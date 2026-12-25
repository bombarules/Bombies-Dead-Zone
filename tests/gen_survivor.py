"""Builds the third squad member, the fast-moving street survivor (concept board: street-survivor.png):
assets/hero/survivor.glb (skinned, the shared 18-bone skeleton: pistol on "gun", machete on "gun2")
and the first-person views survivor_fps.glb (pistol) and survivor_fps2.glb (machete).
Run after gen_hero.py:  python3 tests/gen_survivor.py   (HERO_Q=0.45 for the phone version)
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
sys.path.insert(0, os.path.dirname(__file__))
import gen_hero as GH
from gen_hero import *
import gen_hero_tex as TX

CONCEPT = os.path.join(os.path.dirname(__file__), "..", "assets", "concept", "street-survivor.png")
FACE_LOCAL = os.path.join(os.path.dirname(__file__), "survivor_face_ref.png")

# ---------------------------------------------------------------- textures (her own atlas)
def tex_jacket(T):
    """Worn oxblood leather with the hand-painted acid-yellow X's, hazard marks and chalk scrawl."""
    low = TX.fnoise(T, 2.0, 301); hi = TX.fnoise(T, 0.6, 302)
    img = np.ones((T, T, 3))*np.array([80, 31, 25], float)*(0.7 + 0.5*low)[..., None]
    img *= (0.9 + 0.2*hi)[..., None]
    img = TX.mix(img, (128, 66, 48), TX.smooth(0.6, 0.78, TX.fnoise(T, 2.2, 303))*0.5)      # worn highlights
    img = TX.mix(img, (42, 18, 14), TX.smooth(0.58, 0.74, TX.fnoise(T, 2.0, 304))*0.7)       # grime
    cr = np.abs(TX.fnoise(T, 1.7, 305, aniso=(1, 2.6)) - 0.5)
    img *= (1 - 0.4*TX.smooth(0.03, 0.0, cr))[..., None]
    TX.HEIGHT["suit"] = np.clip(TX.smooth(0.0, 0.07, cr)*0.8 + hi*0.2, 0, 1)
    img = TX.scratches(img, int(T*0.25), 306, (176, 110, 86), 0.5, (6, 40))
    im = Image.fromarray(TX.finish(img).astype(np.uint8)); d = ImageDraw.Draw(im)
    rng = np.random.default_rng(307)
    Y = (178, 196, 52)
    for _ in range(5):                                               # big painted X's
        cx, cy = rng.uniform(.1, .9, 2)*T; r = rng.uniform(.06, .11)*T; w = int(T*.022)
        d.line([(cx-r, cy-r), (cx+r, cy+r)], fill=Y, width=w); d.line([(cx-r, cy+r), (cx+r, cy-r)], fill=Y, width=w)
    for _ in range(3):                                               # hazard triangles
        cx, cy = rng.uniform(.1, .9, 2)*T; r = rng.uniform(.04, .06)*T
        d.polygon([(cx, cy-r), (cx+r, cy+r*.8), (cx-r, cy+r*.8)], outline=Y, width=int(T*.01))
    for _ in range(26):                                              # chalk scrawl
        x, y = rng.uniform(0, T, 2); pts = [(x, y)]
        for k in range(rng.integers(3, 7)):
            x += rng.uniform(-T*.03, T*.03); y += rng.uniform(-T*.02, T*.02); pts.append((x, y))
        d.line(pts, fill=(210, 205, 200), width=2)
    for _ in range(4):                                               # stencil words
        d.text(tuple(rng.uniform(.05, .8, 2)*T), ["KEEP OUT", "NO GO", "X X", "INFECTED"][_ % 4], fill=Y)
    a = np.asarray(im.filter(ImageFilter.GaussianBlur(0.6)), float)
    return TX.finish(TX.mix(a, (60, 30, 24), TX.smooth(0.62, 0.78, TX.fnoise(T, 2.0, 308))*0.45))   # paint wear

