import numpy as np
from rig import *

D2R=np.pi/180
def qmul(a,b):
    x1,y1,z1,w1=a; x2,y2,z2,w2=b
    return np.array([w1*x2+x1*w2+y1*z2-z1*y2, w1*y2-x1*z2+y1*w2+z1*x2,
                     w1*z2+x1*y2-y1*x2+z1*w2, w1*w2-x1*x2-y1*y2-z1*z2])
def qaxis(ax,deg):
    h=deg*D2R/2; s=np.sin(h); v=[0,0,0]; v[ax]=s; return np.array([v[0],v[1],v[2],np.cos(h)])
def qeuler(rx,ry,rz):
    return qmul(qmul(qaxis(1,ry),qaxis(0,rx)),qaxis(2,rz))
def qmat(q):
    x,y,z,w=q
    return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],
                     [2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],
                     [2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])

LOCAL=np.array([HEAD[i]-(HEAD[PARENT[i]] if PARENT[i]>=0 else 0) for i in range(len(BONES))])
LOCAL[0]=HEAD[0]

def fk(eulers,hips_delta):
    """eulers: (nb,3) deg. returns world rotation mats (nb,3,3) & world positions (nb,3)"""
    nb=len(BONES); R=np.zeros((nb,3,3)); Pw=np.zeros((nb,3))
    for i in range(nb):
        Rl=qmat(qeuler(*eulers[i]))
        t=LOCAL[i].copy()
        if i==0: t=t+hips_delta
        if PARENT[i]<0: R[i]=Rl; Pw[i]=t
        else:
            R[i]=R[PARENT[i]]@Rl; Pw[i]=Pw[PARENT[i]]+R[PARENT[i]]@t
    return R,Pw

def skin(P,J,Wt,R,Pw):
    out=np.zeros_like(P)
    for k in range(4):
        b=J[:,k]
        rel=P-HEAD[b]                              # in bind: vertex relative to bone head
        out+=Wt[:,k:k+1]*(np.einsum('nij,nj->ni',R[b],rel)+Pw[b])
    return out

# ----------------------------------------------------------- pose helpers
def E():  return np.zeros((len(BONES),3))
def pose(**kw):
    e=E(); hd=np.zeros(3)
    for k,v in kw.items():
        if k=="hips_t": hd=np.array(v,float)
        else: e[IDX[k]]=v
    return e,hd
def merge(base,over):
    d=dict(base); d.update(over); return d

GUARD=dict(UpperArm_L=(-32,0,-14),LowerArm_L=(-105,0,0),UpperArm_R=(-32,0,14),LowerArm_R=(-105,0,0),
           UpperLeg_L=(-12,0,0),LowerLeg_L=(22,0,0),Foot_L=(-8,0,0),
           UpperLeg_R=(8,0,0),LowerLeg_R=(18,0,0),Foot_R=(-10,0,0),
           Spine=(4,0,0),Chest=(4,0,0),Head=(-6,0,0))

def ease(t): return t*t*(3-2*t)
def sample_keys(keys,T,fps=30,loop=False):
    """keys: [(time, dict)] -> list of (eulers, hips_delta) at fps"""
    n=int(round(T*fps))+ (0 if loop else 1)
    out=[]
    for f in range(n):
        t=f/fps
        k=0
        while k<len(keys)-2 and t>keys[k+1][0]: k+=1
        t0,d0=keys[k]; t1,d1=keys[k+1]
        u=ease(np.clip((t-t0)/(t1-t0),0,1))
        e0,h0=pose(**d0); e1,h1=pose(**d1)
        out.append((e0+(e1-e0)*u, h0+(h1-h0)*u))
    return out

def cyc(T,fn,fps=30):
    n=int(round(T*fps)); out=[]
    for f in range(n):
        out.append(fn(2*np.pi*f/n))
    return out

