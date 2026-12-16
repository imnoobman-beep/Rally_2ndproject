"""Estimate a single off-screen overhead return between two observed turns."""
import math


def overhead_returns(hits, frames, contact, fps, width, height):
    result = []
    for first, last in zip(hits, hits[1:]):
        result.append(first)
        if (first["hitter"] != last["hitter"] or first.get("estimatedContact")
                or last.get("estimatedContact") or last["timeMs"]-first["timeMs"] > 3000):
            continue
        left, right = first["frameIndex"], last["frameIndex"]
        seen = [j for j in range(left,right+1) if frames[j]["visible"]]
        gaps = [(a,b) for a,b in zip(seen,seen[1:]) if b-a >= .3*fps]
        if len(gaps) != 1:
            continue
        a,b = gaps[0]
        stride = max(2,round(fps*.1))
        if a-stride < left or b+stride > right:
            continue
        if not all(frames[i]["visible"] for j in (a-stride,b)
                   for i in range(j,j+stride+1)):
            continue
        start,end = frames[a],frames[b]
        if max(start["y"],end["y"]) > .065*height:
            continue
        if min(frames[a-stride]["y"]-start["y"],
               frames[b+stride]["y"]-end["y"]) < .015*height:
            continue
        # Horizontal reversal distinguishes a return from an uninterrupted lob.
        dx1 = start["x"]-frames[a-stride]["x"]
        dx2 = frames[b+stride]["x"]-end["x"]
        if dx1*dx2 >= 0 or abs(dx1-dx2) < .008*width:
            continue
        team = "near" if first["hitter"] == "far" else "far"
        swings = []
        for i in range(a+stride,b-stride+1):
            for p in contact.raw[i]["players"]:
                h = p["boxHeight"]
                if p["side"] != team or p.get("poseInterpolated") or h <= 0:
                    continue
                pid = p["playerId"]
                if not any(q.get("originalId")==pid and not q.get("interpolated")
                           for q in contact.filtered[i]["players"]):
                    continue
                for arm in ("left","right"):
                    def joint(j, name):
                        for pose in contact.raw[j]["players"]:
                            if pose["playerId"] == pid and not pose.get("poseInterpolated"):
                                q = pose["joints"].get(arm+name)
                                if q and q["confidence"] >= .5:
                                    return q
                    wrist = joint(i,"Wrist")
                    elbow = joint(i,"Elbow")
                    shoulder = joint(i,"Shoulder")
                    prior = joint(i-stride,"Wrist")
                    after = joint(i+stride,"Wrist")
                    if not all((wrist,elbow,shoulder,prior,after)):
                        continue
                    x,y = wrist["x"],wrist["y"]
                    if not y < elbow["y"] < shoulder["y"] or shoulder["y"]-y < .2*h:
                        continue
                    if prior["y"]-y < .06*h or after["y"]-y < .2*h or y > .45*h:
                        continue
                    if max(abs(x-start["x"]),abs(x-end["x"])) > h:
                        continue
                    if (x-start["x"])*dx1 <= 0 or (end["x"]-x)*dx2 <= 0:
                        continue
                    swings.append((y/h,i,pid))
        if not swings or len({s[2] for s in swings}) != 1:
            continue
        if swings[-1][1]-swings[0][1] > .2*fps:
            continue
        _,i,pid = min(swings)
        result.append(dict(frameIndex=i,timeMs=frames[i]["timeMs"],hitter=team,
                           side=team,playerId=pid,estimatedContact=True,inferred=True,
                           evidence="offscreenOverhead",x=None,y=None,
                           lastVisibleFrame=a,nextVisibleFrame=b))
    return result + hits[-1:]
