"""Rigs static enemy GLBs (auto skeleton + skin weights) and bakes procedural clips.
Usage: python make_enemy_rigs.py [src_dir=tools/rigging/src] [out_dir=assets/models/enemies] [--preview]
Needs: numpy (+ matplotlib for --preview). Sources: enemy1.glb / enemy2.glb (static, A-pose, facing +Z)."""
import json, struct, math, sys, os
import numpy as np

FPS = 30
BONES = ['Hips', 'Spine', 'Chest', 'Neck', 'Head']
PARENT = {'Hips': None, 'Spine': 'Hips', 'Chest': 'Spine', 'Neck': 'Chest', 'Head': 'Neck'}
for s in 'LR':
    for n, p in (('UpperArm', 'Chest'), ('LowerArm', 'UpperArm'), ('Hand', 'LowerArm'),
                 ('UpperLeg', 'Hips'), ('LowerLeg', 'UpperLeg'), ('Foot', 'LowerLeg')):
        BONES.append(f'{n}_{s}')
        PARENT[f'{n}_{s}'] = p if p in ('Chest', 'Hips') else f'{p}_{s}'
NV = len(BONES) * 3 + 3
I3 = np.eye(3)

# ---------------- characters (left side x>0, feet at y=0, facing +Z) ----------------
CH = {
    'enemy1': dict(hips=.93, spine=1.08, chest=1.28, neck=1.55, head=1.62, tip=1.90,
                   sh=(.20, 1.40), el=(.30, 1.15), wr=(.365, .92), ht=(.385, .83),
                   hp=(.10, .93), kn=(.11, .52), an=(.12, .10), toe=(.12, .0, .19), tw=1.0, aw=.075),
    'enemy2': dict(hips=.93, spine=1.08, chest=1.28, neck=1.53, head=1.60, tip=1.90,
                   sh=(.26, 1.37), el=(.34, 1.12), wr=(.395, .88), ht=(.41, .80),
                   hp=(.11, .93), kn=(.12, .52), an=(.13, .10), toe=(.13, .0, .27), tw=1.2, aw=.09),
}
REST = {}; TIP = {}; SOLE = {}; HPTS = {}


def setup(c):
    REST.clear(); TIP.clear(); SOLE.clear(); HPTS.clear()
    REST.update(Hips=np.array([0, c['hips'], 0.]), Spine=np.array([0, c['spine'], 0.]),
                Chest=np.array([0, c['chest'], 0.]), Neck=np.array([0, c['neck'], .01]),
                Head=np.array([0, c['head'], .01]))
    TIP['Head'] = np.array([0, c['tip'], .01])
    for s, m in (('L', 1), ('R', -1)):
        f = lambda x, y, z=0.: np.array([m * x, y, z])
        REST[f'UpperArm_{s}'] = f(*c['sh']); REST[f'LowerArm_{s}'] = f(*c['el']); REST[f'Hand_{s}'] = f(*c['wr'])
        REST[f'UpperLeg_{s}'] = f(*c['hp']); REST[f'LowerLeg_{s}'] = f(*c['kn']); REST[f'Foot_{s}'] = f(*c['an'])
        TIP[f'Hand_{s}'] = f(*c['ht']); TIP[f'Foot_{s}'] = f(*c['toe'])
        SOLE[s] = [f(c['an'][0], 0., c['an'][1] * 0 - .06), f(c['toe'][0], 0., c['toe'][2])]
        HPTS[s] = [TIP[f'Hand_{s}']]


def end_of(b):
    if b in TIP: return TIP[b]
    kids = [k for k in BONES if PARENT[k] == b]
    pri = [k for k in kids if not k.startswith('UpperLeg') and not k.startswith('UpperArm')] or kids
    return REST[pri[0]]


def seg_d(P, a, b):
    ab = b - a; t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(P - (a + t[:, None] * ab), axis=1)


