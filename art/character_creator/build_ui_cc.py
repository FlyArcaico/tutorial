# Slime Ascension — piezas de interfaz del creador de personajes (originales, mismo estilo
# que la pantalla de carga: cristal azul noche, oro y aguamarina).
# Uso: blender -b --factory-startup --python build_ui_cc.py -- [solo=header,button,card,tab,icons,runes,thumb,divider]
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ccart import (  # noqa: E402
    C,
    aa,
    bezier,
    ellipse_d,
    erase,
    finish,
    grid,
    lsart,
    paint,
    polygon_mask,
    rrect,
    seg_dist,
    smooth,
    stroke,
    tapered,
)

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
ONLY = set()
for a in argv:
    if a.startswith("solo="):
        ONLY = set(a[5:].split(","))


def want(name):
    return not ONLY or name in ONLY


GOLD = C(225, 182, 100)
GOLD_LIGHT = C(255, 232, 160)
GOLD_DARK = C(150, 105, 45)
AQUA = C(110, 230, 255)
WHITE = C(255, 255, 255)


def vgrad(H, W, top, bottom, y0=0, y1=None):
    y1 = H if y1 is None else y1
    _, y = grid(H, W)
    v = np.clip((y - y0) / max(1, (y1 - y0)), 0, 1)[..., None]
    return top[None, None] * (1 - v) + bottom[None, None] * v


def gem(img, x, y, cx, cy, r, S):
    d = np.abs(x - cx) + np.abs(y - cy)
    paint(img, C(40, 25, 10), aa(d - r - 2.5 * S, S))
    paint(img, GOLD, aa(d - r - 1.2 * S, S))
    t = np.clip(d / r, 0, 1)[..., None]
    col = C(190, 250, 255)[None, None] * (1 - t) + C(0, 140, 210)[None, None] * t
    lsart.over(img, np.concatenate([col, aa(d - r, S)[..., None]], axis=2))
    paint(img, WHITE, aa(np.hypot(x - cx + r * 0.3, y - cy + r * 0.3) - r * 0.18, S) * 0.9)


def star4(img, x, y, cx, cy, r, S, color=WHITE, alpha=1.0, thin=0.18):
    dx, dy = np.abs(x - cx), np.abs(y - cy)
    d = (dx * dy) ** 0.5 - r * thin
    d = np.maximum(d, np.hypot(dx, dy) - r)
    paint(img, color, aa(d, S) * alpha)


def plate_sdf(x, y, cx, cy, pw, ph, point=2.6):
    """Placa alargada con puntas en los extremos (hexágono estirado)."""
    p = (np.abs(x - cx) / pw + np.abs(y - cy) / (ph * point)) - 1
    return np.maximum(p * pw, np.abs(y - cy) - ph)


def draw_plate(img, x, y, cx, cy, pw, ph, S, top=C(26, 40, 86), bottom=C(6, 10, 30), glow=0.45, point=2.6):
    plate = plate_sdf(x, y, cx, cy, pw, ph, point)
    if glow:
        paint(img, C(70, 200, 255), lsart.blur(aa(plate + 4 * S, S), 10 * S) * glow)
    paint(img, GOLD_DARK, aa(plate - 3.2 * S, S))
    H, W = img.shape[:2]
    fillc = vgrad(H, W, top, bottom, cy - ph, cy + ph)
    lsart.over(img, np.concatenate([fillc, aa(plate, S)[..., None]], axis=2))
    # brillo de cristal en la mitad de arriba
    shine = aa(plate, S) * np.clip(1 - (y - (cy - ph)) / (ph * 0.9), 0, 1) ** 2 * 0.14
    paint(img, WHITE, shine)
    paint(img, GOLD_LIGHT, aa(np.abs(plate + 1.0 * S) - 1.0 * S, S))
    paint(img, AQUA, aa(np.abs(plate + 6 * S) - 0.7 * S, S) * 0.9)
    return plate