def walk_like(A,K,Aarm,elbow,lean,twist,bob):
    def fn(p):
        d={}
        for s,sg in (("L",1),("R",-1)):
            ph=p if s=="L" else p+np.pi
            th=A*np.sin(ph); kn=K*max(0,np.cos(ph))+4
            d["UpperLeg_"+s]=(-th,0,0); d["LowerLeg_"+s]=(kn,0,0)
            d["Foot_"+s]=((th-kn)*0.55,0,0)
            sa=-Aarm*np.sin(ph)           # arm swings opposite to same-side leg
            d["UpperArm_"+s]=(-sa-10,0,(-12 if s=="L" else 12))
            d["LowerArm_"+s]=(-(elbow+18*max(0,sa/Aarm)),0,0)
        d["Hips"]=(0,-twist*0.6*np.sin(p),0)
        d["Spine"]=(lean*0.5,twist*0.5*np.sin(p),0)
        d["Chest"]=(lean*0.5,twist*0.6*np.sin(p),0)
        d["Head"]=(-lean*0.7,-twist*0.8*np.sin(p),0)
        e,h=pose(**d); return e,h
    return fn

ANIMS={}   # name -> dict(frames=[...], loop=bool, ground=bool)
def add(name,frames,loop,ground=True): ANIMS[name]=dict(frames=frames,loop=loop,ground=ground)

# idle (fighter breathing)
def idle(p):
    b=np.sin(p)
    d=merge(GUARD,{})
    d["Chest"]=(4+2*b,0,0); d["Spine"]=(4+1*b,0,0)
    d["Head"]=(-6-1.5*b,0,0)
    d["UpperArm_L"]=(-32-2*b,0,-14); d["UpperArm_R"]=(-32-2*b,0,14)
    d["LowerArm_L"]=(-105+3*b,0,0); d["LowerArm_R"]=(-105+3*b,0,0)
    return pose(**d)
add("idle",cyc(1.6,idle),True)
add("walk",cyc(0.9,walk_like(26,34,24,22,5,8,0)),True)
add("run",cyc(0.56,walk_like(46,70,52,95,18,14,0)),True)

# punches
def mk(T,keys,**kw):
    return sample_keys(keys,T)
G=GUARD
punch1=[(0.0,G),
 (0.08,merge(G,dict(Chest=(2,-14,0),Spine=(2,-8,0),Hips=(0,-6,0),UpperArm_R=(-18,0,14),LowerArm_R=(-125,0,0),Head=(-6,10,0),hips_t=(0,0,-0.03)))),
 (0.16,merge(G,dict(Chest=(8,32,0),Spine=(4,16,0),Hips=(0,16,0),Head=(-6,-34,0),UpperArm_R=(-82,0,10),LowerArm_R=(-6,0,0),
        UpperLeg_L=(-30,0,0),LowerLeg_L=(24,0,0),UpperLeg_R=(18,0,0),LowerLeg_R=(14,0,0),hips_t=(0,0,0.1)))),
 (0.27,merge(G,dict(Chest=(8,28,0),Spine=(4,14,0),Hips=(0,14,0),Head=(-6,-30,0),UpperArm_R=(-80,0,10),LowerArm_R=(-8,0,0),
        UpperLeg_L=(-30,0,0),LowerLeg_L=(24,0,0),UpperLeg_R=(18,0,0),LowerLeg_R=(14,0,0),hips_t=(0,0,0.1)))),
 (0.5,G)]
add("punch1",sample_keys(punch1,0.5),False)
def mirror(d):
    o={}
    for k,v in d.items():
        if k=="hips_t": o[k]=v; continue
        rx,ry,rz=v
        if k.endswith("_L"): o[k[:-2]+"_R"]=(rx,ry,-rz)
        elif k.endswith("_R"): o[k[:-2]+"_L"]=(rx,ry,-rz)
        else: o[k]=(rx,-ry,-rz)
    return o
punch2=[(t,mirror(d)) for t,d in punch1]
add("punch2",sample_keys(punch2,0.5),False)

