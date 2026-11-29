# Slime Ascension — fondo de la pantalla de carga en capas (paralaje pintado en 2D).
# Capas: cielo · montañas lejanas · montañas medias · bosque + pueblo + castillo ·
#        colinas cercanas (goblins y lobos) · primer plano (ramas, rocas, hierba alta)
# Personajes: los goblins del proyecto (sprites renderizados con render_goblins.py) y
# criaturas originales dibujadas aquí (dragón en silueta, pareja de lobos, pájaros).
# Uso: blender -b --factory-startup --python build_bg.py -- [day|dusk] [preview]
import math
import os
import sys

import numpy as np

REPO = r"C:\Users\falda\OneDrive\Documentos\RobloxProjects\tutorial"
HERE = os.path.join(REPO, "art", "loading_screen")
sys.path.insert(0, HERE)
import lsart  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
MODE = "dusk" if "dusk" in argv else "day"
OUT = os.path.join(REPO, "loading_assets")

W, H = 2048, 1152  # se pinta al doble y se reduce a 1024x576
rng_global = np.random.default_rng(2026)


# --------------------------------------------------------------------------------------
# Utilidades
# --------------------------------------------------------------------------------------
def C(r, g, b):
    return np.array((r / 255, g / 255, b / 255), dtype=np.float32)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def grid(h, w, x0=0, y0=0):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    return x + 0.5 + x0, y + 0.5 + y0


def layer(color, mask):
    out = np.zeros(mask.shape + (4,), dtype=np.float32)
    out[..., :3] = color
    out[..., 3] = np.clip(mask, 0, 1)
    return out


def vnoise(h, w, cx, cy, seed):
    rng = np.random.default_rng(seed)
    gw, gh = int(math.ceil(w / cx)) + 2, int(math.ceil(h / cy)) + 2
    g = rng.random((gh, gw)).astype(np.float32)
    xs, ys = np.arange(w, dtype=np.float32) / cx, np.arange(h, dtype=np.float32) / cy
    x0, y0 = np.floor(xs).astype(int), np.floor(ys).astype(int)
    fx, fy = xs - x0, ys - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b, c, d = g[y0][:, x0], g[y0][:, x0 + 1], g[y0 + 1][:, x0], g[y0 + 1][:, x0 + 1]
    top = a + (b - a) * fx[None]
    bot = c + (d - c) * fx[None]
    return top + (bot - top) * fy[:, None]


def fbm(h, w, cx, cy, seed, octaves=5):
    total, amp, norm = np.zeros((h, w), np.float32), 1.0, 0.0
    for i in range(octaves):
        total += amp * vnoise(h, w, max(1, cx / 2**i), max(1, cy / 2**i), seed + i * 13)
        norm += amp
        amp *= 0.5
    return total / norm


def noise1d(n, cell, seed, octaves=5):
    return fbm(1, n, cell, 1, seed, octaves)[0]


def blur1(a, r):
    r = int(r)
    k = np.ones(2 * r + 1, np.float32) / (2 * r + 1)
    return np.convolve(np.pad(a, r, mode="edge"), k, mode="valid")


def poly_mask(pts, h, w, x0=0, y0=0):
    """Máscara de un polígono (par-impar) sobre una ventana h x w que empieza en (x0, y0)."""
    x, y = grid(h, w, x0, y0)
    inside = np.zeros((h, w), bool)
    n = len(pts)
    for i in range(n):
        xa, ya = pts[i]
        xb, yb = pts[(i + 1) % n]
        if ya == yb:
            continue
        cond = (ya > y) != (yb > y)
        xi = xa + (y - ya) * (xb - xa) / (yb - ya)
        inside ^= cond & (x < xi)
    return inside.astype(np.float32)


def put(dst, src, x, y):
    lsart.over(dst, src, int(round(x)), int(round(y)))


class Patch:
    """Lienzo pequeño para dibujar un objeto y pegarlo en el fondo."""

    def __init__(self, w, h):
        self.w, self.h = int(w), int(h)
        self.img = lsart.blank(self.h, self.w)
        self.x, self.y = grid(self.h, self.w)

    def fill(self, color, mask):
        lsart.over(self.img, layer(color, mask))

    def circle(self, cx, cy, r, color, alpha=1.0):
        d = np.hypot(self.x - cx, self.y - cy)
        self.fill(color, np.clip(r - d + 0.5, 0, 1) * alpha)

    def ellipse(self, cx, cy, rx, ry, color, alpha=1.0, rot=0.0):
        dx, dy = self.x - cx, self.y - cy
        if rot:
            c, s = math.cos(rot), math.sin(rot)
            dx, dy = dx * c + dy * s, -dx * s + dy * c
        k = np.sqrt((dx / rx) ** 2 + (dy / ry) ** 2)
        self.fill(color, np.clip((1 - k) * min(rx, ry) + 0.5, 0, 1) * alpha)

    def poly(self, pts, color, alpha=1.0):
        self.fill(color, poly_mask(pts, self.h, self.w) * alpha)

    def rect(self, x0, y0, x1, y1, color, alpha=1.0):
        m = ((self.x >= x0) & (self.x < x1) & (self.y >= y0) & (self.y < y1)).astype(np.float32)
        self.fill(color, m * alpha)