def scroll_curl(cx, cy, r0, turns, direction, n=90):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        a = t * turns * 2 * math.pi
        r = r0 * (1 - t * 0.85)
        pts.append((cx + direction * math.cos(a + math.pi) * r, cy - math.sin(a + math.pi) * r))
    return pts


# --------------------------------------------------------------------------------------
# Cabecera de panel: placa con filigranas a los lados (el texto lo pone Roblox)
# --------------------------------------------------------------------------------------
if want("header"):
    S = 2
    W, H = 1024 * S, 150 * S
    x, y = grid(H, W)
    img = lsart.blank(H, W)
    cx, cy = W / 2, H / 2
    pw, ph = 300 * S, 38 * S
    draw_plate(img, x, y, cx, cy, pw, ph, S)
    for sgn in (-1, 1):
        start = cx + sgn * (pw + 6 * S)
        end = cx + sgn * 470 * S
        line = [(start + (end - start) * t, cy + math.sin(t * math.pi) * -5 * S) for t in np.linspace(0, 1, 50)]
        stroke(img, line, 3 * S, GOLD, S)
        stroke(img, scroll_curl(end, cy - 9 * S, 13 * S, 1.3, sgn), 2.6 * S, GOLD, S)
        low = [(start + (end - start) * t * 0.7, cy + 10 * S + math.sin(t * math.pi) * 4 * S) for t in np.linspace(0, 1, 30)]
        stroke(img, low, 1.6 * S, GOLD_DARK, S, 0.9)
        dx = cx + sgn * (pw + 90 * S)
        dd = np.abs(x - dx) + np.abs(y - cy) * 1.3 - 7 * S
        paint(img, AQUA, aa(dd, S))
        paint(img, WHITE, aa(np.hypot(x - dx, y - cy) - 1.5 * S, S))
    # rombo dorado arriba en el centro
    gem(img, x, y, cx, cy - ph - 2 * S, 9 * S, S)
    finish(img, "Header_Plate.png", S)

# --------------------------------------------------------------------------------------
# Botones: principal (Confirmar) y secundario (Atrás)
# --------------------------------------------------------------------------------------
if want("button"):
    for name, (bw, bh), top, bottom, stars in (
        ("Button_Primary.png", (768, 168), C(70, 130, 230), C(16, 34, 110), True),
        ("Button_Secondary.png", (512, 128), C(36, 52, 96), C(10, 16, 40), False),
    ):
        S = 2
        W, H = bw * S, bh * S
        x, y = grid(H, W)
        img = lsart.blank(H, W)
        cx, cy = W / 2, H / 2
        pw, ph = (bw / 2 - 40) * S, (bh / 2 - 34) * S
        plate = draw_plate(img, x, y, cx, cy, pw, ph, S, top=top, bottom=bottom, glow=0.6 if stars else 0.25, point=3.4)
        # banda brillante en el centro (como una gema alargada)
        if stars:
            paint(img, C(160, 230, 255), aa(plate, S) * np.exp(-(((y - cy) / (ph * 0.55)) ** 2)) * 0.18)
        for sgn in (-1, 1):
            ex = cx + sgn * (pw + 2 * S)
            if stars:
                star4(img, x, y, ex, cy, 30 * S, S, GOLD_LIGHT)
                star4(img, x, y, ex, cy, 14 * S, S, WHITE, 0.9)
            else:
                gem(img, x, y, ex, cy, 8 * S, S)
        finish(img, name, S)

