"""Builds the one-piece hero: assets/hero/hero.glb (single skinned mesh, ONE material/atlas)
and assets/hero/hero_fps.glb (first-person weapon + gloved hands, same atlas).
Run:  python3 tests/gen_hero.py
"""
import json, struct, io, sys, os
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from gen_hero_geo import *
import gen_hero_tex as TX

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "hero")
os.makedirs(OUT, exist_ok=True)
LAYOUT = TX.layout()
LITE = float(os.environ.get("HERO_Q", "1")) < 1.0
ATLAS_OUT = 1024 if LITE else TX.ATLAS
SUFFIX = "_lite" if LITE else ""
EMISSIVE_FACTOR = [0.5, 0.5, 0.5]

BONES = ["root", "hips", "chest", "head", "up_l", "fore_l", "hand_l", "up_r", "fore_r", "hand_r",
         "thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r", "gun", "gun2"]
PARENT = {"hips": "root", "chest": "hips", "head": "chest", "up_l": "chest", "fore_l": "up_l", "hand_l": "fore_l",
          "up_r": "chest", "fore_r": "up_r", "hand_r": "fore_r", "thigh_l": "hips", "shin_l": "thigh_l",
          "foot_l": "shin_l", "thigh_r": "hips", "shin_r": "thigh_r", "foot_r": "shin_r", "gun": "root", "gun2": "root"}
REST = {"root": (0, 0, 0), "hips": (0, .95, 0), "chest": (0, 1.2, 0), "head": (0, 1.55, 0),
        "up_l": (-.215, 1.45, 0), "fore_l": (-.215, 1.18, 0), "hand_l": (-.215, .93, 0),
        "up_r": (.215, 1.45, 0), "fore_r": (.215, 1.18, 0), "hand_r": (.215, .93, 0),
        "thigh_l": (-.125, .93, 0), "shin_l": (-.125, .5, 0), "foot_l": (-.125, .1, 0),
        "thigh_r": (.125, .93, 0), "shin_r": (.125, .5, 0), "foot_r": (.125, .1, 0),
        "gun": (.26, 1.0, -.28), "gun2": (.26, 1.0, -.28)}
BI = {n: i for i, n in enumerate(BONES)}

# ---------------------------------------------------------------- weights
def W_single(b):
    def f(P, aux):
        j = np.zeros((len(P), 4), int); w = np.zeros((len(P), 4)); j[:, 0] = BI[b]; w[:, 0] = 1; return j, w
    return f

def W_blend_y(top, bot, y0, y1):
    def f(P, aux):
        t = TX.smooth(y0, y1, P[:, 1]); j = np.zeros((len(P), 4), int); w = np.zeros((len(P), 4))
        j[:, 0] = BI[top]; w[:, 0] = t; j[:, 1] = BI[bot]; w[:, 1] = 1-t; return j, w
    return f

def W_chain(*stops):
    """stops: [(bone, y_center), ...] descending y; smooth blending between consecutive bones near boundary."""
    def f(P, aux):
        n = len(P); j = np.zeros((n, 4), int); w = np.zeros((n, 4))
        y = P[:, 1]
        # piecewise: bones listed top->bottom with boundaries (y_hi, y_lo)
        raw = []
        for k, (b, yc) in enumerate(stops):
            raw.append(np.zeros(n))
        out_j = []; out_w = []
        # linear partition of unity by hat functions on joint heights
        ys = np.array([s[1] for s in stops])  # descending
        for k, (b, yc) in enumerate(stops):
            hat = np.zeros(n)
            if k > 0:
                up = ys[k-1]; m = (y <= up) & (y >= yc)
                hat = np.where(m, (y-yc)/(up-yc), hat)
            if k < len(stops)-1:
                dn = ys[k+1]; m = (y <= yc) & (y >= dn)
                hat = np.where(m, (y-dn)/(yc-dn), hat)
            else:
                hat = np.where(y <= yc, 1, hat)
            if k == 0:
                hat = np.where(y >= yc, 1, hat)
            out_j.append(np.full(n, BI[b])); out_w.append(hat)
        # keep top 4
        J = np.stack(out_j, 1); Wt = np.stack(out_w, 1)
        order = np.argsort(-Wt, 1)[:, :4]
        j = np.take_along_axis(J, order, 1); w = np.take_along_axis(Wt, order, 1)
        w = w/np.maximum(w.sum(1, keepdims=True), 1e-9)
        if j.shape[1] < 4:
            pad = 4-j.shape[1]; j = np.pad(j, ((0, 0), (0, pad))); w = np.pad(w, ((0, 0), (0, pad)))
        return j, w
    return f

def W_joints(bones, ys, bw=.05):
    """bones top->down, ys = joint heights between them; blends only within +-bw of each joint."""
    def f(P, aux):
        n = len(P); y = P[:, 1]
        t = [TX.smooth(yj-bw, yj+bw, y) for yj in ys]
        ws = []
        for k in range(len(bones)):
            w = np.ones(n)
            if k > 0: w = w*(1-t[k-1])
            if k < len(bones)-1: w = w*t[k]
            ws.append(w)
        Wt = np.stack(ws, 1); J = np.tile(np.array([BI[b] for b in bones]), (n, 1))
        order = np.argsort(-Wt, 1)[:, :4]
        j = np.take_along_axis(J, order, 1); w = np.take_along_axis(Wt, order, 1)
        w = w/np.maximum(w.sum(1, keepdims=True), 1e-9)
        if j.shape[1] < 4:
            pad = 4-j.shape[1]; j = np.pad(j, ((0, 0), (0, pad))); w = np.pad(w, ((0, 0), (0, pad)))
        return j, w
    return f

def W_aux(a, b):
    def f(P, aux):
        j = np.zeros((len(P), 4), int); w = np.zeros((len(P), 4))
        j[:, 0] = BI[a]; w[:, 0] = 1-aux; j[:, 1] = BI[b]; w[:, 1] = aux; return j, w
    return f

