# Slime Ascension — utilidades 2D del creador de personajes (mismas bases que la pantalla de carga).
# Imágenes = arrays numpy (alto, ancho, 4) en sRGB 0..1 con alfa recto (ver art/loading_screen/lsart.py).
import math
import os
import sys

import numpy as np

# Raíz del repositorio relativa a este archivo (funciona igual en el PC y en el portátil)
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(REPO, "art", "loading_screen"))
import lsart  # noqa: E402

OUT = os.path.join(REPO, "art", "character_creator", "out")
os.makedirs(OUT, exist_ok=True)


def C(r, g, b):
    return np.array(lsart.srgb(r, g, b), dtype=np.float32)


def grid(h, w):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    return x + 0.5, y + 0.5


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def aa(d, px=1.0):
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
    out = np.zeros(mask.shape + (4,), dtype=np.float32)
    out[..., :3] = color
    out[..., 3] = np.clip(mask, 0, 1)
    return out


def paint(dst, color, mask):
    lsart.over(dst, layer(color, mask))


def erase(dst, mask):
    """Hace transparente la zona de la máscara (para dejar huecos)."""
    dst[..., 3] *= 1 - np.clip(mask, 0, 1)


def seg_dist(x, y, pts):
    """Distancia a una polilínea."""
    d = np.full(x.shape, 1e9, np.float32)
    for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
        vx, vy = bx - ax, by - ay
        L2 = vx * vx + vy * vy + 1e-6
        t = np.clip(((x - ax) * vx + (y - ay) * vy) / L2, 0, 1)
        d = np.minimum(d, np.hypot(x - ax - vx * t, y - ay - vy * t))
    return d


def stroke(img, pts, width, color, S, alpha=1.0):
    x, y = grid(*img.shape[:2])
    paint(img, color, aa(seg_dist(x, y, pts) - width / 2, S) * alpha)


def tapered(img, pts, w_mid, w_end, color, S, alpha=1.0, w_start=None):
    """Pincelada: gruesa en el centro y fina en las puntas (w_start para empezar gruesa)."""
    H_, W_ = img.shape[:2]
    xs_ = np.array([p[0] for p in pts])
    ys_ = np.array([p[1] for p in pts])
    pad_ = w_mid * 2 + 4
    x0, x1 = int(max(0, xs_.min() - pad_)), int(min(W_, xs_.max() + pad_))
    y0, y1 = int(max(0, ys_.min() - pad_)), int(min(H_, ys_.max() + pad_))
    gx, gy = grid(y1 - y0, x1 - x0)
    gx, gy = gx + x0, gy + y0
    m = np.zeros_like(gx)
    n = len(pts)
    for i in range(n - 1):
        (ax, ay), (bx, by) = pts[i], pts[i + 1]
        t_mid = (i + 0.5) / (n - 1)
        if w_start is not None:
            width = w_start + (w_end - w_start) * t_mid
        else:
            width = w_end + (w_mid - w_end) * math.sin(math.pi * t_mid) ** 0.8
        vx, vy = bx - ax, by - ay
        L2 = vx * vx + vy * vy + 1e-6
        t = np.clip(((gx - ax) * vx + (gy - ay) * vy) / L2, 0, 1)
        dd = np.hypot(gx - ax - vx * t, gy - ay - vy * t)
        m = np.maximum(m, aa(dd - width / 2, S))
    full = np.zeros((H_, W_), np.float32)
    full[y0:y1, x0:x1] = m
    paint(img, color, full * alpha)


def bezier(p0, p1, p2, n=40, p3=None):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        if p3 is None:
            a = (1 - t) ** 2
            b = 2 * (1 - t) * t
            c = t * t
            pts.append((a * p0[0] + b * p1[0] + c * p2[0], a * p0[1] + b * p1[1] + c * p2[1]))
        else:
            a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t**3
            pts.append(
                (
                    a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0],
                    a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1],
                )
            )
    return pts


def polygon_mask(shape, pts, S):
    """Máscara (con borde suave) de un polígono cerrado."""
    H_, W_ = shape
    x, y = grid(H_, W_)
    xs_ = np.array([p[0] for p in pts])
    ys_ = np.array([p[1] for p in pts])
    inside = np.zeros((H_, W_), bool)
    n = len(pts)
    for i in range(n):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % n]
        cond = (ay > y) != (by > y)
        xint = (bx - ax) * (y - ay) / (by - ay + 1e-9) + ax
        inside ^= cond & (x < xint)
    d = seg_dist(x, y, list(pts) + [pts[0]])
    sd = np.where(inside, -d, d)
    return aa(sd, S)


def metal_shade(height, light=(-0.45, -0.75, 0.5), strength=3.0):
    gy, gx = np.gradient(height)
    nx, ny, nz = -gx * strength, -gy * strength, np.ones_like(height)
    n = np.sqrt(nx * nx + ny * ny + nz * nz)
    L = np.array(light) / np.linalg.norm(light)
    diff = np.clip((nx * L[0] + ny * L[1] + nz * L[2]) / n, 0, 1)
    spec = diff**18
    return diff, spec


def finish(arr, name, f=1):
    if f > 1:
        arr = lsart.downsample(arr, f)
    path = os.path.join(OUT, name)
    lsart.save(arr, path)
    print("SAVED", name, arr.shape[1], "x", arr.shape[0])
    return arr
