"""Motion verification for portrait doubles footage, in original image coordinates."""
import math
import cv2
import numpy as np


def shift(a,b):
    # Estimate camera translation for a nearby pair, ignoring moving players.
    pts = cv2.goodFeaturesToTrack(a,180,.01,8)
    if pts is None or len(pts)<8:
        return np.zeros(2)
    nxt, mask, _ = cv2.calcOpticalFlowPyrLK(a,b,pts,None)
    if nxt is None or mask is None:
        return np.zeros(2)
    moves = (nxt-pts).reshape(-1,2)[mask.ravel()==1]
    return np.median(moves,axis=0) if len(moves)>=8 else np.zeros(2)


def observe(video,start,total,width,top,fps):
    candidates=[]
    peaks={}
    lag=max(1,round(fps*.067))
    buffer={}
    cap=cv2.VideoCapture(str(video))
    offsets=np.zeros((total,2))
    try:
        if not cap.isOpened() or not cap.set(cv2.CAP_PROP_POS_FRAMES,start):
            raise RuntimeError("Cannot open portrait video")
        previous=None
        size=min(width,400)
        for i in range(total):
            ok,frame=cap.read()
            if not ok:
                raise RuntimeError("Incomplete portrait clip")
            gray=cv2.cvtColor(cv2.resize(frame[top:top+width],(size,size),interpolation=cv2.INTER_AREA),cv2.COLOR_BGR2GRAY)
            if previous is not None:
                offsets[i]=offsets[i-1]+shift(previous,gray)*width/size
            previous=gray
            candidates.append(blobs(frame))
            buffer[i]=cv2.cvtColor(frame,cv2.COLOR_BGR2GRAY)
            if i>=2*lag:
                t=i-lag
                def align(j):
                    dx,dy=offsets[t]-offsets[j]
                    return cv2.warpAffine(buffer[j],np.float32([[1,0,dx],[0,1,dy]]),
                                          (width,frame.shape[0]),borderMode=cv2.BORDER_REPLICATE)
                change=cv2.subtract(buffer[t],cv2.max(align(i),align(i-2*lag)))
                # Lettering outside the moving scene is fixed to the screen.
                # It must change in both coordinate systems to be a candidate.
                fixed=cv2.subtract(buffer[t],cv2.max(buffer[i],buffer[i-2*lag]))
                change[fixed < 12] = 0
                peaks[t]=features(buffer[t],cv2.GaussianBlur(change,(3,3),.8),width)
                del buffer[i-2*lag]
        return offsets,candidates,peaks
    finally:
        cap.release()


def static_points(points,offsets,width,fps):
    # Reject lights and fixed lettering even when the camera pans.
    span=max(5,round(.20*fps))
    rejected=set()
    for t in points:
        if t+span > len(offsets):
            continue
        ids=[i for i in range(t,t+span) if i in points]
        if len(ids)<.85*span:
            continue
        xy=np.array([points[i] for i in ids])
        if min(np.linalg.norm(np.ptp(x,axis=0)) for x in (xy,xy-offsets[ids])) < width*.018:
            rejected.update(ids)
    return rejected


def supported(points,width,fps):
    # A new location must be part of a coherent flight, never a lone detection.
    keep=set()
    for i in points:
        if not all(t in points for t in (i+1,i+2,i+3)):
            continue
        xy=np.array([points[t] for t in range(i,i+4)])
        delta=np.diff(xy,axis=0)
        speeds=np.linalg.norm(delta,axis=1)
        if not .012*width <= np.linalg.norm(xy[-1]-xy[0]) or max(speeds) > width*3.5/fps:
            continue
        if np.max(np.linalg.norm(np.diff(delta,axis=0),axis=1)) > .018*width+.5*max(speeds):
            continue
        keep.update(range(i,i+4))
    return keep
def blobs(image):
    w=image.shape[1]
    gray=image.min(2)
    n,labels,stats,centers=cv2.connectedComponentsWithStats((gray>180).astype('uint8'))
    cand=[]
    for (x,y,dx,dy,area),(cx,cy) in zip(stats[1:],centers[1:]):
        if not 0.000024*w*w<=area<=.00043*w*w or min(dx,dy)<.005*w or max(dx,dy)>.04*w:continue
        if area<dx*dy*.35 or min(dx,dy)<.36*max(dx,dy):continue
        r=int(max(dx,dy)*1.1)
        box=gray[max(0,y-r):y+dy+r,max(0,x-r):x+dx+r]
        if (box>165).sum()>area*2.8:continue
        cand.append((int(round(cx)),int(round(cy)),int(area)))
    return cand if len(cand)<=100 else []
