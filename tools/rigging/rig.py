import numpy as np
from load import *

def ss(x,a,b):
    t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)

# name, parent, head position (x,y,z)   (L = +X, model faces +Z)
Z=-0.1
BONES=[
 ("Hips",None,(0,-0.02,Z)),
 ("Spine","Hips",(0,0.05,Z)),
 ("Chest","Spine",(0,0.25,Z)),
 ("Neck","Chest",(0,0.46,Z)),
 ("Head","Neck",(0,0.52,Z)),
 ("UpperArm_L","Chest",(0.2,0.38,Z)),
 ("LowerArm_L","UpperArm_L",(0.255,0.25,Z)),
 ("Hand_L","LowerArm_L",(0.285,-0.06,Z)),
 ("UpperArm_R","Chest",(-0.2,0.38,Z)),
 ("LowerArm_R","UpperArm_R",(-0.255,0.25,Z)),
 ("Hand_R","LowerArm_R",(-0.285,-0.06,Z)),
 ("UpperLeg_L","Hips",(0.1,-0.04,Z)),
 ("LowerLeg_L","UpperLeg_L",(0.11,-0.45,Z)),
 ("Foot_L","LowerLeg_L",(0.12,-0.83,Z)),
 ("UpperLeg_R","Hips",(-0.1,-0.04,Z)),
 ("LowerLeg_R","UpperLeg_R",(-0.11,-0.45,Z)),
 ("Foot_R","LowerLeg_R",(-0.12,-0.83,Z)),
]
NAMES=[b[0] for b in BONES]; IDX={n:i for i,n in enumerate(NAMES)}
PARENT=[IDX[b[1]] if b[1] else -1 for b in BONES]
HEAD=np.array([b[2] for b in BONES],float)

def compute_weights(P):
    n=len(P); W=np.zeros((n,len(BONES)))
    x,y=P[:,0],P[:,1]; ax=np.abs(x)
    # torso chain
    chain=[(-0.05,"Hips"),(0.05,"Spine"),(0.25,"Chest"),(0.40,"Chest"),(0.46,"Neck"),(0.52,"Head")]
    T=np.zeros((n,len(BONES)))
    ys=[c[0] for c in chain]
    for k in range(len(chain)-1):
        y0,b0=chain[k]; y1,b1=chain[k+1]
        m=(y>=y0)&(y<y1); t=((y-y0)/(y1-y0))[m]
        T[m,IDX[b0]]+=1-t; T[m,IDX[b1]]+=t
    T[y<ys[0],IDX["Hips"]]=1; T[y>=ys[-1],IDX["Head"]]=1
    # arm amount
    thr=0.17+0.052*ss(-y,0.0,0.12); wd=0.05-0.038*ss(-y,0.0,0.06)        # pants are wider than shirt lower down
    a=ss(ax,thr,thr+wd)*ss(y,-0.30,-0.25)*ss(y,0.47,0.37)
    # leg amount
    l=ss(-y,0.0,0.12)*(1-ss(ax,0.24,0.26)*ss(y,-0.2,-0.1)*0)  # simple
    l=l*(1-a)
    # split
    for s,sf in (("L",1),("R",-1)):
        sidea=a*(x*sf>0)
        # upper/lower/hand by y
        wu=ss(y,0.25-0.04,0.25+0.04); wh=ss(-y,0.065-0.025,0.065+0.025)
        wl=np.clip(1-wu-wh,0,1)
        W[:,IDX["UpperArm_"+s]]=sidea*wu
        W[:,IDX["LowerArm_"+s]]=sidea*wl
        W[:,IDX["Hand_"+s]]=sidea*wh
        sidel=l*ss(x*sf,-0.03,0.03)
        wt=1-ss(-y,0.45-0.08,0.45+0.08)
        wf=ss(-y,0.83-0.04,0.83+0.04)
        wk=np.clip(1-wt-wf,0,1)
        W[:,IDX["UpperLeg_"+s]]=sidel*wt
        W[:,IDX["LowerLeg_"+s]]=sidel*wk
        W[:,IDX["Foot_"+s]]=sidel*wf
    rest=1-W.sum(1)
    W+=T*rest[:,None]
    # top-4, normalise
    order=np.argsort(-W,axis=1)[:,:4]
    J=order.astype(np.uint16)
    Wt=np.take_along_axis(W,order,axis=1)
    Wt/=Wt.sum(1,keepdims=True)
    return J,Wt.astype(np.float32)

if __name__=="__main__":
    j,b=load()
    p=j['meshes'][0]['primitives'][0]
    P=acc(j,b,p['attributes']['POSITION'])
    J,Wt=compute_weights(P)
    import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
    cm=plt.get_cmap('tab20')
    dom=J[:,0]
    f,ax=plt.subplots(1,2,figsize=(12,9))
    ax[0].scatter(P[:,0],P[:,1],s=1.5,c=[cm(d) for d in dom]); ax[0].set_aspect('equal')
    ax[1].scatter(P[:,2],P[:,1],s=1.5,c=[cm(d) for d in dom]); ax[1].set_aspect('equal')
    for i,nm in enumerate(NAMES):
        ax[0].text(HEAD[i,0],HEAD[i,1],nm,fontsize=5)
    plt.tight_layout(); plt.savefig('weights.png',dpi=70)