def weights(P, c):
    rad = {'Hips': .2 * c['tw'], 'Spine': .2 * c['tw'], 'Chest': .22 * c['tw'], 'Neck': .08, 'Head': .15}
    L = []
    for b in BONES:
        a, e = REST[b], end_of(b)
        if b == 'Hips': a = a - np.array([0, .06, 0])
        base = b.split('_')[0]
        r = rad.get(b, {'UpperArm': c['aw'], 'LowerArm': c['aw'] * .8, 'Hand': .06, 'UpperLeg': .1, 'LowerLeg': .08, 'Foot': .07}.get(base, .1))
        lg = -(seg_d(P, a, e) / r) ** 2
        if b.endswith('_L'): lg = lg - np.clip((-P[:, 0] + .015) / .05, 0, 1) * 10
        if b.endswith('_R'): lg = lg - np.clip((P[:, 0] + .015) / .05, 0, 1) * 10
        L.append(lg)
    L = np.stack(L, 1); idx = np.argsort(-L, 1)[:, :4]; l = np.take_along_axis(L, idx, 1)
    w = np.exp(l - l.max(1, keepdims=True)); w /= w.sum(1, keepdims=True)
    return idx.astype(np.uint8), w.astype(np.float32)


# ---------------- math ----------------
def rx(a): c, s = math.cos(a), math.sin(a); return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
def ry(a): c, s = math.cos(a), math.sin(a); return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
def rz(a): c, s = math.cos(a), math.sin(a); return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
def R_of(e): return ry(e[1]) @ rx(e[0]) @ rz(e[2])


def quat(m):
    t = m[0, 0] + m[1, 1] + m[2, 2]
    if t > 0:
        s = math.sqrt(t + 1) * 2; q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, s / 4]
    elif m[0, 0] > m[1, 1] and m[0, 0] > m[2, 2]:
        s = math.sqrt(1 + m[0, 0] - m[1, 1] - m[2, 2]) * 2; q = [s / 4, (m[0, 1] + m[1, 0]) / s, (m[0, 2] + m[2, 0]) / s, (m[2, 1] - m[1, 2]) / s]
    elif m[1, 1] > m[2, 2]:
        s = math.sqrt(1 + m[1, 1] - m[0, 0] - m[2, 2]) * 2; q = [(m[0, 1] + m[1, 0]) / s, s / 4, (m[1, 2] + m[2, 1]) / s, (m[0, 2] - m[2, 0]) / s]
    else:
        s = math.sqrt(1 + m[2, 2] - m[0, 0] - m[1, 1]) * 2; q = [(m[0, 2] + m[2, 0]) / s, (m[1, 2] + m[2, 1]) / s, s / 4, (m[1, 0] - m[0, 1]) / s]
    q = np.array(q); return q / np.linalg.norm(q)


def fk(Rl, T):
    Rw, Pw = {}, {}
    for b in BONES:
        p = PARENT[b]; r = Rl.get(b, I3)
        if p is None: Rw[b] = r; Pw[b] = REST[b] + T
        else: Rw[b] = Rw[p] @ r; Pw[b] = Pw[p] + Rw[p] @ (REST[b] - REST[p])
    return Rw, Pw


def pt(Rw, Pw, b, p): return Pw[b] + Rw[b] @ (p - REST[b])


def snap_y(rots, mode):
    Rw, Pw = fk({b: R_of(r) for b, r in rots.items()}, np.zeros(3))
    pts = []
    for s in 'LR':
        if mode == 'feet': pts += [pt(Rw, Pw, f'Foot_{s}', p) for p in SOLE[s]]
        else: pts += [pt(Rw, Pw, f'Hand_{s}', p) for p in HPTS[s]]
    return -min(p[1] for p in pts)


# ---------------- pose helpers ----------------
SH = {'UA': 'UpperArm', 'LA': 'LowerArm', 'HA': 'Hand', 'UL': 'UpperLeg', 'LL': 'LowerLeg', 'FT': 'Foot'}


def P(**k):
    d = {}
    for key, v in k.items():
        if key in ('T', 'snap'): d[key] = v; continue
        base, _, side = key.partition('_')
        if base in SH:
            if side: d[f'{SH[base]}_{side}'] = v
            else: d[f'{SH[base]}_L'] = v; d[f'{SH[base]}_R'] = (v[0], -v[1], -v[2])
        else: d[base] = v
    return d


def M(base, **kw): d = dict(base); d.update(P(**kw)); return d


def vec(p, gm=None):
    p = dict(p); hx = p.get('Hips', (0, 0, 0))[0]
    for s in 'LR':
        if f'Foot_{s}' not in p:
            p[f'Foot_{s}'] = (-(hx + p.get(f'UpperLeg_{s}', (0,))[0] + p.get(f'LowerLeg_{s}', (0,))[0]), 0, 0)
    mode = p.get('snap', gm)
    T = np.array(p.get('T', (0, 0, 0)), float)
    if mode: T = T + np.array([0, snap_y({b: np.radians(p[b]) for b in BONES if b in p}, mode), 0])
    v = np.zeros(NV)
    for i, b in enumerate(BONES): v[i * 3:i * 3 + 3] = p.get(b, (0, 0, 0))
    v[-3:] = T; return v


