# Builds assets/models/props/backpack.glb from the atlas assets/textures/backpack.png
# Run from project root: python tools/models/make_backpack.py
import json, struct, numpy as np
from PIL import Image
TEX = "assets/textures/backpack.png"; OUT = "assets/models/props/backpack.glb"
img = Image.open(TEX); IW, IH = img.size; K = IW / 1254.0
def R(x0, y0, x1, y1): return (x0*K/IW, y0*K/IH, x1*K/IW, y1*K/IH)
FRONT=(40,60,500,700); FRONT_UV=R(*FRONT)
UVS = {"+z":FRONT_UV, "-z":R(560,30,890,690), "+y":R(930,20,1220,225), "-y":R(15,750,415,925),
       "+x":R(1105,265,1225,725), "-x":R(940,265,1090,725)}
FACES = {"+z":((0,0,1),(1,0,0),(0,1,0)), "-z":((0,0,-1),(-1,0,0),(0,1,0)),
         "+x":((1,0,0),(0,0,-1),(0,1,0)), "-x":((-1,0,0),(0,0,1),(0,1,0)),
         "+y":((0,1,0),(1,0,0),(0,0,-1)), "-y":((0,-1,0),(1,0,0),(0,0,1))}
P, N, T, I = [], [], [], []
def add(p, n, t, idx):
    b = len(P); P.extend(p); N.extend(n); T.extend(t); I.extend([b+i for i in idx])
def rbox(c, s, r, uv, n=8):
    h = np.array(s)/2.0; c = np.array(c); inner = h - r
    for f, (nr, rt, up) in FACES.items():
        nr, rt, up = map(np.array, (nr, rt, up))
        rect = uv[f] if isinstance(uv, dict) else uv
        ps, ns, ts = [], [], []
        for i in range(n+1):
            for j in range(n+1):
                a, b = i/n, j/n
                p = nr*abs(h@nr) + rt*(2*a-1)*abs(h@rt) + up*(2*b-1)*abs(h@up)
                q = np.clip(p, -inner, inner); d = p-q; l = np.linalg.norm(d)
                nn = d/l if l > 1e-9 else nr
                ps.append(c+q+nn*r); ns.append(nn)
                ts.append((rect[0]+(rect[2]-rect[0])*a, rect[3]-(rect[3]-rect[1])*b))
        idx = []
        for i in range(n):
            for j in range(n):
                v = i*(n+1)+j; idx += [v, v+n+1, v+n+2, v, v+n+2, v+1]
        add(ps, ns, ts, idx)
def ribbon(path, wdir, width, th, rect, along="v"):
    path = [np.array(p, float) for p in path]; wdir = np.array(wdir, float); m = len(path)
    for side in (1, -1):
        ps, ns, ts = [], [], []
        for k, p in enumerate(path):
            t = path[min(k+1, m-1)] - path[max(k-1, 0)]; t /= np.linalg.norm(t)
            nn = np.cross(wdir, t); nn /= np.linalg.norm(nn); s = k/(m-1)
            for c in (0, 1):
                ps.append(p + wdir*(c-0.5)*width + nn*side*th/2); ns.append(nn*side)
                ts.append((rect[0]+(rect[2]-rect[0])*(s if along == "u" else c),
                           rect[1]+(rect[3]-rect[1])*(c if along == "u" else s)))
        idx = []
        for k in range(m-1):
            a = k*2; q = [a, a+1, a+3, a, a+3, a+2]
            idx += q if side == 1 else q[::-1]
        add(ps, ns, ts, idx)
W, H, D = 0.32, 0.44, 0.20
rbox((0, 0, 0), (W, H, D), 0.045, UVS, 10)
def fpart(rect, prot, r):
    x0, y0, x1, y1 = rect; u = ((x0+x1)/2-FRONT[0])/460; v = ((y0+y1)/2-FRONT[1])/640
    rbox(((u-0.5)*W, H/2-v*H, D/2+prot/2-0.003), ((x1-x0)/460*W, (y1-y0)/640*H, prot), r, R(*rect), 5)
fpart((100,180,440,395), 0.022, 0.008)   # flap
fpart((95,420,445,690), 0.026, 0.008)    # zip pocket
fpart((245,265,295,560), 0.032, 0.004)   # center strap
fpart((238,345,300,440), 0.040, 0.004)   # buckle
rbox((-W/2-0.022, -0.11, 0.0), (0.05, 0.2, 0.12), 0.012, R(735,735,848,945), 6)
rbox(( W/2+0.022, -0.11, 0.0), (0.05, 0.2, 0.12), 0.012, R(868,735,988,945), 6)
rbox((0, -0.215, 0.0), (0.24, 0.02, 0.15), 0.008, R(15,750,415,925), 4)  # base pad
for sx, rect in ((-1, R(1010,730,1115,1130)), (1, R(1145,730,1245,1130))):
    pts = []
    for s in np.linspace(0, 1, 14):
        pts.append((sx*0.085*(1-0.1*s), 0.17-0.4*s, -D/2-0.008-0.016*np.sin(np.pi*s)))
    ribbon(pts, (1, 0, 0), 0.05, 0.012, rect, "v")
hp = [(0, 0.22+0.045*np.sin(a), -0.04-0.035*np.cos(a)) for a in np.linspace(0, np.pi, 12)]
ribbon(hp, (-1, 0, 0), 0.035, 0.01, R(660,25,785,70), "u")
Pa = np.array(P, np.float32); Na = np.array(N, np.float32); Ta = np.array(T, np.float32); Ia = np.array(I, np.uint32)
png = open(TEX, "rb").read()
def pad(b, c=b"\0"): return b + c*((4-len(b) % 4) % 4)
blobs = [Pa.tobytes(), Na.tobytes(), Ta.tobytes(), Ia.tobytes(), png]; offs = []; o = 0; binb = b""
for b in blobs: offs.append((o, len(b))); b = pad(b); binb += b; o += len(b)
g = {"asset": {"version": "2.0", "generator": "make_backpack.py"}, "scene": 0, "scenes": [{"nodes": [0]}],
     "nodes": [{"name": "Backpack", "mesh": 0}],
     "meshes": [{"name": "Backpack", "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
     "materials": [{"name": "backpack_mat", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 1.0}}],
     "textures": [{"source": 0, "sampler": 0}], "samplers": [{"magFilter": 9728, "minFilter": 9728, "wrapS": 33071, "wrapT": 33071}],
     "images": [{"bufferView": 4, "mimeType": "image/png"}],
     "buffers": [{"byteLength": len(binb)}],
     "bufferViews": [{"buffer": 0, "byteOffset": offs[i][0], "byteLength": offs[i][1]} for i in range(5)],
     "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(Pa), "type": "VEC3", "min": Pa.min(0).tolist(), "max": Pa.max(0).tolist()},
                   {"bufferView": 1, "componentType": 5126, "count": len(Na), "type": "VEC3"},
                   {"bufferView": 2, "componentType": 5126, "count": len(Ta), "type": "VEC2"},
                   {"bufferView": 3, "componentType": 5125, "count": len(Ia), "type": "SCALAR"}]}
js = pad(json.dumps(g).encode(), b" ")
open(OUT, "wb").write(struct.pack("<III", 0x46546C67, 2, 12+8+len(js)+8+len(binb)) +
    struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binb), 0x004E4942) + binb)
print("ok", len(Pa), "verts", len(Ia)//3, "tris")
