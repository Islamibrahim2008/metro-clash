import numpy as np
from rig import *

def cut_arms(j,b,p,planes=(0.29,0.27,0.25,0.23,0.21,-0.04,-0.0525,-0.065,-0.0775,-0.09)):
    """Insert edge rows across the arm quads (elbow/wrist) so the skin can bend smoothly."""
    P=[v for v in acc(j,b,p['attributes']['POSITION'])]
    N=[v for v in acc(j,b,p['attributes']['NORMAL'])]
    T=[v for v in acc(j,b,p['attributes']['TANGENT'])]
    U=[v for v in acc(j,b,p['attributes']['TEXCOORD_0'])]
    I=acc(j,b,p['indices']).reshape(-1,3)
    J0,W0=compute_weights(np.array(P))
    ids=[IDX[n+s] for n in ('UpperArm_','LowerArm_','Hand_') for s in 'LR']
    aw=np.zeros(len(P))
    for k in range(4): aw+=np.where(np.isin(J0[:,k],ids),W0[:,k],0)
    tris=[(int(t[0]),int(t[1]),int(t[2]),bool((aw[t]>0.5).all())) for t in I]
    for c in planes:
        cache={}; out=[]
        def mid(i,k):
            key=(min(i,k),max(i,k))
            if key in cache: return cache[key]
            t=(c-P[i][1])/(P[k][1]-P[i][1])
            P.append(P[i]+(P[k]-P[i])*t)
            n=N[i]+(N[k]-N[i])*t; N.append(n/np.linalg.norm(n))
            tg=T[i].copy(); tt=T[i][:3]+(T[k][:3]-T[i][:3])*t; tg[:3]=tt/np.linalg.norm(tt); T.append(tg)
            U.append(U[i]+(U[k]-U[i])*t)
            cache[key]=len(P)-1; return cache[key]
        for a,b_,c_,f in tris:
            v=[a,b_,c_]
            if not f: out.append((a,b_,c_,f)); continue
            s=[P[x][1]<c for x in v]
            if s[0]==s[1]==s[2]: out.append((a,b_,c_,f)); continue
            r=0 if s[1]==s[2] else (1 if s[0]==s[2] else 2)   # lone vertex index
            v0,v1,v2=v[r],v[(r+1)%3],v[(r+2)%3]
            m1,m2=mid(v0,v1),mid(v0,v2)
            out+= [(v0,m1,m2,f),(m1,v1,v2,f),(m1,v2,m2,f)]
        tris=out
    # drop the bridge triangles that glue the hands to the hips/thighs (they stretch into "blades")
    Pn=np.array(P); Jn,Wn=compute_weights(Pn); awn=np.zeros(len(Pn))
    for k in range(4): awn+=np.where(np.isin(Jn[:,k],ids),Wn[:,k],0)
    cls=awn>0.5; kept=[]
    for t in tris:
        v=list(t[:3]); mixed=cls[v].any() and not cls[v].all()
        if mixed and Pn[v][:,1].max()<0.2 and np.abs(Pn[v][:,0]).min()>0.14: continue
        kept.append(t)
    print('bridge tris removed',len(tris)-len(kept)); tris=kept
    # prune triangles that over-stretch in any animation frame (leftover slivers)
    from anim import ANIMS, fk, skin
    tarr=np.array([t[:3] for t in tris]); bad=np.zeros(len(tarr),bool)
    E=[(0,1),(1,2),(2,0)]
    for an in ANIMS.values():
        for fr in an['frames'][::2]:
            R,Pw=fk(fr[0],np.array(fr[1])); V=skin(Pn,Jn,Wn,R,Pw)
            for i,k in E:
                r0=np.maximum(np.linalg.norm(Pn[tarr[:,i]]-Pn[tarr[:,k]],axis=1),0.03)
                r=np.linalg.norm(V[tarr[:,i]]-V[tarr[:,k]],axis=1)
                bad|=(r/r0>5.0)
    print('stretched tris removed',bad.sum()); tris=[t for t,x in zip(tris,bad) if not x]
    return (np.array(P,'<f4'),np.array(N,'<f4'),np.array(T,'<f4'),np.array(U,'<f4'),
            np.array([t[:3] for t in tris],'<u4').reshape(-1))