EASE = {'smooth': lambda u: u * u * (3 - 2 * u), 'in': lambda u: u * u, 'out': lambda u: 1 - (1 - u) ** 2, 'lin': lambda u: u}


def kf(keys, gm='feet'):
    ks = [(t, vec(p, gm), (e[0] if e else 'smooth')) for t, p, *e in keys]
    def fn(t):
        if t <= ks[0][0]: return ks[0][1]
        for i in range(1, len(ks)):
            if t <= ks[i][0]:
                t0, v0, _ = ks[i - 1]; t1, v1, e = ks[i]
                return v0 + (v1 - v0) * EASE[e]((t - t0) / (t1 - t0))
        return ks[-1][1]
    return fn


def gait(T, A, K, B, ua, la, rz_, lean, sway, head=0):
    def fn(t):
        ph = 2 * math.pi * t / T; s = math.sin(ph); c = math.cos(ph)
        d = P(Hips=(0, -sway * s, 0), Spine=(lean * .6, sway * .9 * s, 0), Chest=(lean * .4, sway * .5 * s, 0), Head=(head - lean * .7, 0, 0))
        for side, sn, cs, sg in (('L', s, c, 1), ('R', -s, -c, -1)):
            d.update(P(**{f'UL_{side}': (-A * sn, 0, 0), f'LL_{side}': (8 + K * max(0, cs), 0, 0),
                          f'UA_{side}': (ua + B * sn, 0, rz_ * sg), f'LA_{side}': (la - 10 * sn, 0, 0)}))
        return vec(d, 'feet')
    return fn


# ---------------- clips ----------------
LYING = P(Hips=(-90, 0, 0), T=(0, -.81, 0), snap=False, UA=(0, 0, 25), UL=(0, 0, 6), FT=(0, 0, 0), Head=(-6, 0, 0))


def hit_clip(G, k=1.0):
    h = G['Hips'][1]
    pk = M(G, Hips=(-9 * k, h, 0), Spine=(-15 * k, G['Spine'][1], 0), Head=(-26 * k, 6, 0), UA=(-15, 0, 28 * k), LA=(-50, 0, 0))
    return kf([(0, G), (.06, pk, 'out'), (.16, pk), (.4, G)])


def knockdown_clip(G):
    h = G['Hips'][1]
    return kf([(0, G), (.12, M(G, Hips=(-15, h, 0), Spine=(-15, 0, 0), Head=(-25, 0, 0), UA=(-40, 0, 40)), 'out'),
               (.3, M(G, Hips=(-55, 0, 0), T=(0, .18, 0), snap=False, UA=(-70, 0, 45), LA=(-20, 0, 0), UL=(-60, 0, 0), LL=(50, 0, 0), FT=(0, 0, 0), Head=(-20, 0, 0))),
               (.5, LYING, 'in'), (.6, M(LYING, T=(0, -.74, 0), Hips=(-84, 0, 0))), (.72, LYING), (1.0, LYING)])


def block_clip(G, k=1.0):
    b = M(G, Hips=(0, G['Hips'][1], 0), Spine=(15, 0, 0), Chest=(8, 0, 0), Head=(8, 0, 0), UA=(-72, 0, -26), LA=(-125, 0, 0), UL_L=(-22, 0, 0), LL_L=(36 * k + 8, 0, 0), UL_R=(12, 0, 0), LL_R=(36 * k + 12, 0, 0))
    return kf([(0, G), (.18, b), (.34, M(b, Spine=(17, 0, 0))), (.5, b)])