kick=[(0.0,G),
 (0.10,merge(G,dict(Chest=(0,-10,0),UpperLeg_R=(-70,0,0),LowerLeg_R=(105,0,0),Foot_R=(0,0,0),UpperLeg_L=(-6,0,0),LowerLeg_L=(14,0,0),
        Chest_=0,Head=(-6,8,0)))),
 (0.20,merge(G,dict(Chest=(-14,-8,0),Spine=(-8,-4,0),Hips=(-8,-6,0),Head=(4,6,0),UpperLeg_R=(-98,0,0),LowerLeg_R=(4,0,0),Foot_R=(-20,0,0),
        UpperLeg_L=(10,0,0),LowerLeg_L=(24,0,0),Foot_L=(-10,0,0),UpperArm_L=(-10,0,-45),UpperArm_R=(-20,0,35),LowerArm_L=(-40,0,0),LowerArm_R=(-60,0,0)))),
 (0.32,merge(G,dict(Chest=(-14,-8,0),Spine=(-8,-4,0),Hips=(-8,-6,0),Head=(4,6,0),UpperLeg_R=(-98,0,0),LowerLeg_R=(4,0,0),Foot_R=(-20,0,0),
        UpperLeg_L=(10,0,0),LowerLeg_L=(24,0,0),Foot_L=(-10,0,0),UpperArm_L=(-10,0,-45),UpperArm_R=(-20,0,35),LowerArm_L=(-40,0,0),LowerArm_R=(-60,0,0)))),
 (0.6,G)]
for _,d in kick: d.pop("Chest_",None)
add("kick",sample_keys(kick,0.6),False)

# jump (crouch -> launch -> tuck), hold last pose
jump=[(0.0,G),
 (0.09,merge(G,dict(Spine=(14,0,0),Chest=(8,0,0),UpperLeg_L=(-38,0,0),LowerLeg_L=(70,0,0),Foot_L=(-30,0,0),UpperLeg_R=(-38,0,0),LowerLeg_R=(70,0,0),Foot_R=(-30,0,0),
        UpperArm_L=(25,0,-20),UpperArm_R=(25,0,20),LowerArm_L=(-20,0,0),LowerArm_R=(-20,0,0),hips_t=(0,-0.1,0)))),
 (0.2,merge(G,dict(Spine=(-4,0,0),Chest=(-2,0,0),UpperLeg_L=(0,0,0),LowerLeg_L=(4,0,0),UpperLeg_R=(0,0,0),LowerLeg_R=(4,0,0),Foot_L=(25,0,0),Foot_R=(25,0,0),
        UpperArm_L=(-150,0,-15),UpperArm_R=(-150,0,15),LowerArm_L=(-10,0,0),LowerArm_R=(-10,0,0),hips_t=(0,0.05,0)))),
 (0.4,merge(G,dict(UpperLeg_L=(-50,0,0),LowerLeg_L=(80,0,0),UpperLeg_R=(-30,0,0),LowerLeg_R=(60,0,0),Foot_L=(10,0,0),Foot_R=(10,0,0),
        UpperArm_L=(-120,0,-25),UpperArm_R=(-120,0,25),LowerArm_L=(-30,0,0),LowerArm_R=(-30,0,0),Chest=(4,0,0),hips_t=(0,0.05,0)))),]
add("jump",sample_keys(jump,0.4),False,ground=False)

def fall(p):
    b=np.sin(p)
    d=dict(UpperLeg_L=(-30+8*b,0,3),LowerLeg_L=(50,0,0),UpperLeg_R=(10-8*b,0,-3),LowerLeg_R=(35,0,0),Foot_L=(15,0,0),Foot_R=(15,0,0),
           UpperArm_L=(-40,0,-70+6*b),UpperArm_R=(-40,0,70-6*b),LowerArm_L=(-40,0,0),LowerArm_R=(-40,0,0),Spine=(6,0,0),Chest=(4,0,0),Head=(-4,0,0))
    return pose(**d)
add("fall",cyc(0.5,fall),True,ground=False)

hit=[(0.0,G),
 (0.07,merge(G,dict(Chest=(-18,-14,0),Spine=(-12,-8,0),Head=(18,16,0),Hips=(-4,-6,0),UpperArm_L=(-10,0,-40),UpperArm_R=(-18,0,40),LowerArm_L=(-40,0,0),LowerArm_R=(-50,0,0),
        UpperLeg_L=(-18,0,0),LowerLeg_L=(30,0,0),UpperLeg_R=(14,0,0),LowerLeg_R=(24,0,0),hips_t=(0,0,-0.06)))),
 (0.35,G)]
add("hit",sample_keys(hit,0.35),False)

