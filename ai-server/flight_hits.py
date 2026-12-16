"""Doubles: require a change in flight, use racket detections as corroboration."""
import math
import numpy as np


def swing(contact, i, pid, arm, h, fps):
    # Displacement relative to the shoulder ignores whole-body translations.
    radius = max(2, round(.13*fps))
    offsets = []
    for frame in contact.raw[max(0,i-radius):i+radius+1]:
        for pose in frame["players"]:
            if pose["playerId"] != pid or pose.get("poseInterpolated"):
                continue
            wrist = pose["joints"].get(arm+"Wrist")
            shoulder = pose["joints"].get(arm+"Shoulder")
            if wrist and shoulder and min(wrist["confidence"], shoulder["confidence"]) >= .35:
                offsets.append((wrist["x"]-shoulder["x"],wrist["y"]-shoulder["y"]))
    if len(offsets) < 3:
        return 0.
    return min(.5,max(math.dist(a,b) for a in offsets for b in offsets)/h)


def owner(contact, i, xy, fps, width):
    poses = {p["playerId"]: p for p in contact.raw[i]["players"]}
    scores = []
    seen = {}
    for player in contact.filtered[i]["players"]:
        pose = poses.get(player.get("originalId"))
        if not pose or player.get("interpolated") or pose.get("poseInterpolated"):
            continue
        h = pose["boxHeight"]
        if h <= 0:
            continue
        wrists = [(k[:-5],w) for k,w in pose["joints"].items()
                  if k.endswith("Wrist") and w and w["confidence"] >= .35]
        if not wrists:
            continue
        side = player["side"]
        seen[side] = seen.get(side, 0) + 1
        options = []
        for arm,w in wrists:
            pixels = math.dist(xy,(w["x"],w["y"]))
            distance = pixels/h
            if distance > .72 or xy[1] >= pose["footY"]-.12*h:
                continue
            activity = swing(contact,i,pose["playerId"],arm,h,fps)
            if distance > .65 and activity < .15:
                continue
            # Penalize distant foreground hands and reward an active arm.
            score = pixels/math.sqrt(h*width*.16) - activity
            options.append((score,side,player["playerId"],distance,activity))
        if options:
            scores.append(min(options))
    if not scores:
        return None
    scores.sort()
    score,side,pid,distance,activity = scores[0]
    for other,team,_,_,_ in scores[1:]:
        if other-score < .1:
            if team != side:
                return None
            pid = None
    if seen.get(side, 0) < 2:
        pid = None
    contest = any(team != side and motion >= .15 and gap <= .7
                  for _,team,_,gap,motion in scores[1:])
    return dict(side=side,playerId=pid,contested=contest,wristDistanceRatio=round(distance,3),
                armMotion=round(activity,3))


def detect_turns(frames, contact, fps, width, unsupported):
    # Work at a normalized 30 Hz / 1920 px scale without modifying observations.
    scale = 1920 / width
    time = 30 / fps
    ids = [i for i,p in enumerate(frames) if p["visible"]]
    pos = {i:np.array([frames[i]["x"],frames[i]["y"]],float) for i in ids}
