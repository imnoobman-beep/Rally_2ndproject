import json
import math
import os
from pathlib import Path


def stationary(frames, fps):
    """Flag persistent, nearly identical boxes for a fixed camera."""
    radius = max(3, round(fps * 0.3))
    for i, frame in enumerate(frames):
        lo, hi = max(0, i-radius), min(len(frames), i+radius+1)
        for box in frame["detections"]:
            x, y, r, b = box["xyxy"]
            tolerance = max(2, .08 * math.hypot(r-x, b-y))
            matches = []
            for j in range(lo, hi):
                if any(max(abs(a-c) for a, c in zip(box["xyxy"], other["xyxy"]))
                       <= tolerance for other in frames[j]["detections"]):
                    matches.append(j)
            box["static"] = (len(matches) >= max(4, math.ceil(.65*(hi-lo)))
                             and matches[-1]-matches[0] >= radius)


def analyze(config, weights, size=1920, confidence=.1):
    import cv2
    from ultralytics import YOLO

    model = YOLO(str(weights))
    ids = [k for k, v in model.names.items() if v.lower() == "racket"]
    if not ids:
        raise ValueError("Missing racket class")
    cap = cv2.VideoCapture(config["video_path"])
    start, limit = config["start"], config["limit"]
    frames = []
    try:
        fps = cap.get(cv2.CAP_PROP_FPS)
        if not cap.isOpened() or not fps > 0:
            raise ValueError("Cannot read video or FPS")
        if start and not cap.set(cv2.CAP_PROP_POS_FRAMES, start):
            raise ValueError("Cannot seek to start")
        while not limit or len(frames) < limit:
            ok, image = cap.read()
            if not ok:
                if limit or not frames:
                    raise RuntimeError("Incomplete video segment")
                break
            h, w = image.shape[:2]
            result = model.predict(image, imgsz=size, conf=confidence,
                                   classes=ids, verbose=False)[0]
            boxes = [{"xyxy": row[:4], "confidence": row[4]}
                     for row in result.boxes.data.tolist()]
            i = len(frames)
            frames.append(dict(frameIndex=i, sourceFrame=start+i, detections=boxes))
            if len(frames) % 30 == 0:
                print("Frames processed", len(frames), flush=True)
    finally:
        cap.release()

    stationary(frames, fps)
    boxes = [b for f in frames for b in f["detections"]]
    count = sum(b["static"] for b in boxes)
    summary = dict(raw=len(boxes), static=count, candidates=len(boxes)-count)
    data = dict(videoName=config["video_name"], startFrame=start, fps=fps,
                width=w, height=h, totalFrames=len(frames), mode=config["mode"],
                model=Path(weights).name, imgsz=size, confidence=confidence,
                summary=summary, frames=frames)
    target = config["tracking_dir"] / "racket.json"
    tmp = target.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, indent=2), encoding="utf-8")
    tmp.replace(target)
    print(target, summary)
    if all((target.parent / name).is_file()
           for name in ("tracking.json", "tracking_filtered.json")):
        from racket_players import save_matches
        save_matches(data, target.parent)
    else:
        print("Player association skipped: missing tracking files")


if __name__ == "__main__":
    from analysis_config import get_config
    config = get_config()
    weights = Path(os.getenv("RACKET_WEIGHTS", Path.home() / "Desktop/best.pt"))
    if not weights.is_file():
        raise FileNotFoundError(weights)
    analyze(config, weights)
