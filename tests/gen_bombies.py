"""Builds the Bombies: assets/bombies/<type>.glb for shambler, runner, tank, spitter, screamer and boss
(the Brute). One skinned mesh + one material each, on the squad's 18-bone skeleton with two bones
repurposed: "gun" is the JAW (child of head) and "gun2" holds the mutation SPIKES (child of chest,
collapsed until the Bombie mutates). The emission map holds the veins; it is dark until mutation.
Run:  python3 tests/gen_bombies.py   (HERO_Q=0.6 for phone versions)
"""
import os, sys
BOMBIE_LITE = os.environ.get("BOMBIE_LITE") == "1"
os.environ["HERO_Q"] = "0.32" if BOMBIE_LITE else "0.6"     # a crowd of these is on screen at once
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
sys.path.insert(0, os.path.dirname(__file__))
import gen_hero as GH
from gen_hero import *
import gen_hero_tex as TX

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "bombies")
os.makedirs(OUT, exist_ok=True)

# jaw + spike bones
GH.PARENT["gun"] = "head"
GH.REST["gun"] = (0, 1.6, -.04)
GH.PARENT["gun2"] = "chest"
GH.REST["gun2"] = (0, 1.36, .1)
for _s, _x in (("l", -.225), ("r", .225)):
    GH.REST["up_" + _s] = (_x, 1.44, 0)
    GH.REST["fore_" + _s] = (_x, 1.13, 0)
    GH.REST["hand_" + _s] = (_x, .8, 0)
GH.EMISSIVE_FACTOR = [1.0, 1.0, 1.0]
GH.LITE = BOMBIE_LITE
GH.SUFFIX = "_lite" if BOMBIE_LITE else ""
GH.ATLAS_OUT = 512 if BOMBIE_LITE else 1024

# ---------------------------------------------------------------- textures
_vein_mask = {}

def tex_hide(T):
    """Wet, mottled charcoal-brown hide: wrinkles, sores, dark veins under the skin."""
    low = TX.fnoise(T, 2.1, 401); hi = TX.fnoise(T, 0.6, 402)
    img = np.ones((T, T, 3))*np.array([64, 52, 44], float)*(0.65 + 0.6*low)[..., None]
    img *= (0.9 + 0.2*hi)[..., None]
    img = TX.mix(img, (96, 62, 48), TX.smooth(0.6, 0.76, TX.fnoise(T, 2.0, 403))*0.55)       # bruised patches
    img = TX.mix(img, (30, 24, 20), TX.smooth(0.6, 0.72, TX.fnoise(T, 1.8, 404))*0.7)        # rot
    img = TX.mix(img, (112, 28, 22), TX.smooth(0.68, 0.74, TX.fnoise(T, 1.6, 405))*0.8)      # open sores
    wr = np.abs(TX.fnoise(T, 1.5, 406, aniso=(1, 3)) - 0.5)
    wr2 = np.abs(TX.fnoise(T, 1.2, 407) - 0.5)
    img *= (1 - 0.35*TX.smooth(0.03, 0.0, wr) - 0.2*TX.smooth(0.02, 0.0, wr2))[..., None]
    v = np.abs(TX.fnoise(T, 1.75, 408) - 0.5); v2 = np.abs(TX.fnoise(T, 1.4, 409) - 0.5)
    veins = np.clip(TX.smooth(0.012, 0.0, v) + 0.7*TX.smooth(0.009, 0.0, v2), 0, 1)
    _vein_mask["hide"] = veins
    img = TX.mix(img, (40, 22, 26), veins*0.7)
    TX.HEIGHT["suit"] = np.clip(TX.smooth(0.0, 0.05, wr)*0.6 + TX.smooth(0.0, 0.04, wr2)*0.3 + veins*0.3, 0, 1)
    return TX.finish(TX.specks(img, int(T*0.4), 410, (150, 120, 90), 1.2, 0.35))

def emit_hide(a):
    m = _vein_mask.get("hide")
    if m is None:
        return a*0
    h, w = a.shape[:2]
    out = np.zeros_like(a)
    T = m.shape[0]
    # paste the vein mask the same way the albedo tile was pasted (wrapped gutter)
    g = (h - T)//2
    mm = np.pad(m, ((g, g), (g, g)), mode="wrap")[:h, :w]
    out[..., 0] = mm*255; out[..., 1] = mm*70; out[..., 2] = mm*20
    return out

