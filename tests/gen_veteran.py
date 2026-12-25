"""Builds the second squad member, the scarred military veteran (concept board: military-veteran.png):
assets/hero/veteran.glb (skinned, same 17-bone skeleton as the hazmat hero so HeroRig drives it)
and assets/hero/veteran_fps.glb (first-person pump shotgun + armoured gloves).
Run after gen_hero.py:  python3 tests/gen_veteran.py
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter
sys.path.insert(0, os.path.dirname(__file__))
import gen_hero as GH
from gen_hero import *          # MeshBuilder, helpers, weights, REST
import gen_hero_tex as TX

CONCEPT = os.path.join(os.path.dirname(__file__), "..", "assets", "concept", "military-veteran.png")
FACE_LOCAL = os.path.join(os.path.dirname(__file__), "veteran_face_ref.png")

def tex_vet_face(T):
    """Scarred face from the concept board (cheekbones to chin, below the goggles)."""
    if not os.path.exists(FACE_LOCAL):
        Image.open(CONCEPT).convert("RGB").crop((418, 198, 512, 272)).save(FACE_LOCAL)
    im = Image.open(FACE_LOCAL).convert("RGB").resize((T, T), Image.LANCZOS)
    im = im.filter(ImageFilter.UnsharpMask(2, 60, 2))
    return TX.finish(np.asarray(im, float))

# the veteran's atlas: same regions, the visor cell holds his face and does not glow
GH.LAYOUT["visor"]["fn"] = tex_vet_face
GH.LAYOUT["visor"]["rough"] = .65
TX.VISOR_EMIT = lambda a: a*0.0

OLIVE = (.4, .5, 1.25)          # tints the mustard fabric texture to olive drab
WEB = (.95, 1.08, .8)           # olive webbing (the webbing texture is already khaki)
PLATE = (1.35, 1.4, 1.3)        # gunmetal armour, a shade lighter than the hazmat's metal
SKIN = (3.3, 2.45, 1.95)

def build_shotgun(mb, W, off=(0, 0, 0)):
    """Pump shotgun with a full stock. Gun-local like the sprayer: grip at the origin, barrel along -Z
    on y=.04, pump under it where HeroRig puts the left hand (0,-.085,-.25), muzzle at z=-.68."""
    ox, oy, oz = off
    def p(x, y, z): return (x+ox, y+oy, z+oz)
    Z = (90, 0, 0)
    def zc(r, z0, z1, reg, x=0, y=.04, seg=14, **kw):
        cyl(mb, r, r, abs(z1-z0), p(x, y, (z0+z1)/2), reg, W, rot=Z, seg=seg, **kw)
    bx(mb, (.052, .08, .24), p(0, .025, -.03), "metal", W, q=5, color=PLATE)                 # receiver
    bx(mb, (.054, .03, .1), p(0, .04, -.03), "silver", W, q=5)                                # ejection port band
    zc(.019, -.15, -.68, "metal", seg=12, color=PLATE)                                        # barrel
    zc(.015, -.15, -.6, "metal", y=-.002, seg=10)                                             # magazine tube
    zc(.022, -.6, -.62, "silver", y=.02, seg=12)                                              # barrel clamp
    zc(.021, -.665, -.685, "metal", seg=12)                                                   # muzzle ring
    zc(.012, -.68, -.69, "rubber", seg=8)                                                     # bore
    bx(mb, (.05, .055, .17), p(0, -.03, -.29), "rubber", W, q=5)                              # pump
    for k in range(5):
        bx(mb, (.053, .006, .012), p(0, -.03 + (k-2)*.01, -.29), "metal", W, q=4)             # pump grooves
    bx(mb, (.012, .018, .014), p(0, .068, -.64), "silver", W, q=4)                            # bead sight
    # stock: wrist at the grip, comb up to the shoulder, rubber butt pad
    tub(mb, [p(0, -.03, .06), p(0, -.05, .14), p(0, -.03, .3)], .028, "leather", W, sides=8, per=6, color=(1.4, 1.3, 1.2))
    bx(mb, (.044, .1, .2), p(0, -.03, .24), "leather", W, rot=(-6, 0, 0), q=5, color=(1.4, 1.3, 1.2))
    bx(mb, (.048, .12, .025), p(0, -.035, .35), "rubber", W, rot=(-6, 0, 0), q=5)
    tub(mb, [p(0, -.03, .0), p(0, -.07, -.02), p(0, -.065, -.07), p(0, -.03, -.08)], .005, "metal", W, sides=6, per=5)   # trigger guard
    bx(mb, (.008, .03, .008), p(0, -.045, -.045), "metal", W, q=4)                            # trigger
    for k in range(4):                                                                        # shell carrier on the side
        cyl(mb, .009, .009, .05, p(-.034, .03, -.08 + k*.025), "misc", W, rot=(0, 0, 0), seg=8, mode="native", uvrect=(0, 0, .5, .5))
    # sling + flashlight like the concept art
    tub(mb, [p(.03, .0, .3), p(.06, -.12, .1), p(.05, -.1, -.3), p(.03, -.02, -.45)], .008, "webbing", W, sides=6, per=8)
    zc(.017, -.4, -.52, "rubber", x=.032, y=.0, seg=10)
    zc(.02, -.52, -.535, "silver", x=.032, y=.0, seg=10)

def build_veteran():
    mb = MeshBuilder(True)
    S = W_single
    HD, CH, HP = S("head"), S("chest"), S("hips")
    # ---------------- under-suit: olive fatigues with real folds
    torso = [(.0, .88, 0, -1), (.13, .89, .3, -.9), (.17, .95, 1, -.2), (.178, 1.05, 1, 0), (.176, 1.13, 1, 0),
             (.182, 1.24, 1, .1), (.186, 1.34, .9, .3), (.17, 1.43, .6, .7), (.11, 1.5, .3, .95), (.0, 1.52, 0, 1)]
    mb.add(cloth(torso, 32, .012, ((.12, .02, 1.5), (.06, .008, 2.2)), joints=((1.1, .05, 1.0),), seed=41),
           xf((0, 0, 0), (0, 0, 0), (1.3, 1, .95)), "suit", W_chain(("chest", 1.32), ("hips", 1.0)), mode="cyl", uvscale=(1.12, .75), color=OLIVE)
    ell(mb, (.17, .13, .16), (0, .93, 0), "suit", HP, scale=(1.2, 1, 1), seg=18, color=OLIVE)
    # ---------------- head: scarred face, helmet with ear guards, glowing orange goggles
    ell(mb, (.098, .125, .11), (0, 1.67, .0), "glove", HD, seg=20, rings=14, color=SKIN)                     # head
    cyl(mb, .06, .07, .1, (0, 1.56, .0), "glove", HD, seg=14, color=SKIN)                                   # neck
    mb.add(superell(2.6, 24, 12), xf((0, 1.645, -.083), (0, 0, 0), (.088, .072, .04)), "visor", HD, mode="xyproj")   # face
    ell(mb, (.124, .1, .134), (0, 1.75, .005), "metal", HD, seg=24, rings=14, q=2.2, color=PLATE)            # helmet shell
    lath(mb, [(.124, 1.705, 0, -1), (.13, 1.71, 1, 0), (.13, 1.72, 1, 0), (.124, 1.725, 0, 1)], (0, 0, .005), "silver", HD, seg=24, scale=(1, 1, 1.08))   # rim
    bx(mb, (.07, .04, .03), (0, 1.81, -.105), "metal", HD, rot=(-35, 0, 0), q=5)                             # NVG mount
    bx(mb, (.03, .008, .012), (-.035, 1.835, -.098), "rubber", HD, rot=(-35, 0, 40), q=5)                     # scratched X
    bx(mb, (.03, .008, .012), (-.035, 1.835, -.098), "rubber", HD, rot=(-35, 0, -40), q=5)
    for sx in (-1, 1):
        bx(mb, (.035, .085, .085), (sx*.13, 1.665, .005), "metal", HD, q=5, color=PLATE)                    # ear guards
        bx(mb, (.012, .03, .03), (sx*.15, 1.65, -.01), "rubber", HD, q=5)
        bx(mb, (.03, .06, .02), (sx*.11, 1.74, -.095), "metal", HD, rot=(0, sx*-28, 0), q=5, color=(1.6, 1.2, 1.0))   # rusty side plates
    mb.add(superell(3.0, 26, 10), xf((0, 1.708, -.1), (0, 0, 0), (.112, .032, .05)), "rubber", HD)          # goggle frame
    mb.add(superell(3.0, 26, 10), xf((0, 1.708, -.128), (0, 0, 0), (.1, .024, .03)), "visor", HD, mode="native", uvrect=(.02, .02, .05, .05), color=(.25, .2, .18))   # smoked lens band
    for sx in (-1, 1):
        ell(mb, (.016, .011, .006), (sx*.042, 1.708, -.157), "misc", HD, seg=10, rings=5, mode="native", uvrect=(.05, .55, .4, .4))   # orange glow points
    # ---------------- gorget + armour: chest/back plates, abdomen plates, big pauldrons
    lath(mb, [(.11, 1.58, 0, 1), (.15, 1.53, .6, .8), (.2, 1.47, .8, .5), (.215, 1.43, 1, 0), (.18, 1.41, 0, -1)], (0, 0, 0), "metal",
         W_chain(("head", 1.57), ("chest", 1.44)), seg=24, scale=(1.18, 1, .95), color=PLATE)
    for k in range(-2, 3):
        a = np.radians(k*22)
        ell(mb, (.006, .006, .004), (np.sin(a)*.2*1.18, 1.46, -np.cos(a)*.2*.95 - .006), "silver", CH, seg=6, rings=4)   # rivets
    bx(mb, (.36, .26, .05), (0, 1.3, -.175), "metal", CH, rot=(-6, 0, 0), q=6, color=PLATE)                  # chest plate
    bx(mb, (.16, .1, .012), (0, 1.33, -.202), "metal", CH, rot=(-6, 0, 0), q=6, color=(1.1, 1.1, 1.05))      # raised centre panel
    for (sx, y) in ((-1, 1.25), (1, 1.25)):
        bx(mb, (.08, .03, .01), (sx*.1, y, -.205), "silver", CH, rot=(-6, 0, 0), q=5)
    bx(mb, (.34, .3, .05), (0, 1.28, .16), "metal", CH, q=6, color=PLATE)                                    # back plate
    for k, y in enumerate((1.14, 1.07)):
        bx(mb, (.33 - .02*k, .07, .045), (0, y, -.17 + .01*k), "metal", W_chain(("chest", 1.2), ("hips", 1.0)), rot=(4, 0, 0), q=6, color=PLATE)
    for sx in (-1, 1):
        bx(mb, (.05, .2, .05), (sx*.19, 1.25, -.0), "metal", CH, q=5, color=PLATE)                            # side plates
        # chest pouches (olive webbing) over the lower plate
        bx(mb, (.075, .09, .04), (sx*.09, 1.17, -.205), "webbing", CH, q=5, color=WEB)
    # small backpack + canister + radio like the concept
    bx(mb, (.24, .28, .11), (0, 1.27, .235), "webbing", CH, q=6, color=WEB)
    bx(mb, (.25, .08, .12), (0, 1.39, .236), "webbing", CH, q=6, color=(.8, .9, .7))
    cyl(mb, .035, .035, .2, (.15, 1.3, .22), "metal", CH, seg=12, color=PLATE)
    cyl(mb, .006, .006, .25, (-.1, 1.5, .25), "rubber", CH, seg=6)                                             # antenna
    tub(mb, [(.15, 1.41, .22), (.2, 1.47, .1), (.19, 1.43, -.06), (.17, 1.32, -.16)], .012, "rubber", CH, sides=8, pitch=.016, amp=.12, per=24)
    # ---------------- arms: olive sleeves, layered pauldrons, forearm guards, armoured gloves
    for sx, s in ((-1, "l"), (1, "r")):
        up, fo, ha = "up_"+s, "fore_"+s, "hand_"+s
        X = sx*.215
        sleeve = [(.0, 1.46, 0, 1), (.08, 1.45, .6, .6), (.09, 1.38, 1, .05), (.088, 1.26, 1, 0), (.082, 1.18, 1, -.05),
                  (.084, 1.12, 1, .05), (.078, 1.06, 1, -.1), (.07, 1.04, .5, -.8)]
        mb.add(cloth(sleeve, 22, .01, ((.09, .022, 1.7), (.048, .009, 2.4)), joints=((1.18, .05, .9),), seed=51+sx),
               xf((X, 0, 0), (0, 0, 0), (.95, 1, .95)), "suit", W_joints([up, fo], [1.18], .05), mode="cyl", uvscale=(.46, .5), color=OLIVE)
        PW = W_blend_y(up, "chest", 1.37, 1.48)
        ell(mb, (.13, .085, .135), (X + sx*.02, 1.49, 0), "metal", PW, seg=18, rings=10, q=2.4, color=PLATE)          # pauldron
        ell(mb, (.115, .06, .12), (X + sx*.04, 1.41, 0), "metal", S(up), seg=16, rings=8, q=2.4, color=(1.2, 1.24, 1.15))
        ell(mb, (.008, .008, .005), (X + sx*.06, 1.53, -.11), "silver", PW, seg=6, rings=4)
        bx(mb, (.03, .02, .1), (X + sx*.13, 1.47, 0), "metal", PW, q=5, color=(1.7, 1.25, 1.0))                        # rusty edge
        bx(mb, (.11, .16, .11), (X, 1.08, -.005), "metal", S(fo), q=5, color=PLATE)                                    # forearm guard
        bx(mb, (.015, .12, .07), (X + sx*.058, 1.08, -.005), "rubber", S(fo), q=5)
        lath(mb, [(.074, 1.0, 0, 1), (.08, .99, 1, .2), (.07, .93, 1, -.1), (.06, .9, 1, 0), (.054, .87, .8, -.5)],
             (X, 0, 0), "glove", W_joints([fo, ha], [.93], .03), seg=14)
        ell(mb, (.057, .07, .045), (X, .835, 0), "glove", S(ha), seg=12, rings=8, q=2.8)
        bx(mb, (.06, .03, .04), (X, .86, -.03), "metal", S(ha), q=5, color=PLATE)                                       # knuckle plate
        for fi in range(4):
            ell(mb, (.015, .025, .018), (X + (fi-1.5)*.026, .78, -.026), "glove", S(ha), seg=8, rings=5, q=2.6)
            ell(mb, (.013, .036, .014), (X + (fi-1.5)*.026, .748, -.016), "glove", S(ha), seg=6, rings=4)
        ell(mb, (.018, .04, .02), (X - sx*.037, .825, -.04), "glove", S(ha), seg=8, rings=5, rot=(0, 0, sx*-28))
    # ---------------- belt with olive pouches all round
    lath(mb, [(.172, .99, 0, -1), (.182, .99, 1, 0), (.182, 1.06, 1, 0), (.172, 1.06, 0, 1)], (0, 0, 0), "leather", HP, scale=(1.2, 1, .95), seg=26)
    bx(mb, (.06, .055, .014), (0, 1.025, -.175), "metal", HP, q=5)
    for ang in (-150, -120, -90, -60, -30, 30, 60, 90, 120, 150):
        a = np.radians(ang); px, pz = np.sin(a)*.2*1.12, -np.cos(a)*.19*.95
        bx(mb, (.08, .12, .05), (px, .985, pz), "webbing", HP, rot=(0, -ang, 0), q=5, color=WEB)
        bx(mb, (.085, .045, .056), (px, 1.03, pz), "webbing", HP, rot=(0, -ang, 0), q=5, color=(.8, .9, .7))
    for k, ang in enumerate((-40, -24)):                                                        # shotgun shells on the left hip
        a = np.radians(ang); px, pz = np.sin(a)*.24, -np.cos(a)*.2
        for j in range(4):
            cyl(mb, .009, .009, .05, (px + j*.016*np.cos(a), .97, pz + j*.016*np.sin(a)), "misc", HP, seg=8, mode="native", uvrect=(0, 0, .5, .5))
    # ---------------- legs: olive cargo trousers, thigh plates, knee pads, shin guards, heavy boots
    for sx, s in ((-1, "l"), (1, "r")):
        th, sh, ft = "thigh_"+s, "shin_"+s, "foot_"+s
        X = sx*.125
        leg = [(.0, .97, 0, 1), (.1, .96, .5, .7), (.12, .87, 1, .1), (.117, .72, 1, 0), (.11, .58, 1, -.05), (.108, .5, 1, 0),
               (.11, .45, 1, .05), (.112, .415, 1, 0), (.1, .385, .6, -.7), (.08, .37, 0, -1)]
        LW = W_joints(["hips", th, sh, ft], [.93, .5, .12], .055)
        mb.add(cloth(leg, 26, .011, ((.13, .03, 1.6), (.065, .012, 2.3)), joints=((.5, .06, .5), (.43, .035, 1.0)), seed=61+sx),
               xf((X, 0, 0), (0, 0, 0), (.9, 1, .94)), "suit", LW, mode="cyl", uvscale=(.58, .66), uvoff=(.2+.3*sx, .1), color=OLIVE)
        bx(mb, (.13, .2, .04), (X, .76, -.11), "metal", S(th), rot=(4, sx*-10, 0), q=6, color=PLATE)                     # thigh plate
        bx(mb, (.03, .2, .012), (X + sx*.08, .76, -.06), "rubber", S(th), q=5)
        bx(mb, (.08, .13, .05), (X + sx*.115, .72, -.01), "webbing", S(th), q=5, color=WEB)                             # cargo pocket
        ell(mb, (.075, .085, .045), (X, .5, -.1), "metal", W_joints([th, sh], [.5], .03), seg=16, rings=10, q=2.4, color=PLATE)   # knee pad
        bx(mb, (.11, .24, .045), (X, .27, -.095), "metal", S(sh), rot=(-4, 0, 0), q=6, color=PLATE)                       # shin guard
        BW = W_joints([sh, ft], [.13], .05)
        lath(mb, [(.098, .42, 0, 1), (.104, .41, 1, .2), (.1, .3, 1, -.05), (.094, .18, 1, -.1), (.09, .12, 1, 0), (.088, .09, 0, -1)],
             (X, 0, 0), "boot", BW, seg=18, scale=(.92, 1, 1.0))
        ell(mb, (.072, .06, .145), (X, .066, -.045), "boot", S(ft), seg=16, rings=10, q=2.6)
        ell(mb, (.07, .05, .066), (X, .062, -.15), "metal", S(ft), seg=14, rings=8, q=2.4, color=PLATE)                  # steel toe
        bx(mb, (.15, .035, .31), (X, .017, -.05), "rubber", S(ft), q=3.4)
        bx(mb, (.135, .035, .075), (X, .03, .075), "rubber", S(ft), q=3)
    build_shotgun(mb, W_single("gun"), off=GH.REST["gun"])
    build_rifle(mb, W_single("gun2"), off=GH.REST["gun2"])
    return mb

def vet_fps_extra(mb):
    bx(mb, (.062, .03, .045), (.0, -.045, .02), "metal", None, q=5, color=PLATE)               # knuckle plate
    bx(mb, (.11, .1, .2), (.03, -.2, .32), "metal", None, rot=(-62, 8, 0), q=5, color=PLATE)    # forearm guard

if __name__ == "__main__":
    write_glb(os.path.join(GH.OUT, "veteran%s.glb" % GH.SUFFIX), build_veteran(), True, "Veteran")
    if not GH.LITE:
        write_glb(os.path.join(GH.OUT, "veteran_fps.glb"), build_fps(build_shotgun, True, "suit", OLIVE, left=(-.002, -.085, -.29), extra=vet_fps_extra),
                  False, "VeteranFps", textures=False)
        write_glb(os.path.join(GH.OUT, "veteran_fps2.glb"), build_fps(build_rifle, True, "suit", OLIVE, left=(-.002, -.06, -.3), extra=vet_fps_extra),
                  False, "VeteranFps2", textures=False)
