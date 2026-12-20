"""Conservative lateral rejection for calibrated, fixed-camera doubles footage."""
import math
import numpy as np


def filter_court(shuttle, tracking, folder):
    path = folder / "court_manual.npz"
    if not path.exists():
        path = folder / "court.npz"
    if not path.exists():
        return {"status": "no calibration"}
    with np.load(path) as court:
        H = court["H"] if "H" in court else np.linalg.inv(court["H_inverse"])
        scale = shuttle["width"] / float(court["width"])
    frames = shuttle["frames"]
    poses = tracking["frames"]
    if (len(poses) != len(frames) or tracking["videoName"] != shuttle["videoName"]
            or any(f["frameIndex"] != i for i, f in enumerate(poses))):
        raise ValueError("Tracking and shuttle frames differ")
    def project(x, y):
        u, _, w = H @ np.array([x, y, 1.])
        return float(u / w) * scale

    # Ground homography is used only for reference lines, never on airborne points.
    net = [project(x, 6.7) for x in (0, 6.1)]
    span = abs(net[1]-net[0])
    bounds = net + [project(x, 0) for x in (0, 6.1)]
    if not all(map(math.isfinite, bounds)) or span < 1:
        return {"status": "invalid calibration"}
    lo, hi = min(bounds)-.1*span, max(bounds)+.1*span
    step = span * min(.48, .32*30/shuttle["fps"])

    def close_to_player(i):
        f = frames[i]
        for p in poses[i]["players"]:
            if (p.get("poseInterpolated") or not -.6 <= p["courtX"] <= 6.7
                    or not -1 <= p["courtY"] <= 14.4):
                continue
            for hand in ("leftWrist", "rightWrist"):
                w = (p.get("joints") or {}).get(hand)
                if w and w["confidence"] >= .5 and math.hypot(
                        w["x"]-f["x"], w["y"]-f["y"]) <= .35*p["boxHeight"]:
                    return True
        return False

    runs = []
    for i, point in enumerate(frames):
        if not point["visible"]:
            continue
        if (not runs or runs[-1][-1] != i-1
                or abs(point["x"]-frames[i-1]["x"]) > step):
            runs.append([])
        runs[-1].append(i)

    # A wrist overlap alone cannot rescue an unrelated flight. Require
    # a short, plausible link to a court observation across a missed frame.
    def linked(run):
        for edge, direction in ((run[0], -1), (run[-1], 1)):
            for gap in range(2, 5):
                j = edge + direction * gap
                if not 0 <= j < len(frames):
                    break
                if frames[j-direction]["visible"]:
                    break
                other = frames[j]
                if other["visible"] and lo <= other["x"] <= hi:
                    if math.hypot(other["x"]-frames[edge]["x"],
                                  other["y"]-frames[edge]["y"]) <= step*math.sqrt(gap):
                        return True
        return False

    counts = {"outside": 0, "isolatedJump": 0}
    for run in runs:
        # Keep the whole flight, including an outbound shot beyond the sideline.
        anchored = any(lo <= frames[i]["x"] <= hi for i in run)
        reason = None
        if not anchored and not (linked(run) and any(close_to_player(i) for i in run)):
            reason = "outside"
        elif len(run) == 1:
            i = run[0]
            if 0 < i < len(frames)-1:
                a, b = frames[i-1], frames[i+1]
                if a["visible"] and b["visible"] and abs(a["x"]-b["x"]) < step/2:
                    reason = "isolatedJump"
        if reason:
            for i in run:
                p = frames[i]
                p.update(rawX=p["x"], rawY=p["y"], x=None, y=None,
                         visible=False, rejection=reason)
                counts[reason] += 1
    return dict(status="filtered", **counts)