def tex_pale(T):
    """Grey-white drowned skin (sewer board): blotchy, blue-grey veins, bruising, grime in the creases."""
    low = TX.fnoise(T, 2.0, 461); hi = TX.fnoise(T, 0.6, 462)
    img = np.ones((T, T, 3))*np.array([78, 74, 66], float)*(0.7 + 0.45*low)[..., None]
    img *= (0.92 + 0.16*hi)[..., None]
    img = TX.mix(img, (110, 118, 120), TX.smooth(0.55, 0.75, TX.fnoise(T, 2.2, 463))*0.6)    # blue-grey mottling
    img = TX.mix(img, (96, 60, 58), TX.smooth(0.64, 0.76, TX.fnoise(T, 1.9, 464))*0.55)      # bruises
    img = TX.mix(img, (46, 44, 34), TX.smooth(0.5, 0.72, TX.fnoise(T, 1.6, 465))*0.75)       # sewer grime
    img = TX.mix(img, (60, 66, 44), TX.smooth(0.6, 0.8, TX.fnoise(T, 2.4, 471))*0.45)        # algae stain
    img = TX.mix(img, (120, 34, 28), TX.smooth(0.7, 0.75, TX.fnoise(T, 1.5, 466))*0.8)       # wounds
    wr = np.abs(TX.fnoise(T, 1.4, 467, aniso=(1, 3)) - 0.5)
    img *= (1 - 0.3*TX.smooth(0.03, 0.0, wr))[..., None]
    v = np.abs(TX.fnoise(T, 1.7, 468) - 0.5); v2 = np.abs(TX.fnoise(T, 1.35, 469) - 0.5)
    veins = np.clip(TX.smooth(0.01, 0.0, v) + 0.7*TX.smooth(0.008, 0.0, v2), 0, 1)
    _vein_mask["pale"] = veins
    img = TX.mix(img, (70, 78, 96), veins*0.6)
    TX.HEIGHT["pad"] = np.clip(TX.smooth(0.0, 0.05, wr)*0.6 + veins*0.35, 0, 1)
    return TX.finish(TX.specks(img, int(T*0.3), 470, (60, 50, 40), 1.2, 0.3))

def emit_pale(a):
    m = _vein_mask.get("pale")
    if m is None:
        return a*0
    h, w = a.shape[:2]
    out = np.zeros_like(a)
    g = (h - m.shape[0])//2
    mm = np.pad(m, ((g, g), (g, g)), mode="wrap")[:h, :w]
    out[..., 0] = mm*255; out[..., 1] = mm*70; out[..., 2] = mm*20
    return out

def tex_rag(T):
    img = TX._worn(T, (46, 42, 36), 421, (88, 80, 66), (16, 14, 12), 0.4, 0.2, "boot", (1, 3))
    return TX.finish(TX.mix(img, (70, 30, 24), TX.smooth(0.64, 0.76, TX.fnoise(T, 2.0, 422))*0.6))   # old blood

def tex_flesh(T):
    low = TX.fnoise(T, 1.9, 431)
    img = np.ones((T, T, 3))*np.array([120, 30, 26], float)*(0.6 + 0.7*low)[..., None]
    st = np.abs(TX.fnoise(T, 1.5, 432, aniso=(1, 4)) - 0.5)      # muscle striations
    img *= (1 - 0.35*TX.smooth(0.04, 0.0, st))[..., None]
    img = TX.mix(img, (190, 150, 120), TX.smooth(0.7, 0.8, TX.fnoise(T, 2.2, 433))*0.5)       # fat / sinew
    TX.HEIGHT["glove"] = np.clip(TX.smooth(0.0, 0.06, st), 0, 1)
    return TX.finish(img)

def tex_bone(T):
    img = TX._worn(T, (176, 160, 128), 441, (220, 208, 180), (96, 76, 50), 0.3, 0.2, "metal")
    return TX.finish(TX.mix(img, (90, 40, 30), TX.smooth(0.66, 0.78, TX.fnoise(T, 2.0, 442))*0.5))

def tex_mouth(T):
    return TX._worn(T, (40, 12, 12), 451, (90, 30, 28), (10, 4, 4), 0.2, 0.05, "rubber")