def E1():
    G = P(Hips=(0, 20, 0), Spine=(8, -10, 0), Chest=(4, -10, 0), Head=(2, -8, 0), UA=(-55, 0, 8), LA=(-105, 0, 0), UL_L=(-22, 0, 0), LL_L=(30, 0, 0), UL_R=(12, 0, 0), LL_R=(34, 0, 0))
    GR = lambda **kw: M(G, Hips=(kw.pop('hx', 0), kw.pop('hy', 20), kw.pop('hz', 0)), **kw)
    dn = dict(LL_L=(46, 0, 0), UL_L=(-30, 0, 0), LL_R=(50, 0, 0), UL_R=(16, 0, 0), Spine=(12, -10, 0))
    C = {}
    C['idle'] = (1.0, kf([(0, G), (.25, M(G, **dn)), (.5, G), (.75, M(G, Head=(6, -8, 0), **dn)), (1.0, G)]))
    C['walk'] = (1.0, gait(1.0, 30, 45, 12, -45, -100, 8, 6, 8))
    C['run'] = (.55, gait(.55, 58, 95, 40, -20, -95, 6, 16, 14))
    # snap kick
    chamber = GR(Spine=(-8, -10, 0), UL_R=(-70, 0, 0), LL_R=(120, 0, 0), UL_L=(-10, 0, 0), LL_L=(20, 0, 0), hy=30)
    kick = M(chamber, UL_R=(-88, 0, 0), LL_R=(5, 0, 0), Spine=(-14, -10, 0), Hips=(0, 38, 0))
    C['attack1'] = (.6, kf([(0, G), (.15, chamber), (.26, kick, 'in'), (.38, kick), (.6, G)]))
    # tornado kick
    air = lambda y, hy_, **kw: M(G, Hips=(0, hy_, 0), T=(0, y, 0), UL_R=(-82, 0, 0), LL_R=(4, 0, 0), UL_L=(-20, 0, 0), LL_L=(95, 0, 0), UA=(-30, 0, 55), LA=(-30, 0, 0), **kw)
    C['attack2'] = (.85, kf([(0, G), (.16, GR(hy=-30, UL_L=(-30, 0, 0), LL_L=(60, 0, 0), LL_R=(60, 0, 0), UL_R=(-20, 0, 0), Spine=(14, 0, 0))),
                             (.30, air(.15, 60, snap='feet')), (.46, air(.25, 220, snap='feet')), (.60, air(.12, 340, snap='feet')),
                             (.72, GR(hy=395, LL_L=(55, 0, 0), UL_L=(-28, 0, 0), LL_R=(60, 0, 0), UL_R=(-20, 0, 0))), (.85, GR(hy=380))]))
    # backflip kick
    tuck = dict(UA=(-150, 0, 20), UL=(-80, 0, 0), LL=(100, 0, 0), FT=(10, 0, 0))
    C['flip_kick'] = (1.0, kf([(0, G), (.18, M(G, Hips=(0, 20, 0), Spine=(10, 0, 0), UA=(30, 0, 10), UL=(-30, 0, 0), LL=(60, 0, 0))),
                               (.32, M(G, Hips=(-70, 20, 0), T=(0, .3, 0), snap=False, **tuck), 'out'),
                               (.48, M(G, Hips=(-180, 20, 0), T=(0, .6, 0), snap=False, **tuck)),
                               (.64, M(G, Hips=(-290, 20, 0), T=(0, .4, 0), snap=False, UA=(-120, 0, 30), UL_R=(-100, 0, 0), LL_R=(5, 0, 0), UL_L=(-60, 0, 0), LL_L=(60, 0, 0), FT=(0, 0, 0))),
                               (.80, M(G, Hips=(-358, 20, 0), T=(0, 0, 0), UL=(-30, 0, 0), LL=(60, 0, 0), UA=(-40, 0, 20))),
                               (1.0, GR(hx=-360))]))
    # slide kick
    sl = M(G, Hips=(-70, 0, 0), T=(0, -.68, 0), snap=False, Spine=(25, 0, 0), Chest=(25, 0, 0), Head=(30, 0, 0), UA=(40, 0, 20), LA=(-10, 0, 0),
           UL_R=(-20, 0, 0), LL_R=(0, 0, 0), UL_L=(-40, 0, 0), LL_L=(85, 0, 0), FT=(-10, 0, 0))
    C['slide_kick'] = (.8, kf([(0, G), (.14, GR(hx=-25, Spine=(20, 0, 0), UL_L=(-40, 0, 0), LL_L=(70, 0, 0), UL_R=(-30, 0, 0), LL_R=(40, 0, 0))), (.26, sl, 'out'), (.52, sl),
                               (.68, GR(Spine=(20, 0, 0), UL_L=(-60, 0, 0), LL_L=(110, 0, 0), UL_R=(-20, 0, 0), LL_R=(60, 0, 0))), (.8, G)]))
    # side cartwheel to character-left (+X)
    cw = lambda z, y, **kw: M(G, Hips=(0, 0, z), T=(0, y, 0), snap=False, UA=(-175, 0, 10), LA=(0, 0, 0), UL=(0, 0, 42), LL=(0, 0, 0), FT=(0, 0, 0), Spine=(0, 0, 0), Chest=(0, 0, 0), Head=(0, 0, 0), **kw)
    C['cartwheel'] = (.85, kf([(0, G), (.14, GR(hz=-15, UL_L=(-20, 0, 15), LL_L=(50, 0, 0), UA=(-100, 0, 20))), (.30, cw(-100, .25), 'out'), (.45, cw(-190, .55)),
                               (.60, cw(-290, .30)), (.72, GR(hz=-360, UL_L=(-25, 0, 0), LL_L=(55, 0, 0))), (.85, GR(hz=-360))]))
    # handstand scissor kick (front handspring)
    hs = lambda hx_, y, **kw: M(G, **{**dict(Hips=(hx_, 0, 0), T=(0, y, 0), snap=False, Spine=(0, 0, 0), Chest=(0, 0, 0), Head=(-10, 0, 0), UA=(-168, 0, 8), LA=(0, 0, 0), UL=(0, 0, 0), LL=(0, 0, 0), FT=(0, 0, 0)), **kw})
    hand = M(hs(180, 0, snap='hands'), UL_L=(-45, 0, 8), UL_R=(40, 0, -8))
    C['handstand_kick'] = (1.35, kf([(0, G), (.18, GR(hx=45, Spine=(20, 0, 0), UA=(-160, 0, 5), UL_L=(-55, 0, 0), LL_L=(70, 0, 0), UL_R=(35, 0, 0), LL_R=(20, 0, 0))),
                                    (.40, hs(130, .35)), (.58, hand), (.76, M(hand, UL_L=(40, 0, 8), UL_R=(-45, 0, -8)), 'in'), (.94, hs(260, .35, UL_L=(-10, 0, 8), UL_R=(-10, 0, -8))),
                                    (1.12, GR(hx=355, UL=(-25, 0, 0), LL=(50, 0, 0), Spine=(10, 0, 0))), (1.35, GR(hx=360))]))
    # taunt: shadow box + flex
    jabL = M(G, UA_L=(-90, 0, 5), LA_L=(-8, 0, 0), Spine=(8, -25, 0)); crossR = M(G, Hips=(0, 50, 0), UA_R=(-92, 0, -5), LA_R=(-5, 0, 0))
    flex = M(G, Hips=(0, 0, 0), UA=(-10, 0, 85), LA=(0, 0, 90), Spine=(-5, 0, 0), Chest=(-10, 0, 0), Head=(-5, 0, 0), UL=(-8, 0, 8), LL=(15, 0, 0))
    C['taunt'] = (1.8, kf([(0, G), (.15, jabL, 'out'), (.3, G), (.45, crossR, 'out'), (.6, G), (.75, M(G, **dn)), (.95, flex), (1.4, flex), (1.8, G)]))
    C['hit'] = (.4, hit_clip(G)); C['knockdown'] = (1.0, knockdown_clip(G)); C['block'] = (.5, block_clip(G))
    st = lambda **kw: M(G, **{**dict(Hips=(0, 0, 0), UA=(10, 0, 15), LA=(-20, 0, 0)), **kw})
    C['death'] = (1.4, kf([(0, G), (.1, M(G, Hips=(-9, 20, 0), Head=(-26, 6, 0)), 'out'),
                           (.4, st(Spine=(25, 0, 0), Head=(20, 0, 0), UL=(-35, 0, 0), LL=(75, 0, 0))),
                           (.7, st(Hips=(-40, 0, 0), T=(0, -.4, 0), snap=False, UL=(-30, 0, 0), LL=(60, 0, 0), FT=(0, 0, 0))),
                           (.95, LYING, 'in'), (1.05, M(LYING, T=(0, -.75, 0))), (1.4, LYING)]))
    crouch = P(Hips=(-10, 0, 0), Spine=(25, 0, 0), UL=(-70, 0, 0), LL=(115, 0, 0), UA=(-20, 0, 20), LA=(-30, 0, 0))
    C['getup'] = (.9, kf([(0, LYING), (.2, M(LYING, Hips=(-60, 0, 0), T=(0, -.55, 0), UL=(-110, 0, 0), LL=(125, 0, 0), UA=(35, 0, 22), Spine=(20, 0, 0))),
                          (.4, crouch), (.55, M(G, T=(0, .15, 0), UL=(-20, 0, 0), LL=(30, 0, 0), UA=(-90, 0, 25))), (.9, G)]))
    return C


