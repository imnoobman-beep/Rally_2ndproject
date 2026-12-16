"""Extra evidence required when a doubles exchange has only two contacts."""
from math import dist


def supported_pair(group, frames, width, height, fps):
    if len(group) != 2 or {h["hitter"] for h in group} != {"near", "far"}:
        return False
    for hit in group:
        if (hit.get("inferred") or hit.get("estimatedContact") or hit.get("contested")
                or hit.get("playerId") is None or (hit.get("angle") or 0) < 90):
            return False
        if hit.get("evidence") != "racket" and not (
                hit.get("evidence") == "trajectory"
                and (hit.get("armMotion") or 0) >= .25
                and hit.get("wristDistanceRatio", 1) <= .5):
            return False

    start, end = (h["frameIndex"] for h in group)
    if not (0 <= start < end < len(frames) and .25*fps <= end-start <= 2*fps):
        return False
    points = []
    for i in range(start, end+1):
        f = frames[i]
        if not f["visible"] or f.get("source") == "motion":
            continue
        if points and i-points[-1][0] > max(1, round(.1*fps)):
            return False
        points.append((i, (f["x"]/width, f["y"]/height)))
    if (len(points) < max(5, .85*(end-start+1))
            or points[0][0] != start or points[-1][0] != end):
        return False
    steps = [dist(a[1], b[1]) for a,b in zip(points,points[1:])]
    span = dist(points[0][1],points[-1][1])
    # Reject stationary jitter, jumps between objects and repeated reversals.
    return span >= .1 and max(steps) <= .4*span and sum(steps) <= 1.8*span