L = GH.LAYOUT
L["suit"].update(fn=tex_hide, rough=.32, metal=0.05, meters=.55, bump=1.4)
L["boot"].update(fn=tex_rag, rough=.9)
L["glove"].update(fn=tex_flesh, rough=.35)
L["metal"].update(fn=tex_bone, rough=.6, metal=0.0)
L["rubber"].update(fn=tex_mouth, rough=.3)
TX.EMIT_HOOKS["suit"] = emit_hide
L["pad"].update(fn=tex_pale, rough=.62, metal=0.0, meters=.55, bump=1.3)
TX.EMIT_HOOKS["pad"] = emit_pale
TX.VISOR_EMIT = lambda a: a*0.0

S = W_single
HIDE = "suit"; RAG = "boot"; FLESH = "glove"; BONE = "metal"; MOUTH = "rubber"; TEETH = "silver"

# ---------------------------------------------------------------- body parts
def limb(mb, prof, x, bones, ys, seed, scale=(1, 1, 1), region=None, folds=.006, color=None):
    kw = dict(color=color) if color else {}
    region = region or HIDE
    mb.add(cloth(prof, 14, .016, ((.07, folds, 1.4), (.04, folds*.5, 2.0)), seed=seed),
           xf((x, 0, 0), (0, 0, 0), scale), region, W_joints(bones, ys, .05), mode="cyl", uvscale=(.4, .6), uvoff=(seed*.13, seed*.07), **kw)

def head(mb, P, skin=None):
    """Skull, sunken sockets, ragged ears, upper teeth; jaw on the jaw bone ("gun")."""
    HD = S("head"); J = S("gun")
    hs = P.get("head_scale", (1, 1, 1))
    kw = dict(color=skin) if skin else {}
    hx, hy, hz = hs
    ell(mb, (.1*hx, .118*hy, .118*hz), (0, 1.69*1 + (hy-1)*.06, .01), HIDE, HD, seg=16, rings=11, q=2.1, **kw)
    ell(mb, (.095*hx, .03, .05), (0, 1.73, -.085*hz), BONE if P.get("bone_brow") else HIDE, HD, seg=12, rings=6, **kw)   # brow ridge
    for sx in (-1, 1):
        ell(mb, (.03, .022, .02), (sx*.04*hx, 1.7, -.1*hz), MOUTH, HD, seg=10, rings=6)                 # sunken socket
        ell(mb, (.012, .03, .022), (sx*.1*hx, 1.68, .0), HIDE, HD, seg=6, rings=4, rot=(0, 0, sx*20), **kw)   # torn ear
    ell(mb, (.02, .026, .018), (0, 1.655, -.112*hz), HIDE, HD, seg=8, rings=5, **kw)                    # collapsed nose
    # upper jaw + teeth
    ell(mb, (.07*hx, .03, .06), (0, 1.615, -.07*hz), MOUTH, HD, seg=12, rings=6)
    for k in range(7):
        x = (k-3)*.016*hx
        bx(mb, (.009, .022, .008), (x, 1.6, -.112*hz + abs(k-3)*.006), TEETH, HD, q=4, color=(.75, .7, .55))
    # lower jaw on the jaw bone
    ell(mb, (.068*hx, .03, .07), (0, 1.565, -.065*hz), HIDE, J, seg=12, rings=6, **kw)
    ell(mb, (.055*hx, .02, .055), (0, 1.585, -.07*hz), MOUTH, J, seg=10, rings=5)
    for k in range(6):
        x = (k-2.5)*.016*hx
        bx(mb, (.009, .02, .008), (x, 1.592, -.11*hz + abs(k-2.5)*.006), TEETH, J, q=4, color=(.75, .7, .55))

def claws(mb, X, sx, ha, long=1.0, skin=None):
    """Big hand, long bony fingers hooked forward, black claws (key art)."""
    kw = dict(color=skin) if skin else {}
    H = S(ha)
    ell(mb, (.05, .06, .036), (X, .76, 0), HIDE, H, seg=10, rings=6, q=2.6, **kw)          # palm
    for fi in range(4):
        f = fi - 1.5
        x = X + f*.021
        L1 = .06*long*(1 - abs(f)*.08); L2 = .05*long*(1 - abs(f)*.1)
        y0 = .7
        # fingers fan out and curl forward at the knuckles, each a little different
        spread = f*.022*long
        tip = (x + spread*1.4, y0 - L1 - L2*.75, -.055 - .01*(fi % 2))
        tub(mb, [(x, y0 + .01, -.005), (x + spread*.7, y0 - L1, -.022), tip], .013, HIDE, H, sides=6, per=3, **kw)
        ell(mb, (.016, .014, .016), (x + spread*.7, y0 - L1, -.022), HIDE, H, seg=6, rings=4, **kw)       # knuckle
        # hooked claw: a tapering curve out of the fingertip
        tub(mb, [tip, (x, tip[1] - .02*long, tip[2] - .02), (x, tip[1] - .03*long, tip[2] - .045*long)], .007, BONE, H, sides=5, per=3, color=(.22, .19, .16))
    tub(mb, [(X - sx*.04, .76, -.02), (X - sx*.06, .71, -.04), (X - sx*.06, .66, -.06)], .011, HIDE, H, sides=6, per=3, **kw)   # thumb

