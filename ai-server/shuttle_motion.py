"""Refine short gaps using local temporal contrast in a fixed-camera clip."""
import cv2
import numpy as np


def recover(shuttle, video, start=0):
    frames = shuttle["frames"]
    fps = shuttle["fps"]
    scale = shuttle["width"] / 1920
    ids = [i for i,p in enumerate(frames) if p["visible"]]
    xy = {i:np.array([frames[i]["x"], frames[i]["y"]], float) for i in ids}
    gaps = {}
    for k in range(1,len(ids)-2):
        l,a,b,r = ids[k-1:k+3]
        if not 1 < b-a <= .4*fps or max(a-l,r-b) > .25*fps:
            continue
        if np.linalg.norm(xy[b]-xy[a]) > .2*shuttle["width"]:
            continue
        gaps[b] = l,a,b,r
    if not gaps:
        return 0
    lag = max(1,round(fps*.067))
    cap = cv2.VideoCapture(str(video))
    if not cap.isOpened():
        raise OSError(f"Cannot read {video}")
    images = {}
    count = 0

    def follow(l,a,b):
        velocity = (xy[a]-xy[l])/abs(a-l)
        point = xy[a]
        found = {}
        for j in range(a+(1 if b>a else -1),b,1 if b>a else -1):
            if j-lag not in images or j+lag not in images:
                break
            expected = point+velocity
            speed = np.linalg.norm(velocity)
            radius = min(24*scale, 7*scale+.38*speed)
            x,y = expected
            x0,y0 = max(0,int(x-radius-5)), max(0,int(y-radius-5))
            x1,y1 = int(x+radius+6),int(y+radius+6)
            if x1<=x0 or y1<=y0 or x0>=shuttle["width"] or y0>=shuttle["height"]:
                break
            before,now,after = [images[t][y0:y1,x0:x1] for t in (j-lag,j,j+lag)]
            diff = cv2.subtract(now,cv2.max(before,after))
            response = cv2.GaussianBlur(diff,(0,0),max(.8,2*scale))
            yy,xx = np.indices(response.shape)
            dist = np.hypot(xx+x0-x,yy+y0-y)
            score = np.where(dist <= radius,response/(1+2*(dist/radius)**2),0)
            py,px = np.unravel_index(np.argmax(score),score.shape)
            if score[py,px] < 18 or response[py,px] < 26 or now[py,px] < 110:
                break
            nxt = np.array([x0+px,y0+py])
            if np.linalg.norm(nxt-point) < 1.5*scale:
                break
            velocity = .65*(nxt-point)+.35*velocity
            point = nxt
            found[j] = point
        return found

    try:
        if start and not cap.set(cv2.CAP_PROP_POS_FRAMES,start):
            raise OSError("Cannot seek to clip")
        for i in range(min(len(frames),max(gaps)+lag)):
            ok,img = cap.read()
            if not ok:
                raise OSError("Incomplete video segment")
            images[i] = cv2.cvtColor(img,cv2.COLOR_BGR2GRAY)
            images.pop(i-round(.4*fps)-2*lag-2,None)
            end = i-lag+1
            if end not in gaps:
                continue
            l,a,b,r = gaps[end]
            forward,back = follow(l,a,b),follow(r,b,a)
            for j in range(a+1,b):
                choices = [s[j] for s in (forward,back) if j in s]
                if not choices:
                    continue
                if len(choices)==2 and np.linalg.norm(choices[0]-choices[1])>10*scale:
                    continue
                if len(choices)==1 and max(len(forward) if j in forward else 0,
                                            len(back) if j in back else 0)<2:
                    continue
                x,y = np.rint(np.mean(choices,axis=0)).astype(int)
                if "rejection" in frames[j]:
                    frames[j]["originalRejection"] = frames[j].pop("rejection")
                frames[j].update(x=int(x),y=int(y),visible=True,source="motion")
                count += 1
    finally:
        cap.release()
    return count
