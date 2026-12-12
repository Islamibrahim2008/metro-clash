import json,struct,numpy as np
from anim import *
j,binb=load()
p=j['meshes'][0]['primitives'][0]
from cutarm import cut_arms
P,N_,T_,U_,I_=cut_arms(j,binb,p)
J,Wt=compute_weights(P)
res=finalize(P,J,Wt)

blob=bytearray(binb)
def pad():
    while len(blob)%4: blob.append(0)
def add_view(data):
    pad(); off=len(blob); blob.extend(data)
    j['bufferViews'].append(dict(buffer=0,byteOffset=off,byteLength=len(data)))
    return len(j['bufferViews'])-1
def add_acc(data,ctype,atype,count,**extra):
    bv=add_view(data)
    a=dict(bufferView=bv,componentType=ctype,count=count,type=atype); a.update(extra)
    j['accessors'].append(a); return len(j['accessors'])-1

nb=len(BONES)
j['accessors'].append(dict(bufferView=add_view(P.tobytes()),componentType=5126,count=len(P),type='VEC3',min=[float(x) for x in P.min(0)],max=[float(x) for x in P.max(0)])); p['attributes']['POSITION']=len(j['accessors'])-1
p['attributes']['NORMAL']=add_acc(N_.tobytes(),5126,'VEC3',len(P))
p['attributes']['TANGENT']=add_acc(T_.tobytes(),5126,'VEC4',len(P))
p['attributes']['TEXCOORD_0']=add_acc(U_.tobytes(),5126,'VEC2',len(P))
p['indices']=add_acc(I_.tobytes(),5125,'SCALAR',len(I_))
# mesh attributes
p['attributes']['JOINTS_0']=add_acc(J.astype(np.uint8).tobytes(),5121,'VEC4',len(P))
p['attributes']['WEIGHTS_0']=add_acc(Wt.astype('<f4').tobytes(),5126,'VEC4',len(P))

# nodes
base=len(j['nodes'])
j['nodes'][0]['name']='Body'; j['nodes'][0]['skin']=0
for i,(n,par,h) in enumerate(BONES):
    node=dict(name=n,translation=[float(v) for v in LOCAL[i]])
    ch=[base+k for k in range(nb) if PARENT[k]==i]
    if ch: node['children']=ch
    j['nodes'].append(node)
# scene root list
sc=j['scenes'][j['scene']]
sc['nodes']=[0,base]
# skin
ibm=np.zeros((nb,16),'<f4')
for i in range(nb):
    m=np.eye(4); m[:3,3]=-HEAD[i]
    ibm[i]=m.T.reshape(-1)         # column-major
ibm_acc=add_acc(ibm.tobytes(),5126,'MAT4',nb)
j['skins']=[dict(name='Armature',inverseBindMatrices=ibm_acc,joints=[base+i for i in range(nb)],skeleton=base)]

# animations
j['animations']=[]
FPS=30
for name,a in res.items():
    fr=a['frames']; n=len(fr)
    times=np.arange(n,dtype='<f4')/FPS
    t_acc=add_acc(times.tobytes(),5126,'SCALAR',n,min=[float(times[0])],max=[float(times[-1])])
    samplers=[]; channels=[]
    for i in range(nb):
        q=np.array([qeuler(*f[0][i]) for f in fr],'<f4')
        # keep quaternion hemisphere continuous
        for k in range(1,n):
            if np.dot(q[k],q[k-1])<0: q[k]=-q[k]
        o=add_acc(q.tobytes(),5126,'VEC4',n)
        samplers.append(dict(input=t_acc,output=o,interpolation='LINEAR'))
        channels.append(dict(sampler=len(samplers)-1,target=dict(node=base+i,path='rotation')))
    tr=np.array([LOCAL[0]+f[1] for f in fr],'<f4')
    o=add_acc(tr.tobytes(),5126,'VEC3',n)
    samplers.append(dict(input=t_acc,output=o,interpolation='LINEAR'))
    channels.append(dict(sampler=len(samplers)-1,target=dict(node=base,path='translation')))
    j['animations'].append(dict(name=name,samplers=samplers,channels=channels))
pad()
j['buffers'][0]['byteLength']=len(blob)
js=json.dumps(j,separators=(',',':')).encode()
while len(js)%4: js+=b' '
out=bytearray()
out+=struct.pack('<4sII',b'glTF',2,12+8+len(js)+8+len(blob))
out+=struct.pack('<I4s',len(js),b'JSON')+js
out+=struct.pack('<I4s',len(blob),b'BIN\0')+bytes(blob)
open('islam_rigged.glb','wb').write(out)
print(len(out),[a['name'] for a in j['animations']])
