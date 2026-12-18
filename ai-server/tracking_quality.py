"""Conservative eligibility for position coaching. Does not score player skill."""
import math


def assess(data, raw=None):
    frames = data["frames"]
    n, fps = len(frames), data["fps"]
    if not n or not math.isfinite(fps) or fps <= 0 or data["totalFrames"] != n:
        raise ValueError("Invalid tracking duration")
    keys = ("videoName", "mode", "startFrame", "totalFrames", "fps")
    paired = raw is not None and all(raw.get(k)==data.get(k) for k in keys)
    paired = paired and len(raw["frames"]) == n
    doubles = data.get("mode")=="doubles"
    def key(p):
        return p["playerId"] if doubles else p["side"]
    def index(f, i):
        if f["frameIndex"] != i:
            raise ValueError("Tracking frames out of order")
        result = {key(p):p for p in f["players"]}
        if len(result)!=len(f["players"]):
            raise ValueError("Duplicate player in frame")
        return result
    filtered = [index(f,i) for i,f in enumerate(frames)]
    source = [{} for _ in frames]
    if paired:
        for i, f in enumerate(raw["frames"]):
            if doubles:
                source[i] = index(f, i)
                continue
            if f["frameIndex"] != i:
                raise ValueError("Tracking frames out of order")
            # Singles can contain multiple raw tracks per side. Only use
            # the track selected by tracking_filter for this frame.
            for side, selected in filtered[i].items():
                pid = selected.get("originalId")
                matches = [p for p in f["players"] if p["side"] == side
                           and pid is not None and p["playerId"] == pid]
                if len(matches) == 1:
                    source[i][side] = matches[0]
    court = data["court"]
    players = {}
    minimum = max(1, round(fps))
    for pid in sorted(set().union(*filtered)):
        states = []
        runs = []
        start = None
        for i, row in enumerate(filtered):
            p, original = row.get(pid), source[i].get(pid)
            if p is None:
                status = "missing"
            elif p.get("occlusionEstimated") or p.get("interpolated") or (original and original.get("poseInterpolated")):
                status = "interpolated"
            elif (not original or original.get("poseInterpolated") is not False
                  or p.get("interpolated") is not False or original["side"] != p["side"]):
                status = "unknown"
            elif not (0 <= p["courtX"] <= court["width"] and
                      0 <= p["courtY"] <= court["height"]):
                status = "outside"
            else:
                status = "observed"
            states.append(status)
            if status == "observed" and start is None:
                start = i
            if start is not None and (status != "observed" or i == n-1):
                end = i + int(status=="observed")
                if end-start >= minimum:
                    runs.append([start,end])
                start = None
        # Flag implausible travel over 0.2 s, ignoring gaps in the track.
        lag = max(1,round(.2*fps))
        jumps = []
        for i in range(lag,n):
            if "missing" in states[i-lag:i+1]:
                continue
            a,b = filtered[i-lag][pid],filtered[i][pid]
            speed = math.hypot(a["courtX"]-b["courtX"],a["courtY"]-b["courtY"])*fps/lag
            if speed > 10:
                jumps.append(i)
        counts = {s:states.count(s) for s in ("observed","interpolated","missing","unknown","outside")}
        usable = sum(b-a for a,b in runs)
        players[pid] = dict(counts=counts, usableFrames=usable,
                            usableRanges=runs, usableRate=round(usable/n,4),
                            jumpWindowEnds=jumps,
                            eligible=not jumps and usable/n>=.8 and usable>=round(5*fps))
    return dict(players=players, sourceMatched=paired, minRunFrames=minimum,
                minUsableRate=.8, minUsableFrames=round(5*fps),
                maxSpeedMps=10, speedWindowFrames=max(1,round(.2*fps)),
                rangeFormat="local [start,end)")
