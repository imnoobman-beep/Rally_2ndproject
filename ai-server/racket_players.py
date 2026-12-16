"""Associate racket detections with tracked players. Never infer hits here."""
import json
import math
from collections import Counter
from pathlib import Path
from contact_scale import player_scales


def match_frame(boxes, raw, filtered, scales=None):
    poses = {p["playerId"]: p for p in raw}
    options = []
    for box in boxes:
        box.pop("wristDistanceRatio", None)
        box.update(playerId=None, reason="static" if box["static"] else "unmatched")
        if box["static"]:
            continue
        x, y, r, b = box["xyxy"]
        scores = []
        for p in filtered:
            pose = poses.get(p.get("originalId"))
            if not pose or p.get("interpolated") or p.get("occlusionEstimated") or pose.get("poseInterpolated"):
                continue
            height = (pose.get("boxHeight") or 0) if scales is None else scales.get(pose["playerId"], 0)
            if height <= 0 or math.hypot(r-x, b-y) > .65 * height:
                continue
            distances = []
            for name in ("leftWrist", "rightWrist"):
                wrist = (pose.get("joints") or {}).get(name)
                if not wrist or wrist.get("confidence", 0) < .5:
                    continue
                distance = math.hypot((x+r)/2-wrist["x"], (y+b)/2-wrist["y"])
                distances.append(distance/height)
            if distances:
                scores.append((min(distances), p["playerId"]))
        scores.sort()
        if not scores or scores[0][0] > .45:
            continue
        if len(scores)>1 and scores[1][0]-scores[0][0] < .08:
            box["reason"] = "ambiguous"
            continue
        distance, pid = scores[0]
        options.append((distance, -box["confidence"], pid, box))

    used = set()
    for distance, _, pid, box in sorted(options, key=lambda o: o[:2]):
        if pid in used:
            box["reason"] = "duplicate"
            continue
        used.add(pid)
        box.update(playerId=pid, reason="matched", wristDistanceRatio=round(distance, 4))


def associate(data, folder):
    tracks = [json.loads((folder / name).read_text(encoding="utf-8-sig"))
              for name in ("tracking.json", "tracking_filtered.json")]
    start = data["startFrame"]
    counts = Counter()
    players = Counter()
    for t in tracks:
        if (any(t[k] != data[k] for k in ("videoName","mode","width","height"))
                or abs(t["fps"]-data["fps"]) > .01
                or start < t["startFrame"]
                or start+len(data["frames"]) > t["startFrame"]+len(t["frames"])):
            raise ValueError("Tracking and racket video segments differ")
    scales = player_scales(tracks[0]) if data["mode"] == "doubles" else None
    for i, frame in enumerate(data["frames"]):
        source = start+i
        if frame["frameIndex"] != i or frame["sourceFrame"] != source:
            raise ValueError("Invalid racket frame index")
        groups = []
        for t in tracks:
            index = source-t["startFrame"]
            entry = t["frames"][index]
            if entry["frameIndex"] != index:
                raise ValueError("Invalid tracking frame index")
            groups.append(entry["players"])
        scale = None if scales is None else scales[source-tracks[0]["startFrame"]]
        match_frame(frame["detections"], *groups, scales=scale)
        for box in frame["detections"]:
            counts[box["reason"]] += 1
            if box["playerId"] is not None:
                players[str(box["playerId"])] += 1
    data["summary"].update(association=dict(counts), playerDetections=dict(players))


def save_matches(data, folder):
    associate(data, folder)
    tmp = folder/"racket_players.json.tmp"
    tmp.write_text(json.dumps(data, indent=2), encoding="utf-8")
    tmp.replace(folder/"racket_players.json")
    print(data["summary"])


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("folder", type=Path)
    folder = parser.parse_args().folder
    data = json.loads((folder/"racket.json").read_text(encoding="utf-8"))
    save_matches(data, folder)