def spikes(mb, n=5, big=1.0):
    SP = S("gun2")
    for i in range(n):
        x = (i % 2)*.07 - .035
        y = 1.42 - i*.075
        cyl(mb, .0, .03*big, .2*big - i*.015, (x, y + .06, .13 + i*.012), BONE, SP, rot=(-58, 0, (i % 2)*30 - 15), seg=6)

def shreds(mb, P, w):
    """Torn cloth strips hanging off the shoulders, back and waist: the ragged silhouette of the key art."""
    rng = np.random.default_rng(P["seed"] + 77)
    n = P.get("shreds", 14)
    for k in range(n):
        a = rng.uniform(-1.9, 1.9) + (np.pi if k % 3 == 0 else 0)
        high = k % 2 == 0
        top = rng.uniform(1.32, 1.45) if high else rng.uniform(.98, 1.04)
        ln = rng.uniform(.16, .36)
        r = (.205 if high else .2)*w
        x0 = np.sin(a)*r*1.27; z0 = -np.cos(a)*r*.97
        wd = rng.uniform(.04, .09)
        bone = S("chest") if high else S("hips")
        # two flat panels: the upper one follows the body, the lower one hangs and flares
        yaw = -np.degrees(a)
        bx(mb, (wd, ln*.55, .006), (x0, top - ln*.27, z0), RAG, bone, rot=(rng.uniform(-8, 8), yaw, rng.uniform(-10, 10)), q=4)
        bx(mb, (wd*rng.uniform(.5, .9), ln*.5, .005), (x0*1.06, top - ln*.78, z0*1.08), RAG, bone,
           rot=(rng.uniform(-15, 5), yaw + rng.uniform(-12, 12), rng.uniform(-18, 18)), q=4)