# ---------------------------------------------------------------- mesh accumulator
class MeshBuilder:
    def __init__(self, skinned=True):
        self.P = []; self.N = []; self.UV = []; self.J = []; self.W = []; self.C = []
        self.skinned = skinned

    def add(self, prim, M, region, wfn=None, mode="planar", uvrect=None, color=None, uvoff=(0, 0), uvscale=(1, 1)):
        L = LAYOUT[region]
        P = prim["P"]@M[:3, :3].T + M[:3, 3]
        Nm = prim["N"]@np.linalg.inv(M[:3, :3])
        Nm = Nm/np.maximum(np.linalg.norm(Nm, axis=1, keepdims=True), 1e-9)
        F = prim["F"].copy()
        # fix winding vs vertex normals
        a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]
        gn = np.cross(b-a, c-a)
        vn = Nm[F[:, 0]] + Nm[F[:, 1]] + Nm[F[:, 2]]
        flip = (gn*vn).sum(1) < 0
        F[flip] = F[flip][:, [0, 2, 1]]
        a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]
        area = np.linalg.norm(np.cross(b-a, c-a), axis=1)
        keep = area > 1e-9
        F = F[keep]
        # per-vertex weights
        aux = prim.get("aux", np.zeros(len(P)))
        if self.skinned:
            J, Wt = wfn(P, aux)
        else:
            J = np.zeros((len(P), 4), int); Wt = np.zeros((len(P), 4))
        # triangle soup
        Pt = P[F].reshape(-1, 3); Nt = Nm[F].reshape(-1, 3); Jt = J[F].reshape(-1, 4); Wtt = Wt[F].reshape(-1, 4)
        nt = len(F)
        x0, y0, w, h = L["rect"]; g = L["g"]; T = L["T"]
        if mode == "cyl":
            uvp = prim["UV"][F]
            uu = uvp[:, :, 0]*uvscale[0]/L["meters"] + uvoff[0]; vv = uvp[:, :, 1]*uvscale[1]/L["meters"] + uvoff[1]
            uu = uu - np.floor(uu.min(1, keepdims=True)); vv = vv - np.floor(vv.min(1, keepdims=True))
            UVt = np.stack([x0 + g + uu*T, y0 + g + vv*T], -1).reshape(-1, 2)/TX.ATLAS
        elif mode == "planar":
            tn = Nm[F].mean(1); ax = np.argmax(np.abs(tn), 1)
            Pf = P[F]  # (nt,3,3)
            uu = np.zeros((nt, 3)); vv = np.zeros((nt, 3))
            for k, (cu, cv) in enumerate([(2, 1), (0, 2), (0, 1)]):
                m = ax == k
                uu[m] = Pf[m][:, :, cu]; vv[m] = Pf[m][:, :, cv]
            uu = uu/L["meters"] + uvoff[0]; vv = vv/L["meters"] + uvoff[1]
            uu = uu - np.floor(uu.min(1, keepdims=True)); vv = vv - np.floor(vv.min(1, keepdims=True))
            px = x0 + g + uu*T; py = y0 + g + vv*T
            UVt = np.stack([px, py], -1).reshape(-1, 2)/TX.ATLAS
        else:
            uv = prim["UV"] if mode == "native" else None
            if mode == "xyproj":
                uv = np.stack([prim["P"][:, 0]*0.5+0.5, 0.5-prim["P"][:, 1]*0.5], -1)
            if uvrect is not None:
                rx, ry, rw, rh = uvrect  # fraction within region
            else:
                rx, ry, rw, rh = 0, 0, 1, 1
            ux = x0 + g + (rx + np.clip(uv[:, 0], 0, 1)*rw)*(w-2*g)
            uy = y0 + g + (ry + np.clip(uv[:, 1], 0, 1)*rh)*(h-2*g)
            UVt = (np.stack([ux, uy], -1)[F].reshape(-1, 2))/TX.ATLAS
        # vertex colour: dirt near floor + mild noise
        y = Pt[:, 1]
        dirt = TX.smooth(0.6, 0.0, y)*0.5
        col = np.stack([1-dirt*0.42, 1-dirt*0.46, 1-dirt*0.52, np.ones_like(y)], 1)
        if region == "suit":
            col[:, :3] *= (1 - grime(Pt))[:, None]*np.array([1.0, .97, .9])**grime(Pt)[:, None]
        if color is not None:
            col[:, :3] *= np.array(color)
        self.P.append(Pt); self.N.append(Nt); self.UV.append(UVt); self.J.append(Jt); self.W.append(Wtt); self.C.append(col)

    def arrays(self):
        c = lambda l: np.concatenate(l, 0)
        return c(self.P), c(self.N), c(self.UV), c(self.J), c(self.W), c(self.C)

# big dark smears where the suit takes the wear (reference: knees, shins, cuffs, elbows, seat, right thigh)
GRIME = [((.14, .62, .06), .12, .4), ((-.15, .78, .02), .1, .35), ((-.125, .62, -.08), .1, .4), ((.1, 1.22, -.14), .1, .3), ((0, 1.3, .15), .14, .3),
         ((.125, .5, -.1), .12, .62), ((-.125, .5, -.1), .12, .62), ((.125, .36, -.05), .13, .5), ((-.125, .36, -.05), .13, .5),
         ((.15, .74, -.08), .12, .45), ((-.1, .66, -.09), .08, .3), ((0, .9, .13), .17, .35), ((.215, 1.18, .06), .08, .32),
         ((-.215, 1.18, .06), .08, .32), ((.215, 1.09, 0), .08, .5), ((-.215, 1.09, 0), .08, .5), ((0, 1.1, -.14), .13, .3),
         ((.2, 1.38, -.05), .1, .25), ((-.13, 1.25, .14), .13, .3), ((0, 1.5, -.12), .12, .35), ((.1, 1.62, .1), .1, .3)]
def grime(P):
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    n = 0.5 + 0.5*np.sin(23*x + 9*y + 1.3)*np.sin(17*y + 13*z + .7) + 0.25*np.sin(41*x - 37*y + 29*z)
    g = np.zeros(len(P))
    for (c, r, st) in GRIME:
        d2 = (x-c[0])**2 + (y-c[1])**2 + (z-c[2])**2
        g += st*np.exp(-d2/(r*r))
    return np.clip(g*(0.5 + 0.95*np.clip(n, 0, 1.2)) + 0.16*np.clip(n-.55, 0, 1), 0, .82)

# ---------------------------------------------------------------- helpers
def ell(mb, r, pos, region, wfn, scale=(1, 1, 1), rot=(0, 0, 0), q=2.0, seg=14, rings=9, **kw):
    mb.add(superell(q, seg, rings), xf(pos, rot, (r[0]*scale[0], r[1]*scale[1], r[2]*scale[2])), region, wfn, **kw)

def cyl(mb, rt, rb, h, pos, region, wfn, rot=(0, 0, 0), scale=(1, 1, 1), seg=12, **kw):
    prof = [(0, h/2, 0, 1), (rt, h/2, 0, 1), (rt, h/2, 1, 0), (rb, -h/2, 1, 0), (rb, -h/2, 0, -1), (0, -h/2, 0, -1)]
    # side normal tilt
    t = np.hypot(h, rb-rt); nr, ny = h/t, (rb-rt)/t
    prof[2] = (rt, h/2, nr, ny); prof[3] = (rb, -h/2, nr, ny)
    mb.add(lathe(prof, seg), xf(pos, rot, scale), region, wfn, **kw)

def lath(mb, prof, pos, region, wfn, rot=(0, 0, 0), scale=(1, 1, 1), seg=16, **kw):
    mb.add(lathe(prof, seg), xf(pos, rot, scale), region, wfn, **kw)

def bx(mb, size, pos, region, wfn, rot=(0, 0, 0), q=None, **kw):
    if q is None:
        mb.add(box(*size), xf(pos, rot), region, wfn, **kw)
    else:
        mb.add(superell(q, 12, 8), xf(pos, rot, tuple(s/2 for s in size)), region, wfn, **kw)

def tub(mb, pts, r, region, wfn, sides=8, pitch=0, amp=0, per=8, **kw):
    mb.add(tube(pts, r, sides, pitch, amp, per), np.eye(4), region, wfn, **kw)

def mirror_x(p):
    return (-p[0], p[1], p[2])