# --------------------------------------------------------------------------------------
# Tarjeta (9-slice 256x256, SliceCenter 64..192): normal y seleccionada
# --------------------------------------------------------------------------------------
if want("card"):
    for name, sel in (("Card_Normal.png", False), ("Card_Selected.png", True)):
        S = 3
        W = H = 256 * S
        x, y = grid(H, W)
        img = lsart.blank(H, W)
        d = rrect(x, y, 26 * S, 26 * S, 230 * S, 230 * S, 16 * S)
        if sel:
            paint(img, C(80, 200, 255), lsart.blur(aa(np.abs(d) - 3 * S, S), 10 * S) * 0.8)
            fillc = vgrad(H, W, C(60, 110, 210), C(20, 40, 120), 26 * S, 230 * S)
            alpha = 0.95
        else:
            fillc = vgrad(H, W, C(22, 34, 70), C(8, 13, 32), 26 * S, 230 * S)
            alpha = 0.82
        lsart.over(img, np.concatenate([fillc, (aa(d, S) * alpha)[..., None]], axis=2))
        paint(img, WHITE, aa(d, S) * np.clip(1 - (y - 26 * S) / (60 * S), 0, 1) ** 2 * (0.16 if sel else 0.06))
        if sel:
            paint(img, GOLD_DARK, aa(np.abs(d + 1.5 * S) - 2.6 * S, S))
            paint(img, GOLD_LIGHT, aa(np.abs(d + 1.5 * S) - 1.2 * S, S))
            paint(img, AQUA, aa(np.abs(d + 8 * S) - 0.8 * S, S) * 0.9)
        else:
            paint(img, C(120, 140, 180), aa(np.abs(d + 1 * S) - 0.9 * S, S) * 0.55)
            paint(img, GOLD, aa(np.abs(d + 1 * S) - 0.9 * S, S) * np.clip(1 - np.abs(x - W / 2) / (90 * S), 0, 1) * 0.6)
        finish(img, name, S)

# --------------------------------------------------------------------------------------
# Pestaña activa (9-slice 192x96, SliceCenter 48..144 x 40..56)
# --------------------------------------------------------------------------------------
if want("tab"):
    S = 3
    W, H = 192 * S, 96 * S
    x, y = grid(H, W)
    img = lsart.blank(H, W)
    d = rrect(x, y, 14 * S, 16 * S, 178 * S, 80 * S, 14 * S)
    paint(img, C(80, 200, 255), lsart.blur(aa(np.abs(d) - 2 * S, S), 6 * S) * 0.7)
    fillc = vgrad(H, W, C(80, 150, 240), C(24, 60, 160), 16 * S, 80 * S)
    lsart.over(img, np.concatenate([fillc, aa(d, S)[..., None]], axis=2))
    paint(img, WHITE, aa(d, S) * np.clip(1 - (y - 16 * S) / (30 * S), 0, 1) ** 2 * 0.25)
    paint(img, GOLD_LIGHT, aa(np.abs(d + 1 * S) - 1.1 * S, S))
    paint(img, AQUA, aa(np.abs(d + 5 * S) - 0.6 * S, S) * 0.8)
    finish(img, "Tab_Active.png", S)

# --------------------------------------------------------------------------------------
# Iconos 128x128 blancos (Roblox los tiñe con ImageColor3)
# --------------------------------------------------------------------------------------
def icon_canvas():
    S = 4
    N = 128 * S
    x, y = grid(N, N)
    return lsart.blank(N, N), x, y, S


def P(pts, S):
    return [(px * S, py * S) for px, py in pts]


def save_icon(img, name, S):
    # sombra suave para que se lea sobre cualquier fondo
    a = img[..., 3].copy()
    sh = lsart.blur(a, 3 * S) * 0.55
    out = lsart.blank(*a.shape)
    out[..., 3] = np.roll(np.roll(sh, 2 * S, axis=0), 1 * S, axis=1)
    lsart.over(out, img)
    finish(out, name, S)