death=[(0.0,G),
 (0.15,merge(G,dict(Chest=(-18,0,0),Head=(15,0,0),UpperArm_L=(-5,0,-50),UpperArm_R=(-5,0,50),LowerArm_L=(-30,0,0),LowerArm_R=(-30,0,0),LowerLeg_L=(40,0,0),LowerLeg_R=(40,0,0),hips_t=(0,0,-0.1)))),
 (0.55,merge(G,dict(Hips=(-88,0,0),Spine=(-4,0,0),Chest=(-3,0,0),Head=(10,0,0),UpperArm_L=(-5,0,-45),UpperArm_R=(-5,0,45),LowerArm_L=(-12,0,0),LowerArm_R=(-12,0,0),
        UpperLeg_L=(-8,0,-8),LowerLeg_L=(12,0,0),UpperLeg_R=(-4,0,8),LowerLeg_R=(18,0,0),Foot_L=(0,0,0),Foot_R=(0,0,0),hips_t=(0,-0.45,0)))),
 (0.9,merge(G,dict(Hips=(-90,0,0),Spine=(-2,0,0),Chest=(-2,0,0),Head=(8,0,0),UpperArm_L=(-5,0,-50),UpperArm_R=(-5,0,50),LowerArm_L=(-10,0,0),LowerArm_R=(-10,0,0),
        UpperLeg_L=(-6,0,-10),LowerLeg_L=(8,0,0),UpperLeg_R=(-2,0,10),LowerLeg_R=(12,0,0),Foot_L=(0,0,0),Foot_R=(0,0,0),hips_t=(0,-0.45,0)))),]
add("death",sample_keys(death,0.9),False)

# ------------------------------------------------ extra clips: block dodge grab throw hang vault
LEGS_LOW=dict(UpperLeg_L=(-34,0,0),LowerLeg_L=(58,0,0),Foot_L=(-24,0,0),UpperLeg_R=(-6,0,0),LowerLeg_R=(40,0,0),Foot_R=(-30,0,0))
def block(p):
    b=np.sin(p)
    d=merge(G,LEGS_LOW)
    d.update(Spine=(14+1*b,0,0),Chest=(8+1.5*b,0,0),Head=(-12,0,0),
             UpperArm_L=(-78,0,8),UpperArm_R=(-78,0,-8),LowerArm_L=(-122+2*b,0,0),LowerArm_R=(-122+2*b,0,0),hips_t=(0,-0.08,0))
    return pose(**d)
add("block",cyc(1.2,block),True)

dodge=[(0.0,G),
 (0.08,merge(G,merge(LEGS_LOW,dict(Spine=(24,0,0),Chest=(16,0,0),Head=(-18,0,0),UpperArm_L=(20,0,-18),UpperArm_R=(20,0,18),LowerArm_L=(-30,0,0),LowerArm_R=(-30,0,0),hips_t=(0,-0.12,0.04))))),
 (0.20,merge(G,dict(Spine=(34,0,0),Chest=(22,0,0),Head=(-26,0,0),Hips=(8,0,0),UpperLeg_L=(-62,0,0),LowerLeg_L=(84,0,0),Foot_L=(-20,0,0),
        UpperLeg_R=(34,0,0),LowerLeg_R=(46,0,0),Foot_R=(-10,0,0),UpperArm_L=(34,0,-22),UpperArm_R=(34,0,22),LowerArm_L=(-24,0,0),LowerArm_R=(-24,0,0),hips_t=(0,-0.2,0.06)))),
 (0.35,G)]
add("dodge",sample_keys(dodge,0.35),False)

grab=[(0.0,G),
 (0.14,merge(G,merge(LEGS_LOW,dict(Spine=(34,0,0),Chest=(18,0,0),Head=(-20,0,0),UpperArm_L=(-62,0,6),UpperArm_R=(-62,0,-6),LowerArm_L=(-14,0,0),LowerArm_R=(-14,0,0),hips_t=(0,-0.16,0.05))))),
 (0.30,merge(G,dict(Spine=(10,0,0),Chest=(6,0,0),Head=(-8,0,0),UpperArm_L=(-52,0,12),UpperArm_R=(-52,0,-12),LowerArm_L=(-72,0,0),LowerArm_R=(-72,0,0)))),
 (0.45,G)]
add("grab",sample_keys(grab,0.45),False)