# ---------------------------------------------------------------- the gun (gun-local coords, barrel to -Z, grip at origin)
def build_gun(mb, W, off=(0, 0, 0), hero_space=True):
    """The improvised sprayer-rifle from the reference: one long stepped barrel with a ribbed shroud,
    cylindrical receiver, boxy clamp + slotted rail block, two copper-banded canisters strapped to the
    left, a slim copper tube on the right, red/green wiring and a black cable loop.
    Gun-local: barrel along -Z on the axis y=.04, pistol grip at the origin."""
    ox, oy, oz = off
    AY = .04
    def p(x, y, z): return (x+ox, y+oy, z+oz)
    Z = (90, 0, 0)
    def zc(r, z0, z1, reg, x=0, y=AY, seg=14, r2=None):
        cyl(mb, r if r2 is None else r2, r, abs(z1-z0), p(x, y, (z0+z1)/2), reg, W, rot=Z, seg=seg)
    # receiver tube + rear cap with copper plug
    zc(.036, .15, -.2, "metal", seg=18)
    zc(.041, .165, .135, "silver", seg=18)
    zc(.02, .205, .165, "copper", seg=12)
    zc(.012, .225, .205, "rubber", seg=8)
    for z in (.1, -.02, -.14):
        zc(.0385, z+.008, z-.008, "silver", seg=18)                      # clamp bands
    ell(mb, (.011, .011, .008), p(-.03, AY+.022, .04), "misc", W, mode="native", uvrect=(0, 0, .5, .5), seg=8, rings=5)   # red button
    ell(mb, (.006, .006, .005), p(-.034, AY+.012, .0), "misc", W, mode="native", uvrect=(.5, 0, .5, .5), seg=6, rings=4)  # green LED
    # top rail with ribs + rear sight post
    bx(mb, (.026, .016, .3), p(0, AY+.042, -.03), "metal", W, q=6)
    for k in range(7):
        bx(mb, (.032, .008, .014), p(0, AY+.052, .09 - k*.04), "rubber", W, q=5)
    bx(mb, (.012, .03, .012), p(0, AY+.06, .11), "metal", W, q=4)
    # ribbed barrel shroud, stepped down to the barrel, copper ring, flared nozzle
    zc(.031, -.2, -.4, "metal", seg=16)
    for z in (-.23, -.275, -.32, -.365):
        zc(.037, z+.012, z-.012, "rubber", seg=16)
    zc(.043, -.395, -.425, "silver", seg=16)
    zc(.022, -.425, -.6, "metal", seg=14)
    zc(.027, -.5, -.52, "silver", seg=14)
    zc(.028, -.555, -.575, "copper", seg=14)
    zc(.026, -.6, -.65, "rubber", seg=14)
    zc(.03, -.64, -.665, "metal", seg=14, r2=.027)
    zc(.016, -.66, -.672, "rubber", seg=10)                               # bore
    # clamp block under the receiver + slotted rail block (the boxy piece with holes)
    bx(mb, (.062, .07, .09), p(0, -.005, -.09), "metal", W, q=6)
    bx(mb, (.05, .055, .1), p(0, -.03, -.225), "metal", W, q=7)
    for k in range(3):
        for sx in (-1, 1):
            bx(mb, (.006, .014, .018), p(sx*.026, -.03, -.19 - k*.032), "rubber", W, q=5)   # slots
    for sx in (-1, 1):
        cyl(mb, .006, .006, .068, p(sx*.02, -.005, -.09), "silver", W, rot=(0, 0, 90), seg=6) if sx > 0 else None
    # pistol grip, trigger guard, foregrip
    bx(mb, (.04, .125, .052), p(0, -.075, .025), "rubber", W, rot=(-14, 0, 0), q=5)
    bx(mb, (.044, .014, .058), p(0, -.14, .04), "metal", W, rot=(-14, 0, 0), q=5)
    tub(mb, [p(0, -.03, .0), p(0, -.07, -.02), p(0, -.065, -.055), p(0, -.03, -.06)], .005, "metal", W, sides=6, per=5)
    bx(mb, (.038, .1, .042), p(0, -.085, -.25), "rubber", W, q=5)
    # big copper-banded canister strapped on the left, angled like the photo
    def can(x, y, z, r, L, tilt, body="silver", band="copper"):
        R = (90 + tilt, 0, 0); c, sn = np.cos(np.radians(tilt)), np.sin(np.radians(tilt))
        def q(d): return p(x, y - sn*d, z - c*d)
        cyl(mb, r, r, L, q(0), body, W, rot=R, seg=16)
        for d in (-L/2+.012, L/2-.012):
            cyl(mb, r+.004, r+.004, .02, q(d), band, W, rot=R, seg=16)
        cyl(mb, r+.002, r+.002, .03, q(0), "metal", W, rot=R, seg=16)
        cyl(mb, r*.8, r*.55, .02, q(-L/2-.01), body, W, rot=R, seg=14)      # shoulder
        cyl(mb, r*.3, r*.3, .03, q(-L/2-.03), "copper", W, rot=R, seg=8)    # nipple
        cyl(mb, r*.9, r*.9, .008, q(L/2+.004), "rubber", W, rot=R, seg=14)
        return q
    q1 = can(-.088, .025, -.07, .042, .2, 14)
    q2 = can(-.075, -.055, .0, .028, .15, 8, "brass", "rubber")
    for z in (-.02, -.12):
        bx(mb, (.11, .012, .022), p(-.045, AY+.01, z), "leather", W, rot=(0, 0, 8), q=6)   # straps to the receiver
    # slim copper tube + small canister on the right
    zc(.015, .06, -.2, "copper", x=.052, y=AY+.012, seg=10)
    zc(.019, .07, .05, "metal", x=.052, y=AY+.012, seg=10)
    zc(.019, -.19, -.21, "metal", x=.052, y=AY+.012, seg=10)
    can(.062, -.02, -.2, .024, .1, 0, "metal", "copper")
    # pressure gauge
    cyl(mb, .022, .022, .012, p(.03, AY+.05, .06), "silver", W, rot=(0, 0, 70), seg=14)
    cyl(mb, .017, .017, .004, p(.036, AY+.053, .06), "pad", W, rot=(0, 0, 70), seg=12, mode="native")
    # wiring: red pair + green from canisters into the body, black cable loop out the back
    RED = dict(mode="native", uvrect=(0, 0, .5, .5))
    tub(mb, [q1(-.13), p(-.12, .1, -.1), p(-.08, .13, .02), p(-.03, AY+.03, .08)], .0045, "misc", W, sides=5, per=8, **RED)
    tub(mb, [q1(.1), p(-.14, .0, .1), p(-.1, -.06, .16), p(-.03, -.02, .13)], .0045, "misc", W, sides=5, per=8, **RED)
    tub(mb, [q2(-.1), p(-.11, -.1, -.14), p(-.05, -.09, -.2), p(-.02, -.05, -.21)], .004, "misc", W, sides=5, per=8, **RED)
    tub(mb, [p(-.05, .01, -.16), p(-.06, .09, -.13), p(-.035, .1, -.04), p(-.03, AY+.02, .0)], .004, "greenpatch", W, sides=5, per=8)
    tub(mb, [p(-.02, .0, .16), p(-.13, .02, .22), p(-.24, -.04, .17), p(-.27, -.16, .06), p(-.2, -.24, -.02), p(-.1, -.2, -.03), p(-.06, -.1, .0)],
        .009, "rubber", W, sides=6, per=8)
    tub(mb, [p(.02, .02, .17), p(.09, .04, .22), p(.13, -.06, .2), p(.1, -.15, .12)], .007, "rubber", W, sides=6, per=8)

# ---------------------------------------------------------------- the hero
# Built to the reference sheets (tests/hero_ref/): draped mustard hood with a riveted
# rounded-rectangle visor, twin copper-banded filters, bronze corrugated hoses, taped
# collar, single ribbed back tank on a leather harness, leather belt pouches all round,
# long charcoal gauntlets, baggy grimy legs, dark calf boots. Front is -Z, hero's right is +X.
def ring_pts(a, b, n, cx, cy, z, q=4.0, wrap=0.0):
    """rounded-rectangle loop in XY; wrap>0 bends the sides back (+Z) so it follows a curved visor."""
    e = 2.0/q; out = []
    for k in range(n+1):
        t = 2*np.pi*k/n
        x = a*sgnpow(np.cos(t), e)
        out.append((cx + x, cy + b*sgnpow(np.sin(t), e), z + wrap*x*x))
    return out