def tint(img, color, k):
    """Perspectiva atmosférica: mezcla el color hacia el del aire lejano."""
    out = img.copy()
    out[..., :3] = out[..., :3] * (1 - k) + color * k
    return out


# --------------------------------------------------------------------------------------
# Paleta
# --------------------------------------------------------------------------------------
if MODE == "day":
    P = dict(
        sky=[(0.0, C(52, 120, 214)), (0.32, C(96, 168, 236)), (0.55, C(176, 220, 248)), (0.64, C(214, 238, 250))],
        air=C(170, 214, 245), sun=(0.5, 0.1), sun_col=C(255, 246, 214),
        cloud_lit=C(255, 255, 255), cloud_shade=C(178, 205, 236),
        far=C(122, 150, 214), far_lit=C(176, 196, 240), snow=C(250, 252, 255),
        mid=C(66, 128, 150), mid_lit=C(104, 170, 168),
        forest=C(38, 104, 70), forest_lit=C(78, 150, 84),
        hill=C(84, 168, 66), hill_lit=C(150, 214, 92), hill_dark=C(46, 116, 50),
        meadow=C(104, 190, 70), meadow_lit=C(170, 226, 100),
        wall=C(244, 230, 200), wall_dark=C(204, 176, 140), roofs=[C(204, 82, 64), C(64, 104, 186), C(170, 104, 60), C(110, 70, 140)],
        window=C(255, 222, 140), stone=C(212, 204, 216), stone_dark=C(150, 146, 172), castle_roof=C(58, 92, 190),
        rock=C(132, 128, 140), rock_lit=C(190, 186, 196), dragon=C(64, 84, 132), creature_air=0.35,
        wolf=C(120, 126, 142), wolf_lit=C(196, 200, 212), bird=C(40, 50, 80),
    )
else:
    P = dict(
        sky=[(0.0, C(30, 26, 86)), (0.3, C(92, 62, 150)), (0.5, C(220, 120, 150)), (0.62, C(255, 186, 130))],
        air=C(220, 150, 170), sun=(0.5, 0.42), sun_col=C(255, 200, 130),
        cloud_lit=C(255, 196, 170), cloud_shade=C(120, 84, 150),
        far=C(112, 88, 160), far_lit=C(200, 140, 170), snow=C(255, 214, 220),
        mid=C(70, 60, 128), mid_lit=C(140, 96, 150),
        forest=C(30, 52, 80), forest_lit=C(70, 84, 112),
        hill=C(44, 92, 96), hill_lit=C(110, 130, 120), hill_dark=C(22, 50, 66),
        meadow=C(40, 104, 96), meadow_lit=C(110, 150, 120),
        wall=C(210, 180, 190), wall_dark=C(150, 120, 150), roofs=[C(170, 70, 90), C(70, 80, 160), C(140, 90, 90), C(100, 70, 140)],
        window=C(255, 200, 110), stone=C(200, 176, 200), stone_dark=C(130, 110, 150), castle_roof=C(70, 70, 160),
        rock=C(90, 84, 110), rock_lit=C(170, 140, 160), dragon=C(40, 34, 80), creature_air=0.25,
        wolf=C(90, 86, 116), wolf_lit=C(190, 160, 180), bird=C(30, 24, 60),
    )

img = lsart.blank(H, W, alpha=1.0)
X, Y = grid(H, W)
U, V = X / W, Y / H


def ridge_mask(ys):
    return np.clip(np.arange(H, dtype=np.float32)[:, None] + 0.5 - ys[None, :] + 0.5, 0, 1)


def vgrad(stops):
    out = np.zeros((H, W, 3), np.float32)
    pos = [s[0] for s in stops]
    for ch in range(3):
        out[..., ch] = np.interp((np.arange(H) + 0.5) / H, pos, [s[1][ch] for s in stops])[:, None]
    return out


# --------------------------------------------------------------------------------------
# 1. Cielo: degradado, sol, nubes de algodón
# --------------------------------------------------------------------------------------
img[..., :3] = vgrad(P["sky"])
sx, sy = P["sun"]
dsun = np.hypot((U - sx) * W / H, V - sy)
img[..., :3] += P["sun_col"] * (np.exp(-((dsun / 0.045) ** 2)) * 0.95 + np.exp(-((dsun / 0.3) ** 2)) * 0.3)[..., None]
if MODE == "dusk":
    rng = np.random.default_rng(3)
    for _ in range(300):
        px, py = rng.uniform(0, W), rng.uniform(0, H * 0.38)
        r = rng.uniform(1.0, 2.6)
        d = np.hypot(X[: int(H * 0.4)] - px, Y[: int(H * 0.4)] - py)
        img[: int(H * 0.4), :, :3] += (np.clip(r - d, 0, 1) * rng.uniform(0.4, 1.0) * (1 - py / (H * 0.42)))[..., None]


