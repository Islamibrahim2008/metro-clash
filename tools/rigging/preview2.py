import sys
from anim import *
import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
j,b=load(); p=j['meshes'][0]['primitives'][0]
P=acc(j,b,p['attributes']['POSITION']); J,Wt=compute_weights(P)
res=finalize(P,J,Wt)
names=sys.argv[2:]; out=sys.argv[1]
cols=5
f,axs=plt.subplots(len(names),cols,figsize=(cols*3.2,len(names)*4.6))
axs=np.atleast_2d(axs)
for r,n in enumerate(names):
    fr=res[n]['frames']; idx=np.linspace(0,len(fr)-1,cols).astype(int)
    for c,i in enumerate(idx):
        e,h=fr[i]; R,Pw=fk(e,h); S=skin(P,J,Wt,R,Pw)
        ax=axs[r,c]; a=np.radians(50); X=S[:,2]*np.cos(a)+S[:,0]*np.sin(a); ax.scatter(X,S[:,1],s=1.2,c=S[:,0],cmap='coolwarm'); ax.set_xlim(-1,1); ax.set_ylim(-1.05,1.0); ax.set_aspect('equal'); ax.axhline(-0.95,c='r',lw=.5)
        ax.set_title(f"{n} {i}",fontsize=7); ax.axis('off')
plt.tight_layout(); plt.savefig(out,dpi=60)