def build_hero():
    mb = MeshBuilder(True)
    S = W_single
    DARK = (.45, .43, .4)
    # ---------------- torso, pelvis (baggy coverall)
    torso = [(.0, .88, 0, -1), (.13, .89, .3, -.9), (.16, .95, 1, -.2), (.168, 1.05, 1, 0), (.165, 1.13, 1, 0),
             (.172, 1.24, 1, .1), (.176, 1.34, .9, .3), (.165, 1.43, .6, .7), (.12, 1.5, .3, .95), (.0, 1.53, 0, 1)]
    mb.add(cloth(torso, 32, .012, ((.12, .024, 1.5), (.06, .009, 2.2)), joints=((1.1, .05, 1.3), (1.4, .05, .6)), seed=3),
           xf((0, 0, 0), (0, 0, 0), (1.2, 1, .86)), "suit", W_chain(("chest", 1.32), ("hips", 1.0)), mode="cyl", uvscale=(1.12, .75))
    ell(mb, (.165, .13, .15), (0, .93, 0), "suit", S("hips"), scale=(1.14, 1, 1), seg=18)
    # ---------------- hood: tall draped fabric, cowl lying over the shoulders
    HD = S("head")
    ell(mb, (.146, .182, .156), (0, 1.722, .0), "suit", HD, seg=30, rings=22, q=2.35, uvoff=(.37, .45))
    # fabric rolled round the visor opening (the hood hugs the frame)
    tub(mb, ring_pts(.128, .09, 32, 0, 1.728, -.136, wrap=2.4), .022, "suit", HD, sides=8, per=2)
    cowl = [(.1, 1.63, .5, .8), (.125, 1.585, .7, .7), (.15, 1.55, .6, .8), (.19, 1.51, .5, .85), (.215, 1.47, .8, .5),
            (.222, 1.44, 1, 0), (.21, 1.41, .5, -.8), (.17, 1.4, 0, -1)]
    mb.add(cloth(cowl, 30, .011, ((.06, .006, 1.4), (.035, .003, 2.0)), seed=5, taper=.02),
           xf((0, 0, 0), (0, 0, 0), (1.24, 1, .86)), "suit", W_chain(("head", 1.56), ("chest", 1.42)), mode="cyl", uvscale=(1.2, .35), uvoff=(.3, .2))
    tub(mb, [(0, 1.9, .03), (0, 1.86, .12), (0, 1.74, .152), (0, 1.6, .14)], .008, "suit", HD, sides=6)   # back seam
    # hood patches: forehead (riveted), temples
    bx(mb, (.1, .04, .012), (0, 1.862, -.09), "pad", HD, rot=(-52, 0, 0), q=6, mode="native")
    for sx in (-1, 1):
        bx(mb, (.05, .06, .012), (sx*.143, 1.77, -.02), "pad", HD, rot=(0, sx*-82, 0), q=6, mode="native")
    # ---------------- visor: riveted rounded-rect steel frame, cracked green glass, face behind
    VY, VZ = 1.728, -.157
    mb.add(superell(3.0, 26, 12), xf((0, VY, VZ+.075), (0, 0, 0), (.12, .078, .068)), "metal", HD)           # bezel shell
    tub(mb, ring_pts(.112, .072, 32, 0, VY, VZ+.004, wrap=2.6), .0095, "metal", HD, sides=6, per=2, color=(1.5, 1.45, 1.4))                  # frame rim
    mb.add(superell(3.0, 28, 14), xf((0, VY, VZ+.078), (0, 0, 0), (.108, .066, .094)), "visor", HD, mode="xyproj")
    for (rx, ry, rz) in ring_pts(.112, .072, 18, 0, VY, VZ-.007, wrap=2.6)[:-1]:
        ell(mb, (.0055, .0055, .004), (rx, ry, rz), "silver", HD, seg=6, rings=4)                     # rivets
    for sx in (-1, 1):                                                                                     # side clamps
        bx(mb, (.016, .05, .02), (sx*.124, 1.668, -.124), "metal", HD, rot=(0, sx*-30, 0), q=5)
    # ---------------- respirator: taped snout, centre exhale port, twin filters angled outward
    ell(mb, (.082, .05, .07), (0, 1.622, -.108), "rubber", HD, seg=16, rings=10, q=2.6)
    ell(mb, (.05, .042, .05), (0, 1.6, -.15), "metal", HD, seg=14, rings=8, q=2.4)
    cyl(mb, .03, .03, .022, (0, 1.6, -.198), "copper", HD, rot=(90, 0, 0), seg=14)
    cyl(mb, .02, .02, .008, (0, 1.6, -.212), "rubber", HD, rot=(90, 0, 0), seg=12)
    cyl(mb, .008, .008, .012, (0, 1.6, -.218), "copper", HD, rot=(90, 0, 0), seg=8)
    for (pos, rot, size) in [((0, 1.652, -.158), (0, 0, 8), (.19, .026, .012)), ((.02, 1.638, -.162), (0, 0, -20), (.13, .024, .012)),
                             ((-.03, 1.636, -.162), (0, 0, 24), (.12, .022, .012)), ((0, 1.668, -.15), (0, 0, -4), (.17, .02, .012))]:
        bx(mb, size, pos, "tape", HD, rot=rot, q=6)
    for sx in (-1, 1):
        ry = sx*-42; c = np.cos(np.radians(42)); sn = np.sin(np.radians(42))
        def fp(d, dy=0): return (sx*(.084 + sn*d), 1.598 + dy, -.124 - c*d)     # along the filter axis
        R = (90, ry, 0)
        cyl(mb, .05, .05, .056, fp(.03), "metal", HD, rot=R, seg=18, color=(1.25, 1.25, 1.2))            # body
        cyl(mb, .052, .052, .008, fp(.058), "copper", HD, rot=R, seg=18)        # front band
        cyl(mb, .052, .052, .008, fp(.01), "silver", HD, rot=R, seg=18)         # rear band
        cyl(mb, .044, .044, .008, fp(.066), "silver", HD, rot=R, seg=16)        # grille face
        cyl(mb, .03, .03, .006, fp(.071), "rubber", HD, rot=R, seg=12)
        cyl(mb, .012, .012, .008, fp(.075), "copper", HD, rot=R, seg=8)
        for k in range(6):                                                      # grille slots
            a = k*np.pi/3
            ell(mb, (.006, .006, .003), (fp(.071)[0] + np.cos(a)*.02*c, 1.598 + np.sin(a)*.02, fp(.071)[2] + sx*np.cos(a)*.02*sn),
                "silver", HD, seg=5, rings=3)
    # ---------------- collar: overlapping tape + plate patchwork round the throat
    CW = W_chain(("head", 1.56), ("chest", 1.44))
    for k, (ang, y, reg, w, h) in enumerate([(-50, 1.5, "pad", .085, .06), (-30, 1.492, "tape", .09, .055), (-10, 1.486, "pad", .09, .065),
                                             (10, 1.486, "tape", .09, .06), (30, 1.492, "pad", .085, .06), (50, 1.5, "tape", .085, .055),
                                             (-20, 1.528, "tape", .08, .045), (0, 1.524, "pad", .085, .05), (20, 1.528, "tape", .08, .045)]):
        a = np.radians(ang); r = (.2 if y < 1.51 else .172) + .004*(k % 2)
        bx(mb, (w, h, .007), (np.sin(a)*r*1.24, y, -np.cos(a)*r*.86), reg, CW, rot=(48, -ang, 0), q=8,
           mode="native" if reg == "pad" else "planar", color=(.6, .59, .56))
    # ---------------- shoulders + arms + gauntlets
    for sx, s in ((-1, "l"), (1, "r")):
        up, fo, ha = "up_"+s, "fore_"+s, "hand_"+s
        X = sx*.215
        ell(mb, (.09, .09, .093), (X, 1.44, 0), "suit", W_blend_y(up, "chest", 1.37, 1.48), seg=14, rings=9)
        sleeve = [(.0, 1.46, 0, 1), (.075, 1.45, .6, .6), (.086, 1.38, 1, .05), (.084, 1.26, 1, 0), (.078, 1.18, 1, -.05),
                  (.08, 1.12, 1, .05), (.076, 1.06, 1, -.1), (.07, 1.04, .5, -.8)]
        mb.add(cloth(sleeve, 22, .01, ((.09, .03, 1.7), (.048, .011, 2.4)), joints=((1.18, .05, .9), (1.08, .03, .7)), seed=11+sx),
               xf((X, 0, 0), (0, 0, 0), (.9, 1, .9)), "suit", W_joints([up, fo], [1.18], .05), mode="cyl", uvscale=(.46, .5), uvoff=(.1*sx, .55))
        # long charcoal gauntlet to mid-forearm, flared cuff, fist
        lath(mb, [(.072, 1.1, 0, 1), (.08, 1.09, 1, .2), (.076, 1.0, 1, -.1), (.064, .93, 1, -.1), (.055, .9, 1, 0), (.05, .87, .8, -.5)],
             (X, 0, 0), "glove", W_joints([fo, ha], [.93], .03), seg=14, scale=(.93, 1, .93))
        lath(mb, [(.081, 1.1, 0, 1), (.085, 1.095, 1, 0), (.085, 1.075, 1, 0), (.081, 1.07, 0, -1)], (X, 0, 0), "leather", S(fo), seg=14, scale=(.93, 1, .93))
        ell(mb, (.054, .068, .043), (X, .835, 0), "glove", S(ha), seg=12, rings=8, q=2.8)
        for fi in range(4):
            ell(mb, (.0145, .024, .017), (X + (fi-1.5)*.025, .78, -.026), "glove", S(ha), seg=8, rings=5, q=2.6)
            ell(mb, (.0125, .036, .013), (X + (fi-1.5)*.025, .748, -.016), "glove", S(ha), seg=6, rings=4)
        ell(mb, (.017, .04, .019), (X - sx*.036, .825, -.04), "glove", S(ha), seg=8, rings=5, rot=(0, 0, sx*-28))   # thumb
        # shoulder, upper-arm and forearm patches (grey canvas) + tape wraps
        bx(mb, (.085, .016, .1), (X+sx*.03, 1.525, .0), "pad", W_blend_y(up, "chest", 1.37, 1.48), rot=(0, 0, sx*-28), q=6, mode="native")
        bx(mb, (.014, .11, .085), (X+sx*.084, 1.33, .0), "pad", S(up), q=6, mode="native")
        bx(mb, (.085, .04, .012), (X, 1.25, -.082), "tape", S(up), rot=(8, 0, sx*12), q=6)
        bx(mb, (.065, .08, .016), (X, 1.17, .08), "pad", S(fo), q=5, mode="native")
        bx(mb, (.014, .07, .06), (X+sx*.078, 1.14, -.01), "tape", S(fo), q=6)
    # ---------------- chest: olive patch (hero right), grey tag (hero left), tape, zipper
    CH = S("chest")
    bx(mb, (.1, .12, .014), (.105, 1.285, -.153), "greenpatch", CH, rot=(0, -10, 6), q=5, mode="native")
    bx(mb, (.085, .1, .014), (-.105, 1.25, -.153), "pad", CH, rot=(0, 10, -14), q=5, mode="native")
    bx(mb, (.05, .035, .012), (-.12, 1.335, -.15), "tape", CH, rot=(0, 10, 12), q=6)
    bx(mb, (.12, .028, .012), (.06, 1.18, -.15), "tape", CH, rot=(0, -6, -18), q=6)
    bx(mb, (.06, .07, .012), (.1, 1.13, -.146), "pad", CH, rot=(0, -10, 0), q=5, mode="native")
    tub(mb, [(0, 1.42, -.152), (0, 1.3, -.158), (0, 1.1, -.15)], .005, "metal", CH, sides=6)           # zipper
    # ---------------- back tank: single ribbed cylinder, copper bands, valve, leather harness
    bx(mb, (.15, .27, .03), (0, 1.3, .156), "metal", CH, q=6)                                           # back plate
    TZ, TR = .228, .064          # measured off the back photo: 24% of shoulder width, shoulder line to just above the belt
    cyl(mb, TR, TR, .22, (0, 1.315, TZ), "metal", CH, seg=20)
    ell(mb, (TR, .04, TR), (0, 1.425, TZ), "metal", CH, seg=20, rings=8)                                # dome
    ell(mb, (TR, .028, TR), (0, 1.205, TZ), "silver", CH, seg=20, rings=8)
    for y in (1.218, 1.243, 1.268, 1.293):
        cyl(mb, TR+.004, TR+.004, .011, (0, y, TZ), "rubber", CH, seg=20)                               # ribs
    for y in (1.322, 1.395):
        cyl(mb, TR+.003, TR+.003, .015, (0, y, TZ), "copper", CH, seg=20)
    cyl(mb, TR+.002, TR+.002, .042, (0, 1.358, TZ), "metal", CH, seg=20, color=(1.3, 1.28, 1.22))       # label band
    cyl(mb, .019, .019, .04, (0, 1.475, TZ), "silver", CH, seg=12)                                      # neck
    cyl(mb, .028, .028, .012, (0, 1.498, TZ), "copper", CH, seg=12)
    cyl(mb, .01, .01, .04, (.026, 1.49, TZ), "metal", CH, rot=(0, 0, 90), seg=8)                        # valve stub
    mb.add(torus(.018, .005, 12, 6), xf((.052, 1.49, TZ), (0, 0, 90)), "misc", CH, mode="native", uvrect=(0, 0, .5, .5))  # red hand-wheel
    for sx in (-1, 1):
        bx(mb, (.024, .19, .026), (sx*.074, 1.315, TZ-.02), "leather", CH, q=5)                           # tank straps
        tub(mb, [(sx*.09, 1.36, .16), (sx*.115, 1.5, .09), (sx*.12, 1.515, -.02), (sx*.11, 1.44, -.125), (sx*.115, 1.25, -.16), (sx*.13, 1.08, -.15)],
            .014, "leather", W_chain(("chest", 1.3), ("hips", 1.05)), sides=6, per=6)                   # harness
        bx(mb, (.034, .028, .014), (sx*.112, 1.36, -.158), "metal", CH, q=5)                            # buckle
    bx(mb, (.26, .03, .012), (0, 1.335, -.156), "leather", CH, q=6)                                     # sternum strap
    for sx in (-1, 1):
        tub(mb, [(sx*.03, 1.49, .235), (sx*.13, 1.535, .22), (sx*.215, 1.5, .1), (sx*.2, 1.43, -.03), (sx*.16, 1.36, -.12)], .014, "rubber",
            W_chain(("head", 1.6), ("chest", 1.45)), sides=8, pitch=.02, amp=.13, per=26)
        tub(mb, [(sx*.115, 1.5, .09), (sx*.12, 1.36, .15), (sx*.125, 1.2, .15), (sx*.13, 1.07, .15)], .013, "leather",
            W_chain(("chest", 1.3), ("hips", 1.05)), sides=6, per=6)
    bx(mb, (.3, .028, .012), (0, 1.2, .152), "leather", CH, q=6)
    # ---------------- hoses
    HW = W_chain(("head", 1.58), ("chest", 1.44))
    # thick bronze corrugated hose: hero-left filter, round the neck, to the tank valve
    tub(mb, [(-.125, 1.598, -.15), (-.2, 1.565, -.1), (-.225, 1.53, .03), (-.16, 1.515, .15), (-.06, 1.49, .215), (-.01, 1.47, .225)],
        .023, "bronze", HW, sides=10, pitch=.013, amp=.085, per=60)
    # thinner brass coil: hero-right filter over the shoulder to the tank
    tub(mb, [(.125, 1.598, -.15), (.195, 1.56, -.1), (.215, 1.53, .03), (.15, 1.51, .15), (.06, 1.49, .21), (.02, 1.47, .225)],
        .016, "brass", HW, sides=8, pitch=.01, amp=.11, per=60)
    # steel pipe with red fitting riding the right shoulder
    tub(mb, [(.14, 1.56, -.06), (.2, 1.55, .0), (.21, 1.53, .08)], .012, "silver", HW, sides=8)
    cyl(mb, .018, .018, .03, (.2, 1.552, .0), "misc", HW, rot=(90, 40, 0), seg=10, mode="native", uvrect=(0, 0, .5, .5))
    # dark hose draped like a necklace across the chest
    tub(mb, [(-.19, 1.53, -.08), (-.15, 1.45, -.165), (-.04, 1.395, -.185), (.08, 1.4, -.18), (.17, 1.46, -.13), (.2, 1.52, -.04)],
        .019, "rubber", HW, sides=8, pitch=.013, amp=.09, per=60)
    # diagonal cables from each shoulder to the belt
    DW = W_chain(("chest", 1.36), ("hips", 1.08))
    tub(mb, [(.16, 1.46, -.12), (.1, 1.33, -.168), (.02, 1.2, -.166), (-.04, 1.08, -.162)], .012, "rubber", DW, sides=8, pitch=.02, amp=.14, per=30)
    tub(mb, [(-.15, 1.45, -.12), (-.08, 1.32, -.168), (.01, 1.19, -.17), (.06, 1.08, -.162)], .009, "rubber", DW, sides=6, per=8)
    tub(mb, [(.04, 1.4, -.19), (.0, 1.3, -.172), (-.07, 1.18, -.166), (-.1, 1.08, -.16)], .007, "bronze", DW, sides=6, per=8)
    # ---------------- belt: leather, buckle, pouches and canisters all the way round
    HP = S("hips")
    lath(mb, [(.166, .99, 0, -1), (.176, .99, 1, 0), (.176, 1.065, 1, 0), (.166, 1.065, 0, 1)], (0, 0, 0), "leather", HP, scale=(1.2, 1, .9), seg=26)
    bx(mb, (.06, .06, .014), (0, 1.028, -.163), "metal", HP, q=5)
    def pouch(ang, w=.082, h=.135, d=.052, reg="leather", y=.99):
        a = np.radians(ang); px, pz = np.sin(a)*.2*1.04, -np.cos(a)*.185*.9
        bx(mb, (w, h, d), (px, y, pz), reg, HP, rot=(0, -ang, 0), q=5)
        bx(mb, (w+.006, h*.42, d+.008), (px, y+h*.3, pz), reg, HP, rot=(0, -ang, 0), q=5, color=(.8, .8, .8))   # flap
        ell(mb, (.007, .007, .005), (px + np.sin(a)*(d/2+.006), y+h*.12, pz - np.cos(a)*(d/2+.006)), "brass", HP, seg=6, rings=4)  # stud
    def belt_pt(ang, out=0.0):
        a = np.radians(ang); return np.sin(a)*(.2*1.04 + out), -np.cos(a)*(.185*.9 + out)
    for ang in (102, 130, 158, -158, -130, -102):       # utility pouches round the back
        pouch(ang)
    pouch(16, .06, .1, .045)
    # first-aid kit (his right): boxy pouch with a worn red cross
    fx, fz = belt_pt(64)
    bx(mb, (.105, .125, .06), (fx, .985, fz), "leather", HP, rot=(0, -64, 0), q=5)
    bx(mb, (.111, .05, .068), (fx, 1.03, fz), "leather", HP, rot=(0, -64, 0), q=5, color=(.8, .8, .8))
    cx, cz = belt_pt(64, .032)
    for (w, h) in ((.05, .016), (.016, .05)):
        bx(mb, (w, h, .004), (cx, .965, cz), "misc", HP, rot=(0, -64, 0), q=6, mode="native", uvrect=(0, 0, .5, .5), color=(.75, .7, .7))
    # flashlight (his right, front): black body in a belt loop, steel head, lens down
    lx, lz = belt_pt(38, .012)
    cyl(mb, .019, .019, .15, (lx, .985, lz), "rubber", HP, seg=12)
    for y in (1.0, .96):
        cyl(mb, .021, .021, .012, (lx, y, lz), "metal", HP, seg=12)                 # knurled grip rings
    cyl(mb, .019, .028, .03, (lx, .9, lz), "metal", HP, seg=14)                   # flared head
    cyl(mb, .029, .029, .014, (lx, .88, lz), "silver", HP, seg=14)
    cyl(mb, .024, .024, .004, (lx, .872, lz), "tape", HP, seg=12)                  # lens
    cyl(mb, .012, .012, .012, (lx, 1.066, lz), "misc", HP, seg=8, mode="native", uvrect=(0, 0, .5, .5))   # red tail switch
    bx(mb, (.05, .05, .05), (lx, 1.0, lz), "leather", HP, rot=(0, -38, 0), q=5)     # holster loop
    # ammo (his left): three magazine pouches with the mags showing
    for ang in (-24, -46, -68):
        mx, mz = belt_pt(ang)
        bx(mb, (.056, .15, .04), (mx, .975, mz), "leather", HP, rot=(0, -ang, 0), q=5)
        bx(mb, (.06, .05, .046), (mx, 1.03, mz), "leather", HP, rot=(0, -ang, 0), q=5, color=(.8, .8, .8))
        bx(mb, (.042, .03, .026), (mx, 1.062, mz), "metal", HP, rot=(0, -ang, 0), q=5)     # magazine base
        ex, ez = belt_pt(ang, .022)
        ell(mb, (.006, .006, .004), (ex, 1.012, ez), "silver", HP, seg=6, rings=4)         # snap
    pouch(-88, .06, .1, .045)
    # hanging cable loops (hero-left hip and front), as on the reference
    tub(mb, [(-.17, 1.0, -.14), (-.24, .9, -.12), (-.235, .76, -.1), (-.17, .72, -.11), (-.13, .82, -.13), (-.12, .98, -.15)], .009, "rubber", HP, sides=6, per=8)
    tub(mb, [(-.08, 1.0, -.165), (-.1, .88, -.16), (-.05, .8, -.155), (.0, .86, -.16), (.02, .99, -.165)], .007, "rubber", HP, sides=6, per=8)
    tub(mb, [(.15, 1.0, -.15), (.23, .93, -.13), (.25, .86, -.12)], .007, "misc", W_aux("hips", "gun"), sides=6, per=8, mode="native", uvrect=(0, 0, .5, .5))
    # ---------------- legs (baggy, gathered into the boots) + calf boots
    for sx, s in ((-1, "l"), (1, "r")):
        th, sh, ft = "thigh_"+s, "shin_"+s, "foot_"+s
        X = sx*.125
        leg = [(.0, .97, 0, 1), (.1, .96, .5, .7), (.116, .87, 1, .1), (.113, .72, 1, 0), (.107, .58, 1, -.05), (.105, .5, 1, 0),
               (.107, .45, 1, .05), (.11, .415, 1, 0), (.1, .385, .6, -.7), (.08, .37, 0, -1)]
        LW = W_joints(["hips", th, sh, ft], [.93, .5, .12], .055)
        mb.add(cloth(leg, 26, .011, ((.13, .036, 1.6), (.065, .014, 2.3), (.034, .012, .25)), joints=((.5, .06, .5), (.43, .035, 1.2), (.9, .05, .3)), seed=21+sx),
               xf((X, 0, 0), (0, 0, 0), (.84, 1, .9)), "suit", LW, mode="cyl", uvscale=(.58, .66), uvoff=(.2+.3*sx, .1))
        # grimy knee patch + thigh patches
        bx(mb, (.08, .1, .014), (X+sx*.035, .76, -.1), "pad", S(th), rot=(0, 18*sx, 0), q=5, mode="native", color=(.7, .68, .64))
        bx(mb, (.014, .09, .07), (X+sx*.108, .7, .0), "tape", S(th), q=6) if sx < 0 else None
        # boot: wrinkled calf shaft, straps, foot, toe cap, lugged sole
        BW = W_joints([sh, ft], [.13], .05)
        shaft = [(.09, .41, 0, 1), (.097, .4, 1, .2), (.092, .34, 1, -.05), (.095, .28, 1, .1), (.088, .2, 1, -.1), (.083, .12, 1, 0), (.08, .09, 0, -1)]
        mb.add(cloth(shaft, 20, .012, ((.07, .012, 1.0), (.04, .006, 1.6)), joints=((.16, .04, 1.2),), seed=31+sx), xf((X, 0, 0), (0, 0, 0), (.88, 1, .96)), "boot", BW, mode="cyl", uvscale=(.52, .32))
        lath(mb, [(.097, .418, 0, 1), (.102, .414, 1, .5), (.102, .394, 1, -.3), (.096, .39, 0, -1)], (X, 0, 0), "rubber", BW, seg=16, scale=(.88, 1, .96))
        for y in (.3, .22):
            lath(mb, [(.094, y+.012, 0, 1), (.099, y+.01, 1, 0), (.099, y-.01, 1, 0), (.094, y-.012, 0, -1)], (X, 0, 0), "leather", BW, seg=16, scale=(.88, 1, .96), color=(.7, .7, .7))
            bx(mb, (.028, .024, .012), (X+sx*.044, y, -.078), "metal", BW, q=5)
        ell(mb, (.066, .054, .135), (X, .064, -.04), "boot", S(ft), seg=16, rings=10, q=2.6)
        ell(mb, (.064, .045, .062), (X, .06, -.142), "boot", S(ft), seg=14, rings=8, q=2.4, color=(1.6, 1.5, 1.35))    # muddy toe cap
        bx(mb, (.138, .03, .29), (X, .015, -.05), "rubber", S(ft), q=3.4)
        bx(mb, (.124, .03, .07), (X, .028, .07), "rubber", S(ft), q=3)
    # ---------------- gun (rigid on the gun bone)
    build_gun(mb, W_single("gun"), off=(.26, 1.0, -.28))
    build_acid_sprayer(mb, W_single("gun2"), off=REST["gun2"])
    return mb