def cumulus(cx, cy, width, seed, alpha=1.0):
    """Nube hinchada: racimo de círculos con base plana, luz arriba y sombra abajo."""
    rng = np.random.default_rng(seed)
    pw, ph = int(width * 1.3), int(width * 0.7)
    p = Patch(pw, ph)
    base = ph * 0.78
    puffs = []
    for i in range(9):
        t = i / 8
        px = pw * (0.12 + 0.76 * t) + rng.uniform(-10, 10)
        r = width * (0.11 + 0.13 * math.sin(math.pi * t)) * rng.uniform(0.85, 1.15)
        puffs.append((px, base - r * rng.uniform(0.5, 0.9), r))
    mask = np.zeros((ph, pw), np.float32)
    for px, py, r in puffs:
        mask = np.maximum(mask, np.clip(r - np.hypot(p.x - px, p.y - py) + 1, 0, 1))
    mask *= np.clip((base + 4 - p.y) / 6, 0, 1)
    shade = np.clip((p.y - ph * 0.25) / (base - ph * 0.25), 0, 1)
    col = P["cloud_lit"][None, None] * (1 - shade[..., None]) + P["cloud_shade"][None, None] * shade[..., None]
    p.img = layer(col, mask * alpha)
    lsart.over(img, p.img, int(cx - pw / 2), int(cy - ph / 2))


for cx, cy, w_, seed, a in (
    (0.12, 0.13, 420, 1, 0.95), (0.42, 0.08, 300, 2, 0.85), (0.6, 0.2, 380, 3, 0.9),
    (0.95, 0.3, 300, 4, 0.85), (0.27, 0.27, 260, 5, 0.8), (0.82, 0.07, 240, 6, 0.75),
):
    cumulus(cx * W, cy * H, w_, seed, a)


# --------------------------------------------------------------------------------------
# 2-3. Montañas lejanas (azuladas, con nieve) y medias
# --------------------------------------------------------------------------------------
xs_ = np.arange(W, dtype=np.float32)


def mountain_range(base, count, hmin, hmax, wmin, wmax, seed, dark, lit, air_k, snow=False, forest=False):
    rng = np.random.default_rng(seed)
    prof = np.zeros(W, np.float32)
    for c in np.linspace(-0.05, 1.05, count) + rng.uniform(-0.04, 0.04, count):
        h = rng.uniform(hmin, hmax)
        w = rng.uniform(wmin, wmax) * W
        prof = np.maximum(prof, h * np.clip(1 - np.abs(xs_ - c * W) / w, 0, 1) ** 1.2)
    prof = blur1(prof, 8)
    prof += (noise1d(W, 30, seed + 1, 4) - 0.5) * 0.012 * (prof / hmax + 0.3)
    ys = (base - prof) * H
    m = ridge_mask(ys)
    slope = np.gradient(blur1(ys, 14))
    light = (0.5 + 0.5 * np.tanh(slope * 1.1))[None, :, None]
    depth = np.clip((Y - ys[None, :]) / (H * 0.25), 0, 1)[..., None]
    col = dark * (1 - light) + lit * light
    # surcos y laderas (textura)
    grooves = fbm(H, W, 14, 70, seed + 2, 3)[..., None]
    col = col * (0.95 + 0.1 * grooves)
    if forest:
        trees = smooth(0.45, 0.6, fbm(H, W, 40, 24, seed + 4, 4))[..., None] * smooth(0.04, 0.12, depth)
        col = col * (1 - trees * 0.35) + P["forest"] * trees * 0.35
    if snow:
        rel = prof / hmax
        line = H * (0.03 + 0.06 * smooth(0.45, 1.0, rel)) * (0.75 + 0.5 * noise1d(W, 22, seed + 5, 3))
        cap = (1 - smooth(line * 0.8, line, Y - ys[None, :])) * smooth(0.4, 0.65, rel)[None, :]
        col = col + (P["snow"] - col) * (cap[..., None] * (0.55 + 0.45 * light))
    col = col * (1 - 0.1 * depth)
    col = col * (1 - air_k) + P["air"] * air_k
    lsart.over(img, layer(col, m))
    return ys


mountain_range(0.5, 7, 0.17, 0.32, 0.1, 0.19, 31, P["far"], P["far_lit"], 0.38, snow=True)
mid_ys = mountain_range(0.6, 9, 0.06, 0.14, 0.08, 0.14, 37, P["mid"], P["mid_lit"], 0.18, forest=True)