if want("icons"):
    # Pelo: mechones de anime
    img, x, y, S = icon_canvas()
    hair = P([(20, 70), (22, 44), (36, 24), (60, 14), (86, 18), (104, 34), (110, 58), (108, 84), (98, 70), (94, 92),
              (84, 66), (74, 86), (66, 60), (54, 84), (48, 62), (36, 90), (34, 66), (24, 94)], S)
    paint(img, WHITE, polygon_mask(img.shape[:2], hair, S))
    erase(img, aa(seg_dist(x, y, P([(40, 34), (58, 26), (80, 30)], S)) - 2.2 * S, S) * 0.8)
    save_icon(img, "Icon_Hair.png", S)

    # Cara
    img, x, y, S = icon_canvas()
    paint(img, WHITE, aa(np.abs(np.hypot(x - 64 * S, y - 66 * S) - 44 * S) - 5 * S, S))
    for ex in (48, 80):
        paint(img, WHITE, aa(ellipse_d(x, y, ex * S, 58 * S, 6 * S, 9 * S), S))
    tapered(img, bezier((46 * S, 80 * S), (64 * S, 94 * S), (82 * S, 80 * S)), 7 * S, 4 * S, WHITE, S)
    save_icon(img, "Icon_Face.png", S)

    # Cuerpo: figura con regla de altura
    img, x, y, S = icon_canvas()
    paint(img, WHITE, aa(np.hypot(x - 56 * S, y - 24 * S) - 12 * S, S))
    paint(img, WHITE, aa(rrect(x, y, 38 * S, 40 * S, 74 * S, 80 * S, 8 * S), S))
    for lx in (44, 60):
        paint(img, WHITE, aa(rrect(x, y, lx * S, 76 * S, (lx + 12) * S, 116 * S, 5 * S), S))
    for ax_ in (26, 78):
        paint(img, WHITE, aa(rrect(x, y, ax_ * S, 42 * S, (ax_ + 10) * S, 78 * S, 5 * S), S))
    stroke(img, P([(104, 12), (104, 116)], S), 4 * S, WHITE, S)
    for ty in (12, 116):
        stroke(img, P([(96, ty), (112, ty)], S), 4 * S, WHITE, S)
    save_icon(img, "Icon_Body.png", S)

    # Ropa: túnica
    img, x, y, S = icon_canvas()
    shirt = P([(44, 16), (30, 22), (10, 46), (24, 62), (34, 52), (34, 112), (94, 112), (94, 52), (104, 62), (118, 46),
               (98, 22), (84, 16), (64, 40)], S)
    paint(img, WHITE, polygon_mask(img.shape[:2], shirt, S))
    erase(img, aa(seg_dist(x, y, P([(34, 84), (94, 84)], S)) - 3 * S, S))
    erase(img, aa(np.maximum(np.abs(x - 64 * S) - 7 * S, np.abs(y - 84 * S) - 7 * S), S))
    paint(img, WHITE, aa(np.maximum(np.abs(x - 64 * S) - 4 * S, np.abs(y - 84 * S) - 4 * S), S))
    save_icon(img, "Icon_Clothes.png", S)

    # Calzado: bota
    img, x, y, S = icon_canvas()
    boot = P([(40, 12), (76, 12), (76, 70), (104, 80), (116, 92), (116, 110), (28, 110), (28, 96), (40, 92)], S)
    paint(img, WHITE, polygon_mask(img.shape[:2], boot, S))
    erase(img, aa(seg_dist(x, y, P([(40, 26), (76, 26)], S)) - 2.6 * S, S))
    erase(img, aa(seg_dist(x, y, P([(28, 98), (116, 98)], S)) - 2.6 * S, S))
    save_icon(img, "Icon_Shoes.png", S)

    # Candado
    img, x, y, S = icon_canvas()
    arc = [(64 * S + math.cos(a) * 26 * S, 54 * S - math.sin(a) * 30 * S) for a in np.linspace(0, math.pi, 40)]
    arc = [(38 * S, 62 * S)] + arc[::-1][::-1] + [(90 * S, 62 * S)]
    stroke(img, arc, 11 * S, WHITE, S)
    paint(img, WHITE, aa(rrect(x, y, 24 * S, 56 * S, 104 * S, 116 * S, 12 * S), S))
    erase(img, aa(np.hypot(x - 64 * S, y - 80 * S) - 9 * S, S))
    erase(img, aa(rrect(x, y, 60 * S, 82 * S, 68 * S, 102 * S, 3 * S), S))
    save_icon(img, "Icon_Lock.png", S)

    # Ratón (girar)
    img, x, y, S = icon_canvas()
    body = rrect(x, y, 34 * S, 12 * S, 94 * S, 116 * S, 30 * S)
    paint(img, WHITE, aa(np.abs(body) - 4 * S, S))
    paint(img, WHITE, aa(rrect(x, y, 38 * S, 16 * S, 64 * S, 54 * S, 4 * S), S) * aa(body, S))
    stroke(img, P([(64, 14), (64, 54)], S), 4 * S, WHITE, S)
    stroke(img, P([(36, 54), (92, 54)], S), 4 * S, WHITE, S)
    save_icon(img, "Icon_Mouse.png", S)

    # Flecha (derecha)
    img, x, y, S = icon_canvas()
    tapered(img, P([(16, 64), (100, 64)], S), 12 * S, 6 * S, WHITE, S, w_start=6 * S)
    stroke(img, P([(70, 32), (106, 64), (70, 96)], S), 13 * S, WHITE, S)
    save_icon(img, "Icon_Arrow.png", S)

    # Raza: busto
    img, x, y, S = icon_canvas()
    paint(img, WHITE, aa(np.hypot(x - 64 * S, y - 42 * S) - 24 * S, S))
    paint(img, WHITE, aa(ellipse_d(x, y, 64 * S, 118 * S, 46 * S, 44 * S), S) * (y < 116 * S))
    save_icon(img, "Icon_Race.png", S)

    # Rombo (rareza)
    img, x, y, S = icon_canvas()
    d = np.abs(x - 64 * S) / (40 * S) + np.abs(y - 64 * S) / (52 * S)
    paint(img, WHITE, aa((d - 1) * 40 * S, S))
    erase(img, aa(np.abs((d - 0.55) * 40 * S) - 2.5 * S, S) * 0.6)
    save_icon(img, "Icon_Diamond.png", S)

    # Visto bueno
    img, x, y, S = icon_canvas()
    stroke(img, P([(22, 66), (52, 96), (106, 34)], S), 16 * S, WHITE, S)
    save_icon(img, "Icon_Check.png", S)

    # Exclamación (consejos)
    img, x, y, S = icon_canvas()
    tri = P([(64, 10), (120, 112), (8, 112)], S)
    paint(img, WHITE, polygon_mask(img.shape[:2], tri, S))
    erase(img, aa(rrect(x, y, 58 * S, 42 * S, 70 * S, 82 * S, 5 * S), S))
    erase(img, aa(np.hypot(x - 64 * S, y - 96 * S) - 7 * S, S))
    save_icon(img, "Icon_Alert.png", S)