# ---------------------------------------------------------------- first-person weapon + hands
def build_fps(gun_fn=None, two_hand=True, sleeve="suit", sleeve_col=None, glove="glove", glove_col=None,
              left=(-.002, -.085, -.255), extra=None):
    """First-person viewmodel: a weapon in gun-local space + gloved hands and sleeves."""
    mb = MeshBuilder(False)
    G = None
    (gun_fn or build_gun)(mb, G, off=(0, 0, 0))
    gk = dict(color=glove_col) if glove_col else {}
    sk = dict(color=sleeve_col) if sleeve_col else {}
    # right fist on the grip
    ell(mb, (.05, .06, .055), (.0, -.07, .028), glove, G, seg=12, rings=8, q=2.8, **gk)
    for fi in range(4):
        ell(mb, (.012, .02, .02), (.0, -.038 - fi*.017, -.027), glove, G, seg=6, rings=4, **gk)
    cyl(mb, .088, .082, .13, (.0, -.1, .125), glove, G, rot=(-70, 0, 0), seg=12, **gk)
    cyl(mb, .064, .06, .55, (.04, -.255, .42), sleeve, G, rot=(-62, 8, 0), seg=14, **sk)
    if two_hand:
        lx, ly, lz = left
        ell(mb, (.052, .06, .062), (lx, ly, lz), glove, G, seg=12, rings=8, q=2.8, **gk)
        cyl(mb, .085, .08, .14, (lx - .058, ly - .025, lz + .105), glove, G, rot=(-70, -12, 0), seg=12, **gk)
        cyl(mb, .064, .06, .55, (lx - .168, ly - .15, lz + .375), sleeve, G, rot=(-62, -22, 0), seg=14, **sk)
    if extra:
        extra(mb)
    return mb