# --------------------------------------------------------------------------------------
# Árboles con forma de verdad (copa redonda o abeto), luz por arriba-derecha
# --------------------------------------------------------------------------------------
def round_tree(h, seed, air=0.0):
    rng = np.random.default_rng(seed)
    w = h * 0.9
    p = Patch(w, h)
    trunk_w = h * 0.08
    p.poly([(w / 2 - trunk_w, h), (w / 2 + trunk_w, h), (w / 2 + trunk_w * 0.6, h * 0.45), (w / 2 - trunk_w * 0.6, h * 0.45)], C(96, 64, 44))
    p.poly([(w / 2 + trunk_w * 0.1, h), (w / 2 + trunk_w, h), (w / 2 + trunk_w * 0.6, h * 0.45), (w / 2, h * 0.45)], C(130, 90, 60))
    cx, cy = w / 2, h * 0.38
    blobs = [(cx, cy, h * 0.3)]
    for i in range(6):
        a = i / 6 * math.pi * 2 + rng.uniform(-0.3, 0.3)
        blobs.append((cx + math.cos(a) * h * 0.2, cy + math.sin(a) * h * 0.13, h * rng.uniform(0.16, 0.22)))
    mask = np.zeros((p.h, p.w), np.float32)
    for bx, by, r in blobs:
        mask = np.maximum(mask, np.clip(r - np.hypot(p.x - bx, p.y - by) + 0.8, 0, 1))
    # luz: arriba-derecha clara, abajo-izquierda sombra; textura de hojas
    lx = (p.x - cx) / (h * 0.4) - (p.y - cy) / (h * 0.4)
    light = np.clip(0.5 + 0.5 * lx, 0, 1)
    leaves = vnoise(p.h, p.w, max(2, h * 0.06), max(2, h * 0.06), seed)
    k = np.clip(light * 0.8 + (leaves - 0.5) * 0.5, 0, 1)[..., None]
    col = P["hill_dark"] * (1 - k) + P["hill_lit"] * k
    p.fill(col, mask)
    return tint(p.img, P["air"], air)


def pine_tree(h, seed, air=0.0):
    w = h * 0.5
    p = Patch(w, h)
    p.rect(w / 2 - h * 0.03, h * 0.85, w / 2 + h * 0.03, h, C(90, 60, 40))
    for i, (y0, y1, ww) in enumerate(((0.0, 0.42, 0.28), (0.2, 0.65, 0.4), (0.42, 0.9, 0.5))):
        pts = [(w / 2, y0 * h), (w / 2 + ww * w, y1 * h), (w / 2 - ww * w, y1 * h)]
        p.poly(pts, P["forest"])
        p.poly([(w / 2, y0 * h), (w / 2 + ww * w, y1 * h), (w / 2 + ww * w * 0.05, y1 * h)], P["forest_lit"])
    return tint(p.img, P["air"], air)


# --------------------------------------------------------------------------------------
# 4. Bosque + pueblo + castillo (plano medio)
# --------------------------------------------------------------------------------------
town_y = 0.63 * H
plain_ys = (0.62 + 0.012 * noise1d(W, 200, 41, 4)) * H
m = ridge_mask(plain_ys)
pc = P["meadow"] * 0.75 + P["mid_lit"] * 0.25
pc = pc[None, None] * (0.92 + 0.16 * fbm(H, W, 160, 26, 43, 4))[..., None]
lsart.over(img, layer(tint(layer(pc, m), P["air"], 0.12)[..., :3], m))

# línea de bosque lejano (abetos) a lo largo de la llanura
rng = np.random.default_rng(51)
for x in np.arange(-20, W + 20, 9):
    if 0.36 * W < x < 0.62 * W and rng.random() < 0.5:
        continue
    h = rng.uniform(34, 60)
    put(img, pine_tree(h, int(x), air=0.25), x - h * 0.25, plain_ys[int(np.clip(x, 0, W - 1))] - h * 0.92)


def house(w, h, roof_col, seed, lit_windows=True):
    rng = np.random.default_rng(seed)
    roof_h = h * 0.55
    p = Patch(w + 14, h + roof_h + 30)
    top = roof_h + 30
    p.rect(7, top, 7 + w, top + h, P["wall"])
    p.rect(7, top, 7 + w * 0.3, top + h, P["wall_dark"], 0.55)  # cara en sombra
    # tejado a dos aguas
    p.poly([(2, top + 2), (7 + w / 2, top - roof_h), (12 + w, top + 2)], roof_col * 0.72)
    p.poly([(7 + w / 2, top - roof_h), (12 + w, top + 2), (7 + w * 0.55, top + 2)], roof_col)
    # chimenea con humo
    chx = 7 + w * rng.uniform(0.6, 0.75)
    p.rect(chx, top - roof_h * 0.75, chx + w * 0.1, top - roof_h * 0.25, C(150, 110, 90))
    for i in range(5):
        p.circle(chx + w * 0.05 + i * 2.5 + rng.uniform(-1, 1), top - roof_h * 0.8 - i * 6, 3 + i * 1.3, C(240, 240, 245), 0.32 - i * 0.05)
    # ventanas cálidas y puerta
    for wx in (0.25, 0.65):
        p.rect(7 + w * wx, top + h * 0.25, 7 + w * wx + w * 0.16, top + h * 0.5, P["window"] if lit_windows else C(80, 90, 120))
    p.rect(7 + w * 0.42, top + h * 0.55, 7 + w * 0.58, top + h, C(110, 70, 50))
    return p.img


