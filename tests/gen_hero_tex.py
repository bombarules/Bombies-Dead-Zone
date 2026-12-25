"""Procedural texture atlas for the hero: albedo, metal/rough, emission (all share one layout)."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ATLAS = 2048
def smooth(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1); return t*t*(3-2*t)

def fnoise(n, beta, seed, aniso=(1.0, 1.0)):
    rng = np.random.default_rng(seed)
    F = np.fft.fft2(rng.normal(size=(n, n)))
    fy = np.fft.fftfreq(n)[:, None]*n; fx = np.fft.fftfreq(n)[None, :]*n
    f = np.sqrt((fx*aniso[0])**2 + (fy*aniso[1])**2); f[0, 0] = 1
    img = np.real(np.fft.ifft2(F / f**beta))
    img = (img - img.min())/(img.max()-img.min())
    # contrast-normalise around the mean using std
    m, s = img.mean(), img.std()
    return np.clip(0.5 + (img-m)/(s*6), 0, 1)

def mix(base, col, amt):
    return base*(1-amt[..., None]) + np.array(col, float)*amt[..., None]

def scratches(img, n, seed, col, alpha, length=(10, 60), width=1):
    """img: float array (T,T,3); draws wrapped light scratches"""
    T = img.shape[0]; rng = np.random.default_rng(seed)
    layer = Image.new("L", (T, T), 0); d = ImageDraw.Draw(layer)
    for _ in range(n):
        x, y = rng.uniform(0, T, 2); a = rng.uniform(0, np.pi*2); L = rng.uniform(*length)
        dx, dy = np.cos(a)*L, np.sin(a)*L
        for ox in (-T, 0, T):
            for oy in (-T, 0, T):
                d.line([(x+ox, y+oy), (x+dx+ox, y+dy+oy)], fill=int(255*rng.uniform(.4, 1)), width=width)
    m = np.asarray(layer, float)/255*alpha
    return mix(img, col, m)

def specks(img, n, seed, col, rmax=2.5, alpha=0.9):
    T = img.shape[0]; rng = np.random.default_rng(seed)
    layer = Image.new("L", (T, T), 0); d = ImageDraw.Draw(layer)
    for _ in range(n):
        x, y = rng.uniform(0, T, 2); r = rng.uniform(0.6, rmax)
        for ox in (-T, 0, T):
            for oy in (-T, 0, T):
                d.ellipse([x-r+ox, y-r+oy, x+r+ox, y+r+oy], fill=255)
    m = np.asarray(layer, float)/255*alpha
    return mix(img, col, m)

def finish(img):
    return np.clip(img, 0, 255)

# ---- tileable regions ------------------------------------------------------
# Palette sampled from the hero reference sheets (mustard suit, charcoal grime,
# dark leather, gunmetal, copper bands, bronze hoses). HEIGHT[name] feeds the normal map.
HEIGHT = {}

def tex_suit(T):
    base = np.array([168, 128, 36], float)
    low = fnoise(T, 2.0, 1); hi = fnoise(T, 0.6, 3)
    # crumpled / quilted fabric: creases are valleys where the noise crosses 0.5
    n1 = fnoise(T, 1.9, 9); n2 = fnoise(T, 1.5, 10); n3 = fnoise(T, 1.2, 16)
    h = 0.5*np.abs(2*n1-1)**0.7 + 0.32*np.abs(2*n2-1)**0.7 + 0.18*np.abs(2*n3-1)**0.8
    h = np.clip(h*1.9, 0, 1)
    HEIGHT["suit"] = np.asarray(Image.fromarray((h*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.2)), float)/255
    img = np.ones((T, T, 3))*base*(0.74 + 0.34*low)[..., None]
    img *= (0.93 + 0.14*hi)[..., None]
    img = mix(img, (192, 156, 60), smooth(0.62, 0.8, fnoise(T, 2.3, 4))*0.4)       # worn / bleached
    img = mix(img, (150, 104, 30), smooth(0.55, 0.72, fnoise(T, 1.8, 17))*0.5)      # ochre staining
    # grime sits in the creases
    img = mix(img, (52, 42, 24), smooth(0.34, 0.02, h)*0.78)
    # charcoal mottling: big blotches + leopard spots
    img = mix(img, (52, 46, 34), smooth(0.5, 0.64, fnoise(T, 2.1, 5))*0.85)
    img = mix(img, (36, 33, 27), smooth(0.64, 0.7, fnoise(T, 1.3, 15))*0.7)
    img = mix(img, (60, 48, 26), smooth(0.58, 0.72, fnoise(T, 2.0, 6))*0.55)
    st = fnoise(T, 1.6, 7, aniso=(1.0, 5.0))
    img = mix(img, (70, 52, 24), smooth(0.66, 0.82, st)*0.5)                        # drips
    img = specks(img, int(T*0.35), 11, (30, 27, 20), 2.6, 0.8)
    
    img = scratches(img, int(T*0.2), 13, (226, 190, 100), 0.45, (8, 40))
    img = scratches(img, int(T*0.1), 14, (28, 25, 18), 0.6, (20, 90))
    img *= (0.80 + 0.26*h)[..., None]
    return finish(img)

def _worn(T, base, seed, light, dark, crack=0.3, scr=0.25, hname=None, aniso=(1, 1)):
    low = fnoise(T, 2.0, seed); hi = fnoise(T, 0.6, seed+1)
    img = np.ones((T, T, 3))*np.array(base, float)*(0.7 + 0.6*low)[..., None]
    img *= (0.88 + 0.24*hi)[..., None]
    img = mix(img, light, smooth(0.6, 0.78, fnoise(T, 2.3, seed+2))*0.55)
    img = mix(img, dark, smooth(0.6, 0.76, fnoise(T, 2.1, seed+3))*0.8)
    c = np.abs(fnoise(T, 1.6, seed+4, aniso=aniso) - 0.5)
    img *= (1 - crack*smooth(0.035, 0.0, c))[..., None]
    img = scratches(img, int(T*scr), seed+5, light, 0.55, (6, 40))
    if hname:
        HEIGHT[hname] = np.clip(smooth(0.0, 0.08, c)*0.7 + low*0.3, 0, 1)
    return finish(img)

def tex_boot(T):   return _worn(T, (30, 30, 29), 21, (86, 82, 74), (9, 9, 9), 0.4, 0.3, "boot", (1, 2.5))
def tex_glove(T):  return _worn(T, (36, 36, 35), 31, (92, 90, 84), (11, 11, 11), 0.35, 0.25, "glove")
def tex_rubber(T): return _worn(T, (27, 27, 26), 41, (66, 64, 58), (10, 10, 10), 0.15, 0.1, "rubber")
def tex_leather(T): return _worn(T, (31, 30, 29), 131, (84, 80, 72), (10, 10, 10), 0.45, 0.3, "leather")
def tex_bronze(T): return _worn(T, (70, 55, 36), 151, (128, 102, 62), (26, 20, 13), 0.2, 0.2, "bronze")

def tex_metal(T):
    img = _worn(T, (50, 52, 54), 51, (150, 152, 150), (16, 16, 17), 0.1, 0.35, "metal")
    return finish(mix(img, (96, 58, 34), smooth(0.64, 0.76, fnoise(T, 2.4, 58))*0.45))   # rust

def tex_silver(T):
    img = _worn(T, (84, 84, 80), 61, (156, 156, 150), (30, 28, 25), 0.1, 0.3, "silver")
    return finish(mix(img, (112, 66, 36), smooth(0.66, 0.78, fnoise(T, 2.5, 68))*0.55))

def tex_copper(T):
    img = _worn(T, (102, 64, 44), 141, (160, 108, 74), (34, 25, 19), 0.1, 0.3, "copper")
    return finish(mix(img, (70, 98, 80), smooth(0.7, 0.8, fnoise(T, 2.5, 148))*0.35))    # verdigris

def tex_brass(T):  return _worn(T, (118, 88, 40), 91, (186, 150, 84), (40, 31, 19), 0.1, 0.25, "brass")

def tex_webbing(T):
    yy, xx = np.mgrid[0:T, 0:T]
    weave = 0.5 + 0.25*np.sin(xx*2*np.pi/6) + 0.25*np.sin(yy*2*np.pi/6)
    img = _worn(T, (70, 64, 46), 71, (116, 104, 74), (26, 22, 16), 0.2, 0.12)
    HEIGHT["webbing"] = weave
    return finish(img*(0.86 + 0.22*weave)[..., None])

def tex_tape(T):
    yy, xx = np.mgrid[0:T, 0:T]
    img = _worn(T, (104, 106, 102), 81, (168, 170, 166), (44, 42, 36), 0.35, 0.15, "tape", (1, 4))
    return finish(img*(0.94 + 0.06*np.sin(xx*2*np.pi/9))[..., None])

# ---- native-UV regions (drawn once, not tiled) ------------------------------
def _stitched(T, img, ink=(30, 28, 24)):
    im = Image.fromarray(finish(img).astype(np.uint8)); d = ImageDraw.Draw(im)
    m = int(T*0.07)
    for x in range(m, T-m, 14):
        d.line([(x, m), (x+7, m)], fill=ink, width=2); d.line([(x, T-m), (x+7, T-m)], fill=ink, width=2)
    for y in range(m, T-m, 14):
        d.line([(m, y), (m, y+7)], fill=ink, width=2); d.line([(T-m, y), (T-m, y+7)], fill=ink, width=2)
    r = int(T*0.025)
    for cx, cy in ((m*1.6, m*1.6), (T-m*1.6, m*1.6), (m*1.6, T-m*1.6), (T-m*1.6, T-m*1.6)):   # corner rivets
        d.ellipse([cx-r, cy-r, cx+r, cy+r], fill=(150, 150, 144), outline=(24, 22, 20))
    d.rectangle([0, 0, T-1, T-1], outline=(28, 26, 22), width=4)
    return np.asarray(im, float)

def tex_pad(T):
    img = _worn(T, (78, 80, 76), 101, (132, 134, 128), (30, 28, 25), 0.3, 0.3, "pad")
    yy, xx = np.mgrid[0:T, 0:T]
    img *= (0.93 + 0.07*np.sin(xx*2*np.pi/5)*np.sin(yy*2*np.pi/5))[..., None]     # canvas weave
    return _stitched(T, img)

def tex_greenpatch(T):
    img = _worn(T, (60, 72, 42), 111, (112, 124, 80), (24, 24, 16), 0.3, 0.15, "greenpatch")
    return _stitched(T, img, (26, 30, 18))

EMIT_HOOKS = {}     # region -> fn(albedo tile) -> emission tile (Bombie veins)
VISOR_EMIT = lambda a: a*0.9          # the hazmat visor glows green; the veteran overrides this
VISOR_REF = "/mnt/user-data/uploads/ChatGPT_Image_Nov_10_2026_10_54_40_PM-2.png"
VISOR_LOCAL = __import__("os").path.join(__import__("os").path.dirname(__file__), "hero_visor_ref.png")
def tex_visor(T):
    """The face behind the cracked green glass: cropped from the hero close-up reference."""
    import os
    if not os.path.exists(VISOR_LOCAL) and os.path.exists(VISOR_REF):
        Image.open(VISOR_REF).convert("RGB").crop((362+101, 724+73, 362+273, 724+185)).save(VISOR_LOCAL)
    im = Image.open(VISOR_LOCAL).convert("RGB").resize((T, T), Image.LANCZOS)
    im = im.transpose(Image.FLIP_LEFT_RIGHT).filter(ImageFilter.UnsharpMask(3, 80, 2))
    img = np.asarray(im, float)
    img = scratches(img, 26, 121, (190, 255, 190), 0.35, (10, 60))
    return finish(img)

def tex_misc(T):
    img = np.zeros((T, T, 3)); h = T//2
    img[:h, :h] = (150, 26, 20); img[:h, h:] = (70, 255, 110)
    img[h:, :h] = (255, 150, 30); img[h:, h:] = (18, 18, 20)
    return img

def paste(atlas, tile, rect, g, tiled):
    x0, y0, w, h = rect
    if tiled:
        t = np.pad(tile, ((g, g), (g, g), (0, 0)), mode="wrap")
    else:
        t = np.pad(tile, ((g, g), (g, g), (0, 0)), mode="edge")
    atlas[y0:y0+h, x0:x0+w] = t[:h, :w]

# name -> (cell rect px, tile px, gutter px, tiled?, tile_meters, builder, rough, metal)
def layout():
    L = {}
    L["suit"] = dict(rect=(0, 0, 1120, 1120), T=960, g=80, tiled=True, meters=0.95, fn=tex_suit, rough=0.9, metal=0.0, bump=1.3)
    cells = [(1120, 0), (1568, 0), (1120, 448), (1568, 448), (1120, 896), (1568, 896), (1120, 1344), (1568, 1344),
             (0, 1120), (448, 1120), (0, 1568), (448, 1568)]
    spec = [("boot", tex_boot, True, 0.5, .7, 0.0), ("glove", tex_glove, True, 0.4, .68, 0.0),
            ("rubber", tex_rubber, True, 0.45, .5, 0.0), ("metal", tex_metal, True, 0.5, .45, 0.5),
            ("silver", tex_silver, True, 0.5, .4, 0.5), ("webbing", tex_webbing, True, 0.4, .95, 0.0),
            ("tape", tex_tape, True, 0.4, .45, 0.3), ("brass", tex_brass, True, 0.4, .42, 0.55),
            ("pad", tex_pad, False, 1, .85, 0.0), ("greenpatch", tex_greenpatch, False, 1, .9, 0.0),
            ("visor", tex_visor, False, 1, .08, 0.0), ("misc", tex_misc, False, 1, .5, 0.1)]
    for (x, y), (name, fn, tiled, meters, ro, me) in zip(cells, spec):
        g = 48 if tiled else 8
        L[name] = dict(rect=(x, y, 448, 448), T=448-2*g, g=g, tiled=tiled, meters=meters, fn=fn, rough=ro, metal=me, bump=0.7)
    for (x, y), (name, fn, meters, ro, me) in zip([(1120, 1792), (1376, 1792), (1632, 1792)],
            [("leather", tex_leather, 0.3, .6, 0.0), ("copper", tex_copper, 0.3, .4, 0.55), ("bronze", tex_bronze, 0.3, .5, 0.55)]):
        L[name] = dict(rect=(x, y, 256, 256), T=192, g=32, tiled=True, meters=meters, fn=fn, rough=ro, metal=me, bump=0.7)
    return L

def build_atlas(L):
    alb = np.zeros((ATLAS, ATLAS, 3)); mr = np.zeros((ATLAS, ATLAS, 3)); em = np.zeros((ATLAS, ATLAS, 3))
    hgt = np.zeros((ATLAS, ATLAS)); alb[:] = (60, 60, 58); mr[:] = (255, 200, 0)
    for name, s in L.items():
        tile = s["fn"](s["T"])
        paste(alb, tile, s["rect"], s["g"], s["tiled"])
        x0, y0, w, h = s["rect"]
        if name in HEIGHT:
            hh = (HEIGHT[name]*s["bump"])[..., None]
            tmp = np.zeros((ATLAS, ATLAS, 1)); paste(tmp, hh, s["rect"], s["g"], True)
            hgt[y0:y0+h, x0:x0+w] = tmp[y0:y0+h, x0:x0+w, 0]
        mr[y0:y0+h, x0:x0+w] = (255, s["rough"]*255, s["metal"]*255)
        if name in EMIT_HOOKS:
            em[y0:y0+h, x0:x0+w] = EMIT_HOOKS[name](alb[y0:y0+h, x0:x0+w])
        elif name == "visor":
            em[y0:y0+h, x0:x0+w] = VISOR_EMIT(alb[y0:y0+h, x0:x0+w])
        if name == "misc":
            hh = 224
            em[y0:y0+hh, x0+hh:x0+w] = alb[y0:y0+hh, x0+hh:x0+w]*0.9          # green LED
            em[y0+hh:y0+h, x0:x0+hh] = alb[y0+hh:y0+h, x0:x0+hh]*0.9           # orange LED
    lum = alb.mean(-1)/255
    mr[..., 1] = np.clip(mr[..., 1]*(1.1 - 0.35*lum), 0, 255)
    # tangent-space normal map (glTF / OpenGL convention) from the height field
    dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)); dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0))
    n = np.stack([-dx, dy, np.full_like(dx, 0.3)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    nrm = (n*0.5 + 0.5)*255
    f = lambda a: Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    return f(alb), f(mr), f(em), f(nrm)
