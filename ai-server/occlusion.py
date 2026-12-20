"""Conservative offline recovery for a fixed camera. No pose synthesis."""
from math import hypot
import numpy as np


def repair_handoffs(slots, fps):
    """Reattach a short crop-only fragment before an unambiguous reappearance."""
    for src, dst in ((3, 4), (4, 3)):
        track, other = slots.get(src, {}), slots.get(dst, {})
        keys = sorted(track)
        for j, start in enumerate(keys):
            if not j or start not in track or start == keys[j-1]+1:
                continue
            prev = keys[j-1]
            if prev not in track or start-prev > .4*fps:
                continue
            end = start
            while end in track and track[end].get("farCrop") and end not in other:
                end += 1
            if not 0 < end-start <= max(1, round(.12*fps)) or end in track:
                continue
            if not all(t in other for t in range(end, end+3)):
                continue
            a, b = track[prev], track[start]
            jump = hypot(a["court_x"]-b["court_x"], a["court_y"]-b["court_y"])
            if jump < .6 + 8*(start-prev)/fps:
                continue
            last, nxt = track[end-1], other[end]
            height = nxt["box"][3]-nxt["box"][1]
            if hypot(last["foot_x"]-nxt["foot_x"], last["foot_y"]-nxt["foot_y"]) > .15*height:
                continue
            for t in range(start,end):
                sample = track.pop(t)
                sample["trackerId"] = -dst
                other[t] = sample


def bridge(coords, frames, pid, fps, short_gap):
    """Bridge only bounded gaps with foreground overlap and plausible motion."""
    mask = np.zeros(len(coords), dtype=bool)
    valid = np.flatnonzero(np.isfinite(coords).all(axis=1))
    for left, right in zip(valid, valid[1:]):
        gap = right-left-1
        if not short_gap < gap <= 1.8*fps:
            continue
        if np.linalg.norm(coords[right]-coords[left]) > min(3., .5+5*(gap+1)/fps):
            continue
        ends = [next((p for p in frames[t]["players"] if p["playerId"] == pid), None)
                for t in (left, right)]
        if any(not p or p.get("poseInterpolated") or
               not all(k in p for k in ("footX","footY","boxHeight")) for p in ends):
            continue
        path = np.linspace(*[[p["footX"],p["footY"],p["boxHeight"]] for p in ends], gap+2)
        covered = 0
        for t, (x,y,h) in enumerate(path[1:-1], left+1):
            for p in frames[t]["players"]:
                size = p.get("boxHeight",0)
                if p["playerId"] == pid or p.get("poseInterpolated") or size <= h:
                    continue
                if "footX" not in p or "footY" not in p:
                    continue
                if (abs(p["footX"]-x) < .23*size and p["footY"] > y
                        and p["footY"]-size < y-.45*h):
                    covered += 1
                    break
        if covered >= .55*gap:
            coords[left+1:right] = np.linspace(coords[left], coords[right], gap+2)[1:-1]
            mask[left+1:right] = True
    return mask