def body(mb, P):
    global HIDE
    HIDE = "pad" if P.get("pale") else "suit"
    sk = P.get("skin")
    kw = dict(color=sk) if sk else {}
    w = P.get("girth", 1.0); belly = P.get("belly", 1.0)
    torso = [(.0, .88, 0, -1), (.13*w, .89, .3, -.9), (.16*w*belly, .97, 1, -.2), (.17*w*belly, 1.07, 1, 0), (.16*w, 1.16, 1, 0),
             (.17*w, 1.27, 1, .1), (.18*w, 1.37, .9, .3), (.15*w, 1.45, .6, .7), (.08, 1.52, .3, .95), (.0, 1.54, 0, 1)]
    mb.add(cloth(torso, 18, .014, ((.08, .009, 1.3), (.04, .004, 2.0)), joints=((1.1, .05, 1.2),), seed=P["seed"]),
           xf((0, 0, 0), (0, 0, 0), (1.25, 1, .9)), HIDE, W_chain(("chest", 1.32), ("hips", 1.0)), mode="cyl", uvscale=(1.2, .8), **kw)
    cyl(mb, .05*w, .058*w, .1, (0, 1.565, .0), HIDE, S("head"), seg=10, **kw)                     # neck
    if P.get("ribs"):
        for k in range(5):                                                                        # exposed ribs, flayed side
            tub(mb, [(-.02, 1.33 - k*.045, -.15), (-.11, 1.32 - k*.045, -.12), (-.17, 1.3 - k*.045, -.04)], .009, BONE, S("chest"), sides=5, per=4)
        ell(mb, (.08, .1, .02), (-.1, 1.24, -.13), FLESH, S("chest"), seg=10, rings=6)
    if P.get("rags", True):
        rag = [(.0, 1.0, 0, -1), (.17*w*belly, 1.0, .3, -.9), (.175*w*belly, 1.08, 1, 0), (.168*w, 1.18, 1, 0), (.178*w, 1.3, 1, .1),
               (.186*w, 1.38, .9, .3), (.0, 1.39, 0, 1)]
        mb.add(cloth(rag, 18, .014, ((.09, .012, 1.6), (.05, .006, 2.2)), seed=P["seed"]+1),
               xf((0, 0, .004), (0, 0, 0), (1.27, 1, .93)), RAG, W_chain(("chest", 1.3), ("hips", 1.02)), mode="cyl", uvscale=(1.1, .8))
        for k in range(6):                                                                        # tattered hem strips
            a = k/6*2*np.pi + .3
            bx(mb, (.05, .1, .01), (np.sin(a)*.2*w*belly, .95, -np.cos(a)*.16*w*belly), RAG, S("hips"), rot=(0, -np.degrees(a), (k % 3 - 1)*12), q=4)
    # the hunch: trapezius hump behind the neck, the neck thrust forward
    hump = P.get("hump", 1.0)
    ell(mb, (.15*w*hump, .1*hump, .11*hump), (0, 1.47, .06), HIDE, W_blend_y("head", "chest", 1.52, 1.44), seg=14, rings=8, **kw)
    for sx in (-1, 1):
        ell(mb, (.1*w, .07, .09), (sx*.13*w, 1.46, .02), HIDE, S("chest"), seg=10, rings=6, **kw)     # traps into shoulders
    if P.get("pale"):
        for k in range(6):                                                                       # spine knobs down the back
            ell(mb, (.02, .018, .02), (0, 1.42 - k*.075, .17*w - k*.004), HIDE, S("chest") if k < 4 else S("hips"), seg=6, rings=4, **kw)
        for k in range(5):                                                                       # ribs pressing through
            for sx in (-1, 1):
                tub(mb, [(sx*.03, 1.32 - k*.045, -.17*w), (sx*.12*w, 1.31 - k*.045, -.14*w), (sx*.19*w, 1.29 - k*.045, -.05)],
                    .007, HIDE, S("chest"), sides=5, per=4, **kw)
    if P.get("rags", True):
        shreds(mb, P, w)
    head(mb, P, sk)
    # arms
    al = P.get("arm", 1.0); thick = P.get("arm_thick", 1.0)
    for sx, s in ((-1, "l"), (1, "r")):
        up, fo, ha = "up_"+s, "fore_"+s, "hand_"+s
        X = sx*.225
        sh = .8 if P.get("pale") else 1.0
        ell(mb, (.095*thick*sh, .085*thick*sh, .09*thick*sh), (X*(.96 if P.get("pale") else 1), 1.43, 0), HIDE, W_blend_y(up, "chest", 1.36, 1.48), seg=12, rings=7, **kw)
        arm = [(.0, 1.45, 0, 1), (.072, 1.44, .6, .6), (.078, 1.36, 1, .05), (.066, 1.22, 1, 0), (.056, 1.13, 1, -.05),
               (.058, 1.05, 1, .05), (.046, .9, 1, -.1), (.036, .82, 1, -.3), (.03, .78, .5, -.8)]
        limb(mb, arm, X, [up, fo, ha], [1.13, .81], P["seed"]+3+sx, scale=(thick, 1, thick), color=sk)
        if s == "r" and P.get("club"):
            # the Brute's right fist: fused bone club
            ell(mb, (.11, .14, .11), (X, .7, -.01), BONE, S(ha), seg=12, rings=8, q=2.4)
            for k in range(6):
                a = k/6*2*np.pi
                cyl(mb, .0, .028, .1, (X + np.sin(a)*.1, .66, np.cos(a)*.1), BONE, S(ha), rot=(np.cos(a)*70, 0, -np.sin(a)*70), seg=5)
        else:
            claws(mb, X, sx, ha, P.get("claw", 1.0), sk)
        if P.get("flayed_arm") and s == "l":
            ell(mb, (.05, .09, .045), (X, 1.25, -.03), FLESH, S(up), seg=10, rings=6)
    # legs
    lt = P.get("leg_thick", 1.0)
    for sx, s in ((-1, "l"), (1, "r")):
        th, sh, ft = "thigh_"+s, "shin_"+s, "foot_"+s
        X = sx*.12
        leg = [(.0, .97, 0, 1), (.095, .96, .5, .7), (.1, .87, 1, .1), (.09, .72, 1, 0), (.08, .58, 1, -.05), (.075, .5, 1, 0),
               (.07, .4, 1, .05), (.06, .2, 1, 0), (.055, .12, .6, -.7), (.04, .1, 0, -1)]
        limb(mb, leg, X, ["hips", th, sh, ft], [.93, .5, .12], P["seed"]+7+sx, scale=(lt, 1, lt), color=sk)
        if P.get("rags", True):
            pant = [(.1, .97, 0, 1), (.108, .95, 1, .1), (.1, .72, 1, 0), (.09, .58, 1, -.05), (.086, .5, 1, 0), (.088, .44 if s == "l" else .66, 1, 0), (.07, .43 if s == "l" else .65, 0, -1)]
            mb.add(cloth(pant, 14, .016, ((.08, .012, 1.6), (.045, .006, 2.2)), seed=P["seed"]+11+sx),
                   xf((X, 0, 0), (0, 0, 0), (lt*1.02, 1, lt*1.04)), RAG, W_joints(["hips", th, sh], [.93, .5], .05), mode="cyl", uvscale=(.5, .6))
        ell(mb, (.05, .04, .12), (X, .045, -.05), HIDE, S(ft), seg=10, rings=6, q=2.4, **kw)     # bare, splayed feet
        for k in range(3):
            ell(mb, (.012, .01, .03), (X + (k-1)*.025, .025, -.17), HIDE, S(ft), seg=5, rings=3, **kw)
    if P.get("hunch_mass"):
        ell(mb, (.2, .16, .14), (0, 1.38, .1), HIDE, S("chest"), seg=12, rings=8, **kw)          # tank's swollen back
        for k in range(4):
            ell(mb, (.05, .05, .04), (np.sin(k)*.12, 1.45 - k*.06, .2), FLESH, S("chest"), seg=8, rings=5)   # tumours
    if P.get("plates"):
        for (pos, size, rot) in [((0, 1.47, .06), (.32, .06, .28), (8, 0, 0)), ((.22, 1.5, .0), (.15, .07, .2), (0, 0, -25)),
                                  ((-.22, 1.5, .0), (.15, .07, .2), (0, 0, 25)), ((0, 1.32, .16), (.26, .2, .05), (-10, 0, 0)),
                                  ((0, 1.79, .0), (.16, .05, .18), (0, 0, 0))]:
            bx(mb, size, pos, BONE, S("head") if pos[1] > 1.7 else S("chest"), rot=rot, q=4)
    if P.get("sacs"):
        ell(mb, (.07, .06, .06), (0, 1.5, -.11), FLESH, S("chest"), seg=10, rings=6)              # throat sac (glow added in game)
    if P.get("long_skull"):
        ell(mb, (.075, .09, .1), (0, 1.79, .05), HIDE, S("head"), seg=12, rings=8, **kw)
    spikes(mb, 5, P.get("spike", 1.0))