<<<<<<< HEAD
    # Remove isolated spikes before measuring either side of a turn.
    spikes = set()
    for a in ids:
        if not all(t in pos for t in range(a-2,a+3)):
            continue
        jump = min(math.dist(pos[a],pos[t]) for t in (a-1,a+1))
        if (jump*scale > 50 and math.dist(pos[a-1],pos[a+1]) < .25*jump
                and max(math.dist(pos[a-1],pos[a-2]), math.dist(pos[a+1],pos[a+2])) < .3*jump):
            spikes.add(a)
    ids = [i for i in ids if i not in spikes]
    candidates = []

    def flight(keys):
        span = (keys[-1]-keys[0])*time
        if span > 6 or span < 1:
            return None
        delta = pos[keys[-1]]-pos[keys[0]]
        speed = math.hypot(*delta)*scale/span
        if not 3 <= speed <= 230:
            return None
        # Reject spikes and switches between unrelated detections.
        length = sum(math.dist(pos[a],pos[b]) for a,b in zip(keys,keys[1:]))
        if length > 1.22*math.hypot(*delta):
            return None
        return delta/span, speed

    for k in range(2,len(ids)-2):
        a = ids[k]
        for offset in (0,1):
            if k+offset+2 >= len(ids):
                continue
            b = ids[k+offset]
            gap = (b-a)*time
            if offset and (b-a == 1 or gap > 5.1):
                continue
            left = flight(ids[k-2:k+1])
            right = flight(ids[k+offset:k+offset+3])
            if not left or not right:
                continue
            u, incoming = left
            v, outgoing = right
            angle = math.degrees(math.atan2(abs(u[0]*v[1]-u[1]*v[0]),u@v))
            if angle < 40:
                continue
            i, xy = a, pos[a]
            if offset:
                # Solve for a shared time of contact inside the missing interval.
                change = u-v
                dt = float((pos[b]-pos[a]-gap*v)@change/(change@change))
                if not 0 <= dt <= gap:
                    continue
                x1, x2 = pos[a]+dt*u, pos[b]-(gap-dt)*v
                if math.dist(x1,x2)*scale > 25:
                    continue
                xy = (x1+x2)/2
                i = a+round(dt/time)
            racket = contact.find(i,frames)
            # Without a racket, require an established approach before the turn.
            if not racket and (k < 3 or (a-ids[k-3])*time > 8):
                continue
            impulse = math.hypot(*(u-v))*scale
            # A smooth apex or a slow bounce is not a strike.
            if (outgoing < 5 or impulse < (10 if racket else 13)
                    or (not racket and angle < 55)
                    or (offset and not racket and angle < 75)):
                continue
            evidence = racket or owner(contact,i,xy,fps,width)
            if not racket and impulse < 16 and (angle < 110 or not evidence or evidence["armMotion"] < .25):
                continue
            if evidence is None:
                unsupported.append(dict(frameIndex=i,timeMs=frames[i]["timeMs"],
                                        angle=round(angle)))
                continue
            if not racket and not offset:
                # At the clip edge a weak arm motion alone cannot establish
                # an incoming shot (e.g. a serve or shuttle release).
                if a < .15*fps and evidence["armMotion"] < .15:
                    continue
            hit = dict(frameIndex=i, timeMs=frames[i]["timeMs"],
                       x=round(float(xy[0])), y=round(float(xy[1])),
                       angle=round(angle), hitter=evidence["side"],
                       distance=evidence.get("racketDistanceRatio",evidence.get("wristDistanceRatio")),
                       evidence="racket" if racket else "trajectory",
                       estimatedContact=bool(offset or frames[i].get("source")=="motion"), **evidence)
            rank = (bool(racket), impulse, angle)
            candidates.append((rank,hit))

    # One event per swing. Keep the strongest change instead of the last one.
    hits = []
    for _, hit in sorted(candidates,key=lambda item:item[0],reverse=True):
        if all(abs(hit["timeMs"]-other["timeMs"]) > 230 for other in hits):
            hits.append(hit)
    return sorted(hits,key=lambda hit:hit["frameIndex"])


def frozen_returns(hits, frames, contact, fps, width):
    """Estimate a return only across a stuck detection and a reversed flight."""
    result = []
    for first, last in zip(hits, hits[1:]):
        result.append(first)
        if (first["hitter"] != last["hitter"] or
                any(h.get("estimatedContact") or h.get("contested") for h in (first,last))):
            continue
        lo, hi = first["frameIndex"], last["frameIndex"]
        if not .6*fps <= hi-lo <= 2*fps:
            continue
        points = {i: np.array([frames[i]["x"], frames[i]["y"]],float)
                  for i in range(lo,hi+1) if frames[i]["visible"] and frames[i].get("source") != "motion"}
        step = max(2,round(.1*fps))
        if lo not in points or lo+step not in points or hi not in points:
            continue
        incoming = points[lo+step]-points[lo]
        options = []
        for b in range(lo+2*step,hi-step):
            if not all(t in points for t in range(b,b+step+1)):
                continue
            stuck = [points[t] for t in range(b-2*step,b) if t in points]
            if len(stuck) < 1.5*step or max(math.dist(p,stuck[-1]) for p in stuck) > .01*width:
                continue
            velocity = (points[b+step]-points[b])/step
            if (math.dist(stuck[-1],points[b]) < .06*width
                    or np.linalg.norm(velocity)*fps < .25*width
                    or incoming@velocity >= -.6*np.linalg.norm(incoming)*np.linalg.norm(velocity)
                    or (points[hi]-points[b])@velocity <= 0):
                continue
            if any(math.dist(points[t],points[b]+(t-b)*velocity) > .013*width
                   for t in range(b,b+step+1)):
                continue
            for dt in range(1,step+1):
                i = b-dt
                xy = points[b]-dt*velocity
                evidence = owner(contact,i,xy,fps,width)
                if (not evidence or evidence["side"] == first["hitter"] or evidence["contested"]
                        or evidence["playerId"] is None or evidence["armMotion"] < .3
                       ):
                    continue
                options.append((i,xy,evidence))
                break
        if len(options) == 1:
            i,xy,e = options[0]
            result.append(dict(frameIndex=i,timeMs=frames[i]["timeMs"],hitter=e["side"],
                               x=round(float(xy[0])),y=round(float(xy[1])),inferred=True,
                               estimatedContact=True,evidence="frozenReturn",
                               distance=e["wristDistanceRatio"],**e))
    return result + hits[-1:]
