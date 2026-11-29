# Slime Ascension — arte 2D del creador de personajes (todo original).
# Uso: "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python build_cc.py -- [solo=faces,clothes,...]
# Salida en art/character_creator/out/ (luego se suben a Roblox y sus IDs van a
# src/shared/CharacterCatalog.luau).
#
#   Face_<id>_Lines.png  líneas, blanco de los ojos, boca (se ve tal cual)
#   Face_<id>_Iris.png   iris en grises (Roblox lo tiñe con el color de ojos: Decal.Color3)
#   Face_<id>_Brows.png  cejas en blanco (Roblox las tiñe con el color del pelo, oscurecido)
#   Shirt_<id>.png / Pants_<id>.png  plantillas de ropa clásica 585x559 en tonos claros
#                       (Roblox las tiñe con el color elegido: Clothing.Color3)
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ccart import (  # noqa: E402
    C,
    OUT,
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


# ======================================================================================
# CARAS (512x512). Ojos de anime: párpado grueso, iris grande con brillos.
# ======================================================================================
LINE = C(28, 18, 22)
LINE_SOFT = C(70, 40, 44)
WHITE = C(252, 252, 255)

FACES = {
    # open: apertura del ojo · tilt: + = extremo exterior más alto · brow: (dy interior, dy exterior)
    "Calm": dict(eyes="open", open=1.0, tilt=0.0, brow=(0, -4), mouth="smile_small"),
    "Happy": dict(eyes="happy", brow=(-6, -8), mouth="open_smile", blush=True),
    "Bold": dict(eyes="open", flick=False, open=0.82, tilt=0.16, brow=(12, -6), mouth="smirk"),
    "Kind": dict(eyes="open", open=1.08, tilt=-0.08, brow=(-8, 0), mouth="smile", blush=True),
    "Cool": dict(eyes="open", flick=False, open=0.58, tilt=0.05, brow=(2, 0), mouth="flat"),
    "Spark": dict(eyes="open", open=1.16, tilt=0.0, brow=(-10, -10), mouth="grin", sparkle=True),
    "Wink": dict(eyes="wink", open=1.0, tilt=0.0, brow=(-4, -6), mouth="open_smile"),
    "Stern": dict(eyes="open", flick=False, open=0.72, tilt=0.1, brow=(14, 2), mouth="frown"),
}

EYE_Y = 248
EYE_DX = 64
EYE_W = 41
EYE_H = 37
MOUTH_Y = 322
FACE_ZOOM = 1.85  # cuánto se amplían los rasgos al final


def eye_shape(cx, cy, o, open_, tilt):
    w, h = EYE_W, EYE_H
    inner = (cx - o * w * 0.95, cy + 0.12 * h)
    outer = (cx + o * w, cy - tilt * h - 0.05 * h)
    upper = bezier(
        inner,
        (cx - o * w * 0.55, cy - h * 1.25 * open_),
        (cx + o * w * 0.5, cy - h * 1.3 * open_ - tilt * h * 0.5),
        n=50,
        p3=outer,
    )
    lower = bezier(outer, (cx + o * w * 0.55, cy + h * 0.95), (cx - o * w * 0.5, cy + h * 0.9), n=50, p3=inner)
    return upper, lower


def draw_open_eye(lines, iris, brows, cx, cy, o, p, S):
    H, W = lines.shape[:2]
    x, y = grid(H, W)
    open_, tilt = p.get("open", 1.0), p.get("tilt", 0.0)
    upper, lower = eye_shape(cx, cy, o, open_, tilt)
    region = polygon_mask((H, W), upper + lower[1:-1], S)

    # iris (ovalado y alto)
    icx, icy = cx + o * 2 * S, cy + EYE_H * 0.18
    irx, iry = EYE_W * 0.6, EYE_H * 0.98
    iris_d = ellipse_d(x, y, icx, icy, irx, iry)
    iris_m = aa(iris_d, S) * region

    # --- capa de líneas ---
    # blanco del ojo, un poco azulado arriba (sombra del párpado)
    up_d = seg_dist(x, y, upper)
    sclera = WHITE[None, None] * np.ones((H, W, 1), np.float32)
    shade = np.clip(1 - up_d / (16 * S), 0, 1)[..., None]
    sclera = sclera * (1 - shade * 0.35) + C(170, 180, 215)[None, None] * shade * 0.35
    lsart.over(lines, np.concatenate([sclera, region[..., None]], axis=2))
    erase(lines, iris_m)  # hueco: ahí se ve el iris (otra calcomanía, teñida)
    # sombra del párpado sobre el iris (semitransparente)
    paint(lines, C(10, 6, 20), iris_m * np.clip(1 - up_d / (20 * S), 0, 1) ** 1.3 * 0.55)
    # brillos (misma dirección de luz en los dos ojos)
    hl = ellipse_d(x, y, icx - irx * 0.32, icy - iry * 0.34, irx * 0.3, iry * 0.2, rot=-0.4)
    paint(lines, C(255, 255, 255), aa(hl, S) * region)
    paint(lines, C(255, 255, 255), aa(np.hypot(x - icx - irx * 0.36, y - icy - iry * 0.32) - irx * 0.12, S) * region * 0.9)
    if p.get("sparkle"):
        sx_, sy_ = icx + irx * 0.05, icy + iry * 0.05
        star = (np.abs(x - sx_) * np.abs(y - sy_)) ** 0.5 - 2.2 * S
        star = np.maximum(star, np.hypot(x - sx_, y - sy_) - irx * 0.42)
        paint(lines, C(255, 255, 255), aa(star, S) * region * 0.85)
    # párpado superior: más grueso hacia fuera, con pestaña
    if p.get("flick", True):
        tapered(lines, upper, 0, 12 * S, LINE, S, w_start=3.5 * S)
        ox, oy = upper[-1]
        flick = bezier((ox - o * 6 * S, oy + 2 * S), (ox + o * 8 * S, oy - 2 * S), (ox + o * 14 * S, oy - 10 * S), n=16)
        tapered(lines, flick, 0, 2 * S, LINE, S, w_start=9 * S)
    else:
        # párpado recto y firme, sin pestaña marcada (más masculino)
        tapered(lines, upper, 0, 9 * S, LINE, S, w_start=5 * S)
    # párpado inferior: solo la parte de fuera, fina
    lower_outer = lower[2:24]
    tapered(lines, lower_outer, 3.2 * S, 0.8 * S, LINE_SOFT, S)

    # --- capa del iris (grises: Roblox lo tiñe) ---
    v = np.clip((y - (icy - iry)) / (2 * iry), 0, 1)
    tone = 0.38 + 0.6 * v**1.2
    col = np.repeat(tone[..., None], 3, axis=2)
    lsart.over(iris, np.concatenate([col, iris_m[..., None]], axis=2))
    # aro oscuro y pupila
    paint(iris, C(30, 30, 30), aa(np.abs(iris_d + 1.6 * S) - 1.8 * S, S) * region)
    paint(iris, C(25, 25, 25), aa(ellipse_d(x, y, icx, icy - iry * 0.02, irx * 0.42, iry * 0.48), S) * region * 0.85)
    # reflejo claro abajo
    glow = aa(ellipse_d(x, y, icx, icy + iry * 0.55, irx * 0.62, iry * 0.3), 3 * S) * region
    paint(iris, C(255, 255, 255), glow * 0.55)


def draw_happy_eye(lines, cx, cy, o, S, flat=1.0):
    arc = bezier((cx - EYE_W * 0.95, cy + 8 * S), (cx, cy - 44 * S * flat), (cx + EYE_W * 0.95, cy + 8 * S), n=40)
    tapered(lines, arc, 11 * S, 3 * S, LINE, S)


def draw_brow(brows, cx, cy, o, dy_in, dy_out, S):
    by = cy - EYE_H * 1.75
    inner = (cx - o * EYE_W * 0.85, by + dy_in * S)
    outer = (cx + o * EYE_W * 0.95, by + dy_out * S + 4 * S)
    mid = ((inner[0] + outer[0]) / 2, min(inner[1], outer[1]) - 7 * S)
    tapered(brows, bezier(inner, mid, outer, n=30), 0, 2.5 * S, C(255, 255, 255), S, w_start=9 * S)


def draw_mouth(lines, kind, S):
    H, W = lines.shape[:2]
    x, y = grid(H, W)
    cx, cy = 256 * S, MOUTH_Y * S
    dark = C(110, 32, 46)
    if kind == "smile_small":
        tapered(lines, bezier((cx - 16 * S, cy - 3 * S), (cx, cy + 8 * S), (cx + 16 * S, cy - 3 * S)), 4.5 * S, 2 * S, LINE, S)
    elif kind == "smile":
        tapered(lines, bezier((cx - 26 * S, cy - 6 * S), (cx, cy + 12 * S), (cx + 26 * S, cy - 6 * S)), 5 * S, 2 * S, LINE, S)
    elif kind == "flat":
        tapered(lines, [(cx - 14 * S, cy + 2 * S), (cx + 14 * S, cy + 2 * S)], 4 * S, 2 * S, LINE, S)
    elif kind == "frown":
        tapered(lines, bezier((cx - 16 * S, cy + 8 * S), (cx, cy - 4 * S), (cx + 16 * S, cy + 8 * S)), 4.5 * S, 2 * S, LINE, S)
    elif kind == "smirk":
        tapered(lines, bezier((cx - 20 * S, cy + 2 * S), (cx + 4 * S, cy + 8 * S), (cx + 22 * S, cy - 8 * S)), 5 * S, 2 * S, LINE, S)
    elif kind in ("open_smile", "grin"):
        half = 28 if kind == "grin" else 22
        depth = 34 if kind == "grin" else 28
        top = cy - 8 * S
        pts = [(cx - half * S, top)] + bezier(
            (cx + half * S, top), (cx + half * 0.8 * S, top + depth * S), (cx - half * 0.8 * S, top + depth * S), n=30, p3=(cx - half * S, top)
        )
        m = polygon_mask((H, W), pts, S)
        paint(lines, dark, m)
        paint(lines, C(235, 120, 130), m * aa(ellipse_d(x, y, cx, top + depth * 0.82 * S, half * 0.55 * S, depth * 0.32 * S), S))
        if kind == "grin":
            paint(lines, C(255, 255, 255), m * aa(y - (top + 7 * S), S))
        outline = seg_dist(x, y, pts + [pts[0]])
        paint(lines, LINE, aa(outline - 1.6 * S, S))


def draw_blush(lines, S):
    H, W = lines.shape[:2]
    x, y = grid(H, W)
    for side in (-1, 1):
        bx, by = (256 + side * 84) * S, 288 * S
        paint(lines, C(255, 120, 140), aa(ellipse_d(x, y, bx, by, 34 * S, 13 * S), 10 * S) * 0.45)
        for k in (-1, 0, 1):
            stroke(lines, [(bx + (k * 12 - 5) * S, by + 5 * S), (bx + (k * 12 + 3) * S, by - 5 * S)], 2.2 * S, C(230, 90, 110), S, 0.55)


def build_face(face_id, p):
    S = 2
    N = 512 * S
    lines, iris, brows = lsart.blank(N, N), lsart.blank(N, N), lsart.blank(N, N)
    for o in (-1, 1):
        cx, cy = (256 + o * EYE_DX) * S, EYE_Y * S
        kind = p["eyes"]
        if kind == "happy" or (kind == "wink" and o == 1):
            draw_happy_eye(lines, cx, cy, o, S, flat=0.8 if kind == "wink" else 1.0)
        else:
            draw_open_eye(lines, iris, brows, cx, cy, o, p, S)
        draw_brow(brows, cx, cy, o, p["brow"][0], p["brow"][1], S)
    if p.get("blush"):
        draw_blush(lines, S)
    draw_mouth(lines, p["mouth"], S)

    # Acercar: los rasgos se dibujan en el centro y se amplían para que llenen la cara
    def zoom(arr):
        c0 = int((256 - 256 / FACE_ZOOM) * S)
        c1 = N - c0
        return lsart.resize(arr[c0:c1, c0:c1], N, N)

    return (
        finish(zoom(lines), f"Face_{face_id}_Lines.png", S),
        finish(zoom(iris), f"Face_{face_id}_Iris.png", S),
        finish(zoom(brows), f"Face_{face_id}_Brows.png", S),
    )


def tinted(arr, color):
    out = arr.copy()
    out[..., :3] *= color
    return out


if want("faces"):
    tiles = []
    for face_id, p in FACES.items():
        lines, iris, brows = build_face(face_id, p)
        tile = lsart.blank(512, 512, color=lsart.srgb(240, 200, 165), alpha=1.0)
        lsart.over(tile, tinted(iris, C(60, 150, 230)))
        lsart.over(tile, tinted(brows, C(50, 34, 30)))
        lsart.over(tile, lines)
        tiles.append(tile)
    sheet = lsart.blank(512 * 2, 512 * 4, alpha=1.0)
    for i, t in enumerate(tiles):
        sheet[(i // 4) * 512 : (i // 4 + 1) * 512, (i % 4) * 512 : (i % 4 + 1) * 512] = t
    lsart.save(lsart.downsample(sheet, 2), os.path.join(OUT, "_faces_sheet.png"))
    print("SAVED _faces_sheet.png")
