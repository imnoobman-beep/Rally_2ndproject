"""Second pass on the far half. Never replace a full-frame observation."""
from itertools import permutations
import cv2
import numpy as np


def region(inverse, width, height):
    corners = np.float32([[[0, 0], [6.1, 0], [0, 6.7], [6.1, 6.7]]])
    points = cv2.perspectiveTransform(corners, np.linalg.inv(inverse))[0]
    if not np.isfinite(points).all():
        return None
    scale = np.linalg.norm(points[3] - points[2]) / 6.1
    left, top = points.min(axis=0) - scale * np.array([.7, 2.2])
    right, bottom = points.max(axis=0) + scale * np.array([.7, .4])
    x, y = max(0, int(left)), max(0, int(top))
    w, h = min(width, int(right)), min(height, int(bottom))
    if min(w-x, h-y) < 32 or max(w-x, h-y) >= .85*max(width, height):
        return None
    return x, y, w, h


def duplicate(a, b):
    box, other = a["box"], b["box"]
    intersection = np.maximum(0, np.minimum(box[2:], other[2:]) -
                              np.maximum(box[:2], other[:2])).prod()
    union = np.prod(box[2:]-box[:2]) + np.prod(other[2:]-other[:2]) - intersection
    distance = np.hypot(a["foot_x"]-b["foot_x"], a["foot_y"]-b["foot_y"])
    return intersection > .45*union or distance < .22*min(box[3]-box[1], other[3]-other[1])


def shirt(image, pose):
    joints = pose[[5, 6, 11, 12]]
    if joints[:, 2].min() < .35:
        return None
    shoulders, hips = joints[:2, :2].mean(0), joints[2:, :2].mean(0)
    x, y = np.rint(.65*shoulders + .35*hips).astype(int)
    r = max(2, int(np.linalg.norm(shoulders-hips)*.18))
    patch = image[max(0,y-r):y+r, max(0,x-r):x+r]
    return np.median(patch, axis=(0,1)) if patch.size else None


def recover(slots, config, inverse, width, height, fps, total, foot, project, weights):
    roi = region(inverse, width, height)
    missing = [i for i in range(total) if any(i not in slots.get(k, {}) for k in (3, 4))]
    if not roi or not missing:
        return 0
    from ultralytics import YOLO
    detector = YOLO(str(weights))
    x, y, right, bottom = roi
    candidates = {}
    video = cv2.VideoCapture(config["video_path"])
    try:
        if not video.isOpened() or not video.set(cv2.CAP_PROP_POS_FRAMES, config["start"] + missing[0]):
            return 0
        cursor = missing[0]
        for i in missing:
            while cursor < i:
                if not video.grab():
                    raise RuntimeError("Far court frame unavailable")
                cursor += 1
            ok, image = video.read()
            cursor += 1
            if not ok:
                break
            result = detector(image[y:bottom, x:right], imgsz=1024, conf=.25,
                              device="cpu", verbose=False)[0]
            if result.keypoints is None:
                continue
            occupied = [frames[i] for frames in slots.values() if i in frames]
            for k in (3, 4):
                sample = slots.get(k, {}).get(i)
                if sample and not sample.get("poseInterpolated"):
                    sample["shirt"] = shirt(image, sample["person"])
            found = []
            for box, pose in zip(result.boxes.xyxy.cpu().numpy(), result.keypoints.data.cpu().numpy()):
                if box[3] >= bottom-y-2 or box[1] <= 1:
                    continue
                box = box + np.float32([x, y, x, y])
                pose = pose.copy()
                pose[:, :2] += (x, y)
                fx, fy = foot(pose, box)
                cx, cy = project(fx, fy)
                if not (-.35 <= cx <= 6.45 and -.9 <= cy < 6.7):
                    continue
                sample = dict(box=box, person=pose, foot_x=fx, foot_y=fy,
                              court_x=cx, court_y=cy, farCrop=True, shirt=shirt(image, pose))
                if not any(duplicate(sample, p) for p in occupied + found):
                    found.append(sample)
            if found:
                candidates[i] = found
    finally:
        video.release()
    from occlusion import repair_handoffs
    count = merge(slots, candidates, fps)
    repair_handoffs(slots, fps)
    return count


def merge(slots, candidates, fps):
    # Match to existing observations on both sides of a gap in image space.
    anchors = {k: sorted(slots.get(k, {})) for k in (3, 4)}
    colors = {}
    for k, times in anchors.items():
        samples = [slots[k][t]["shirt"] for t in times if slots[k][t].get("shirt") is not None]
        if len(samples) >= 3:
            colors[k] = np.median(samples, axis=0)
    last = {}
    count = 0
    def distance(a, b):
        return np.hypot(a["foot_x"]-b["foot_x"], a["foot_y"]-b["foot_y"]) / max(1, a["box"][3]-a["box"][1])

    # Before the first full-frame ID, propagate backward from that anchor.
    # Otherwise the order of detector boxes arbitrarily seeds the first IDs.
    pivot = min((times[0] for times in anchors.values() if times), default=0)
    order = sorted((i for i in candidates if i < pivot), reverse=True)
    order.extend(sorted(i for i in candidates if i >= pivot))
    for i in order:
        found = candidates[i]
        free = [k for k in (3, 4) if i not in slots.get(k, {})]
        valid = [a for a in found if any(distance(a, b) < .35 for j in (i-1, i+1)
                                         for b in candidates.get(j, []))]
        def cost(k, a):
            if a is None:
                return 1.
            times = anchors[k]
            idx = np.searchsorted(times, i)
            neighbors = times[max(0, idx-1):idx+1]
            if k in last and (last[k] < pivot) == (i < pivot):
                neighbors.append(last[k])
            if not neighbors:
                return .8
            t = min(neighbors, key=lambda t: abs(i-t))
            gap = abs(i-t)/fps
            if gap > .5:
                return .8
            ref = colors.get(k, slots[k][t].get("shirt"))
            appearance = 0.
            if ref is not None and a.get("shirt") is not None:
                appearance = min(.85, np.mean(np.abs(a["shirt"]-ref))/120)
            return distance(a, slots[k][t])/(.35+5*gap) + min(.4,gap) + appearance

        pairs = permutations(valid + [None]*len(free), len(free))
        best = min(pairs, key=lambda pair: sum(cost(k,a) for k,a in zip(free,pair)))
        for k, a in zip(free, best):
            if a is not None:
                a["trackerId"] = -k
                slots.setdefault(k, {})[i] = a
                last[k] = i
                count += 1
    return count