# ---------------------------------------------------------------- secondary weapons (gun-local, grip at origin, barrel -Z)
def build_acid_sprayer(mb, W, off=(0, 0, 0)):
    """Engineer's experimental acid sprayer: glowing acid reservoir slung under a short body,
    pressure pump, a long wand with a flared nozzle. Fires a short-range corrosive stream."""
    ox, oy, oz = off
    def p(x, y, z): return (x+ox, y+oy, z+oz)
    Z = (90, 0, 0)
    GLOW = dict(mode="native", uvrect=(.55, .05, .4, .4))
    cyl(mb, .034, .034, .3, p(0, .04, -.06), "metal", W, rot=Z, seg=14)                        # body
    cyl(mb, .04, .04, .03, p(0, .04, .09), "copper", W, rot=Z, seg=14)
    cyl(mb, .045, .045, .2, p(0, -.06, -.17), "misc", W, rot=Z, seg=14, **GLOW)                 # acid reservoir (glows)
    for z in (-.08, -.26):
        cyl(mb, .05, .05, .02, p(0, -.06, z), "copper", W, rot=Z, seg=14)                       # reservoir clamps
    bx(mb, (.012, .1, .03), p(0, -.01, -.17), "metal", W, q=5)                                    # hanger
    cyl(mb, .012, .012, .38, p(0, .045, -.38), "silver", W, rot=Z, seg=10)                       # wand
    cyl(mb, .016, .03, .06, p(0, .045, -.6), "copper", W, rot=Z, seg=12)                         # flared nozzle
    cyl(mb, .024, .024, .012, p(0, .045, -.635), "metal", W, rot=Z, seg=12)
    cyl(mb, .02, .02, .05, p(0, .045, -.2), "rubber", W, rot=Z, seg=10)                          # wand grip collar
    bx(mb, (.038, .1, .042), p(0, -.07, -.25 + .01), "rubber", W, q=5)                           # foregrip
    bx(mb, (.04, .125, .05), p(0, -.075, .025), "rubber", W, rot=(-14, 0, 0), q=5)                # pistol grip
    tub(mb, [p(0, -.03, .0), p(0, -.07, -.02), p(0, -.065, -.055), p(0, -.03, -.06)], .005, "metal", W, sides=6, per=5)
    cyl(mb, .022, .022, .07, p(.04, .09, .02), "brass", W, seg=10)                               # pump cylinder
    cyl(mb, .009, .009, .05, p(.04, .14, .02), "metal", W, seg=8)
    cyl(mb, .02, .02, .01, p(-.04, .075, .05), "silver", W, rot=(0, 0, 90), seg=12)              # gauge
    tub(mb, [p(0, -.06, -.27), p(-.06, -.03, -.32), p(-.04, .03, -.36), p(0, .045, -.33)], .008, "bronze", W, sides=6, per=8)
    tub(mb, [p(0, -.02, .1), p(.08, -.06, .12), p(.08, -.08, -.08), p(.03, -.08, -.12)], .007, "rubber", W, sides=6, per=8)

