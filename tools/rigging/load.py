import json,struct,numpy as np
def load(path='islam_static.glb'):
    d=open(path,'rb').read()
    l=struct.unpack('<I',d[12:16])[0]
    j=json.loads(d[20:20+l]); binstart=20+l+8
    binlen=struct.unpack('<I',d[20+l:24+l])[0]
    binb=d[binstart:binstart+binlen]
    return j,binb
def acc(j,binb,i):
    a=j['accessors'][i]; bv=j['bufferViews'][a['bufferView']]
    ncomp={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
    dt={5126:'<f4',5121:'u1',5123:'<u2',5125:'<u4'}[a['componentType']]
    isz=np.dtype(dt).itemsize
    off=bv.get('byteOffset',0)+a.get('byteOffset',0)
    st=bv.get('byteStride',ncomp*isz)
    n=a['count']
    raw=np.frombuffer(binb,dtype=np.uint8,count=(n-1)*st+ncomp*isz,offset=off)
    out=np.lib.stride_tricks.as_strided(raw,shape=(n,ncomp*isz),strides=(st,1)).copy()
    return out.view(dt).reshape(n,ncomp)