def tracks(data,offsets,width):
    unit=width/720
    for t,items in enumerate(data):
        if t+4>len(data):break
        for x,y,area in items:
            if area < .00007*width**2:continue
            for u,v,size in data[t+1]:
                if not .6*area <= size <= 1.7*area:continue
                if math.hypot(u-x,v-y)>.06*width:continue
                path=[(x,y,area),(u,v,size)]
                for items2 in data[t+2:t+24]:
                    a,b,_=path[-2];c,d,_=path[-1]
                    opts=[(math.hypot(m-2*c+a,n-2*d+b),(m,n,k)) for m,n,k in items2 if .5*area<=k<=1.8*area]
                    if not opts:break
                    error,next_pt=min(opts)
                    if error>unit*4+.18*math.hypot(c-a,d-b):break
                    path.append(next_pt)
                if len(path)<4:continue
                xy=np.asarray(path)[:,:2]
                moved=xy-offsets[t:t+len(path)]
                if np.linalg.norm(np.ptp(moved,axis=0))<width*.012:continue
                yield t,path

def fuse(raw, offsets, data, width, fps, peaks):
    base={i:(p["x"],p["y"]) for i,p in raw.items()}
    final={}
    allowed=supported(base,width,fps)-static_points(base,offsets,width,fps)
    for i in sorted(allowed):
        final[i]=dict(x=base[i][0],y=base[i][1],source="tracknet")
    # Accept consistent arcs or extend a model-confirmed trajectory from a nearby, moving white object.
    if not final:
        return final
    for t,path in tracks(data,offsets,width):
        end=t+len(path)-1
        xy=np.array(path)[:,:2]-offsets[t:end+1]
        travel=np.linalg.norm(xy[-1]-xy[0])
        speed=travel/(end-t)
        arc=len(path)>=max(7,.22*fps) and xy[0,1]-xy[:,1].min()>.008*width and xy[-1,1]-xy[:,1].min()>.006*width
        if arc and np.std(np.array(path)[:,2]) < .2*np.mean(np.array(path)[:,2]):
            for i,(x,y,_) in enumerate(path,t):
                final.setdefault(i,dict(x=x,y=y,source="motion"))
            continue
        if not arc and (speed<.009*width*30/fps or travel < .05*width):
            continue
        for j,k in [(t,-1),(end,1)]:
            anchor=next((i for i in range(j+k,j+k*(1+round(.2*fps)),k)
                         if i in final and final[i]["source"]!="motion"),None)
            if anchor is None:continue
            point=path[0 if k==-1 else -1][:2]
            distance=math.dist(point,(final[anchor]["x"],final[anchor]["y"]))
            if distance<width*(.03+.035*abs(j-anchor)*30/fps):
                for i,(x,y,_) in enumerate(path,t):
                    if i not in final:
                        final[i]=dict(x=x,y=y,source="motion")
                break
    # Trace a recovered approach backwards only while bright motion agrees.
    for t in sorted(final):
        if t-1 in final or final[t]["source"]!="motion":continue
        if not all(t+j in final for j in (1,2,3)):continue
        def at(i):return np.array([final[i]["x"],final[i]["y"]])
        pt=at(t)
        velocity=(pt-at(t+3))/3
        found={}
        for j in range(t-1,max(-1,t-round(.3*fps)),-1):
            if j in final:break
            opts=[(np.linalg.norm(pt+velocity-[x,y]),x,y) for s,x,y in peaks.get(j,[]) if s>=100]
            if not opts:break
            err,x,y=min(opts)
            if err>.008*width+.4*np.linalg.norm(velocity):break
            velocity=.7*(np.array([x,y])-pt)+.3*velocity
            pt=np.array([x,y])
            found[j]=dict(x=x,y=y,source="motion")
        if len(found)>=3:final.update(found)
    return final

def features(now,response,width):
    r=max(3,round(.009*width))
    contrast=cv2.morphologyEx(now,cv2.MORPH_TOPHAT,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*r+1,2*r+1)))
    score=cv2.min(response,contrast)
    peak=cv2.dilate(score,np.ones((2*r+1,2*r+1),np.uint8))
    yy,xx=np.where((score==peak)&(score>=40)&(now>=155))
    return sorted([(int(score[y,x]),int(x),int(y)) for x,y in zip(xx,yy)],reverse=True)[:80]

def refine(positions, config, tracking):
    width, height, fps = tracking["width"], tracking["height"], tracking["fps"]
    if config["mode"] != "doubles" or height <= width or not positions:
        return positions
    top = (height-width)//2
    offsets, data, peaks = observe(config["video_path"], tracking["startFrame"],
                                  tracking["totalFrames"],width,top,fps)
    return fuse(positions, offsets, data, width, fps, peaks)

