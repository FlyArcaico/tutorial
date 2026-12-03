"""Void skybox (6 cube faces) + crack masks with alpha, for the real-time cinematic.
python roblox_sky.py <tex_dir>   (refuses to overwrite)"""
import os
import sys

import numpy as np
from PIL import Image

out = sys.argv[1]
rng = np.random.default_rng(11)
N = 1024


def save(name, arr, mode):
    path = os.path.join(out, name)
    if os.path.exists(path):
        raise SystemExit("refusing to overwrite " + path)
    Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8), mode).save(path)
    print("WROTE", name)


# directions of each face (Roblox Sky: Bk=+Z? we name by the axis each face looks along, Y up)
def face_dirs(face):
    a = (np.arange(N) + 0.5) / N * 2 - 1
    u, v = np.meshgrid(a, -a)
    one = np.ones_like(u)
    d = {"Ft": (u, v, -one), "Bk": (-u, v, one), "Rt": (one, v, u), "Lf": (-one, v, -u),
         "Up": (u, one, v), "Dn": (u, -one, -v)}[face]
    d = np.stack(d, -1)
    return d / np.linalg.norm(d, axis=-1, keepdims=True)


# nebula: a few soft lobes of deep teal and a faint warm one, very dark (the crystal must stay the star)
lobes = [(rng.normal(size=3), rng.uniform(0.25, 0.7), c, w) for c, w in
         [((0.02, 0.10, 0.12), 1.0), ((0.01, 0.06, 0.09), 1.0), ((0.03, 0.08, 0.10), 0.8),
          ((0.06, 0.04, 0.02), 0.5), ((0.0, 0.05, 0.07), 1.0), ((0.02, 0.07, 0.08), 0.7)]]
stars = rng.normal(size=(5000, 3))
stars /= np.linalg.norm(stars, axis=1, keepdims=True)
mag = rng.uniform(0, 1, 5000) ** 6
for face in ("Ft", "Bk", "Rt", "Lf", "Up", "Dn"):
    d = face_dirs(face)
    col = np.zeros(d.shape)
    col += np.array([0.004, 0.010, 0.016])
    for axis, width, c, w in lobes:
        axis = axis / np.linalg.norm(axis)
        dot = np.clip(d @ axis, -1, 1)
        col += w * np.array(c)[None, None, :] * np.exp(-((1 - dot) / (width * 0.35)) ** 1.5)[..., None]
    # stars: project each onto this face if visible
    for s, m in zip(stars, mag):
        k = {"Ft": (0, 1, 2, -1), "Bk": (0, 1, 2, 1), "Rt": (2, 1, 0, 1), "Lf": (2, 1, 0, -1),
             "Up": (0, 2, 1, 1), "Dn": (0, 2, 1, -1)}[face]
        if s[k[2]] * k[3] <= 0:
            continue
        p = s / abs(s[k[2]])
        dd = face_dirs.__defaults__  # noqa: F841
        # find pixel by brute nearest: use the face mapping inverted
        if face == "Ft":
            u, v = p[0], p[1]
        elif face == "Bk":
            u, v = -p[0], p[1]
        elif face == "Rt":
            u, v = p[2], p[1]
        elif face == "Lf":
            u, v = -p[2], p[1]
        elif face == "Up":
            u, v = p[0], p[2]
        else:
            u, v = p[0], -p[2]
        if abs(u) > 1 or abs(v) > 1:
            continue
        x = int((u + 1) / 2 * N)
        y = int((1 - (v + 1) / 2) * N)
        b = 0.25 + 0.9 * m
        tint = np.array([0.8, 0.95, 1.0]) if rng.random() < 0.8 else np.array([1.0, 0.9, 0.75])
        r = 1 if m < 0.5 else 2
        for oy in range(-r, r + 1):
            for ox in range(-r, r + 1):
                xx, yy = x + ox, y + oy
                if 0 <= xx < N and 0 <= yy < N:
                    col[yy, xx] += tint * b * np.exp(-(ox * ox + oy * oy) / (0.6 if r == 1 else 1.4))
    save("sky_%s.png" % face, col, "RGB")

# crack masks with alpha = the lines (for SurfaceAppearance AlphaMode Transparency)
for k in (1, 2, 3):
    g = np.asarray(Image.open(os.path.join(out, "crack_%d.png" % k)).convert("L")).astype(float) / 255
    save("crack_%d_alpha.png" % k, np.dstack([np.ones_like(g)] * 3 + [g]), "RGBA")
