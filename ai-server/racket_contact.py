"""Require spatial contact in the same image as the observed shuttle."""
import json
import math
from contact_scale import player_scales


class RacketContact:
    def __init__(self, folder, tracking, shuttle):
        def load(name):
            return json.loads((folder / name).read_text(encoding="utf-8-sig"))

        filtered = load("tracking_filtered.json")
        rackets = load("racket_players.json")
        for data in (tracking, filtered, rackets, shuttle):
            keys = ["videoName", "width", "height", "totalFrames"]
            if data is not shuttle:
                keys.extend(["mode", "startFrame"])
            if (any(data[k] != tracking[k] for k in keys)
                    or abs(data["fps"] - tracking["fps"]) > .01
                    or len(data["frames"]) != tracking["totalFrames"]
                    or any(f["frameIndex"] != i for i, f in enumerate(data["frames"]))):
                raise ValueError("Mismatched tracking, shuttle or racket segment")
        self.filtered = filtered["frames"]
        self.scales = player_scales(tracking)
        # Use the same scale for trajectory and overhead checks, without
        # changing the detector boxes saved in tracking.json.
        self.raw = [dict(f, players=[
            dict(p, boxHeight=scale.get(p["playerId"], 0))
            for p in f["players"]])
            for f, scale in zip(tracking["frames"], self.scales)]
        self.boxes = rackets["frames"]
        self.radius = max(1, round(tracking["fps"] * .033))

    def find(self, index, frames):
        matches = {}
        for j in range(max(0, index-self.radius), min(len(frames), index+self.radius+1)):
            shuttle = frames[j]
            if not shuttle["visible"]:
                continue
            players = {p["playerId"]: p for p in self.filtered[j]["players"]}
            poses = {p["playerId"]: p for p in self.raw[j]["players"]}
            for box in self.boxes[j]["detections"]:
                pid = box["playerId"]
                if box["static"] or box["reason"] != "matched" or pid not in players:
                    continue
                player = players[pid]
                pose = poses.get(player.get("originalId"))
                if not pose or player.get("interpolated") or player.get("occlusionEstimated") or pose.get("poseInterpolated"):
                    continue
                height = self.scales[j].get(pose["playerId"], 0)
                if height <= 0 or player["side"] not in ("near", "far"):
                    continue
                x, y = shuttle["x"], shuttle["y"]
                left, top, right, bottom = box["xyxy"]
                ratio = math.hypot(max(left-x, 0, x-right), max(top-y, 0, y-bottom))/height
                # Allow localization error up to 8% of the player's image height.
                if ratio > .08:
                    continue
                score = (abs(j-index), ratio, -box["confidence"])
                if pid not in matches or score < matches[pid][0]:
                    matches[pid] = score, dict(playerId=pid, side=player["side"],
                        racketFrameIndex=j, racketDistanceRatio=round(ratio, 4),
                        racketConfidence=box["confidence"])
        if len(matches) == 1:
            return next(iter(matches.values()))[1]
        return None