def E2():
    G = P(Hips=(0, 0, 0), Spine=(14, 0, 0), Chest=(10, 0, 0), Head=(-12, 0, 0), UA=(-10, 0, 28), LA=(-30, 0, 0), UL_L=(-10, 0, 8), LL_L=(18, 0, 0), UL_R=(8, 0, -8), LL_R=(16, 0, 0))
    C = {}
    br = dict(Chest=(16, 0, 0), UA=(-10, 0, 34), Head=(-18, 0, 0))
    paw = M(G, UL_R=(-40, 0, -8), LL_R=(60, 0, 0)); scr = M(G, UL_R=(-12, 0, -8), LL_R=(12, 0, 0))
    C['idle'] = (2.0, kf([(0, G), (.6, M(G, **br)), (1.2, G), (1.4, paw), (1.55, scr), (1.7, paw), (1.85, scr), (2.0, G)]))
    C['walk'] = (1.15, gait(1.15, 26, 32, 22, -6, -25, 24, 12, 10, -12))
    C['run'] = (.65, gait(.65, 50, 85, 40, -5, -60, 18, 26, 14, -18))
    C['charge'] = (.42, gait(.42, 62, 100, 15, -45, -70, 14, 38, 6, -30))
    hay_w = M(G, Hips=(0, -20, 0), Spine=(10, -40, 0), Chest=(6, -30, 0), UA_R=(40, 0, -75), LA_R=(-35, 0, 0), UA_L=(-45, 0, 5), LA_L=(-100, 0, 0), UL_L=(-18, 0, 8), LL_L=(40, 0, 0), UL_R=(15, 0, -8), LL_R=(40, 0, 0))
    hay_s = M(hay_w, Hips=(0, 25, 0), Spine=(22, 55, 0), Chest=(10, 30, 0), UA_R=(-80, 0, -40), LA_R=(-20, 0, 0), UL_L=(-30, 0, 8), LL_L=(30, 0, 0))
    C['attack1'] = (.85, kf([(0, G), (.30, hay_w), (.46, hay_s, 'in'), (.58, hay_s), (.85, G)]))
    up = M(G, Spine=(-15, 0, 0), Chest=(-15, 0, 0), Head=(-10, 0, 0), UA=(-165, 0, -10), LA=(-10, 0, 0), UL=(-5, 0, 8), LL=(25, 0, 0))
    sl = M(G, Spine=(45, 0, 0), Chest=(25, 0, 0), Head=(-20, 0, 0), UA=(-35, 0, -10), LA=(-30, 0, 0), UL=(-20, 0, 8), LL=(45, 0, 0))
    C['attack2'] = (1.0, kf([(0, G), (.35, up), (.5, sl, 'in'), (.7, sl), (1.0, G)]))
    low = M(G, Spine=(35, 0, 0), Chest=(25, 0, 0), Head=(-30, 0, 0), Hips=(5, 0, 0), UA=(-20, 0, 15), LA=(-70, 0, 0), UL=(-25, 0, 0), LL=(40, 0, 0))
    C['charge_windup'] = (1.0, kf([(0, G), (.2, paw), (.34, scr), (.5, paw), (.64, scr), (.85, low), (1.0, low)]))
    sA = M(G, Hips=(0, 0, 6), Spine=(30, 0, 0), Chest=(20, 0, 0), Head=(25, 12, 0), UA=(5, 0, 14), LA=(-15, 0, 0), UL=(-12, 0, 8), LL=(35, 0, 0))
    sB = M(sA, Hips=(0, 0, -6), Head=(25, -12, 0))
    C['charge_stun'] = (.8, kf([(0, sA), (.4, sB), (.8, sA)]))
    roar = M(G, Spine=(-20, 0, 0), Chest=(-15, 0, 0), Head=(-22, 0, 0), UA=(-20, 0, 65), LA=(-20, 0, 0))
    pL = M(G, Spine=(-5, 0, 0), UA_L=(-50, 0, -35), LA_L=(-115, 0, -20), UA_R=(-10, 0, -28)); pR = M(G, Spine=(-5, 0, 0), UA_R=(-50, 0, 35), LA_R=(-115, 0, 20), UA_L=(-10, 0, 28))
    C['taunt'] = (2.0, kf([(0, G), (.35, roar), (.7, roar), (.85, pL), (1.0, pR), (1.15, pL), (1.3, pR), (1.45, pL), (1.6, pR), (2.0, G)]))
    C['hit'] = (.45, hit_clip(G, .7)); C['knockdown'] = (1.1, knockdown_clip(G)); C['block'] = (.5, block_clip(G, .8))
    C['death'] = (1.9, kf([(0, G), (.12, M(G, Hips=(-8, 0, 0), Head=(-22, 6, 0), UA=(-15, 0, 35)), 'out'),
                           (.5, M(G, Hips=(-12, 0, 0), Spine=(-10, 0, 0), UL=(-15, 0, 8), LL=(25, 0, 0), UA=(5, 0, 25), LA=(-20, 0, 0))),
                           (.85, M(G, T=(0, -.4, 0), snap=False, UL=(-90, 0, 8), LL=(110, 0, 0), FT=(0, 0, 0), Spine=(10, 0, 0), UA=(8, 0, 20))),
                           (1.15, M(G, Hips=(-50, 0, 0), T=(0, -.5, 0), snap=False, UL=(-40, 0, 8), LL=(70, 0, 0), FT=(0, 0, 0))),
                           (1.4, LYING, 'in'), (1.5, M(LYING, T=(0, -.75, 0))), (1.9, LYING)]))
    prop = M(LYING, Hips=(-75, 0, 0), T=(0, -.75, 0), UA=(40, 0, 20), Spine=(15, 0, 0))
    kneel = M(G, Hips=(-30, 0, 0), T=(0, -.45, 0), snap=False, UL=(-80, 0, 8), LL=(110, 0, 0), FT=(0, 0, 0), UA=(20, 0, 20), Spine=(20, 0, 0))
    C['getup'] = (1.5, kf([(0, LYING), (.4, prop), (.8, kneel), (1.1, M(G, Hips=(8, 0, 0), Spine=(25, 0, 0), UL=(-45, 0, 8), LL=(80, 0, 0), UA=(-10, 0, 25))), (1.5, G)]))
    return C