def tex_camo(T):
    """Urban camo cargo pants: charcoal / olive / tan blotches, dusty and creased."""
    img = np.ones((T, T, 3))*np.array([40, 39, 36], float)
    for seed, col, lo in ((311, (60, 58, 48), .56), (312, (22, 22, 20), .58), (313, (78, 74, 62), .66)):
        img = TX.mix(img, col, TX.smooth(lo, lo+.03, TX.fnoise(T, 2.3, seed)))
    img *= (0.85 + 0.3*TX.fnoise(T, 0.6, 314))[..., None]
    cr = np.abs(TX.fnoise(T, 1.6, 315, aniso=(1, 3)) - 0.5)
    img *= (1 - 0.35*TX.smooth(0.03, 0.0, cr))[..., None]
    TX.HEIGHT["pad"] = np.clip(TX.smooth(0.0, 0.08, cr), 0, 1)
    img = TX.mix(img, (96, 90, 76), TX.smooth(0.68, 0.8, TX.fnoise(T, 2.2, 316))*0.25)       # dust
    return TX.finish(img)

def tex_skin(T):
    low = TX.fnoise(T, 2.0, 321); hi = TX.fnoise(T, 0.7, 322)
    img = np.ones((T, T, 3))*np.array([150, 112, 92], float)*(0.85 + 0.25*low)[..., None]
    img *= (0.95 + 0.08*hi)[..., None]
    img = TX.mix(img, (120, 92, 76), TX.smooth(0.62, 0.78, TX.fnoise(T, 2.0, 323))*0.5)       # grime
    return TX.finish(TX.specks(img, int(T*0.3), 324, (90, 70, 58), 1.2, 0.4))

def tex_hair(T):
    yy, xx = np.mgrid[0:T, 0:T]
    strands = 0.5 + 0.5*np.sin(xx*0.9 + 6*TX.fnoise(T, 1.4, 331)*np.pi)
    img = np.ones((T, T, 3))*np.array([30, 24, 20], float)*(0.7 + 0.6*strands)[..., None]
    TX.HEIGHT["brass"] = strands
    return TX.finish(img)

def tex_face(T):
    if not os.path.exists(FACE_LOCAL):
        Image.open(CONCEPT).convert("RGB").crop((414, 146, 490, 224)).save(FACE_LOCAL)
    im = Image.open(FACE_LOCAL).convert("RGB").resize((T, T), Image.LANCZOS).filter(ImageFilter.UnsharpMask(2, 60, 2))
    return TX.finish(np.asarray(im, float))

L = GH.LAYOUT
L["suit"].update(fn=tex_jacket, rough=.55, meters=.9)
L["pad"].update(fn=tex_camo, tiled=True, meters=.6, g=48, T=448-96, rough=.9)
L["copper"].update(fn=tex_skin, rough=.6, metal=0.0)
L["brass"].update(fn=tex_hair, rough=.7, metal=0.0, meters=.12)
L["visor"].update(fn=tex_face, rough=.6)
TX.VISOR_EMIT = lambda a: a*0.0

TANK = (.5, .5, .52)           # black tank top from the rubber texture
GLOVE_FINGERLESS = (.9, .9, .9)

# ---------------------------------------------------------------- weapons
def build_pistol(mb, W, off=(0, 0, 0)):
    """Big-frame semi-auto pistol: slide, frame, wrapped grip, extended magazine. Muzzle at z=-.2."""
    ox, oy, oz = off
    def p(x, y, z): return (x+ox, y+oy, z+oz)
    bx(mb, (.032, .036, .22), p(0, .035, -.09), "metal", W, q=6, color=(1.3, 1.3, 1.26))      # slide
    for k in range(5):
        bx(mb, (.034, .02, .004), p(0, .04, .0 - k*.009), "rubber", W, q=4)                    # serrations
    bx(mb, (.028, .03, .17), p(0, .008, -.075), "metal", W, q=6)                               # frame
    bx(mb, (.03, .115, .045), p(0, -.055, .01), "rubber", W, rot=(-16, 0, 0), q=5)             # grip
    bx(mb, (.024, .03, .03), p(0, -.12, .03), "metal", W, rot=(-16, 0, 0), q=5)                # extended mag base
    tub(mb, [p(0, -.005, -.01), p(0, -.035, -.025), p(0, -.03, -.06), p(0, -.005, -.065)], .004, "metal", W, sides=6, per=5)
    cyl(mb, .008, .008, .01, p(0, .035, -.205), "rubber", W, rot=(90, 0, 0), seg=8)           # bore
    bx(mb, (.006, .01, .006), p(0, .058, -.19), "silver", W, q=4)                              # front sight
    bx(mb, (.018, .01, .006), p(0, .058, .01), "silver", W, q=4)
    for k in range(3):
        bx(mb, (.032, .006, .04), p(0, -.03 - k*.03, .012), "tape", W, rot=(-16, 0, 0), q=5)   # tape wrap