def build_rifle(mb, W, off=(0, 0, 0)):
    """Veteran's battle rifle: steel receiver, long fluted barrel with a brake, box magazine,
    low scope, wooden furniture worn to bare metal."""
    ox, oy, oz = off
    def p(x, y, z): return (x+ox, y+oy, z+oz)
    Z = (90, 0, 0)
    WOOD = (1.6, 1.15, .8)
    bx(mb, (.05, .085, .3), p(0, .03, -.06), "metal", W, q=6, color=(1.3, 1.3, 1.25))
    cyl(mb, .016, .016, .44, p(0, .045, -.42), "metal", W, rot=Z, seg=12)
    cyl(mb, .024, .024, .06, p(0, .045, -.66), "metal", W, rot=Z, seg=12)                       # muzzle brake
    for k in range(3):
        bx(mb, (.052, .008, .012), p(0, .045, -.65 + k*.015), "rubber", W, q=4)
    bx(mb, (.046, .055, .26), p(0, .01, -.3), "leather", W, q=5, color=WOOD)                     # wooden handguard
    bx(mb, (.032, .12, .055), p(0, -.075, -.08), "metal", W, rot=(8, 0, 0), q=5)                # box magazine
    bx(mb, (.04, .125, .05), p(0, -.075, .025), "rubber", W, rot=(-14, 0, 0), q=5)               # grip
    tub(mb, [p(0, -.03, .0), p(0, -.07, -.02), p(0, -.065, -.055), p(0, -.03, -.06)], .005, "metal", W, sides=6, per=5)
    tub(mb, [p(0, -.02, .08), p(0, -.05, .18), p(0, -.03, .33)], .028, "leather", W, sides=8, per=6, color=WOOD)
    bx(mb, (.044, .11, .2), p(0, -.025, .26), "leather", W, rot=(-6, 0, 0), q=5, color=WOOD)
    bx(mb, (.048, .12, .025), p(0, -.03, .37), "rubber", W, rot=(-6, 0, 0), q=5)
    cyl(mb, .019, .019, .2, p(0, .11, -.05), "metal", W, rot=Z, seg=12)                          # scope
    cyl(mb, .026, .022, .05, p(0, .11, -.16), "metal", W, rot=Z, seg=12)
    cyl(mb, .025, .022, .04, p(0, .11, .06), "metal", W, rot=Z, seg=12)
    cyl(mb, .02, .02, .004, p(0, .11, -.187), "misc", W, rot=Z, seg=10, mode="native", uvrect=(.05, .55, .4, .4))   # lens glint
    for z in (-.1, .0):
        bx(mb, (.03, .04, .016), p(0, .08, z), "metal", W, q=5)                                  # scope rings
    tub(mb, [p(.03, .0, .3), p(.05, -.12, .1), p(.04, -.08, -.3), p(.026, -.0, -.42)], .008, "webbing", W, sides=6, per=8)   # sling

