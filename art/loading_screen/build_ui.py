# Slime Ascension — piezas 2D de la pantalla de carga (todo original).
# Uso: blender -b --factory-startup --python build_ui.py -- [solo=nombre,nombre]
# Salida en loading_assets/:
#   Logo_SlimeAscension_v2.png  logo recortado y centrado (sin margen transparente)
#   Bar_Frame.png               marco de la barra (9-slice, 1024x128)
#   Bar_Liquid.png              textura del líquido (repetible en horizontal)
#   Bar_Wave.png                superficie ondulada del líquido (repetible)
#   Tip_Frame.png               panel de consejos (9-slice, 256x256)
#   Soft_Glow.png               mancha suave (sombra, brillos, partículas)
#   Sparkle.png                 destello de 4 puntas
#   Light_Rays.png              rayos de luz
#   Vignette.png                viñeta
#   Slime_Mascot.png            mascota slime original (plan B si no hay imagen propia)
#   BG_Valley_Day.png / BG_Valley_Dusk.png  fondos de paisaje 1024x576
import math
import os
import sys

import numpy as np

REPO = r"C:\Users\falda\OneDrive\Documentos\RobloxProjects\tutorial"
sys.path.insert(0, os.path.join(REPO, "art", "loading_screen"))
import lsart  # noqa: E402

OUT = os.path.join(REPO, "loading_assets")
argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
ONLY = set()
for a in argv:
    if a.startswith("solo="):
        ONLY = set(a[5:].split(","))


def want(name):
    return not ONLY or name in ONLY


def C(r, g, b):
    return np.array(lsart.srgb(r, g, b), dtype=np.float32)


def grid(h, w):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    return x + 0.5, y + 0.5


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def aa(d, px=1.0):
    """Máscara con borde suave a partir de una distancia con signo (negativa dentro)."""
    return np.clip(0.5 - d / px, 0, 1)


def rrect(x, y, x0, y0, x1, y1, r):
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    bx, by = (x1 - x0) / 2 - r, (y1 - y0) / 2 - r
    qx, qy = np.abs(x - cx) - bx, np.abs(y - cy) - by
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r


def ellipse_d(x, y, cx, cy, rx, ry, rot=0.0):
    if rot:
        c, s = math.cos(rot), math.sin(rot)
        dx, dy = x - cx, y - cy
        x, y = cx + dx * c + dy * s, cy - dx * s + dy * c
    k = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)
    return (k - 1) * min(rx, ry)


def layer(color, mask):
    """Capa RGBA: color (3,) o (h,w,3) y máscara de alfa."""
    out = np.zeros(mask.shape + (4,), dtype=np.float32)
    out[..., :3] = color
    out[..., 3] = np.clip(mask, 0, 1)
    return out


def paint(dst, color, mask):
    lsart.over(dst, layer(color, mask))


def vnoise(h, w, cell_x, cell_y, seed, wrap_x=False):
    """Ruido de valor suave; wrap_x lo hace repetible en horizontal."""
    rng = np.random.default_rng(seed)
    gw = int(math.ceil(w / cell_x)) + 2
    gh = int(math.ceil(h / cell_y)) + 2
    g = rng.random((gh, gw)).astype(np.float32)
    xs = np.arange(w, dtype=np.float32) / cell_x
    ys = np.arange(h, dtype=np.float32) / cell_y
    x0 = np.floor(xs).astype(int)
    y0 = np.floor(ys).astype(int)
    fx = xs - x0
    fy = ys - y0
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    if wrap_x:
        n = int(round(w / cell_x))
        xa, xb = x0 % n, (x0 + 1) % n
    else:
        xa, xb = x0, x0 + 1
    a = g[y0][:, xa]
    b = g[y0][:, xb]
    c = g[y0 + 1][:, xa]
    d = g[y0 + 1][:, xb]
    top = a + (b - a) * fx[None]
    bot = c + (d - c) * fx[None]
    return top + (bot - top) * fy[:, None]


def fbm(h, w, cell_x, cell_y, seed, octaves=5, wrap_x=False):
    total = np.zeros((h, w), np.float32)
    amp, norm = 1.0, 0.0
    for i in range(octaves):
        total += amp * vnoise(h, w, max(1, cell_x / 2**i), max(1, cell_y / 2**i), seed + i * 17, wrap_x)
        norm += amp
        amp *= 0.5
    return total / norm


def noise1d(w, cell, seed, octaves=5, ridged=False):
    n = fbm(1, w, cell, 1, seed, octaves)[0]
    if ridged:
        n = 1 - np.abs(2 * n - 1)
    return n


def stamp(dst, cx, cy, radius, color, alpha=1.0, softness=0.35):
    """Punto redondo con borde suave (para flores, estrellas, luciérnagas)."""
    r = int(radius * 2 + 3)
    x0, y0 = int(cx) - r, int(cy) - r
    H, W = dst.shape[:2]
    if x0 >= W or y0 >= H or x0 + 2 * r < 0 or y0 + 2 * r < 0:
        return
    x, y = grid(2 * r, 2 * r)
    d = np.hypot(x + x0 - cx, y + y0 - cy)
    m = np.clip(1 - smooth(radius * (1 - softness), radius, d), 0, 1) * alpha
    lsart.over(dst, layer(C(*color) if len(color) == 3 and max(color) > 1 else np.array(color), m), x0, y0)


def finish(arr, name, f=1):
    if f > 1:
        arr = lsart.downsample(arr, f)
    path = os.path.join(OUT, name)
    lsart.save(arr, path)
    print("SAVED", name, arr.shape[1], "x", arr.shape[0])
    return arr