# --------------------------------------------------------------------------------------
# Círculos de runas de la plataforma (1024, blancos: Roblox los tiñe)
# --------------------------------------------------------------------------------------
def glyph(img, x, y, cx, cy, ang, size, rng, S):
    """Runa inventada: 2-3 trazos rectos dentro de una caja, girada hacia el centro."""
    c, s = math.cos(ang), math.sin(ang)

    def rot(px, py):
        return (cx + (px * c - py * s) * size, cy + (px * s + py * c) * size)

    pts_sets = []
    base = [(-0.5, -0.6), (-0.5, 0.6)] if rng.random() < 0.5 else [(0.0, -0.6), (0.0, 0.6)]
    pts_sets.append(base)
    for _ in range(rng.integers(1, 3)):
        a = (rng.uniform(-0.5, 0.5), rng.uniform(-0.6, 0.6))
        b = (rng.uniform(-0.5, 0.5), rng.uniform(-0.6, 0.6))
        pts_sets.append([a, b])
    for pts in pts_sets:
        stroke(img, [rot(*p) for p in pts], 3.2 * S, WHITE, S)


if want("runes"):
    S = 2
    N = 1024 * S
    x, y = grid(N, N)
    c0 = N / 2
    r = np.hypot(x - c0, y - c0)
    ang = np.arctan2(y - c0, x - c0)
    rng = np.random.default_rng(7)

    # Exterior: anillos dobles con runas entre medias y nudos
    img = lsart.blank(N, N)
    for rr, w in ((500, 5), (478, 2.5), (402, 2.5), (384, 5)):
        paint(img, WHITE, aa(np.abs(r - rr * S) - w / 2 * S, S))
    count = 36
    for i in range(count):
        a = i / count * 2 * math.pi
        gx, gy = c0 + math.cos(a) * 440 * S, c0 + math.sin(a) * 440 * S
        if i % 9 == 0:
            d = np.abs(x - gx) + np.abs(y - gy) - 20 * S
            paint(img, WHITE, aa(np.abs(d) - 2.5 * S, S))
            paint(img, WHITE, aa(np.hypot(x - gx, y - gy) - 6 * S, S))
        else:
            glyph(img, x, y, gx, gy, a + math.pi / 2, 24 * S, rng, S)
    # puntitos en el borde
    for i in range(72):
        a = i / 72 * 2 * math.pi
        paint(img, WHITE, aa(np.hypot(x - c0 - math.cos(a) * 515 * S, y - c0 - math.sin(a) * 515 * S) - 3 * S, S) * 0.8)
    finish(img, "Rune_Outer.png", S)

    # Interior: estrella de 8 puntas, anillo y círculos pequeños
    img = lsart.blank(N, N)
    paint(img, WHITE, aa(np.abs(r - 330 * S) - 2.5 * S, S))
    paint(img, WHITE, aa(np.abs(r - 150 * S) - 2.5 * S, S))
    paint(img, WHITE, aa(np.abs(r - 120 * S) - 1.5 * S, S))
    for k in range(2):
        pts = []
        for i in range(4):
            a = i / 4 * 2 * math.pi + k * math.pi / 4
            pts.append((c0 + math.cos(a) * 330 * S, c0 + math.sin(a) * 330 * S))
        stroke(img, pts + [pts[0]], 4 * S, WHITE, S)
    for i in range(8):
        a = i / 8 * 2 * math.pi + math.pi / 8
        px, py = c0 + math.cos(a) * 232 * S, c0 + math.sin(a) * 232 * S
        paint(img, WHITE, aa(np.abs(np.hypot(x - px, y - py) - 26 * S) - 2 * S, S))
        paint(img, WHITE, aa(np.hypot(x - px, y - py) - 6 * S, S))
    # rayos finos del centro
    for i in range(16):
        a = i / 16 * 2 * math.pi
        stroke(img, [(c0 + math.cos(a) * 158 * S, c0 + math.sin(a) * 158 * S),
                     (c0 + math.cos(a) * 196 * S, c0 + math.sin(a) * 196 * S)], 2 * S, WHITE, S, 0.8)
    finish(img, "Rune_Inner.png", S)

# --------------------------------------------------------------------------------------
# Tirador del deslizador (rombo dorado con gema) y separador
# --------------------------------------------------------------------------------------
if want("thumb"):
    S = 4
    N = 64 * S
    x, y = grid(N, N)
    img = lsart.blank(N, N)
    d = np.abs(x - N / 2) + np.abs(y - N / 2)
    paint(img, C(120, 220, 255), lsart.blur(aa(d - 22 * S, S), 5 * S) * 0.7)
    gem(img, x, y, N / 2, N / 2, 18 * S, S)
    finish(img, "Slider_Thumb.png", S)

if want("divider"):
    S = 2
    W, H = 512 * S, 32 * S
    x, y = grid(H, W)
    img = lsart.blank(H, W)
    fade = np.clip(1 - np.abs(x - W / 2) / (W / 2), 0, 1) ** 0.7
    paint(img, GOLD, aa(np.abs(y - H / 2) - 1.0 * S, S) * fade)
    d = np.abs(x - W / 2) + np.abs(y - H / 2) * 1.2
    paint(img, GOLD_LIGHT, aa(d - 9 * S, S))
    paint(img, AQUA, aa(d - 5 * S, S))
    finish(img, "Divider.png", S)