TYPES = {
    # dark hulks (key art): broad, humped, long arms, rags
    "shambler": dict(seed=500, girth=1.12, hump=1.25, arm_thick=1.12, claw=1.3, ribs=True, shreds=16),
    "tank":     dict(seed=540, girth=1.45, belly=1.3, arm_thick=1.6, leg_thick=1.45, hunch_mass=True, hump=1.5,
                     head_scale=(1.05, .95, 1.0), skin=(.95, .85, .8), spike=1.3, claw=1.2, shreds=18),
    "boss":     dict(seed=600, girth=1.3, belly=1.1, arm_thick=1.5, leg_thick=1.35, club=True, plates=True, bone_brow=True,
                     hump=1.6, skin=(.8, .55, .5), spike=1.6, shreds=20),
    # pale drowned (sewer board): gaunt, ribs and spine showing, bald
    "runner":   dict(seed=520, pale=True, girth=.8, hump=.8, arm=1.1, arm_thick=.76, leg_thick=.8, claw=1.6, flayed_arm=True,
                     head_scale=(.94, 1.0, 1.06), shreds=6),
    "spitter":  dict(seed=560, pale=True, girth=.86, hump=.9, arm_thick=.84, leg_thick=.85, sacs=True, skin=(.88, .95, .82), shreds=8),
    "screamer": dict(seed=580, pale=True, girth=.8, hump=.7, arm_thick=.8, leg_thick=.82, long_skull=True, rags=False,
                     head_scale=(.9, 1.12, 1.0), claw=1.4),
}

if __name__ == "__main__":
    only = sys.argv[1:] or list(TYPES)
    for name in only:
        mb = MeshBuilder(True)
        body(mb, TYPES[name])
        write_glb(os.path.join(OUT, "%s%s.glb" % (name, GH.SUFFIX)), mb, True, "Bombie_" + name)