def build_machete(mb, W, off=(0, 0, 0)):
    """Machete: cord-wrapped handle, small guard, long chipped blade forward along -Z."""
    ox, oy, oz = off
    def p(x, y, z): return (x+ox, y+oy, z+oz)
    cyl(mb, .017, .019, .14, p(0, 0, .02), "leather", W, rot=(90, 0, 0), seg=10)
    for k in range(5):
        cyl(mb, .02, .02, .01, p(0, 0, -.03 + k*.025), "webbing", W, rot=(90, 0, 0), seg=10)
    bx(mb, (.022, .06, .02), p(0, .0, -.06), "metal", W, q=5)                                  # guard
    # blade: widening toward the tip, then a clipped point
    for k, (z0, z1, h0, h1) in enumerate([(-.07, -.25, .042, .05), (-.25, -.45, .05, .058), (-.45, -.56, .058, .03)]):
        zc = (z0+z1)/2; h = (h0+h1)/2
        bx(mb, (.006, h, abs(z1-z0)+.004), p(0, .012 + (h-.042)/2, zc), "silver", W, q=6)
    bx(mb, (.0075, .01, .48), p(0, -.012, -.31), "metal", W, q=6, color=(1.4, 1.4, 1.36))      # sharpened edge
    for k in range(4):                                                                       # chips + rust
        bx(mb, (.008, .012, .02), p(0, .045 + .002*k, -.18 - k*.08), "copper", W, q=4, color=(.7, .45, .35))