# ---------------- GLB io ----------------
def read_glb(path):
    d = open(path, 'rb').read(); jl = struct.unpack('<I', d[12:16])[0]
    j = json.loads(d[20:20 + jl]); bo = 20 + jl; bl = struct.unpack('<I', d[bo:bo + 4])[0]
    return j, bytearray(d[bo + 8:bo + 8 + bl])


def write_glb(path, j, b):
    while len(b) % 4: b.append(0)
    js = json.dumps(j, separators=(',', ':')).encode(); js += b' ' * ((4 - len(js) % 4) % 4)
    tot = 12 + 8 + len(js) + 8 + len(b)
    open(path, 'wb').write(struct.pack('<III', 0x46546C67, 2, tot) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(b), 0x004E4942) + bytes(b))


def add(j, b, arr, **acc):
    while len(b) % 4: b.append(0)
    off = len(b); b += arr.tobytes()
    j['bufferViews'].append(dict(buffer=0, byteOffset=off, byteLength=arr.nbytes))
    j['accessors'].append(dict(bufferView=len(j['bufferViews']) - 1, **acc)); return len(j['accessors']) - 1


def build(name, src, dst, clips_fn):
    c = CH[name]; setup(c); j, b = read_glb(src)
    prim = j['meshes'][0]['primitives'][0]; pa = j['accessors'][prim['attributes']['POSITION']]
    bv = j['bufferViews'][pa['bufferView']]; assert 'byteStride' not in bv
    off = bv.get('byteOffset', 0) + pa.get('byteOffset', 0); n = pa['count']
    Pn = np.frombuffer(bytes(b[off:off + n * 12]), np.float32).reshape(-1, 3).copy()
    Pn[:, 1] += -Pn[:, 1].min(); b[off:off + n * 12] = Pn.astype(np.float32).tobytes()
    pa['min'] = Pn.min(0).tolist(); pa['max'] = Pn.max(0).tolist()
    ji, w = weights(Pn.astype(np.float64), c)
    prim['attributes']['JOINTS_0'] = add(j, b, ji, componentType=5121, count=n, type='VEC4')
    prim['attributes']['WEIGHTS_0'] = add(j, b, w, componentType=5126, count=n, type='VEC4')
    ibm = np.tile(np.eye(4, dtype=np.float32).ravel(), (len(BONES), 1))
    for i, bn in enumerate(BONES): ibm[i, 12:15] = -REST[bn]
    ibm_a = add(j, b, ibm, componentType=5126, count=len(BONES), type='MAT4')
    nodes = [{'name': 'Body', 'mesh': 0, 'skin': 0}, {'name': 'Armature', 'children': [2]}]
    for bn in BONES:
        p = PARENT[bn]; nd = {'name': bn, 'translation': (REST[bn] - (REST[p] if p else 0)).tolist()}
        ch = [2 + k for k, o in enumerate(BONES) if PARENT[o] == bn]
        if ch: nd['children'] = ch
        nodes.append(nd)
    j['nodes'] = nodes; j['scenes'] = [{'nodes': [1, 0]}]; j['scene'] = 0
    j['skins'] = [{'name': 'Skin', 'joints': list(range(2, 2 + len(BONES))), 'inverseBindMatrices': ibm_a, 'skeleton': 2}]
    j['animations'] = []; info = {}
    for cn, (T, fn) in clips_fn().items():
        nf = int(round(T * FPS)); ts = np.array([i / FPS for i in range(nf + 1)], np.float32)
        V = np.stack([fn(min(float(t), T)) for t in ts])
        tacc = add(j, b, ts, componentType=5126, count=len(ts), type='SCALAR', min=[float(ts[0])], max=[float(ts[-1])])
        an = {'name': cn, 'samplers': [], 'channels': []}
        def chan(node, path, acc):
            an['samplers'].append({'input': tacc, 'output': acc, 'interpolation': 'LINEAR'})
            an['channels'].append({'sampler': len(an['samplers']) - 1, 'target': {'node': node, 'path': path}})
        tr = (V[:, -3:] + REST['Hips']).astype(np.float32)
        chan(2, 'translation', add(j, b, tr, componentType=5126, count=len(ts), type='VEC3'))
        for i, bn in enumerate(BONES):
            qs = np.stack([quat(R_of(np.radians(V[f, i * 3:i * 3 + 3]))) for f in range(len(ts))])
            for f in range(1, len(qs)):
                if qs[f] @ qs[f - 1] < 0: qs[f] = -qs[f]
            chan(2 + i, 'rotation', add(j, b, qs.astype(np.float32), componentType=5126, count=len(ts), type='VEC4'))
        j['animations'].append(an); info[cn] = round(T, 2)
    j['buffers'][0]['byteLength'] = len(b)
    write_glb(dst, j, b); print(name, len(Pn), 'verts', info); return clips_fn