town = []
rng = np.random.default_rng(9)
for _ in range(34):
    hx = rng.uniform(0.62, 0.96) * W
    hy = town_y + rng.uniform(-8, 26)
    town.append((hy, hx))
for hy, hx in sorted(town):
    s = 1.45 + (hy - town_y) / 45
    w_, h_ = rng.uniform(34, 50) * s, rng.uniform(22, 30) * s
    roof = P["roofs"][rng.integers(0, len(P["roofs"]))]
    hp = tint(house(w_, h_, roof, int(hx), lit_windows=True), P["air"], 0.12)
    put(img, hp, hx - w_ / 2 - 7, hy - hp.shape[0] + 4)

# castillo sobre un otero detrás del pueblo
cx0, cbase = 0.8 * W, town_y - 26
mound = poly_mask([(cx0 - 230, cbase + 40), (cx0 - 120, cbase - 10), (cx0 + 130, cbase - 14), (cx0 + 240, cbase + 40)], H, W)
lsart.over(img, layer(P["hill"] * 0.8 + P["air"] * 0.2, mound))
castle = Patch(420, 380)
base_y = 360


def tower(px, w, h, roof_h):
    castle.rect(px - w / 2, base_y - h, px + w / 2, base_y, P["stone"])
    castle.rect(px - w / 2, base_y - h, px - w / 6, base_y, P["stone_dark"], 0.6)
    castle.poly([(px - w / 2 - 6, base_y - h), (px, base_y - h - roof_h), (px + w / 2 + 6, base_y - h)], P["castle_roof"])
    castle.poly([(px, base_y - h - roof_h), (px + w / 2 + 6, base_y - h), (px + 3, base_y - h)], P["castle_roof"] * 1.25)
    castle.poly([(px, base_y - h - roof_h - 26), (px + 18, base_y - h - roof_h - 20), (px, base_y - h - roof_h - 14)], C(220, 60, 70))
    castle.rect(px - 1, base_y - h - roof_h - 26, px + 1, base_y - h - roof_h, C(80, 70, 70))
    for wy in range(2):
        castle.rect(px - 4, base_y - h + 22 + wy * 34, px + 4, base_y - h + 36 + wy * 34, P["window"])


castle.rect(70, base_y - 120, 350, base_y, P["stone"])  # muralla
castle.rect(70, base_y - 120, 140, base_y, P["stone_dark"], 0.5)
for bx in range(70, 350, 16):  # almenas
    castle.rect(bx, base_y - 132, bx + 9, base_y - 120, P["stone"])
castle.rect(190, base_y - 60, 230, base_y, C(90, 66, 52))  # puerta
castle.ellipse(210, base_y - 60, 20, 14, C(90, 66, 52))
castle.rect(150, base_y - 210, 270, base_y - 120, P["stone"])  # torre del homenaje
castle.rect(150, base_y - 210, 180, base_y - 120, P["stone_dark"], 0.5)
for bx in range(150, 270, 14):
    castle.rect(bx, base_y - 222, bx + 8, base_y - 210, P["stone"])
for wx in (170, 200, 230):
    castle.rect(wx, base_y - 180, wx + 9, base_y - 160, P["window"])
tower(72, 46, 190, 70)
tower(348, 46, 200, 74)
tower(210, 56, 270, 90)
castle_img = lsart.resize(castle.img, int(castle.w * 1.35), int(castle.h * 1.35))
lsart.over(img, tint(castle_img, P["air"], 0.12), int(cx0 - 210 * 1.35), int(cbase - base_y * 1.35 + 26))


# --------------------------------------------------------------------------------------
# 5. Colinas cercanas, árboles con luz y sombra, goblins y lobos
# --------------------------------------------------------------------------------------
n = noise1d(W, 420, 53, 6)
hill_ys = (0.76 - 0.05 * n - 0.09 * np.exp(-(((xs_ / W) - 0.16) / 0.13) ** 2)) * H + 30
m = ridge_mask(hill_ys)
tex = fbm(H, W, 80, 50, 57, 5)
slope = np.gradient(blur1(hill_ys, 30))[None, :]
lightk = np.clip(0.55 + slope * 0.08 + (tex - 0.5) * 0.5, 0, 1)[..., None]
hc = P["hill"] * (1 - lightk) + P["hill_lit"] * lightk
depth = np.clip((Y - hill_ys[None, :]) / (H * 0.2), 0, 1)[..., None]
hc = hc * (1 - 0.25 * depth)
blades = fbm(H, W, 4, 40, 59, 3)[..., None]
hc = hc * (0.9 + 0.18 * blades)
lsart.over(img, layer(hc, m))

