"""Rigs extra playable characters with Islam's skeleton + clips (anim.py).
Run inside tools/rigging with yousef.glb / seif.glb next to it:  python3 make_hero_rigs.py yousef"""
import sys
import numpy as np
import load as L
import rig

# sh/el/wr = arm joints (x,y); lx = leg x (hip, knee, ankle) for L and R; torso = (y, half-width)
CH = {
    "yousef": dict(z=-0.05, sh=(.20, .50), el=(.27, .22), wr=(.29, -.02), neck=.64, head=.71,
                   legL=(.10, .15, .22), legR=(-.10, -.13, -.16),
                   torso=[(-.15, .23), (-.05, .23), (.05, .215), (.2, .175), (.35, .18), (.45, .195), (.6, .23)]),
    "seif": dict(z=-0.06, sh=(.22, .52), el=(.28, .22), wr=(.31, -.02), neck=.66, head=.73,
                 legL=(.11, .16, .22), legR=(-.11, -.14, -.17),
                 torso=[(-.15, .235), (-.05, .235), (.05, .23), (.2, .20), (.35, .20), (.45, .21), (.6, .25)]),
}
name = sys.argv[1]
c = CH[name]
KNEE, ANKLE = -0.46, -0.83


def head_of(bone):
    side = 1 if bone.endswith("_L") else -1
    leg = c["legL"] if side > 0 else c["legR"]
    z = c["z"]
    table = {"Hips": (0, .03, z), "Spine": (0, .13, z), "Chest": (0, .34, z),
             "Neck": (0, c["neck"], z), "Head": (0, c["head"], z)}
    if bone in table:
        return table[bone]
    part = bone[:-2]
    if part == "UpperArm": return (side * c["sh"][0], c["sh"][1], z)
    if part == "LowerArm": return (side * c["el"][0], c["el"][1], z)
    if part == "Hand": return (side * c["wr"][0], c["wr"][1], z)
    if part == "UpperLeg": return (leg[0], .01, z)
    if part == "LowerLeg": return (leg[1], KNEE, z)
    return (leg[2], ANKLE, z)


rig.HEAD[:] = np.array([head_of(n) for n in rig.NAMES], float)
IDX, ss = rig.IDX, rig.ss


def compute_weights(P):
    n = len(P)
    W = np.zeros((n, len(rig.BONES)))
    x, y = P[:, 0], P[:, 1]
    ax = np.abs(x)
    chain = [(.02, "Hips"), (.15, "Spine"), (.35, "Chest"), (c["neck"] - .08, "Chest"),
             (c["neck"], "Neck"), (c["head"], "Head")]
    T = np.zeros((n, len(rig.BONES)))
    for (y0, b0), (y1, b1) in zip(chain, chain[1:]):
        m = (y >= y0) & (y < y1)
        t = ((y - y0) / (y1 - y0))[m]
        T[m, IDX[b0]] += 1 - t
        T[m, IDX[b1]] += t
    T[y < chain[0][0], IDX["Hips"]] = 1
    T[y >= chain[-1][0], IDX["Head"]] = 1

    ys, ws = zip(*c["torso"])
    thr = np.interp(y, ys, ws)
    wd = np.interp(y, [.25, .45], [.015, .05])
    arm = ss(ax, thr - wd * .3, thr + wd) * ss(y, -.22, -.17) * ss(y, c["sh"][1] + .1, c["sh"][1] - .02)
    leg = ss(-y, -.05, .09) * (1 - arm)
    ey, wy = c["el"][1], c["wr"][1]
    for s, sf in (("L", 1), ("R", -1)):
        a = arm * (x * sf > 0)
        wu = ss(y, ey - .04, ey + .04)
        wh = ss(-y, -wy - .025, -wy + .025)
        W[:, IDX["UpperArm_" + s]] = a * wu
        W[:, IDX["LowerArm_" + s]] = a * np.clip(1 - wu - wh, 0, 1)
        W[:, IDX["Hand_" + s]] = a * wh
        g = leg * ss(x * sf, -.03, .03)
        wt = 1 - ss(-y, -KNEE - .08, -KNEE + .08)
        wf = ss(-y, -ANKLE - .04, -ANKLE + .04)
        W[:, IDX["UpperLeg_" + s]] = g * wt
        W[:, IDX["LowerLeg_" + s]] = g * np.clip(1 - wt - wf, 0, 1)
        W[:, IDX["Foot_" + s]] = g * wf
    W += T * (1 - W.sum(1))[:, None]
    order = np.argsort(-W, axis=1)[:, :4]
    Wt = np.take_along_axis(W, order, axis=1)
    Wt /= Wt.sum(1, keepdims=True)
    return order.astype(np.uint16), Wt.astype(np.float32)


rig.compute_weights = compute_weights
_load = L.load
rig.load = L.load = lambda path=None: _load(name + ".glb")

import cutarm
ey, wy = c["el"][1], c["wr"][1]
cutarm.cut_arms.__defaults__ = (tuple(ey + d for d in (.04, .02, 0, -.02, -.04))
                                + tuple(wy + d for d in (.025, .0125, 0, -.0125, -.025)),)
src = open("export.py").read().replace("islam_rigged.glb", name + "_rigged.glb")
exec(compile(src, "export.py", "exec"), {"__name__": "__export__"})