def preview(name, clips, path):
    import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
    cols = 4; rows = (len(clips) + cols - 1) // cols
    fig, ax = plt.subplots(rows, cols, figsize=(cols * 5, rows * 2.6))
    for a, (cn, (T, fn)) in zip(ax.ravel(), clips.items()):
        for k in range(6):
            v = fn(T * k / 5 * .999); Rl = {bn: R_of(np.radians(v[i * 3:i * 3 + 3])) for i, bn in enumerate(BONES)}
            Rw, Pw = fk(Rl, v[-3:]); o = k * 1.0
            for bn in BONES:
                p = PARENT[bn]
                if p: a.plot([Pw[p][2] + o, Pw[bn][2] + o], [Pw[p][1], Pw[bn][1]], 'k-', lw=1)
                if bn in TIP: e = pt(Rw, Pw, bn, TIP[bn]); a.plot([Pw[bn][2] + o, e[2] + o], [Pw[bn][1], e[1]], 'r-', lw=1)
        a.set_title(cn, fontsize=8); a.set_aspect('equal'); a.axhline(0, c='g', lw=.5); a.set_xticks([]); a.set_yticks([])
    plt.tight_layout(); plt.savefig(path, dpi=55)


if __name__ == '__main__':
    a = [x for x in sys.argv[1:] if not x.startswith('--')]
    sd = a[0] if a else 'tools/rigging/src'; od = a[1] if len(a) > 1 else 'assets/models/enemies'
    os.makedirs(od, exist_ok=True)
    for nm, fn in (('enemy1', E1), ('enemy2', E2)):
        build(nm, f'{sd}/{nm}.glb', f'{od}/{nm}.glb', fn)
        if '--preview' in sys.argv: setup(CH[nm]); preview(nm, fn(), f'{nm}_preview.png')