# camino de tierra que serpentea hacia el pueblo (se estrecha con la distancia)
path_pts_l, path_pts_r = [], []
for i in range(41):
    t = i / 40  # 0 = abajo (cerca), 1 = junto al pueblo
    py = H * (1.02 - t * (1.02 - 0.64))
    px = W * (0.42 + 0.3 * t + 0.07 * math.sin(t * math.pi * 1.6))
    half = (1 - t) * 70 + 8
    path_pts_l.append((px - half, py))
    path_pts_r.append((px + half, py))
path_mask = poly_mask(path_pts_l + path_pts_r[::-1], H, W) * (Y > hill_ys[None, :] - 4)
path_col = C(214, 186, 130) if MODE == "day" else C(150, 120, 120)
path_tex = (0.9 + 0.2 * fbm(H, W, 20, 8, 81, 3))[..., None]
lsart.over(img, layer(path_col * path_tex, path_mask))
edge = np.clip(lsart.blur(path_mask, 3) - path_mask, 0, 1)
lsart.over(img, layer(C(90, 120, 50), edge * 0.6))

# flores repartidas por la pradera (más grandes cuanto más cerca)
rng = np.random.default_rng(83)
flower_cols = [C(255, 140, 190), C(255, 228, 96), C(255, 255, 255), C(196, 160, 255)]
for _ in range(700):
    fx = rng.uniform(0, W)
    top = hill_ys[int(fx)]
    fy = top + 10 + (H - top - 10) * rng.random() ** 1.4
    if path_mask[int(min(fy, H - 1)), int(fx)] > 0.5:
        continue
    near = (fy - top) / (H - top)
    r = 1.5 + near * 5
    x0, y0 = int(fx - r - 2), int(fy - r - 2)
    p = Patch(r * 2 + 5, r * 2 + 5)
    p.circle(fx - x0, fy - y0, r, flower_cols[rng.integers(0, 4)])
    p.circle(fx - x0, fy - y0, r * 0.35, C(255, 210, 90))
    lsart.over(img, p.img, x0, y0)

# árboles sueltos y arboledas sobre las colinas (lados, para no quedar detrás del logo)
rng = np.random.default_rng(61)
trees = []
for _ in range(20):
    side = rng.random() < 0.55
    tx = rng.uniform(0.0, 0.34) * W if side else rng.uniform(0.58, 0.64) * W
    trees.append((tx, rng.uniform(80, 150)))
for tx, th in sorted(trees, key=lambda t: t[1]):
    ty = hill_ys[int(np.clip(tx, 0, W - 1))] + th * 0.06
    put(img, round_tree(th, int(tx)), tx - th * 0.45, ty - th)


def sprite(path, height):
    s = lsart.load(path)
    s = lsart.crop_to_content(s, margin=1)
    h_, w_ = s.shape[:2]
    return lsart.resize(s, int(w_ * height / h_), int(height))


def contact_shadow(cx, cy, w):
    p = Patch(w * 1.6, w * 0.4)
    d = ((p.x - p.w / 2) / (w * 0.55)) ** 2 + ((p.y - p.h / 2) / (w * 0.12)) ** 2
    p.fill(C(10, 30, 10), np.exp(-d * 2.2) * 0.55)
    put(img, p.img, cx - p.w / 2, cy - p.h / 2)


# goblins del proyecto en la loma izquierda
for name, gx, gh, flip in (("goblin_warrior.png", 0.155, 190, False), ("goblin_club.png", 0.225, 150, True)):
    s = sprite(os.path.join(HERE, "sprites", name), gh)
    if flip:
        s = s[:, ::-1].copy()
    gy = hill_ys[int(gx * W)] + 6
    contact_shadow(gx * W, gy - 2, s.shape[1] * 0.6)
    put(img, s, gx * W - s.shape[1] / 2, gy - s.shape[0])


def wolf(scale, facing=1, howl=False):
    """Lobo original estilizado (de perfil), relleno con luz en el lomo."""
    p = Patch(200 * scale, 140 * scale)
    s = scale

    def P_(pts):
        return [((x if facing > 0 else 200 - x) * s, y * s) for x, y in pts]

    body = P_([(40, 70), (60, 52), (120, 50), (150, 58), (160, 80), (150, 96), (60, 98), (42, 90)])
    neck_head = (
        P_([(140, 60), (152, 30), (162, 18), (176, 6), (182, 14), (178, 26), (186, 40), (172, 48), (160, 72)])
        if howl
        else P_([(140, 60), (158, 40), (168, 26), (172, 14), (178, 24), (198, 40), (196, 48), (176, 52), (162, 74)])
    )
    ear = P_([(166, 24), (168, 6), (176, 22)]) if not howl else P_([(160, 22), (156, 6), (166, 18)])
    tail = P_([(44, 72), (14, 70), (2, 84), (20, 86), (42, 88)])
    legs = [P_([(x, 92), (x + 10, 92), (x + 9, 134), (x + 1, 134)]) for x in (56, 74, 132, 148)]
    for poly in [tail, body, neck_head, ear] + legs:
        p.poly(poly, P["wolf"])
    light = np.clip(1 - (p.y - 50 * s) / (40 * s), 0, 1) ** 1.5
    mask = p.img[..., 3].copy()
    p.fill(P["wolf_lit"], mask * light * 0.85)
    eye = P_([(176, 36), (180, 36), (180, 39), (176, 39)]) if not howl else P_([(170, 24), (173, 24), (173, 27), (170, 27)])
    p.poly(eye, C(255, 220, 120))
    return p.img


