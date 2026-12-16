"""Map temporary tracker IDs to four persistent slots in a fixed-camera rally."""
from itertools import product
from math import dist, isfinite


def assign_slots(tracks, sides, fps):
    by_frame = {}
    for raw, samples in tracks.items():
        side = sides[raw]
        last_ground = None
        for frame, sample in sorted(samples.items()):
            x, y = sample["court_x"], sample["court_y"]
            if not (isfinite(x) and isfinite(y) and -1 <= x <= 7.1):
                continue
            on_ground = (5.95 <= y <= 14.9) if side == "near" else (-1.5 <= y <= 7.45)
            if on_ground:
                last_ground = frame, y
            elif last_ground and frame-last_ground[0] <= .4*fps:
                # During jumps the floor projection can move behind the baseline.
                # Stabilize matching only; preserve observed joints and coordinates.
                y = last_ground[1]
            else:
                continue
            by_frame.setdefault((frame, side), {})[raw] = (x, y)

    output = {}
    state = {}
    for (frame, side), positions in sorted(by_frame.items()):
        slots = (1, 2) if side == "near" else (3, 4)
        def cost(slot, raw):
            prev = state.get(slot)
            if raw is None:
                return 4.0
            x, y = positions[raw]
            outside = max(0, -x, x-6.1, -y, y-13.4)
            penalty = outside + .25 * bool(tracks[raw][frame].get("poseInterpolated"))
            if prev is None:
                return 1.5 + penalty
            last, old, pos, velocity = prev
            elapsed = (frame-last)/fps
            prediction = tuple(p+v*min(.25, elapsed) for p,v in zip(pos,velocity))
            distance = dist(prediction, (x,y))
            if dist(pos, (x,y)) > 1.25 + 10*elapsed:
                return float("inf")
            continuity = 1.25 if raw == old and elapsed < 2 else 0
            return distance/(.5+min(elapsed,2)*3) + penalty - continuity

        # Optimize both slots jointly so the same detection cannot be used twice.
        choices = sorted(positions) + [None]
        costs = [{r:cost(slot,r) for r in choices} for slot in slots]
        pair = min(((a,b) for a,b in product(choices, repeat=2)
                    if a is None or a != b),
                   key=lambda ab: costs[0][ab[0]] + costs[1][ab[1]])
        for slot, raw in zip(slots, pair):
            if raw is None:
                continue
            sample = tracks[raw][frame]
            pos = positions[raw]
            velocity = (0.,0.)
            if slot in state:
                last, _, old_pos, old_v = state[slot]
                dt = (frame-last)/fps
                if dt < .25:
                    velocity = tuple(.7*v + .3*max(-8,min(8,(p-q)/dt))
                                     for v,p,q in zip(old_v,pos,old_pos))
            state[slot] = frame, raw, pos, velocity
            sample["trackerId"] = raw
            output.setdefault(slot,{})[frame] = sample
    return output