# --------------------------------------------------------------------------------------
# Logo: recorte exacto al contenido y lienzo cuadrado centrado
# --------------------------------------------------------------------------------------
if want("logo"):
    src = lsart.load(os.path.join(REPO, "art", "logo_concepts", "Concept_B_Ascension_logo.png"))
    a = src[..., 3]
    ys, xs = np.where(a > 0.03)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    crop = src[y0:y1, x0:x1]
    h, w = crop.shape[:2]
    side = max(h, w)
    sq = lsart.blank(side, side)
    lsart.over(sq, crop, (side - w) // 2, (side - h) // 2)
    if side > 1024:
        sq = lsart.resize(sq, 1024, 1024)
    finish(sq, "Logo_SlimeAscension_v2.png")
    print("LOGO crop", x0, y0, x1, y1, "of", src.shape[1], src.shape[0])

# --------------------------------------------------------------------------------------
# Marco de la barra (9-slice). Medidas en píxeles de la imagen final (1024x128):
#   cuerpo exterior x 40..984, y 30..98 · canal interior x 66..958, y 42..86
#   remates con gema centrados en x=54 y x=970 (en Roblox: 3 trozos, remates de 100 px)
# --------------------------------------------------------------------------------------
def metal_shade(height, light=(-0.45, -0.75, 0.5), strength=3.0):
    gy, gx = np.gradient(height)
    nx, ny, nz = -gx * strength, -gy * strength, np.ones_like(height)
    n = np.sqrt(nx * nx + ny * ny + nz * nz)
    L = np.array(light) / np.linalg.norm(light)
    diff = np.clip((nx * L[0] + ny * L[1] + nz * L[2]) / n, 0, 1)
    spec = diff**18
    return diff, spec


def gem(img, x, y, cx, cy, r, S):
    d = np.hypot(x - cx, y - cy)
    # (sin resplandor: se cortaba en los bordes de la imagen)
    # engaste dorado
    paint(img, C(200, 150, 70), aa(d - r - 3 * S, S))
    paint(img, C(255, 225, 150), aa(np.abs(d - r - 1.5 * S) - 0.8 * S, S) * 0.9)
    # gema: degradado radial con faceta
    t = np.clip(d / r, 0, 1)
    col = np.zeros(d.shape + (3,), np.float32)
    inner, outer = C(170, 250, 255), C(0, 120, 190)
    col[:] = inner * (1 - t[..., None]) + outer * t[..., None]
    lsart.over(img, layer(col, aa(d - r, S)))
    hl = ellipse_d(x, y, cx - r * 0.35, cy - r * 0.4, r * 0.38, r * 0.22, rot=-0.5)
    paint(img, C(255, 255, 255), aa(hl, S) * 0.9)
    paint(img, C(255, 255, 255), aa(np.hypot(x - cx - r * 0.35, y - cy - r * 0.35) - r * 0.1, S) * 0.7)


if want("frame"):
    S = 3
    W, H = 1024 * S, 128 * S
    x, y = grid(H, W)
    img = lsart.blank(H, W)
    d_out = rrect(x, y, 40 * S, 30 * S, 984 * S, 98 * S, 34 * S)
    d_in = rrect(x, y, 66 * S, 42 * S, 958 * S, 86 * S, 22 * S)
    rim = aa(d_out, S) * (1 - aa(d_in, S))
    # sombra exterior suave
    shadow = lsart.blur(aa(d_out - 2 * S, S), 8 * S) * 0.6
    lsart.over(img, layer(C(0, 0, 0), np.roll(shadow, 4 * S, axis=0) * (1 - aa(d_in + 2 * S, S))))
    band = np.minimum(-d_out, d_in)  # distancia al borde más cercano dentro del aro
    height = np.sqrt(np.clip(band / (7 * S), 0, 1))
    diff, spec = metal_shade(lsart.blur(height, 1.5 * S) * 6 * S)
    steel = C(38, 48, 72)
    col = steel[None, None] * (0.45 + 0.9 * diff[..., None]) + C(190, 220, 255)[None, None] * spec[..., None] * 0.8
    lsart.over(img, layer(col, rim))
    # filo dorado exterior y línea aguamarina interior
    paint(img, C(225, 180, 95), aa(np.abs(d_out + 2.5 * S) - 1.0 * S, S) * rim)
    paint(img, C(110, 230, 255), aa(np.abs(d_in - 1.2 * S) - 0.9 * S, S) * 0.85)
    # sombra interior arriba del canal (da profundidad sobre el líquido)
    inside = aa(d_in, S)
    top_shadow = np.clip(1 - (y - 42 * S) / (11 * S), 0, 1) ** 1.5 * 0.55
    lsart.over(img, layer(C(2, 6, 16), inside * top_shadow))
    # remates en rombo con gema
    for cx in (54 * S, 970 * S):  # dentro de la imagen con margen (antes se cortaban)
        cy = 64 * S
        dd = (np.abs(x - cx) / (40 * S) + np.abs(y - cy) / (54 * S) - 1) * 40 * S
        sh = lsart.blur(aa(dd, S), 5 * S) * 0.6
        lsart.over(img, layer(C(0, 0, 0), np.roll(sh, 3 * S, axis=0)))
        hgt = np.sqrt(np.clip(-dd / (10 * S), 0, 1))
        df, sp = metal_shade(lsart.blur(hgt, 1.5 * S) * 8 * S)
        c2 = C(46, 56, 84)[None, None] * (0.45 + 0.9 * df[..., None]) + C(200, 230, 255)[None, None] * sp[..., None]
        lsart.over(img, layer(c2, aa(dd, S)))
        paint(img, C(230, 185, 100), aa(np.abs(dd + 2.5 * S) - 1.1 * S, S))
        # puntas pequeñas arriba y abajo
        for sgn in (-1, 1):
            ty = cy + sgn * 44 * S
            dt = (np.abs(x - cx) / (7 * S) + np.abs(y - ty) / (12 * S) - 1) * 7 * S
            paint(img, C(235, 195, 115), aa(dt, S))
        gem(img, x, y, cx, cy, 15 * S, S)
    finish(img, "Bar_Frame.png", S)

# --------------------------------------------------------------------------------------
# Líquido de la barra (en tonos claros: el color lo pone un UIGradient en Roblox)
# --------------------------------------------------------------------------------------
if want("liquid"):
    W, H = 256, 64
    x, y = grid(H, W)
    v = y / H
    lum = 0.62 + 0.3 * (1 - v)  # más claro arriba
    lum += 0.25 * np.exp(-(((v - 0.2) / 0.08) ** 2))  # banda de brillo
    swirl = fbm(H, W, 64, 24, 5, octaves=4, wrap_x=True)
    lum += (swirl - 0.5) * 0.22
    lum -= 0.18 * smooth(0.75, 1.0, v)  # fondo más oscuro
    img = lsart.blank(H, W, alpha=1.0)
    img[..., :3] = np.clip(lum, 0, 1)[..., None]
    finish(img, "Bar_Liquid.png")

if want("wave"):
    S = 4
    W, H = 128 * S, 32 * S
    x, y = grid(H, W)
    u = x / W
    surf = (18 + 4.5 * np.sin(2 * math.pi * u) + 2.0 * np.sin(4 * math.pi * u + 1.3)) * S
    d = surf - y  # >0 por encima de la superficie
    body = aa(d, S)
    img = layer(C(255, 255, 255) * 0.92, body)
    rimline = aa(np.abs(d + 1.5 * S) - 1.2 * S, S)
    paint(img, C(255, 255, 255), rimline)
    finish(img, "Bar_Wave.png", S)

# --------------------------------------------------------------------------------------
# Panel de consejos (9-slice 256x256, SliceCenter = Rect(64, 64, 192, 192))
# --------------------------------------------------------------------------------------
if want("tip"):
    S = 3
    W = H = 256 * S
    x, y = grid(H, W)
    d = rrect(x, y, 24 * S, 24 * S, 232 * S, 232 * S, 26 * S)
    img = lsart.blank(H, W)
    glow = lsart.blur(aa(np.abs(d) - 1.5 * S, S), 9 * S) * 0.7
    lsart.over(img, layer(C(70, 200, 255), glow))
    v = y / H
    fillc = C(8, 16, 38)[None, None] * (1 - v[..., None]) + C(4, 8, 22)[None, None] * v[..., None]
    lsart.over(img, layer(fillc, aa(d, S) * 0.72))
    paint(img, C(255, 255, 255), aa(np.abs(d + 5 * S) - 0.6 * S, S) * (y < 60 * S) * 0.12)
    paint(img, C(120, 230, 255), aa(np.abs(d) - 1.1 * S, S) * 0.95)
    for cx, cy in ((24 * S, 24 * S), (232 * S, 24 * S), (24 * S, 232 * S), (232 * S, 232 * S)):
        dd = (np.abs(x - cx) + np.abs(y - cy) - 7 * S)
        paint(img, C(140, 240, 255), aa(dd, S))
        paint(img, C(255, 255, 255), aa(np.hypot(x - cx, y - cy) - 1.6 * S, S) * 0.9)
    finish(img, "Tip_Frame.png", S)

# --------------------------------------------------------------------------------------
# Sprites pequeños
# --------------------------------------------------------------------------------------
if want("glow"):
    W = 128
    x, y = grid(W, W)
    r = np.hypot(x - W / 2, y - W / 2) / (W / 2)
    a = np.exp(-(r**2) * 3.2) * (1 - smooth(0.85, 1.0, r))
    finish(layer(C(255, 255, 255), a), "Soft_Glow.png")

if want("sparkle"):
    W = 128
    x, y = grid(W, W)
    dx, dy = np.abs(x - W / 2) / (W / 2), np.abs(y - W / 2) / (W / 2)
    star = np.maximum(np.exp(-dx * 9) * np.exp(-(dy**2) * 400), np.exp(-dy * 9) * np.exp(-(dx**2) * 400))
    diag = np.exp(-np.abs(dx - dy) * 30) * np.exp(-np.hypot(dx, dy) * 7) * 0.5
    core = np.exp(-(dx**2 + dy**2) * 60)
    a = np.clip(star + diag + core, 0, 1)
    finish(layer(C(255, 255, 255), a), "Sparkle.png")

if want("rays"):
    W = 1024
    x, y = grid(W, W)
    ox, oy = W * 0.5, -W * 0.08
    ang = np.arctan2(x - ox, y - oy)
    dist = np.hypot(x - ox, y - oy) / W
    rng = np.random.default_rng(7)
    a = np.zeros_like(x)
    for _ in range(14):
        c = rng.uniform(-0.9, 0.9)
        wdt = rng.uniform(0.015, 0.06)
        a += np.exp(-(((ang - c) / wdt) ** 2)) * rng.uniform(0.35, 1.0)
    a *= np.exp(-dist * 1.6) * (1 - smooth(0.7, 1.05, dist))
    finish(layer(C(255, 255, 255), np.clip(a * 0.75, 0, 1)), "Light_Rays.png")

if want("vignette"):
    W = 512
    x, y = grid(W, W)
    r = np.hypot(x / W - 0.5, y / W - 0.5) / 0.7071
    finish(layer(C(0, 0, 0), smooth(0.45, 1.05, r) ** 1.4 * 0.92), "Vignette.png")


# --------------------------------------------------------------------------------------
# Mascota slime original: cúpula de gelatina aguamarina con un brote de hojas
# --------------------------------------------------------------------------------------
def draw_mascot(size, face="happy", glass=False, sprout=True, polish=False):
    S = 2
    W = size * S
    x, y = grid(W, W)
    u, v = x / W, y / W
    cx, cy = 0.5, 0.6
    rx = 0.42
    ry = np.where(v < cy, 0.36, 0.30)
    k = (np.abs(u - cx) / rx) ** np.where(v < cy, 2.0, 3.2) + (np.abs(v - cy) / ry) ** np.where(v < cy, 2.0, 3.2)
    kk = k ** (1 / np.where(v < cy, 2.0, 3.2))
    d = (kk - 1) * 0.3 * W
    body = aa(d, S)
    img = lsart.blank(W, W)
    if sprout:
        # brote (detrás del borde superior)
        stem = ellipse_d(u * W, v * W, 0.5 * W, 0.215 * W, 0.012 * W, 0.05 * W)
        leafs = []
        for sgn in (-1, 1):
            leafs.append(ellipse_d(u * W, v * W, (0.5 + sgn * 0.06) * W, 0.17 * W, 0.065 * W, 0.03 * W, rot=sgn * 0.55))
        sprout_d = np.minimum(stem, np.minimum(*leafs))
        paint(img, C(30, 90, 60), aa(sprout_d - 3 * S, S))
        paint(img, C(120, 215, 110), aa(sprout_d, S))
        for sgn in (-1, 1):
            vein = ellipse_d(u * W, v * W, (0.5 + sgn * 0.06) * W, 0.17 * W, 0.04 * W, 0.004 * W, rot=sgn * 0.55)
            paint(img, C(170, 240, 150), aa(vein, S) * 0.8)
    if polish:
        # Cristal pulido: azul intenso con degradado suave, luz interior, borde iluminado
        # abajo (luz que atraviesa la gelatina), sombra interior fina y brillos limpios
        paint(img, C(12, 40, 110), aa(d - 4 * S, S))
        t = np.clip((v - (cy - 0.36)) / 0.66, 0, 1)
        col = C(120, 190, 255) * (1 - t[..., None]) + C(38, 112, 240) * t[..., None]
        core = np.exp(-(((u - 0.5) / 0.24) ** 2 + ((v - 0.66) / 0.15) ** 2))
        col = col + (C(185, 240, 255) - col) * core[..., None] * 0.45
        rim_top = smooth(0.86, 1.0, kk) * (1 - smooth(cy - 0.12, cy + 0.04, v))
        col = col * (1 - rim_top[..., None] * 0.35) + C(20, 70, 180) * rim_top[..., None] * 0.35
        rim_bot = smooth(0.8, 0.99, kk) * smooth(cy, cy + 0.25, v)
        col = col + (C(170, 235, 255) - col) * rim_bot[..., None] * 0.7
        lsart.over(img, layer(col, body))
        # brillo grande suave arriba a la izquierda + destello nítido + reflejo abajo
        sheen = np.exp(-((ellipse_d(u * W, v * W, 0.33 * W, 0.37 * W, 0.15 * W, 0.07 * W, rot=-0.45) / (0.05 * W)) ** 2))
        paint(img, C(255, 255, 255), np.clip(sheen, 0, 1) * 0.35 * body)
        paint(img, C(255, 255, 255), aa(ellipse_d(u * W, v * W, 0.31 * W, 0.37 * W, 0.085 * W, 0.04 * W, rot=-0.5), S) * 0.95)
        paint(img, C(255, 255, 255), aa(np.hypot(u - 0.2, v - 0.48) * W - 0.02 * W, S) * 0.9)
        paint(img, C(255, 255, 255), aa(ellipse_d(u * W, v * W, 0.7 * W, 0.86 * W, 0.1 * W, 0.016 * W, rot=-0.2), S) * 0.4)
    elif glass:
        # Aspecto de cristal como el slime del juego: interior azul intenso (45,125,250),
        # borde azul clarito, luz interior suave
        paint(img, C(14, 46, 120), aa(d - 4.5 * S, S))
        t = np.clip((v - (cy - 0.36)) / 0.66, 0, 1)
        top, bottom = C(110, 175, 255), C(45, 125, 250)
        col = top * (1 - t[..., None]) + bottom * t[..., None]
        rimk = smooth(0.78, 0.98, kk)[..., None]
        col = col * (1 - rimk * 0.6) + C(165, 225, 255) * rimk * 0.6
        core = np.exp(-(((u - 0.5) / 0.2) ** 2 + ((v - 0.64) / 0.13) ** 2))
        col = col + (C(190, 245, 255) - col) * core[..., None] * 0.5
        lsart.over(img, layer(col, body * 0.97))
    else:
        # contorno
        paint(img, C(16, 70, 130), aa(d - 4.5 * S, S))
        # cuerpo con degradado y borde más oscuro
        t = np.clip((v - (cy - 0.36)) / 0.66, 0, 1)
        top, bottom = C(165, 240, 255), C(45, 165, 235)
        col = top * (1 - t[..., None]) + bottom * t[..., None]
        edge = smooth(0.7, 1.0, kk)[..., None]
        col = col * (1 - edge * 0.35) + C(30, 120, 210) * edge * 0.35
        core = np.exp(-(((u - 0.5) / 0.22) ** 2 + ((v - 0.66) / 0.14) ** 2))
        col = col + (C(230, 255, 255) - col) * core[..., None] * 0.35
        lsart.over(img, layer(col, body))
    if not polish:
        # brillos
        paint(img, C(255, 255, 255), aa(ellipse_d(u * W, v * W, 0.3 * W, 0.4 * W, 0.09 * W, 0.045 * W, rot=-0.6), S) * 0.9)
        paint(img, C(255, 255, 255), aa(np.hypot(u - 0.21, v - 0.5) * W - 0.022 * W, S) * 0.85)
        paint(img, C(255, 255, 255), aa(ellipse_d(u * W, v * W, 0.72 * W, 0.84 * W, 0.08 * W, 0.018 * W, rot=-0.3), S) * 0.35)
    # mejillas
    for sx in (0.27, 0.73):
        m = np.exp(-(((u - sx) / 0.055) ** 2 + ((v - 0.71) / 0.028) ** 2))
        paint(img, C(255, 140, 185), m * 0.7 * body)
    if polish:
        # más detalle dentro de la gelatina: burbujitas y una franja de luz cáustica abajo
        rng_b = np.random.default_rng(12)
        for bx, by, br in ((0.24, 0.8, 0.022), (0.3, 0.86, 0.013), (0.78, 0.74, 0.018), (0.69, 0.82, 0.011), (0.58, 0.88, 0.009)):
            bd = np.hypot(u - bx, v - by) * W - br * W
            paint(img, C(200, 240, 255), aa(np.abs(bd) - 0.003 * W, S) * 0.7)
            paint(img, C(255, 255, 255), aa(np.hypot(u - bx + br * 0.35, v - by + br * 0.35) * W - br * 0.3 * W, S) * 0.8)
        caustic = (0.5 + 0.5 * np.sin(u * 38 + np.sin(v * 22) * 2)) * smooth(0.78, 0.9, v) * (1 - smooth(0.9, 0.97, v))
        paint(img, C(200, 245, 255), caustic * body * 0.22)
        del rng_b
    if face == "closed":
        # ojos cerrados de felicidad: dos arcos hacia arriba "^ ^" (sin boca abierta)
        for ex in (0.385, 0.615):
            arc = [(ex * W + math.cos(a) * 0.055 * W, 0.6 * W - math.sin(a) * 0.034 * W) for a in np.linspace(0.15, math.pi - 0.15, 40)]
            stroke_path(img, arc, 0.016 * W, C(18, 26, 58), S)
        dm = np.hypot(u - 0.5, v - 0.655) * W - 0.034 * W
        smile = aa(np.abs(dm) - 0.006 * W, S) * (v > 0.665)
        paint(img, C(18, 26, 58), smile)
        img = lsart.downsample(img, S)
        return lsart.crop_to_content(img, margin=2)
    # ojos grandes
    for ex in (0.385, 0.615):
        de = ellipse_d(u * W, v * W, ex * W, 0.6 * W, 0.052 * W, 0.078 * W)
        paint(img, C(22, 30, 64), aa(de, S))
        iris = ellipse_d(u * W, v * W, ex * W, 0.625 * W, 0.04 * W, 0.04 * W)
        paint(img, C(40, 90, 160), aa(iris, S) * aa(de, S) * 0.8)
        paint(img, C(255, 255, 255), aa(np.hypot(u - ex + 0.016, v - 0.575) * W - 0.022 * W, S))
        paint(img, C(255, 255, 255), aa(np.hypot(u - ex - 0.018, v - 0.64) * W - 0.01 * W, S))
    if face == "surprised":
        # boquita en "o"
        mouth = aa(ellipse_d(u * W, v * W, 0.5 * W, 0.705 * W, 0.024 * W, 0.03 * W), S)
        paint(img, C(70, 20, 45), mouth)
        paint(img, C(255, 120, 150), aa(ellipse_d(u * W, v * W, 0.5 * W, 0.72 * W, 0.014 * W, 0.012 * W), S) * mouth)
    else:
        # boca sonriente con lengüita
        dm = np.hypot(u - 0.5, v - 0.672) * W - 0.04 * W
        mouth = aa(dm, S) * (v > 0.672)
        paint(img, C(70, 20, 45), mouth)
        tongue = np.hypot(u - 0.5, v - 0.712) * W - 0.022 * W
        paint(img, C(255, 120, 150), aa(tongue, S) * mouth)
    img = lsart.downsample(img, S)
    return lsart.crop_to_content(img, margin=2)


if want("mascot3"):
    finish(draw_mascot(512, sprout=False, polish=True), "Slime_Mascot_v3.png")

if want("mascot2"):
    finish(draw_mascot(512, glass=True), "Slime_Mascot_v2.png")

if want("mascot"):
    finish(draw_mascot(512), "Slime_Mascot.png")


# Mascota sorprendida con un "!" de gelatina, para el panel de consejos
def exclamation(H, W, x0, y0, h):
    x, y = grid(H, W)
    img = lsart.blank(H, W)
    # palo que se estrecha hacia abajo (cápsula de radio variable), algo inclinado
    ax, ay = x0, y0 + h * 0.1
    bx, by = x0 - h * 0.1, y0 + h * 0.66
    vx, vy = bx - ax, by - ay
    t = np.clip(((x - ax) * vx + (y - ay) * vy) / (vx * vx + vy * vy), 0, 1)
    px, py = ax + vx * t, ay + vy * t
    bar_d = np.hypot(x - px, y - py) - (h * 0.1 * (1 - t) + h * 0.03 * t)
    dot_d = np.hypot(x - (x0 - h * 0.13), y - (y0 + h * 0.84)) - h * 0.075
    shape = np.minimum(bar_d, dot_d)
    paint(img, C(16, 70, 130), aa(shape - 4, 1))
    t = np.clip((y - y0) / h, 0, 1)[..., None]
    col = C(190, 245, 255) * (1 - t) + C(70, 185, 240) * t
    lsart.over(img, layer(col, aa(shape, 1)))
    hl = ellipse_d(x, y, x0 + h * 0.02, y0 + h * 0.22, h * 0.03, h * 0.11, rot=0.18)
    paint(img, C(255, 255, 255), aa(hl, 1) * 0.85)
    paint(img, C(255, 255, 255), aa(np.hypot(x - (x0 - h * 0.15), y - (y0 + h * 0.82)) - h * 0.022, 1) * 0.9)
    return img


if want("tipicon"):
    body = draw_mascot(400, face="surprised")
    bh, bw = body.shape[:2]
    H, W = int(bh * 1.55), int(bw * 1.3)
    canvas = lsart.blank(H, W)
    lsart.over(canvas, exclamation(H, W, W * 0.84, H * 0.03, H * 0.48))
    lsart.over(canvas, body, 0, H - bh)
    finish(lsart.crop_to_content(canvas, margin=2), "Tip_Mascot.png")


# --------------------------------------------------------------------------------------
# Fondos: valle de fantasía estilo anime (de día y al atardecer)
# --------------------------------------------------------------------------------------
def ridge_mask(H, ys):
    yy = np.arange(H, dtype=np.float32)[:, None] + 0.5
    return np.clip(yy - ys[None, :] + 0.5, 0, 1)


def vgrad(H, W, stops):
    v = (np.arange(H, dtype=np.float32) + 0.5) / H
    out = np.zeros((H, W, 3), np.float32)
    pos = [s[0] for s in stops]
    for ch in range(3):
        col = np.interp(v, pos, [s[1][ch] for s in stops])
        out[..., ch] = col[:, None]
    return out


def landscape(dusk):
    W, H = 2048, 1152
    x, y = grid(H, W)
    u, v = x / W, y / H
    P = (
        dict(
            sky=[(0, C(34, 28, 80)), (0.35, C(110, 70, 140)), (0.55, C(235, 140, 130)), (0.62, C(255, 190, 140))],
            sun=(0.68, 0.5, C(255, 190, 120)),
            cloud_lo=C(120, 80, 140), cloud_hi=C(255, 175, 160),
            far=C(110, 85, 150), mid=C(70, 62, 120), plain=C(70, 75, 115), hill=C(38, 66, 92),
            meadow_top=C(36, 84, 92), meadow_bot=C(14, 36, 50), haze=C(220, 150, 160), snow=C(250, 200, 210),
        )
        if dusk
        else dict(
            sky=[(0, C(64, 128, 214)), (0.35, C(120, 175, 230)), (0.58, C(220, 236, 244)), (0.62, C(235, 244, 246))],
            sun=(0.8, 0.16, C(255, 250, 225)),
            cloud_lo=C(176, 196, 222), cloud_hi=C(255, 255, 255),
            far=C(150, 178, 215), mid=C(98, 150, 155), plain=C(160, 196, 128), hill=C(92, 166, 92),
            meadow_top=C(132, 206, 96), meadow_bot=C(66, 140, 56), haze=C(215, 232, 242), snow=C(245, 250, 255),
        )
    )
    img = lsart.blank(H, W, alpha=1.0)
    img[..., :3] = vgrad(H, W, P["sky"])
    sx, sy, sc = P["sun"]
    dsun = np.hypot((u - sx) * W / H, v - sy)
    img[..., :3] += sc * (np.exp(-((dsun / 0.05) ** 2)) * 0.9 + np.exp(-((dsun / 0.25) ** 2)) * 0.35)[..., None]
    if dusk:  # estrellas
        rng = np.random.default_rng(3)
        for _ in range(260):
            px, py = rng.uniform(0, W), rng.uniform(0, H * 0.4) ** 1.0
            stamp(img, px, py, rng.uniform(1.2, 3.2), C(255, 250, 235), alpha=rng.uniform(0.4, 1.0) * (1 - py / (H * 0.45)))
    # nubes (dos capas, alargadas)
    for seed, cy0, cy1, cell, op in ((11, 0.0, 0.34, 300, 0.95), (23, 0.12, 0.42, 180, 0.8)):
        n = fbm(H, W, cell * 2.6, cell * 0.55, seed, octaves=6)
        band = smooth(cy0, cy0 + 0.08, v) * (1 - smooth(cy1 - 0.12, cy1, v))
        cov = smooth(0.46, 0.62, n) * band
        shade = smooth(0.52, 0.85, n)[..., None]
        col = P["cloud_lo"] * (1 - shade) + P["cloud_hi"] * shade
        lsart.over(img, layer(col, cov * op))
    # montañas: picos sueltos (perfil de "tiendas" suavizado) + detalle, caras al sol más claras
    xs_ = np.arange(W, dtype=np.float32)

    def blur1(a, r):
        k = np.ones(int(r) * 2 + 1, np.float32) / (int(r) * 2 + 1)
        return np.convolve(np.pad(a, int(r), mode="edge"), k, mode="valid")

    def mountains(base, count, hmin, hmax, wmin, wmax, seed, color, haze_k, snow=False):
        rng = np.random.default_rng(seed)
        prof = np.zeros(W, np.float32)
        for c in np.linspace(-0.05, 1.05, count) + rng.uniform(-0.04, 0.04, count):
            h = rng.uniform(hmin, hmax)
            w = rng.uniform(wmin, wmax) * W
            prof = np.maximum(prof, h * np.clip(1 - np.abs(xs_ - c * W) / w, 0, 1) ** 1.25)
        prof = blur1(prof, 10)
        prof += (noise1d(W, 40, seed + 1, octaves=4) - 0.5) * 0.018 * (prof / max(hmax, 1e-3) + 0.3)
        ys = (base - prof) * H
        m = ridge_mask(H, ys)
        slope = np.gradient(blur1(ys, 18))
        light = (0.5 + 0.5 * np.tanh(slope * 0.9))[None, :]  # baja hacia la derecha = cara al sol
        depth = np.clip((y - ys[None, :]) / (H * 0.2), 0, 1)
        streak = fbm(H, W, 10, 90, seed + 3, octaves=3)
        col = color[None, None] * (0.78 + 0.38 * light[..., None] + 0.08 * (streak[..., None] - 0.5))
        col = col * (1 - 0.12 * depth[..., None])
        col = col * (1 - haze_k) + P["haze"] * haze_k * (0.7 + 0.3 * depth[..., None])
        if snow:
            rel = prof / hmax
            line = H * (0.035 + 0.05 * smooth(0.5, 1.0, rel)) * (0.8 + 0.4 * noise1d(W, 25, seed + 5, octaves=3))
            cap = (1 - smooth(line * 0.85, line, y - ys[None, :])[...]) * smooth(0.45, 0.7, rel)[None, :]
            col = col + (P["snow"] - col) * (cap * (0.55 + 0.45 * light))[..., None]
        lsart.over(img, layer(col, m))
        return ys

    mountains(0.5, 7, 0.16, 0.3, 0.12, 0.2, 31, P["far"], 0.4, snow=True)
    mountains(0.57, 9, 0.05, 0.12, 0.08, 0.15, 37, P["mid"], 0.2)
    # llanura con pueblo y castillo a lo lejos
    plain_y = np.full(W, 0.6 * H)
    m = ridge_mask(H, plain_y)
    pc = P["plain"][None, None] * (1 + 0.12 * (fbm(H, W, 200, 30, 41) - 0.5))[..., None]
    lsart.over(img, layer(pc * (1 - 0.3) + P["haze"] * 0.3, m))
    rng = np.random.default_rng(9)
    roof_cols = [C(190, 110, 90), C(170, 120, 110), C(120, 110, 130)]
    for _ in range(320):
        hx = rng.normal(0.58, 0.12) * W
        hy = rng.uniform(0.603, 0.64) * H
        hw, hh = rng.uniform(6, 14), rng.uniform(5, 9)
        x0, y0 = int(hx), int(hy)
        house = lsart.blank(int(hh * 2) + 2, int(hw) + 2)
        house[int(hh):, :, :3] = P["haze"] * 0.5 + C(235, 225, 210) * 0.5
        house[int(hh):, :, 3] = 0.8
        house[: int(hh), :, :3] = roof_cols[rng.integers(0, 3)] * 0.7 + P["haze"] * 0.3
        house[: int(hh), :, 3] = 0.8
        lsart.over(img, house, x0, y0)
        if dusk and rng.random() < 0.45:
            stamp(img, hx + hw / 2, hy + hh * 1.5, 2.2, C(255, 200, 110))
            stamp(img, hx + hw / 2, hy + hh * 1.5, 7, C(255, 170, 80), alpha=0.25, softness=1.0)
    # castillo
    cxc, base = 0.66 * W, 0.605 * H
    castle_col = P["haze"] * 0.45 + C(235, 232, 240) * 0.55
    roof = P["haze"] * 0.3 + C(70, 110, 190) * 0.7
    for dx, tw, th in ((-46, 22, 78), (0, 34, 120), (46, 22, 90), (-24, 60, 50), (24, 60, 56)):
        xx0 = int(cxc + dx - tw / 2)
        piece = lsart.blank(int(th), int(tw), castle_col, 1.0)
        lsart.over(img, piece, xx0, int(base - th))
        if tw < 40:
            rx_, ry_ = grid(int(th * 0.5), int(tw) + 8)
            tri = np.abs(rx_ - (tw + 8) / 2) * (th * 0.5) / ((tw + 8) / 2) < ry_
            lsart.over(img, layer(roof, tri.astype(np.float32)), xx0 - 4, int(base - th - th * 0.5))
    if dusk:
        for wy in range(3):
            stamp(img, cxc, base - 100 + wy * 26, 2.6, C(255, 210, 120))
    # colinas cercanas
    n = noise1d(W, 380, 53, octaves=6)
    hill_y = (0.7 - 0.07 * n) * H
    m = ridge_mask(H, hill_y)
    tex = fbm(H, W, 90, 60, 57, octaves=5)
    hc = P["hill"][None, None] * (0.85 + 0.3 * tex[..., None])
    depth = np.clip((y - hill_y[None, :]) / (H * 0.12), 0, 1)[..., None]
    hc = hc * (1 - 0.2 * depth) + P["haze"] * 0.12
    lsart.over(img, layer(hc, m))
    # arboledas: copas redondas en grupos sobre la cresta de las colinas
    rng = np.random.default_rng(61)
    clump = noise1d(W, 160, 63, octaves=3)
    for _ in range(700):
        tx = rng.uniform(0, W)
        if clump[int(tx)] < 0.52:
            continue
        ty = hill_y[int(tx)] + rng.uniform(-4, 30)
        r = rng.uniform(7, 15)
        stamp(img, tx, ty + 3, r, P["hill"] * 0.45, alpha=0.9, softness=0.2)
        stamp(img, tx - r * 0.25, ty, r * 0.8, P["hill"] * 0.75, alpha=0.9, softness=0.3)
    # pradera delantera (sube a la izquierda para la mascota)
    n = noise1d(W, 420, 67, octaves=6)
    jag = noise1d(W, 6, 71, octaves=2) * 10
    meadow_y = (0.83 - 0.05 * n - 0.1 * np.exp(-(((np.arange(W) / W) - 0.2) / 0.16) ** 2)) * H + jag
    m = ridge_mask(H, meadow_y)
    depth = np.clip((y - meadow_y[None, :]) / (H * 0.25), 0, 1)[..., None]
    mc = P["meadow_top"] * (1 - depth) + P["meadow_bot"] * depth
    blades = fbm(H, W, 5, 70, 73, octaves=3)
    mc = mc * (0.82 + 0.36 * blades[..., None])
    lsart.over(img, layer(mc, m))
    # flores / luciérnagas
    rng = np.random.default_rng(19)
    flower_cols = (
        [C(120, 240, 255), C(200, 150, 255), C(150, 255, 210)]
        if dusk
        else [C(250, 140, 190), C(255, 225, 90), C(255, 255, 255), C(200, 160, 255)]
    )
    for _ in range(900):
        fx = rng.uniform(0, W)
        top = meadow_y[min(W - 1, int(fx))]
        fy = top + (H - top) * rng.random() ** 1.6
        if fy < top + 6:
            continue
        near = (fy - top) / (H - top)
        r = 2 + near * 9 * rng.uniform(0.6, 1.2)
        col = flower_cols[rng.integers(0, len(flower_cols))]
        if dusk:
            stamp(img, fx, fy, r * 2.5, col, alpha=0.25, softness=1.0)
        stamp(img, fx, fy, r, col, alpha=0.95)
        stamp(img, fx, fy, r * 0.35, C(255, 230, 120) if not dusk else C(255, 255, 255))
    if dusk:
        for _ in range(70):
            fx, fy = rng.uniform(0, W), rng.uniform(0.55, 0.95) * H
            stamp(img, fx, fy, 16, C(220, 255, 140), alpha=0.25, softness=1.0)
            stamp(img, fx, fy, 3, C(240, 255, 190))
    # flores grandes desenfocadas en primer plano
    rng = np.random.default_rng(29)
    fg = lsart.blank(H, W)
    for _ in range(14):
        fx = rng.choice([rng.uniform(0, 0.3), rng.uniform(0.7, 1.0)]) * W
        fy = rng.uniform(0.9, 1.05) * H
        stamp(fg, fx, fy, rng.uniform(25, 60), flower_cols[rng.integers(0, len(flower_cols))], alpha=0.9)
    fg = lsart.blur(fg, 14)
    lsart.over(img, fg)
    # rayos de sol
    ang = np.arctan2(u - sx, v - sy)
    rays = np.zeros_like(u)
    rr = np.random.default_rng(5)
    for _ in range(10):
        c = rr.uniform(-1.6, 1.6)
        rays += np.exp(-(((ang - c) / rr.uniform(0.02, 0.06)) ** 2)) * rr.uniform(0.4, 1)
    rays *= np.exp(-dsun * 2.2) * (0.12 if not dusk else 0.08)
    img[..., :3] = np.clip(img[..., :3] + sc * rays[..., None], 0, 1)
    img[..., 3] = 1
    return lsart.downsample(img, 2)


if want("bg"):
    finish(landscape(False), "BG_Valley_Day.png")
    finish(landscape(True), "BG_Valley_Dusk.png")

print("UI_OK")

# Silueta blanca del logo (para el destello que lo recorre en Roblox)
if want("shine"):
    lg = lsart.load(os.path.join(OUT, "Logo_SlimeAscension_v2.png"))
    a = smooth(0.55, 0.9, lg[..., 3])
    finish(layer(C(255, 255, 255), a), "Logo_Shine.png")
    print("UI_OK")

# --------------------------------------------------------------------------------------
# Fondo en bucle tranquilo: nebulosa azul/morada con estrellas + niebla repetible
# --------------------------------------------------------------------------------------
if want("nebula"):
    W, H = 2048, 1152
    x, y = grid(H, W)
    u, v = x / W, y / H
    img = lsart.blank(H, W, alpha=1.0)
    base = C(10, 14, 46) * (1 - v[..., None]) + C(20, 10, 44) * v[..., None]
    img[..., :3] = base
    # nubes de nebulosa (tres colores mezclados con ruido suave)
    for seed, col, k, cx_, cy_ in (
        (11, C(40, 90, 200), 0.55, 0.3, 0.35),
        (23, C(120, 60, 190), 0.5, 0.72, 0.55),
        (37, C(40, 170, 220), 0.35, 0.55, 0.25),
    ):
        n = fbm(H, W, 520, 360, seed, octaves=6)
        focus = np.exp(-(((u - cx_) / 0.45) ** 2 + ((v - cy_) / 0.4) ** 2))
        m = smooth(0.4, 0.8, n) * focus * k
        img[..., :3] = img[..., :3] * (1 - m[..., None]) + col * m[..., None]
    # resplandor suave detrás del logo
    glow = np.exp(-(((u - 0.5) / 0.28) ** 2 + ((v - 0.36) / 0.3) ** 2)) * 0.22
    img[..., :3] += C(80, 170, 255) * glow[..., None]
    # estrellas: muchas pequeñas y unas pocas brillantes con destello
    rng = np.random.default_rng(5)
    stars = np.zeros((H, W), np.float32)
    ys_ = rng.integers(0, H, 2600)
    xs2 = rng.integers(0, W, 2600)
    stars[ys_, xs2] = rng.uniform(0.25, 1.0, 2600) ** 2
    stars = np.clip(lsart.blur(stars, 1.2) * 6, 0, 1)
    img[..., :3] += stars[..., None] * C(220, 235, 255)
    for _ in range(18):
        sx, sy = rng.uniform(0, W), rng.uniform(0, H * 0.8)
        dx, dy = np.abs(x - sx), np.abs(y - sy)
        sp = (np.exp(-dx / 3) * np.exp(-(dy / 26) ** 2) + np.exp(-dy / 3) * np.exp(-(dx / 26) ** 2)) * 0.7
        sp += np.exp(-((dx**2 + dy**2) / 18))
        img[..., :3] += np.clip(sp, 0, 1)[..., None] * C(200, 230, 255) * rng.uniform(0.5, 1.0)
    # viñeta suave
    r = np.hypot(u - 0.5, (v - 0.45) * 1.2)
    img[..., :3] *= (1 - smooth(0.35, 0.85, r) * 0.55)[..., None]
    img[..., :3] = np.clip(img[..., :3], 0, 1)
    finish(lsart.downsample(img, 2), "BG_Nebula.png")

if want("fog"):
    W, H = 512, 256
    n = fbm(H, W, 128, 64, 91, octaves=5, wrap_x=True)
    x, y = grid(H, W)
    band = np.exp(-(((y / H) - 0.55) / 0.3) ** 2)
    a = smooth(0.42, 0.8, n) * band * 0.55
    finish(layer(C(255, 255, 255), a), "Fog_Tile.png")


# --------------------------------------------------------------------------------------
# Cabecera "TIP": placa oscura con borde de oro y aguamarina, filigranas a los lados y
# letras de oro en 3D (sprites/text_tip.png, de render_text.py)
# --------------------------------------------------------------------------------------
def stroke_path(img, pts, width, color, S, alpha=1.0):
    """Trazo grueso a lo largo de una lista de puntos (círculos encadenados)."""
    H_, W_ = img.shape[:2]
    mask = np.zeros((H_, W_), np.float32)
    x, y = grid(H_, W_)
    xs_ = np.array([p[0] for p in pts])
    ys_ = np.array([p[1] for p in pts])
    x0, x1 = int(max(0, xs_.min() - width * 2)), int(min(W_, xs_.max() + width * 2))
    y0, y1 = int(max(0, ys_.min() - width * 2)), int(min(H_, ys_.max() + width * 2))
    sub_x, sub_y = x[y0:y1, x0:x1], y[y0:y1, x0:x1]
    m = np.zeros_like(sub_x)
    for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
        vx, vy = bx - ax, by - ay
        L2 = vx * vx + vy * vy + 1e-6
        t = np.clip(((sub_x - ax) * vx + (sub_y - ay) * vy) / L2, 0, 1)
        dd = np.hypot(sub_x - ax - vx * t, sub_y - ay - vy * t)
        m = np.maximum(m, aa(dd - width / 2, S))
    mask[y0:y1, x0:x1] = m
    paint(img, color, mask * alpha)


def scroll_curl(cx, cy, r0, turns, direction, n=90):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        a = t * turns * 2 * math.pi
        r = r0 * (1 - t * 0.85)
        pts.append((cx + direction * math.cos(a + math.pi) * r, cy - math.sin(a + math.pi) * r))
    return pts


if want("tipheader"):
    S = 2
    W, H = 640 * S, 150 * S
    x, y = grid(H, W)
    img = lsart.blank(H, W)
    cx, cy = W / 2, H / 2
    pw, ph = 150 * S, 40 * S  # medio ancho / medio alto de la placa
    # placa hexagonal alargada
    plate = (np.abs(x - cx) / pw + np.abs(y - cy) / (ph * 3.2)) - 1
    plate = np.maximum(plate * pw, np.abs(y - cy) - ph)
    glow = lsart.blur(aa(plate + 4 * S, S), 10 * S)
    paint(img, C(70, 200, 255), glow * 0.45)
    paint(img, C(200, 150, 70), aa(plate - 3 * S, S))
    v = (y - (cy - ph)) / (2 * ph)
    fillc = C(22, 32, 70)[None, None] * (1 - v[..., None]) + C(6, 10, 30)[None, None] * v[..., None]
    lsart.over(img, layer(fillc, aa(plate, S)))
    paint(img, C(255, 222, 140), aa(np.abs(plate + 1 * S) - 0.9 * S, S))
    paint(img, C(110, 230, 255), aa(np.abs(plate + 6 * S) - 0.7 * S, S) * 0.9)
    # filigranas: línea dorada que sale de la placa y acaba en una espiral + rombo
    for sgn in (-1, 1):
        start = cx + sgn * (pw + 4 * S)
        end = cx + sgn * 285 * S
        line = [(start + (end - start) * t, cy + math.sin(t * math.pi) * -6 * S) for t in np.linspace(0, 1, 40)]
        stroke_path(img, line, 3 * S, C(230, 190, 105), S)
        curl = scroll_curl(end, cy - 9 * S, 13 * S, 1.3, sgn)
        stroke_path(img, curl, 2.6 * S, C(230, 190, 105), S)
        low = [(start + (end - start) * t * 0.7, cy + 10 * S + math.sin(t * math.pi) * 4 * S) for t in np.linspace(0, 1, 30)]
        stroke_path(img, low, 1.6 * S, C(200, 160, 90), S, 0.85)
        dx = cx + sgn * (pw * 0.55 + 165 * S)
        dd = np.abs(x - dx) + np.abs(y - cy) * 1.3 - 7 * S
        paint(img, C(140, 240, 255), aa(dd, S))
        paint(img, C(255, 255, 255), aa(np.hypot(x - dx, y - cy) - 1.5 * S, S))
    # letras doradas con contorno oscuro y brillo cálido
    txt = lsart.crop_to_content(lsart.load(os.path.join(REPO, "art", "loading_screen", "sprites", "text_tip.png")), margin=2)
    th = int(54 * S)
    txt = lsart.resize(txt, int(txt.shape[1] * th / txt.shape[0]), th)
    pad_ = 10 * S
    t2 = lsart.pad(txt, pad_)
    a = t2[..., 3]
    outline = lsart.dilate(a, 2.5 * S)
    warm = lsart.blur(lsart.dilate(a, 3 * S), 6 * S) * 0.6
    combo = layer(C(255, 200, 90), warm)
    lsart.over(combo, layer(C(30, 16, 6), outline))
    lsart.over(combo, t2)
    lsart.over(img, combo, int(cx - combo.shape[1] / 2), int(cy - combo.shape[0] / 2 + 1 * S))
    finish(img, "Tip_Header.png", S)


# --------------------------------------------------------------------------------------
# Panel de consejos premium (9-slice 256x256, SliceCenter Rect(64, 64, 192, 192)):
# cristal oscuro translúcido, borde de oro + filete aguamarina, esquinas con gema
# --------------------------------------------------------------------------------------
if want("tipframe2"):
    S = 3
    W = H = 256 * S
    x, y = grid(H, W)
    img = lsart.blank(H, W)
    d = rrect(x, y, 30 * S, 30 * S, 226 * S, 226 * S, 18 * S)
    paint(img, C(60, 190, 255), lsart.blur(aa(np.abs(d) - 2 * S, S), 8 * S) * 0.5)
    v = y / H
    fillc = C(16, 26, 60)[None, None] * (1 - v[..., None]) + C(5, 9, 26)[None, None] * v[..., None]
    lsart.over(img, layer(fillc, aa(d, S) * 0.84))
    # reflejo de cristal arriba
    paint(img, C(255, 255, 255), aa(d, S) * np.clip(1 - (y - 30 * S) / (40 * S), 0, 1) * 0.06)
    paint(img, C(215, 172, 92), aa(np.abs(d + 1.2 * S) - 1.3 * S, S))
    paint(img, C(255, 232, 160), aa(np.abs(d + 0.6 * S) - 0.4 * S, S) * 0.8)
    paint(img, C(110, 230, 255), aa(np.abs(d + 6 * S) - 0.7 * S, S) * 0.85)
    for cx_, cy_ in ((30, 30), (226, 30), (30, 226), (226, 226)):
        cx_, cy_ = cx_ * S, cy_ * S
        sx_, sy_ = (1 if cx_ < W / 2 else -1), (1 if cy_ < H / 2 else -1)
        # escuadra de filigrana a lo largo de los dos bordes
        stroke_path(img, [(cx_ + sx_ * 10 * S, cy_ + sy_ * 4 * S), (cx_ + sx_ * 30 * S, cy_ + sy_ * 4 * S)], 1.4 * S, C(240, 200, 120), S)
        stroke_path(img, [(cx_ + sx_ * 4 * S, cy_ + sy_ * 10 * S), (cx_ + sx_ * 4 * S, cy_ + sy_ * 30 * S)], 1.4 * S, C(240, 200, 120), S)
        dd = np.abs(x - cx_) + np.abs(y - cy_) - 10 * S
        paint(img, C(30, 20, 10), aa(dd - 1.5 * S, S))
        paint(img, C(225, 182, 100), aa(dd, S))
        paint(img, C(120, 235, 255), aa(np.abs(x - cx_) + np.abs(y - cy_) - 5 * S, S))
        paint(img, C(255, 255, 255), aa(np.hypot(x - cx_ + 1.2 * S, y - cy_ + 1.2 * S) - 1.2 * S, S))
    finish(img, "Tip_Frame_v2.png", S)

# Mascota v4: más detalle (burbujas, luz cáustica) y ojos cerrados de felicidad "^ ^"
if want("mascot4"):
    finish(draw_mascot(512, face="closed", sprout=False, polish=True), "Slime_Mascot_v4.png")

# Logo en alta calidad: render a más resolución, recorte exacto, 1024 px y un enfoque suave
if want("logo3"):
    src = lsart.load(os.path.join(REPO, "art", "logo_concepts", "Concept_B_Ascension_HQ_logo.png"))
    a = src[..., 3]
    ys, xs = np.where(a > 0.03)
    crop = src[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]
    h, w = crop.shape[:2]
    side = max(h, w)
    sq = lsart.blank(side, side)
    lsart.over(sq, crop, (side - w) // 2, (side - h) // 2)
    sq = lsart.resize(sq, 1024, 1024)
    # máscara de enfoque suave (solo el color; el alfa queda igual)
    soft = lsart.blur(sq[..., :3], 2.0)
    sq[..., :3] = np.clip(sq[..., :3] + (sq[..., :3] - soft) * 0.6, 0, 1)
    finish(sq, "Logo_SlimeAscension_v3.png")
    finish(layer(C(255, 255, 255), smooth(0.55, 0.9, sq[..., 3])), "Logo_Shine_v3.png")


# --------------------------------------------------------------------------------------
# Slime de Slime Ascension (diseño original): gelatina cian/azul con un "núcleo de
# ascensión" (cristal aguamarina que brilla dentro), sin boca. Dos caras para animar:
#   neutral = ojos alargados expresivos · happy = ojos cerrados "^ ^"
# --------------------------------------------------------------------------------------
def draw_core_slime(size, face):
    S = 2
    W = size * S
    x, y = grid(W, W)
    u, v = x / W, y / W
    cx, cy = 0.5, 0.6
    rx = 0.43
    p_ = np.where(v < cy, 2.0, 3.4)
    ry = np.where(v < cy, 0.37, 0.29)
    k = (np.abs(u - cx) / rx) ** p_ + (np.abs(v - cy) / ry) ** p_
    kk = k ** (1 / p_)
    d = (kk - 1) * 0.3 * W
    body = aa(d, S)
    img = lsart.blank(W, W)
    # contorno fino azul oscuro
    paint(img, C(10, 44, 104), aa(d - 3.5 * S, S))
    # cuerpo: cian arriba -> azul profundo abajo, con profundidad interior
    t = np.clip((v - (cy - 0.37)) / 0.66, 0, 1)
    col = C(120, 220, 255) * (1 - t[..., None]) + C(30, 110, 230) * t[..., None]
    depth = np.exp(-(((u - 0.5) / 0.3) ** 2 + ((v - 0.72) / 0.16) ** 2))
    col = col * (1 - depth[..., None] * 0.18)
    rim_bot = smooth(0.8, 0.99, kk) * smooth(cy - 0.02, cy + 0.25, v)
    col = col + (C(175, 240, 255) - col) * rim_bot[..., None] * 0.75
    rim_top = smooth(0.86, 1.0, kk) * (1 - smooth(cy - 0.12, cy + 0.04, v))
    col = col * (1 - rim_top[..., None] * 0.3) + C(20, 80, 190) * rim_top[..., None] * 0.3
    lsart.over(img, layer(col, body * 0.97))
    # núcleo de ascensión: rombo de cristal con halo, en la parte baja del cuerpo
    gx, gy = 0.6, 0.79
    halo = np.exp(-(((u - gx) / 0.13) ** 2 + ((v - gy) / 0.07) ** 2))
    paint(img, C(170, 255, 250), halo * 0.45 * body)
    gd = (np.abs(u - gx) / 0.034 + np.abs(v - gy) / 0.05 - 1) * 0.034 * W
    paint(img, C(20, 120, 150), aa(gd + 0.004 * W, S) * 0.6)
    gcol = C(230, 255, 255) * (1 - np.clip((v - (gy - 0.05)) / 0.1, 0, 1))[..., None] + C(60, 220, 230) * np.clip((v - (gy - 0.05)) / 0.1, 0, 1)[..., None]
    lsart.over(img, layer(gcol, aa(gd, S) * 0.75))
    facet = (np.abs(u - gx) / 0.034 + np.abs(v - gy) / 0.05 - 1) * 0.034 * W
    paint(img, C(255, 255, 255), aa(facet, S) * (u < gx) * (v < gy) * 0.6)
    # brillos de cristal: lámina suave grande, destello nítido, puntito y reflejo inferior
    sheen = np.exp(-((ellipse_d(u * W, v * W, 0.33 * W, 0.37 * W, 0.15 * W, 0.07 * W, rot=-0.45) / (0.05 * W)) ** 2))
    paint(img, C(255, 255, 255), np.clip(sheen, 0, 1) * 0.3 * body)
    paint(img, C(255, 255, 255), aa(ellipse_d(u * W, v * W, 0.31 * W, 0.37 * W, 0.085 * W, 0.038 * W, rot=-0.5), S) * 0.95)
    paint(img, C(255, 255, 255), aa(np.hypot(u - 0.2, v - 0.48) * W - 0.019 * W, S) * 0.9)
    paint(img, C(255, 255, 255), aa(ellipse_d(u * W, v * W, 0.72 * W, 0.87 * W, 0.1 * W, 0.014 * W, rot=-0.2), S) * 0.4)
    # mejillas muy suaves
    for sx_ in (0.26, 0.74):
        m = np.exp(-(((u - sx_) / 0.05) ** 2 + ((v - 0.66) / 0.025) ** 2))
        paint(img, C(255, 150, 200), m * 0.55 * body)
    ink = C(14, 22, 52)
    if face == "happy":
        for ex in (0.375, 0.625):
            arc = [(ex * W + math.cos(a) * 0.058 * W, 0.585 * W - math.sin(a) * 0.036 * W) for a in np.linspace(0.12, math.pi - 0.12, 40)]
            stroke_path(img, arc, 0.018 * W, ink, S)
    else:
        for ex in (0.375, 0.625):
            de = ellipse_d(u * W, v * W, ex * W, 0.575 * W, 0.036 * W, 0.068 * W)
            paint(img, ink, aa(de, S))
            iris = ellipse_d(u * W, v * W, ex * W, 0.6 * W, 0.026 * W, 0.034 * W)
            paint(img, C(40, 120, 200), aa(iris, S) * aa(de, S) * 0.85)
            paint(img, C(255, 255, 255), aa(np.hypot(u - ex + 0.012, v - 0.548) * W - 0.016 * W, S))
            paint(img, C(255, 255, 255), aa(np.hypot(u - ex - 0.012, v - 0.61) * W - 0.007 * W, S))
    img = lsart.downsample(img, S)
    return img


if want("coreslime"):
    imgs = {f: draw_core_slime(512, f) for f in ("neutral", "happy")}
    # mismo recorte para las dos caras (para poder cambiarlas sin que salte)
    a = np.maximum(imgs["neutral"][..., 3], imgs["happy"][..., 3])
    ys, xs = np.where(a > 0.004)
    y0, y1, x0, x1 = max(0, ys.min() - 2), ys.max() + 3, max(0, xs.min() - 2), xs.max() + 3
    for f, im in imgs.items():
        finish(im[y0:y1, x0:x1].copy(), "Slime_" + f.capitalize() + ".png")


# --------------------------------------------------------------------------------------
# Slime de la pantalla de carga, versión refinada (diseño original): más gelatina
# (silueta orgánica algo irregular, translucidez, brillos marcados), ojos cerrados con
# trazo de anime que se afina en las puntas y una pestañita, rubor más visible, sin boca.
# --------------------------------------------------------------------------------------
def tapered_stroke(img, pts, w_mid, w_end, color, S):
    """Trazo que es grueso en el centro y fino en las puntas (pincelada)."""
    H_, W_ = img.shape[:2]
    xs_ = np.array([p[0] for p in pts])
    ys_ = np.array([p[1] for p in pts])
    pad_ = w_mid * 2
    x0, x1 = int(max(0, xs_.min() - pad_)), int(min(W_, xs_.max() + pad_))
    y0, y1 = int(max(0, ys_.min() - pad_)), int(min(H_, ys_.max() + pad_))
    gx, gy = grid(y1 - y0, x1 - x0)
    gx, gy = gx + x0, gy + y0
    m = np.zeros_like(gx)
    n = len(pts)
    for i in range(n - 1):
        (ax, ay), (bx, by) = pts[i], pts[i + 1]
        t_mid = (i + 0.5) / (n - 1)
        width = w_end + (w_mid - w_end) * math.sin(math.pi * t_mid) ** 0.8
        vx, vy = bx - ax, by - ay
        L2 = vx * vx + vy * vy + 1e-6
        t = np.clip(((gx - ax) * vx + (gy - ay) * vy) / L2, 0, 1)
        dd = np.hypot(gx - ax - vx * t, gy - ay - vy * t)
        m = np.maximum(m, aa(dd - width / 2, S))
    full = np.zeros((H_, W_), np.float32)
    full[y0:y1, x0:x1] = m
    paint(img, color, full)


def draw_core_slime_v2(size, eyes="arcs"):
    S = 2
    W = size * S
    x, y = grid(W, W)
    u, v = x / W, y / W
    cx, cy = 0.5, 0.6
    # silueta de gelatina: más ancha que alta, base aplanada y un borde algo ondulado
    ang = np.arctan2(v - cy, u - cx)
    wobble = 1 + 0.012 * np.sin(ang * 3 + 0.6) + 0.008 * np.sin(ang * 5 + 1.7)
    rx = 0.44
    p_ = np.where(v < cy, 2.0, 3.6)
    ry = np.where(v < cy, 0.35, 0.27)
    k = (np.abs(u - cx) / rx) ** p_ + (np.abs(v - cy) / ry) ** p_
    kk = k ** (1 / p_) / wobble
    d = (kk - 1) * 0.3 * W
    body = aa(d, S)
    img = lsart.blank(W, W)
    paint(img, C(18, 60, 140), aa(d - 3.2 * S, S))
    # translucidez: centro claro y luminoso, borde más saturado, base con luz que atraviesa
    t = np.clip((v - (cy - 0.35)) / 0.62, 0, 1)
    col = C(150, 225, 255) * (1 - t[..., None]) + C(60, 150, 245) * t[..., None]
    edge = smooth(0.55, 1.0, kk)[..., None]
    col = col * (1 - edge * 0.35) + C(40, 120, 230) * edge * 0.35
    inner = np.exp(-(((u - 0.47) / 0.24) ** 2 + ((v - 0.6) / 0.18) ** 2))
    col = col + (C(205, 245, 255) - col) * inner[..., None] * 0.35
    caustic = smooth(0.84, 0.98, kk) * smooth(cy, cy + 0.24, v)
    col = col + (C(190, 250, 255) - col) * caustic[..., None] * 0.75
    lsart.over(img, layer(col, body * 0.95))
    # núcleo de cristal pequeño y suave (abajo a la derecha, sin robar protagonismo a la cara)
    gx_, gy_ = 0.64, 0.79
    halo = np.exp(-(((u - gx_) / 0.08) ** 2 + ((v - gy_) / 0.05) ** 2))
    paint(img, C(180, 255, 250), halo * 0.3 * body)
    gd = (np.abs(u - gx_) / 0.024 + np.abs(v - gy_) / 0.036 - 1) * 0.024 * W
    paint(img, C(200, 255, 255), aa(gd, S) * 0.55)
    # brillos: reflejo grande blando + destello nítido + puntito + reflejo de abajo
    sheen = np.exp(-((ellipse_d(u * W, v * W, 0.32 * W, 0.38 * W, 0.16 * W, 0.075 * W, rot=-0.45) / (0.05 * W)) ** 2))
    paint(img, C(255, 255, 255), np.clip(sheen, 0, 1) * 0.32 * body)
    paint(img, C(255, 255, 255), aa(ellipse_d(u * W, v * W, 0.3 * W, 0.37 * W, 0.09 * W, 0.042 * W, rot=-0.5), S) * 0.96)
    paint(img, C(255, 255, 255), aa(np.hypot(u - 0.19, v - 0.49) * W - 0.02 * W, S) * 0.9)
    paint(img, C(255, 255, 255), aa(ellipse_d(u * W, v * W, 0.74 * W, 0.4 * W, 0.03 * W, 0.016 * W, rot=0.5), S) * 0.55)
    paint(img, C(255, 255, 255), aa(ellipse_d(u * W, v * W, 0.7 * W, 0.86 * W, 0.11 * W, 0.014 * W, rot=-0.2), S) * 0.45)
    # rubor: redondo, suave y bien visible
    for sx_ in (0.27, 0.73):
        m = np.exp(-(((u - sx_) / 0.058) ** 2 + ((v - 0.655) / 0.034) ** 2) ** 1.3)
        paint(img, C(255, 135, 190), m * 0.85 * body)
    ink = C(16, 26, 70)
    if eyes == "ovals":
        # ojos cerrados sencillos: dos óvalos estrechos casi horizontales, con una curva
        # hacia arriba muy suave, mismo grosor y puntas redondeadas (sin pestañas)
        for ex in (0.385, 0.615):
            half = 0.042 * W
            sag = 0.008 * W  # cuánto sube el centro respecto a las puntas
            pts = [(ex * W + s * half, 0.588 * W - sag * (1 - s * s)) for s in np.linspace(-1, 1, 30)]
            stroke_path(img, pts, 0.022 * W, ink, S)
    else:
        # ojos cerrados: arco de anime que se afina en las puntas + una pestañita hacia fuera
        for sgn, ex in ((-1, 0.375), (1, 0.625)):
            arc = [(ex * W + math.cos(a) * 0.065 * W, 0.585 * W - math.sin(a) * 0.04 * W) for a in np.linspace(0.08, math.pi - 0.08, 48)]
            tapered_stroke(img, arc, 0.028 * W, 0.007 * W, ink, S)
            ox = ex * W + sgn * 0.063 * W
            oy = 0.585 * W - 0.012 * W
            lash = [(ox + sgn * i * 0.0011 * W, oy - i * 0.0009 * W) for i in range(18)]
            tapered_stroke(img, lash, 0.014 * W, 0.005 * W, ink, S)
    img = lsart.downsample(img, S)
    return lsart.crop_to_content(img, margin=2)


if want("coreslime2"):
    finish(draw_core_slime_v2(512), "Slime_Happy_v2.png")

# Versión 3: el mismo cuerpo que la v2, solo cambian los ojos (óvalos cerrados sencillos)
if want("coreslime3"):
    finish(draw_core_slime_v2(512, eyes="ovals"), "Slime_Happy_v3.png")


# --------------------------------------------------------------------------------------
# Versión 4: copia de la imagen de referencia del dueño. Cúpula azul cielo clara con base
# plana, contorno fino oscuro, brillo grande arriba a la izquierda, ojos entrecerrados
# "> <" (línea larga + rayitas que salen de la punta interior), rubor rosa grande, sin
# boca ni cristal. Coordenadas medidas sobre la referencia, relativas a la caja del cuerpo.
# --------------------------------------------------------------------------------------
def blob_profile_sdf(x, y, bx0, by0, bw, bh, n=220):
    """Silueta orgánica de gelatina (v5). Perfil por altura: arriba redondeada y blanda,
    lo más ancho en la parte media-baja, base aplanada con esquinas suaves, lados algo
    irregulares y una leve asimetría (lado derecho un pelín más lleno, cima corrida).
    Devuelve la distancia con signo exacta (negativa dentro) al contorno."""
    vs = np.linspace(0, 1, n)
    wide = 0.64  # altura donde es más ancho

    def half(vv, side):
        top = np.sin(np.pi / 2 * np.clip(vv / wide, 0, 1)) ** 0.46
        t = np.clip((vv - wide) / (1 - wide), 0, 1)
        bot = (1 - t ** 3.2) ** (1 / 3.2)
        f = np.where(vv < wide, top, bot)
        wob = 1 + 0.012 * np.sin(vv * 7.0 + (0.9 if side > 0 else 2.4)) * np.sin(np.pi * vv)
        full = 0.5 if side > 0 else 0.488
        return full * f * wob

    lean = 0.012 * np.sin(np.pi * vs) - 0.01 * (1 - vs) ** 3  # cima un poco a la izquierda
    cxs = 0.5 + lean
    right = [(bx0 + (c + half(v_, 1)) * bw, by0 + v_ * bh) for v_, c in zip(vs, cxs)]
    left = [(bx0 + (c - half(v_, -1)) * bw, by0 + v_ * bh) for v_, c in zip(vs, cxs)]
    poly = right + left[::-1]
    best = np.full(x.shape, 1e9, np.float32)
    for i in range(len(poly)):
        (ax, ay), (bxx, byy) = poly[i], poly[(i + 1) % len(poly)]
        vx, vy = bxx - ax, byy - ay
        L2 = vx * vx + vy * vy + 1e-9
        t = np.clip(((x - ax) * vx + (y - ay) * vy) / L2, 0, 1)
        best = np.minimum(best, np.hypot(x - ax - vx * t, y - ay - vy * t))
    # dentro/fuera con el propio perfil
    u = (x - bx0) / bw
    v = (y - by0) / bh
    vc = np.clip(v, 0, 1)
    c = np.interp(vc, vs, cxs)
    hr = np.interp(vc, vs, [half(q, 1) for q in vs])
    hl = np.interp(vc, vs, [half(q, -1) for q in vs])
    inside = (v >= 0) & (v <= 1) & (u - c <= hr) & (c - u <= hl)
    return np.where(inside, -best, best)


def draw_core_slime_v4(size, shape="dome"):
    S = 2
    W = size * S
    m = 0.04  # margen alrededor del cuerpo (fracción del ancho)
    bw = W * (1 - 2 * m)  # ancho del cuerpo
    bh = bw / 1.575  # alto del cuerpo (proporción de la referencia)
    H = int(bh + 2 * m * W)
    x, y = grid(H, W)
    bx0, by0 = m * W, m * W

    def P(bu, bv):  # coordenadas relativas al cuerpo -> píxeles
        return bx0 + bu * bw, by0 + bv * bh

    u = (x - bx0) / bw
    v = (y - by0) / bh
    # silueta: cúpula redonda, lo más ancho cerca de la base y la base algo aplanada
    cy = 0.8
    p_ = np.where(v < cy, 2.15, 3.2)
    ry = np.where(v < cy, cy, 1 - cy)
    k = (np.abs(u - 0.5) / 0.5) ** p_ + (np.abs(v - cy) / ry) ** p_
    kk = k ** (1 / p_)
    d = (kk - 1) * 0.25 * bw
    if shape == "blob":
        d = blob_profile_sdf(x, y, bx0, by0, bw, bh)
        kk = 1 + d / (0.25 * bw)  # misma escala que la cúpula para el sombreado del borde
    body = aa(d, S)
    img = lsart.blank(H, W)
    # halo claro muy suave alrededor
    paint(img, C(170, 230, 255), np.exp(-np.maximum(d, 0) / (0.012 * W)) * (d > 0) * 0.35)
    # contorno fino azul marino
    paint(img, C(22, 48, 105), aa(d - 2.4 * S, S))
    # cuerpo: arriba más claro, centro azul cielo, borde algo más saturado
    t = np.clip(v, 0, 1)[..., None]
    col = C(190, 228, 252) * (1 - t) + C(120, 188, 238) * t
    edge = smooth(0.6, 1.0, kk)[..., None]
    col = col * (1 - edge * 0.3) + C(85, 160, 230) * edge * 0.3
    # zona interior algo más oscura (translucidez) en la mitad, como en la referencia
    swirl = np.exp(-(((u - 0.55) / 0.3) ** 2 + ((v - 0.5) / 0.14) ** 2))
    col = col + (C(105, 172, 232) - col) * swirl[..., None] * 0.35
    # luz que atraviesa la base (franja aguamarina clara abajo)
    rim = smooth(0.82, 0.97, kk) * smooth(0.72, 0.95, v)
    col = col + (C(200, 245, 255) - col) * rim[..., None] * 0.8
    lsart.over(img, layer(col, body))
    # velo claro arriba a la izquierda
    sheen = np.exp(-(((u - 0.32) / 0.2) ** 2 + ((v - 0.25) / 0.16) ** 2))
    paint(img, C(255, 255, 255), sheen * 0.3 * body)
    # brillos: el grande, el puntito, el de la derecha y un arco suave abajo a la izquierda
    X, Y = x, y
    blob = shape == "blob"
    # en la gelatina los brillos siguen la curva: el grande más inclinado sobre el hombro
    gx, gy = P(0.3, 0.215) if blob else P(0.285, 0.19)
    paint(img, C(255, 255, 255), aa(ellipse_d(X, Y, gx, gy, 0.068 * bw, 0.036 * bw, rot=-0.55 if blob else -0.3), S) * 0.95)
    gx, gy = P(0.405, 0.125) if blob else P(0.4, 0.11)
    paint(img, C(255, 255, 255), aa(np.hypot(X - gx, Y - gy) - 0.013 * bw, S) * 0.9)
    gx, gy = P(0.775, 0.37) if blob else P(0.765, 0.355)
    paint(img, C(255, 255, 255), aa(ellipse_d(X, Y, gx, gy, 0.022 * bw, 0.016 * bw), S) * 0.85)
    arc = np.exp(-((kk - 0.9) / 0.03) ** 2) * smooth(0.55, 0.75, v) * smooth(0.35, 0.15, u)
    paint(img, C(255, 255, 255), arc * 0.45 * body)
    # rubor rosa grande
    for bu, bv in ((0.19, 0.72), (0.765, 0.735)):
        gx, gy = P(bu, bv)
        mm = aa(ellipse_d(X, Y, gx, gy, 0.085 * bw, 0.052 * bw), 2.5 * S)
        paint(img, C(250, 150, 205), mm * 0.92)
    # ojos "> <": línea larga casi horizontal que baja hacia el centro + rayitas en la punta
    ink = C(28, 44, 96)
    fc = 0.48  # centro de la cara (la referencia la tiene un pelín a la izquierda)
    for sgn in (-1, 1):
        def E(bu, bv):
            return P(fc + sgn * (fc - bu), bv)
        main = [E(0.175 + 0.215 * s, 0.548 + 0.02 * s + 0.065 * s ** 3) for s in np.linspace(0, 1, 40)]
        tapered_stroke(img, main, 0.0095 * bw, 0.0035 * bw, ink, S)
        # rayitas sueltas que apuntan a la punta interior sin tocarla (como "≡")
        tip = E(0.405, 0.64)
        for (ou, ov) in ((0.335, 0.565), (0.318, 0.625), (0.335, 0.69)):
            o = E(ou, ov)
            pts = [(o[0] + (tip[0] - o[0]) * s, o[1] + (tip[1] - o[1]) * s) for s in np.linspace(0, 0.62, 14)]
            tapered_stroke(img, pts, 0.0075 * bw, 0.003 * bw, ink, S)
    img = lsart.downsample(img, S)
    return lsart.crop_to_content(img, margin=2)


if want("coreslime4"):
    finish(draw_core_slime_v4(512), "Slime_Happy_v4.png")

# Versión 5: la misma cara exacta de la v4, con silueta orgánica de gelatina
if want("coreslime5"):
    finish(draw_core_slime_v4(512, shape="blob"), "Slime_Happy_v5.png")