throw=[(0.0,G),
 (0.14,merge(G,dict(Spine=(-8,0,0),Chest=(-12,0,0),Head=(4,0,0),UpperArm_L=(-168,0,-8),UpperArm_R=(-168,0,8),LowerArm_L=(-45,0,0),LowerArm_R=(-45,0,0),
        UpperLeg_L=(-6,0,0),LowerLeg_L=(14,0,0),UpperLeg_R=(14,0,0),LowerLeg_R=(24,0,0),hips_t=(0,0,-0.05)))),
 (0.24,merge(G,dict(Spine=(16,0,0),Chest=(18,0,0),Head=(-10,0,0),UpperArm_L=(-70,0,-4),UpperArm_R=(-70,0,4),LowerArm_L=(-6,0,0),LowerArm_R=(-6,0,0),
        UpperLeg_L=(-34,0,0),LowerLeg_L=(30,0,0),UpperLeg_R=(20,0,0),LowerLeg_R=(14,0,0),hips_t=(0,-0.03,0.1)))),
 (0.33,merge(G,dict(Spine=(14,0,0),Chest=(16,0,0),Head=(-10,0,0),UpperArm_L=(-70,0,-4),UpperArm_R=(-70,0,4),LowerArm_L=(-6,0,0),LowerArm_R=(-6,0,0),
        UpperLeg_L=(-34,0,0),LowerLeg_L=(30,0,0),UpperLeg_R=(20,0,0),LowerLeg_R=(14,0,0),hips_t=(0,-0.03,0.1)))),
 (0.5,G)]
add("throw",sample_keys(throw,0.5),False)

def hang(p):
    b=np.sin(p)
    d=dict(UpperArm_L=(-176,0,-10),UpperArm_R=(-176,0,10),LowerArm_L=(-6,0,0),LowerArm_R=(-6,0,0),
           Spine=(-4+2*b,0,0),Chest=(-2,0,0),Head=(6,0,0),Hips=(3*b,0,0),
           UpperLeg_L=(-10-5*b,0,-2),LowerLeg_L=(22,0,0),Foot_L=(14,0,0),UpperLeg_R=(-4+5*b,0,2),LowerLeg_R=(18,0,0),Foot_R=(14,0,0))
    return pose(**d)
add("hang",cyc(1.8,hang),True,ground=False)

vault=[(0.0,G),
 (0.12,merge(G,dict(Spine=(26,0,0),Chest=(14,0,0),Head=(-16,0,0),UpperArm_L=(-104,0,-8),UpperArm_R=(-104,0,8),LowerArm_L=(-8,0,0),LowerArm_R=(-8,0,0),
        UpperLeg_L=(-30,0,0),LowerLeg_L=(40,0,0),UpperLeg_R=(14,0,0),LowerLeg_R=(30,0,0),hips_t=(0,0.05,0.12)))),
 (0.30,merge(G,dict(Spine=(30,0,0),Chest=(14,0,0),Head=(-18,0,0),UpperArm_L=(-100,0,-8),UpperArm_R=(-100,0,8),LowerArm_L=(-8,0,0),LowerArm_R=(-8,0,0),
        UpperLeg_L=(-88,0,-16),LowerLeg_L=(100,0,0),Foot_L=(-10,0,0),UpperLeg_R=(-84,0,16),LowerLeg_R=(104,0,0),Foot_R=(-10,0,0),hips_t=(0,0.3,0.3)))),
 (0.46,merge(G,dict(Spine=(8,0,0),Chest=(4,0,0),UpperArm_L=(-60,0,-14),UpperArm_R=(-60,0,14),LowerArm_L=(-30,0,0),LowerArm_R=(-30,0,0),
        UpperLeg_L=(-40,0,0),LowerLeg_L=(26,0,0),UpperLeg_R=(-26,0,0),LowerLeg_R=(18,0,0),hips_t=(0,0.12,0.5)))),
 (0.6,G)]
add("vault",sample_keys(vault,0.6),False,ground=False)

def ground_lock(frames,P,J,Wt):
    out=[]
    for e,h in frames:
        R,Pw=fk(e,h); S=skin(P,J,Wt,R,Pw)
        dy=-0.9515-S[:,1].min()
        out.append((e,h+np.array([0,dy,0])))
    return out

def finalize(P,J,Wt):
    res={}
    for n,a in ANIMS.items():
        fr=ground_lock(a['frames'],P,J,Wt) if a['ground'] else a['frames']
        res[n]=dict(frames=fr,loop=a['loop'])
    return res