# ---------------------------------------------------------------- GLB writer
def write_glb(path, mb, skinned, name, textures=True):
    want_tex = textures
    P, N, UV, J, Wt, C = mb.arrays()
    # Weld identical vertices (positions, normals, UVs, weights and colours all equal):
    # far smaller files and better vertex-cache use on phones.
    key = np.concatenate([np.round(P, 5), np.round(N, 3), np.round(UV, 6), J.astype(float), np.round(Wt, 4), np.round(C, 3)], 1)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.reshape(-1)
    P, N, UV, J, Wt, C = P[first], N[first], UV[first], J[first], Wt[first], C[first]
    tri_idx = inv.astype(np.uint32)
    if want_tex:
        alb, mr, em, nrm = TX.build_atlas(LAYOUT)
        if ATLAS_OUT != TX.ATLAS:
            alb, mr, em, nrm = [im.resize((ATLAS_OUT, ATLAS_OUT), Image.LANCZOS) for im in (alb, mr, em, nrm)]
    if os.environ.get("HERO_ATLAS_PREVIEW"):
        alb.save("/tmp/hero_atlas.png")
    bin_chunks = []; views = []; accessors = []
    def add_view(data, target=None):
        pad = (-sum(len(b) for b in bin_chunks)) % 4
        if pad: bin_chunks.append(b"\0"*pad)
        off = sum(len(b) for b in bin_chunks)
        bin_chunks.append(data)
        v = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
        if target: v["target"] = target
        views.append(v); return len(views)-1
    def add_acc(arr, ctype, typ, target=34962, minmax=False):
        data = arr.tobytes(); vi = add_view(data, target)
        a = {"bufferView": vi, "componentType": ctype, "count": int(len(arr)), "type": typ}
        if minmax:
            a["min"] = arr.min(0).tolist(); a["max"] = arr.max(0).tolist()
        accessors.append(a); return len(accessors)-1
    attrs = {}
    attrs["POSITION"] = add_acc(P.astype(np.float32), 5126, "VEC3", minmax=True)
    attrs["NORMAL"] = add_acc(N.astype(np.float32), 5126, "VEC3")
    attrs["TEXCOORD_0"] = add_acc(UV.astype(np.float32), 5126, "VEC2")
    attrs["COLOR_0"] = add_acc(C.astype(np.float32), 5126, "VEC4")
    if skinned:
        attrs["JOINTS_0"] = add_acc(J.astype(np.uint16), 5123, "VEC4")
        attrs["WEIGHTS_0"] = add_acc(Wt.astype(np.float32), 5126, "VEC4")
    ia = add_acc(tri_idx, 5125, "SCALAR", target=34963)
    images = []; textures = []
    def add_img(im, jpeg=True):
        # JPEG (q94) keeps each model under GitHub's 25 MB web-upload limit
        b = io.BytesIO()
        if jpeg:
            im.convert("RGB").save(b, "JPEG", quality=94, subsampling=0, optimize=True)
        else:
            im.save(b, "PNG", optimize=True)
        vi = add_view(b.getvalue()); images.append({"bufferView": vi, "mimeType": "image/jpeg" if jpeg else "image/png"})
        textures.append({"source": len(images)-1}); return len(textures)-1
    t_alb = t_mr = t_em = 0
    if want_tex:
        t_alb, t_mr, t_em = add_img(alb), add_img(mr), add_img(em); t_n = add_img(nrm)
    material = {"name": "HeroAtlas", "pbrMetallicRoughness": {"baseColorTexture": {"index": t_alb}, "metallicFactor": 1.0, "roughnessFactor": 1.0,
                "metallicRoughnessTexture": {"index": t_mr}}, "emissiveTexture": {"index": t_em}, "emissiveFactor": EMISSIVE_FACTOR,
                "normalTexture": {"index": t_n if want_tex else 0, "scale": 1.0}}
    if not want_tex:
        material = {"name": "HeroAtlas", "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 0.8}}
    nodes = []; gltf = {"asset": {"version": "2.0", "generator": "gen_hero.py"}}
    skins = []
    if skinned:
        # node 0 = scene root; bones follow, then mesh node
        nodes.append({"name": name, "children": []})
        for b in BONES:
            nodes.append({"name": b})
        for b in BONES:
            pos = np.array(REST[b]); par = PARENT.get(b)
            ppos = np.array(REST[par]) if par else np.zeros(3)
            nodes[1+BI[b]]["translation"] = (pos-ppos).tolist()
            if par: nodes[1+BI[par]].setdefault("children", []).append(1+BI[b])
        nodes[0]["children"] = [1+BI["root"]]
        ibm = np.zeros((len(BONES), 4, 4), np.float32)
        for b in BONES:
            m = np.eye(4); m[:3, 3] = -np.array(REST[b]); ibm[BI[b]] = m.T   # column-major
        ibm_acc = add_acc(ibm.reshape(-1, 16), 5126, "MAT4", target=None)
        skins.append({"inverseBindMatrices": ibm_acc, "joints": [1+BI[b] for b in BONES], "skeleton": 1+BI["root"]})
        nodes.append({"name": "HeroMesh", "mesh": 0, "skin": 0})
        nodes[0]["children"].append(len(nodes)-1)
    else:
        nodes.append({"name": name, "mesh": 0})
    gltf.update({"scene": 0, "scenes": [{"nodes": [0]}], "nodes": nodes,
                 "meshes": [{"name": name+"Mesh", "primitives": [{"attributes": attrs, "indices": ia, "material": 0}]}],
                 "materials": [material], **({"textures": textures, "images": images} if want_tex else {}), "accessors": accessors, "bufferViews": views})
    if skins: gltf["skins"] = skins
    bindata = b"".join(bin_chunks)
    bindata += b"\0"*((-len(bindata)) % 4)
    gltf["buffers"] = [{"byteLength": len(bindata)}]
    js = json.dumps(gltf).encode(); js += b" "*((-len(js)) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12+8+len(js)+8+len(bindata)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A)); f.write(js)
        f.write(struct.pack("<II", len(bindata), 0x004E4942)); f.write(bindata)
    print(path, "tris:", len(tri_idx)//3, "verts:", len(P), "size KB:", os.path.getsize(path)//1024)
    # also store the albedo atlas (for inspection / docs)
    if textures and name == "Hero" and not LITE: alb.resize((1024, 1024)).save(os.path.join(os.path.dirname(__file__), "hero_atlas_preview.png"))

if __name__ == "__main__":
    hero = build_hero()
    write_glb(os.path.join(OUT, "hero%s.glb" % SUFFIX), hero, True, "Hero")
    if not LITE:
        write_glb(os.path.join(OUT, "hero_fps.glb"), build_fps(), False, "HeroFps", textures=False)
        write_glb(os.path.join(OUT, "hero_fps2.glb"), build_fps(build_acid_sprayer, two_hand=True), False, "HeroFps2", textures=False)