# ---------------------------------------------------------------- body
def build_survivor():
    mb = MeshBuilder(True)
    S = W_single
    HD, CH, HP = S("head"), S("chest"), S("hips")
    # ---------------- black tank top (under the jacket) + torso
    torso = [(.0, .9, 0, -1), (.12, .91, .3, -.9), (.15, .97, 1, -.2), (.15, 1.06, 1, 0), (.146, 1.14, 1, 0),
             (.158, 1.25, 1, .1), (.165, 1.34, .9, .3), (.15, 1.42, .6, .7), (.1, 1.48, .3, .95), (.0, 1.5, 0, 1)]
    mb.add(cloth(torso, 26, .013, ((.1, .01, 1.4), (.05, .005, 2.0)), seed=71),
           xf((0, 0, 0), (0, 0, 0), (1.22, 1, .86)), "rubber", W_chain(("chest", 1.32), ("hips", 1.0)), mode="cyl", uvscale=(1, .7), color=TANK)
    # torn holes in the top: darker patches
    for (x, y) in ((-.03, 1.12), (.04, 1.05), (.0, 1.2)):
        ell(mb, (.022, .016, .006), (x, y, -.13), "copper", CH, seg=8, rings=4, color=(.6, .5, .45))
    # ---------------- leather jacket: open front, collar, lapels
    jacket = [(.0, 1.0, 0, -1), (.165, 1.005, .3, -.9), (.172, 1.06, 1, 0), (.17, 1.14, 1, 0), (.18, 1.25, 1, .1),
              (.19, 1.36, .95, .2), (.19, 1.43, .7, .7), (.15, 1.48, .3, .95), (.08, 1.505, .1, 1), (.0, 1.51, 0, 1)]
    mb.add(cloth(jacket, 28, .012, ((.11, .008, 1.5), (.055, .003, 2.1)), joints=((1.08, .05, .8),), seed=72),
           xf((0, 0, .012), (0, 0, 0), (1.16, 1, .88)), "suit", W_chain(("chest", 1.32), ("hips", 1.02)), mode="cyl", uvscale=(1.1, .8))
    # the open front shows the tank top: a dark inset panel over the jacket's front
    bx(mb, (.11, .36, .012), (0, 1.2, -.168), "rubber", CH, q=4, color=TANK)
    for sx in (-1, 1):
        bx(mb, (.06, .3, .02), (sx*.08, 1.22, -.168), "suit", CH, rot=(0, sx*-12, sx*-6), q=5)           # jacket front edges
        bx(mb, (.075, .16, .018), (sx*.085, 1.4, -.16), "suit", CH, rot=(-18, sx*-20, sx*24), q=5)       # lapels
        bx(mb, (.05, .006, .03), (sx*.1, 1.12, -.176), "silver", CH, q=4)                                 # zips
        bx(mb, (.08, .1, .014), (sx*.12, 1.08, -.17), "suit", CH, rot=(0, sx*-14, 0), q=5, color=(.82, .8, .8))   # pocket flap
    lath(mb, [(.08, 1.47, 0, -1), (.115, 1.49, .6, .8), (.12, 1.53, .9, .3), (.1, 1.56, 0, 1)], (0, 0, .01), "suit", W_chain(("head", 1.55), ("chest", 1.46)), seg=20, scale=(1.2, 1, 1.0))   # collar
    # ---------------- head: face, ears, messy dark hair
    cyl(mb, .045, .052, .1, (0, 1.565, .0), "copper", HD, seg=14)                                         # neck
    ell(mb, (.088, .112, .1), (0, 1.67, .0), "copper", HD, seg=22, rings=14)                              # skull
    mb.add(superell(2.3, 26, 14), xf((0, 1.66, -.03), (0, 0, 0), (.08, .098, .08)), "visor", HD, mode="xyproj")   # face
    for sx in (-1, 1):
        ell(mb, (.012, .024, .016), (sx*.088, 1.665, .0), "copper", HD, seg=8, rings=5)                    # ears
    ell(mb, (.097, .085, .106), (0, 1.73, .012), "brass", HD, seg=22, rings=12, q=2.0)                   # hair cap
    for k in range(16):                                                                                  # messy locks on top
        a = k/16*2*np.pi; rr = .05 if k % 2 else .025
        ell(mb, (.022, .05, .014), (np.sin(a)*rr, 1.79, np.cos(a)*rr + .015), "brass", HD,
            rot=(np.cos(a)*35 + (k*37 % 20 - 10), 0, -np.sin(a)*35 + (k*53 % 24 - 12)), seg=6, rings=4)
    ell(mb, (.092, .1, .07), (0, 1.66, .05), "brass", HD, seg=18, rings=10)                              # back of the hair
    rng = np.random.default_rng(73)
    for i in range(110):                                                                                 # messy locks falling over the skull
        a = rng.uniform(-np.pi, np.pi)                # 0 = back of the head, +-pi = the face
        up = rng.uniform(0.0, 1.0)
        if abs(a) > 2.3 and up < .7:                  # keep the face clear
            continue
        r = .1 + .012*rng.uniform()
        ring = np.sqrt(max(1 - (up*.9)**2, .15))
        cx, cy, cz = np.sin(a)*r*ring, 1.64 + up*.13, np.cos(a)*r*ring
        L_ = rng.uniform(.055, .095)
        out = rng.uniform(8, 30)                      # how far the lock lifts away from the head
        rx = -np.cos(a)*out + rng.uniform(-12, 12)
        rz = np.sin(a)*out + rng.uniform(-12, 12)
        ell(mb, (.022, L_, .014), (cx, cy - L_*.25, cz), "brass", HD, rot=(rx, np.degrees(a), rz), seg=6, rings=4)
    for k in range(9):                                                                                   # bangs + side locks over the brow
        x = (k-4)*.02
        ell(mb, (.016, .05, .011), (x, 1.75 - abs(k-4)*.006, -.088 + abs(k-4)*.004), "brass", HD,
            rot=(-30 + rng.uniform(-15, 15), 0, (k-4)*-7 + rng.uniform(-20, 20)), seg=6, rings=4)
    for sx in (-1, 1):
        ell(mb, (.016, .06, .014), (sx*.086, 1.67, -.04), "brass", HD, rot=(-10, 0, sx*8), seg=6, rings=4)
    # ---------------- gas mask hanging at the throat
    GM = W_chain(("head", 1.56), ("chest", 1.46))
    ell(mb, (.05, .04, .04), (0, 1.47, -.15), "rubber", GM, seg=14, rings=8, q=2.4)
    cyl(mb, .022, .022, .03, (0, 1.455, -.19), "metal", GM, rot=(80, 0, 0), seg=12)
    for sx in (-1, 1):
        cyl(mb, .028, .028, .035, (sx*.055, 1.46, -.16), "metal", GM, rot=(80, sx*-40, 0), seg=14, color=(1.3, 1.25, 1.2))
        cyl(mb, .03, .03, .008, (sx*.066, 1.458, -.173), "metal", GM, rot=(80, sx*-40, 0), seg=14, color=(1.6, 1.4, 1.1))
    tub(mb, [(-.08, 1.47, -.13), (-.1, 1.52, -.06), (.0, 1.56, .03), (.1, 1.52, -.06), (.08, 1.47, -.13)], .006, "rubber", GM, sides=5, per=6)   # strap
    tub(mb, [(0, 1.44, -.19), (.02, 1.36, -.2), (-.01, 1.3, -.19)], .009, "bronze", CH, sides=6, pitch=.012, amp=.15, per=14)   # hose end
    # ---------------- backpack frame + small tank (behind the shoulders)
    tub(mb, [(-.12, 1.15, .16), (-.13, 1.5, .17), (-.08, 1.58, .16), (.08, 1.58, .16), (.13, 1.5, .17), (.12, 1.15, .16)], .009, "metal", CH, sides=6, per=6)
    bx(mb, (.2, .22, .08), (0, 1.27, .19), "webbing", CH, q=5, color=(.8, .85, .7))
    cyl(mb, .03, .03, .18, (-.11, 1.4, .2), "metal", CH, seg=12)
    cyl(mb, .012, .012, .05, (-.11, 1.51, .2), "silver", CH, seg=8)
    for sx in (-1, 1):
        tub(mb, [(sx*.09, 1.42, .14), (sx*.11, 1.48, .06), (sx*.1, 1.45, -.12), (sx*.11, 1.25, -.16)], .011, "webbing", CH, sides=6, per=6, color=(.8, .85, .7))
    # ---------------- arms: leather sleeves, fingerless gloves
    for sx, s in ((-1, "l"), (1, "r")):
        up, fo, ha = "up_"+s, "fore_"+s, "hand_"+s
        X = sx*.21
        ell(mb, (.07, .052, .075), (X*.95, 1.425, 0), "suit", W_blend_y(up, "chest", 1.37, 1.48), seg=14, rings=9)
        sleeve = [(.0, 1.46, 0, 1), (.072, 1.45, .6, .6), (.08, 1.38, 1, .05), (.077, 1.26, 1, 0), (.07, 1.18, 1, -.05),
                  (.068, 1.1, 1, .05), (.06, .98, 1, -.1), (.056, .955, .5, -.8)]
        mb.add(cloth(sleeve, 20, .01, ((.07, .007, 1.6), (.04, .003, 2.3)), joints=((1.18, .05, 1.2),), seed=74+sx),
               xf((X, 0, 0), (0, 0, 0), (.8, 1, .8)), "suit", W_joints([up, fo], [1.18], .05), mode="cyl", uvscale=(.4, .5))
        lath(mb, [(.05, .96, 0, 1), (.054, .95, 1, .1), (.05, .9, 1, -.1), (.046, .87, .8, -.5)], (X, 0, 0), "glove", W_joints([fo, ha], [.93], .03), seg=12)
        ell(mb, (.044, .058, .038), (X, .835, 0), "glove", S(ha), seg=12, rings=8, q=2.8, color=GLOVE_FINGERLESS)
        for fi in range(4):
            ell(mb, (.012, .02, .014), (X + (fi-1.5)*.021, .785, -.024), "glove", S(ha), seg=8, rings=5, q=2.6)
            ell(mb, (.0105, .028, .011), (X + (fi-1.5)*.021, .755, -.016), "copper", S(ha), seg=6, rings=4)   # bare fingers
        ell(mb, (.015, .034, .016), (X - sx*.032, .825, -.036), "copper", S(ha), seg=8, rings=5, rot=(0, 0, sx*-28))
        bx(mb, (.018, .035, .04), (X + sx*.068, 1.2, -.01), "suit", S(up), q=5, color=(1.3, 1.25, .6))   # yellow paint stripe on the sleeve
    # ---------------- belt + holster + pouches
    lath(mb, [(.152, .99, 0, -1), (.162, .99, 1, 0), (.162, 1.04, 1, 0), (.152, 1.04, 0, 1)], (0, 0, 0), "leather", HP, scale=(1.2, 1, .92), seg=24)
    bx(mb, (.05, .045, .012), (0, 1.015, -.16), "silver", HP, q=5)
    for ang in (-60, -100, 110, 150, -150):
        a = np.radians(ang); px, pz = np.sin(a)*.19, -np.cos(a)*.16
        bx(mb, (.06, .085, .04), (px, .985, pz), "webbing", HP, rot=(0, -ang, 0), q=5, color=(.8, .85, .7))
    bx(mb, (.05, .13, .06), (-.205, .9, -.02), "leather", HP, rot=(0, 0, 6), q=5)                    # empty holster, left thigh
    tub(mb, [(-.21, .96, -.06), (-.22, .84, -.05)], .008, "leather", HP, sides=5, per=4)
    # ---------------- legs: camo cargos tucked into black lace-up boots
    for sx, s in ((-1, "l"), (1, "r")):
        th, sh, ft = "thigh_"+s, "shin_"+s, "foot_"+s
        X = sx*.115
        leg = [(.0, .97, 0, 1), (.095, .96, .5, .7), (.11, .87, 1, .1), (.105, .72, 1, 0), (.097, .58, 1, -.05), (.093, .5, 1, 0),
               (.095, .45, 1, .05), (.098, .4, 1, 0), (.088, .37, .6, -.7), (.07, .355, 0, -1)]
        LW = W_joints(["hips", th, sh, ft], [.93, .5, .12], .055)
        mb.add(cloth(leg, 24, .011, ((.12, .028, 1.6), (.06, .011, 2.3)), joints=((.5, .06, .6), (.41, .035, 1.2)), seed=81+sx),
               xf((X, 0, 0), (0, 0, 0), (.88, 1, .9)), "pad", LW, mode="cyl", uvscale=(.5, .6), uvoff=(.2+.3*sx, .1))
        bx(mb, (.08, .12, .045), (X + sx*.1, .72, -.01), "pad", S(th), rot=(0, sx*10, 0), q=5, color=(.85, .85, .82))   # cargo pocket
        bx(mb, (.084, .04, .05), (X + sx*.1, .78, -.01), "pad", S(th), rot=(0, sx*10, 0), q=5, color=(.75, .75, .72))
        BW = W_joints([sh, ft], [.13], .05)
        mb.add(cloth([(.084, .39, 0, 1), (.088, .38, 1, .2), (.084, .3, 1, -.05), (.082, .2, 1, -.1), (.078, .12, 1, 0), (.076, .09, 0, -1)],
                     18, .012, ((.06, .008, 1.2), (.035, .004, 1.8)), joints=((.15, .04, 1.2),), seed=91+sx),
               xf((X, 0, 0), (0, 0, 0), (.9, 1, 1.0)), "boot", BW, mode="cyl", uvscale=(.5, .3))
        for k in range(5):                                                                            # laces
            bx(mb, (.06, .006, .01), (X, .17 + k*.04, -.083), "webbing", BW, rot=(0, 0, 18 if k % 2 else -18), q=4, color=(.4, .4, .4))
        ell(mb, (.066, .054, .135), (X, .064, -.04), "boot", S(ft), seg=16, rings=10, q=2.6)
        ell(mb, (.064, .045, .062), (X, .06, -.142), "boot", S(ft), seg=14, rings=8, q=2.4, color=(1.5, 1.4, 1.3))
        bx(mb, (.136, .03, .29), (X, .015, -.05), "rubber", S(ft), q=3.4)
        bx(mb, (.124, .03, .07), (X, .028, .07), "rubber", S(ft), q=3)
    build_pistol(mb, W_single("gun"), off=GH.REST["gun"])
    build_machete(mb, W_single("gun2"), off=GH.REST["gun2"])
    return mb

if __name__ == "__main__":
    write_glb(os.path.join(GH.OUT, "survivor%s.glb" % GH.SUFFIX), build_survivor(), True, "Survivor")
    if not GH.LITE:
        sk = dict(sleeve="suit", glove="glove")
        write_glb(os.path.join(GH.OUT, "survivor_fps.glb"), build_fps(build_pistol, True, left=(-.03, -.1, -.02), **sk), False, "SurvivorFps", textures=False)
        write_glb(os.path.join(GH.OUT, "survivor_fps2.glb"), build_fps(build_machete, False, **sk), False, "SurvivorFps2", textures=False)