for wx, sc, howl in ((0.875, 0.95, True), (0.94, 0.85, False)):
    wimg = wolf(sc, facing=-1 if not howl else 1, howl=howl)
    wy = hill_ys[int(wx * W)] + 4
    contact_shadow(wx * W, wy - 2, wimg.shape[1] * 0.55)
    put(img, tint(wimg, P["air"], 0.05), wx * W - wimg.shape[1] / 2, wy - wimg.shape[0])


# --------------------------------------------------------------------------------------
# Dragón (silueta original) y pájaros en el cielo
# --------------------------------------------------------------------------------------
def dragon(scale):
    s = scale
    p = Patch(420 * s, 240 * s)

    def T(pts):
        return [(x * s, y * s) for x, y in pts]

    body = T([(150, 130), (200, 112), (262, 116), (300, 132), (260, 150), (196, 152)])
    neck = T([(290, 124), (330, 96), (352, 84), (372, 80), (392, 88), (376, 96), (356, 100), (306, 140)])
    horns = T([(360, 82), (350, 64), (368, 80)])
    tail = T([(160, 140), (110, 150), (60, 170), (20, 196), (40, 182), (90, 156), (154, 128)])
    tail_tip = T([(20, 196), (8, 210), (34, 200), (44, 190)])
    # ala con borde de membrana festoneado
    wing = T([(206, 116), (176, 60), (150, 14), (190, 36), (232, 22), (246, 50), (276, 40), (272, 78), (300, 74), (262, 116)])
    wing_far = T([(236, 118), (250, 80), (276, 50), (284, 84), (306, 88), (270, 120)])
    legs = T([(220, 148), (214, 172), (226, 172), (232, 150)]) + []
    col = P["dragon"]
    for poly in (wing_far, tail, tail_tip, body, neck, horns, wing, legs):
        p.poly(poly, col)
    p.poly(T([(206, 116), (176, 60), (150, 14), (170, 40), (196, 88), (230, 114)]), col * 1.25)  # nervio del ala
    return tint(p.img, P["air"], P["creature_air"])


put(img, dragon(0.95), 0.06 * W, 0.12 * H)


def bird(sz, flap):
    p = Patch(sz * 2.4, sz * 1.2)
    cx, cy = p.w / 2, p.h * 0.6
    for sgn in (-1, 1):
        pts = [(cx, cy), (cx + sgn * sz * 0.55, cy - sz * 0.45 * flap), (cx + sgn * sz * 1.15, cy - sz * 0.2 * flap), (cx + sgn * sz * 0.6, cy - sz * 0.25 * flap), (cx, cy + sz * 0.12)]
        p.poly(pts, P["bird"])
    return tint(p.img, P["air"], 0.3)


rng = np.random.default_rng(71)
for i in range(7):
    put(img, bird(rng.uniform(10, 18), rng.uniform(0.5, 1.1)), (0.58 + rng.uniform(0, 0.2)) * W, (0.1 + rng.uniform(0, 0.14)) * H)


# --------------------------------------------------------------------------------------
# 6. Primer plano: rama arriba a la izquierda, rocas y hierba alta en los lados
# --------------------------------------------------------------------------------------
def leaf_cluster(p, cx, cy, r, seed):
    rng = np.random.default_rng(seed)
    for _ in range(int(r / 3)):
        a = rng.uniform(0, math.pi * 2)
        d = rng.uniform(0, r)
        lx, ly = cx + math.cos(a) * d, cy + math.sin(a) * d * 0.7
        rot = rng.uniform(-1, 1)
        lit = 0.35 + 0.65 * np.clip((lx - cx) / r * 0.5 - (ly - cy) / r * 0.5 + 0.5, 0, 1)
        col = P["hill_dark"] * (1 - lit) + P["hill_lit"] * lit
        p.ellipse(lx, ly, rng.uniform(9, 15), rng.uniform(4, 6), col * 0.85, 1.0, rot)