=======
    candidates = []

    def flight(keys):
        span = (keys[-1]-keys[0])*time
        if span > 6 or span < 1:
            return None
        delta = pos[keys[-1]]-pos[keys[0]]
        speed = math.hypot(*delta)*scale/span
        if not 3 <= speed <= 230:
            return None
        # Reject spikes and switches between unrelated detections.
        length = sum(math.dist(pos[a],pos[b]) for a,b in zip(keys,keys[1:]))
        if length > 1.22*math.hypot(*delta):
            return None
        return delta/span, speed

    for k in range(2,len(ids)-2):
        a = ids[k]
        for offset in (0,1):
            if k+offset+2 >= len(ids):
                continue
            b = ids[k+offset]
            gap = (b-a)*time
            if offset and (b-a == 1 or gap > 5.1):
                continue
            left = flight(ids[k-2:k+1])
            right = flight(ids[k+offset:k+offset+3])
            if not left or not right:
                continue
            u, incoming = left
            v, outgoing = right
            angle = math.degrees(math.atan2(abs(u[0]*v[1]-u[1]*v[0]),u@v))
            if angle < 40:
                continue
            i, xy = a, pos[a]
            if offset:
                # Solve for a shared time of contact inside the missing interval.
                change = u-v
                dt = float((pos[b]-pos[a]-gap*v)@change/(change@change))
                if not 0 <= dt <= gap:
                    continue
                x1, x2 = pos[a]+dt*u, pos[b]-(gap-dt)*v
                if math.dist(x1,x2)*scale > 25:
                    continue
                xy = (x1+x2)/2
                i = a+round(dt/time)
            racket = contact.find(i,frames)
            # Without a racket, require an established approach before the turn.
            if not racket and (k < 3 or (a-ids[k-3])*time > 8):
                continue
            impulse = math.hypot(*(u-v))*scale
            # A smooth apex or a slow bounce is not a strike.
            if (outgoing < 5 or impulse < (10 if racket else 13)
                    or (not racket and angle < 55)
                    or (offset and not racket and angle < 75)):
                continue
            evidence = racket or owner(contact,i,xy,fps,width)
            if not racket and impulse < 16 and (angle < 110 or not evidence or evidence["armMotion"] < .25):
                continue
            if evidence is None:
                unsupported.append(dict(frameIndex=i,timeMs=frames[i]["timeMs"],
                                        angle=round(angle)))
                continue
            hit = dict(frameIndex=i, timeMs=frames[i]["timeMs"],
                       x=round(float(xy[0])), y=round(float(xy[1])),
                       angle=round(angle), hitter=evidence["side"],
                       distance=evidence.get("racketDistanceRatio",evidence.get("wristDistanceRatio")),
                       evidence="racket" if racket else "trajectory",
                       estimatedContact=bool(offset or frames[i].get("source")=="motion"), **evidence)
            rank = (bool(racket), impulse, angle)
            candidates.append((rank,hit))

    # One event per swing. Keep the strongest change instead of the last one.
    hits = []
    for _, hit in sorted(candidates,key=lambda item:item[0],reverse=True):
        if all(abs(hit["timeMs"]-other["timeMs"]) > 230 for other in hits):
            hits.append(hit)
    return sorted(hits,key=lambda hit:hit["frameIndex"])
>>>>>>> branch 'main' of https://github.com/imnoobman-beep/Rally_2dproject.git


def resolve_overlap(hits):
    """Only resolve existing strong turns in a continuous exchange, never add a strike."""
    for left,hit,right in zip(hits,hits[1:],hits[2:]):
        if (not hit.get("contested") or hit["angle"] < 90
                or left.get("contested") or right.get("contested")
                or left["hitter"] != hit["hitter"] or right["hitter"] != hit["hitter"]
                or right["timeMs"]-left["timeMs"] > 2000
                or min(left.get("armMotion",0),right.get("armMotion",0)) < .25
                or hit["armMotion"] >= min(left["armMotion"],right["armMotion"])):
            continue
        hit["initialSide"] = hit["side"]
        hit["side"] = hit["hitter"] = "far" if hit["side"]=="near" else "near"
        hit.update(playerId=None,inferred=True,estimatedContact=True,
                   evidence="overlap",distance=None)
        hit.pop("wristDistanceRatio",None)
        hit.pop("armMotion",None)
