"""Shared image-space scale for racket ownership and shuttle contact."""
from math import isfinite
from statistics import median


def player_scales(tracking):
    frames = tracking["frames"]
    radius = max(1, round(tracking["fps"] * .15))
    observed = []
    for frame in frames:
        heights = {}
        for p in frame["players"]:
            h = p.get("boxHeight") or 0
            if h > 0 and isfinite(h) and not p.get("poseInterpolated"):
                heights[p["playerId"]] = h
        observed.append(heights)

    # Only use a continuous track. Never carry a scale across a missing pose.
    result = []
    for i, current in enumerate(observed):
        scales = {}
        for pid, h in current.items():
            samples = [h]
            for direction in (-1, 1):
                for offset in range(1, radius+1):
                    j = i + direction*offset
                    if not 0 <= j < len(frames) or pid not in observed[j]:
                        break
                    samples.append(observed[j][pid])
            # Keep ordinary depth changes. Suppress isolated box outliers only.
            scales[pid] = h
            if len(samples) >= 5:
                center = median(samples)
                mad = median(abs(x-center) for x in samples)
                if abs(h-center) > max(.10*center, 3*1.4826*mad):
                    scales[pid] = max(.8*h, min(1.25*h, center))
        result.append(scales)
    return result