branch = Patch(560, 300)
branch.poly([(0, 30), (240, 70), (400, 110), (520, 150), (400, 124), (240, 92), (0, 64)], C(70, 48, 36))
branch.poly([(0, 30), (240, 70), (400, 110), (520, 150), (400, 116), (240, 80), (0, 44)], C(110, 76, 54))
for i, (lx, ly, r) in enumerate(((60, 70, 70), (170, 100, 80), (300, 130, 75), (420, 150, 70), (500, 170, 50), (110, 30, 60))):
    leaf_cluster(branch, lx, ly, r, 80 + i)
put(img, branch.img, -40, -40)

rocks = Patch(520, 260)
for i, (rx, ry, rw, rh) in enumerate(((90, 200, 120, 90), (210, 220, 90, 60), (40, 230, 70, 50))):
    pts = [(rx - rw, ry + rh * 0.6), (rx - rw * 0.7, ry - rh * 0.4), (rx - rw * 0.1, ry - rh * 0.7), (rx + rw * 0.6, ry - rh * 0.4), (rx + rw, ry + rh * 0.6)]
    rocks.poly(pts, P["rock"])
    rocks.poly([(rx - rw * 0.1, ry - rh * 0.7), (rx + rw * 0.6, ry - rh * 0.4), (rx + rw, ry + rh * 0.6), (rx + rw * 0.1, ry + rh * 0.2)], P["rock_lit"])
put(img, rocks.img, -30, H - 250)


def grass_clump(p, base_x, base_y, n_blades, height, seed):
    rng = np.random.default_rng(seed)
    for _ in range(n_blades):
        bx = base_x + rng.uniform(-40, 40)
        h = height * rng.uniform(0.5, 1.0)
        lean = rng.uniform(-0.5, 0.5) * h
        w = rng.uniform(4, 8)
        lit = rng.uniform(0, 1)
        col = P["hill_dark"] * (1 - lit) + P["meadow_lit"] * lit
        p.poly([(bx - w, base_y), (bx + w, base_y), (bx + lean, base_y - h)], col)


grass = Patch(W, 300)
for i, gx in enumerate((40, 120, 210, 300, 1760, 1850, 1940, 2020)):
    grass_clump(grass, gx, 300, 18, 220, 90 + i)
rng = np.random.default_rng(97)
for _ in range(60):  # flores en la hierba alta
    fx = rng.choice([rng.uniform(0, 360), rng.uniform(1700, W)])
    grass.circle(fx, rng.uniform(140, 290), rng.uniform(4, 8), [C(255, 140, 190), C(255, 230, 100), C(255, 255, 255)][rng.integers(0, 3)])
put(img, grass.img, 0, H - 300)

# rayos de luz suaves desde el sol
ang = np.arctan2(U - sx, V - sy)
rays = np.zeros_like(U)
rr = np.random.default_rng(5)
for _ in range(9):
    rays += np.exp(-(((ang - rr.uniform(-1.4, 1.4)) / rr.uniform(0.02, 0.05)) ** 2)) * rr.uniform(0.4, 1)
rays *= np.exp(-dsun * 2.0) * (0.14 if MODE == "day" else 0.1)
img[..., :3] = np.clip(img[..., :3] + P["sun_col"] * rays[..., None], 0, 1)

# solo un oscurecido suave abajo (detrás de la barra y los consejos)
bottom = smooth(0.72, 1.0, V)[..., None] * 0.28
img[..., :3] *= 1 - bottom
img[..., 3] = 1


# --------------------------------------------------------------------------------------
# Acabado cinematográfico: resplandor (bloom), luz dorada, gradación de color y viñeta
# --------------------------------------------------------------------------------------
luma = img[..., :3] @ np.array([0.3, 0.59, 0.11], np.float32)
bright = np.clip(luma - 0.86, 0, 1)[..., None] * img[..., :3]
bloom = lsart.blur(bright, 22) * 0.7 + lsart.blur(bright, 60) * 0.45
img[..., :3] = img[..., :3] + bloom
warm = np.exp(-(((U - sx) / 0.55) ** 2 + ((V - sy) / 0.6) ** 2))[..., None]
img[..., :3] += P["sun_col"] * warm * (0.1 if MODE == "day" else 0.14)
luma = (img[..., :3] @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]
shadows = np.clip(1 - luma * 1.6, 0, 1)
highs = np.clip(luma * 1.4 - 0.4, 0, 1)
img[..., :3] = img[..., :3] + C(-6, 4, 18) * shadows * 0.9 + C(14, 8, -8) * highs * 0.9
img[..., :3] = (img[..., :3] - 0.5) * 1.06 + 0.5  # un poco más de contraste
rv = np.hypot((U - 0.5) * 1.1, (V - 0.48) * 1.25)
img[..., :3] *= (1 - smooth(0.42, 0.95, rv) * 0.42)[..., None]
img[..., :3] = np.clip(img[..., :3], 0, 1)
final = lsart.downsample(img, 2)
name = "BG_Valley_Day_v2.png" if MODE == "day" else "BG_Valley_Dusk_v2.png"
lsart.save(final, os.path.join(OUT, name))
print("BG_OK", name)
