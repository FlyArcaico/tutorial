# Preview board per concept: big on dark night gradient, small on bright sky, icon tile.
import os
import sys

import numpy as np

REPO = r"C:\Users\falda\OneDrive\Documentos\RobloxProjects\tutorial"
sys.path.insert(0, os.path.join(REPO, "art", "loading_screen"))
import lsart  # noqa: E402

OUT = os.path.dirname(os.path.abspath(__file__))


def gradient(h, w, top, bottom, vignette=0.0):
    t = np.linspace(0, 1, h)[:, None, None]
    img = np.zeros((h, w, 4), np.float32)
    img[..., :3] = np.array(top) * (1 - t) + np.array(bottom) * t
    if vignette:
        yy, xx = np.mgrid[0:h, 0:w]
        d = np.hypot((xx - w / 2) / (w / 2), (yy - h / 2) / (h / 2))
        img[..., :3] *= (1 - vignette * np.clip(d - 0.3, 0, 1))[..., None]
    img[..., 3] = 1
    return img


def fit(img, max_w, max_h):
    h, w = img.shape[:2]
    s = min(max_w / w, max_h / h)
    return lsart.resize(img, max(1, int(w * s)), max(1, int(h * s)))


for tag in argv if (argv := sys.argv[sys.argv.index("--") + 1 :]) else ["A", "B", "C"]:
    logo = lsart.load(os.path.join(OUT, f"Concept_{tag}_logo.png"))
    W, H = 1600, 1000
    board = gradient(H, W, lsart.srgb(10, 14, 34), lsart.srgb(4, 6, 16))
    # panel 1: main menu feel (dark night + soft aqua light)
    hero = gradient(640, W, lsart.srgb(26, 40, 82), lsart.srgb(8, 12, 30), vignette=0.6)
    big = fit(logo, 1100, 520)
    lsart.over(hero, big, (W - big.shape[1]) // 2, (640 - big.shape[0]) // 2)
    lsart.over(board, hero, 0, 0)
    # panel 2: bright daytime sky (promo / loading over bright art)
    sky = gradient(320, 760, lsart.srgb(120, 190, 235), lsart.srgb(225, 240, 250))
    small = fit(logo, 640, 250)
    lsart.over(sky, small, (760 - small.shape[1]) // 2, (320 - small.shape[0]) // 2)
    lsart.over(board, sky, 20, 660)
    # panel 3: warm sunset art
    sun = gradient(320, 500, lsart.srgb(250, 160, 90), lsart.srgb(110, 60, 120))
    s2 = fit(logo, 440, 230)
    lsart.over(sun, s2, (500 - s2.shape[1]) // 2, (320 - s2.shape[0]) // 2)
    lsart.over(board, sun, 800, 660)
    # panel 4: game icon tile
    icon_path = os.path.join(OUT, f"Concept_{tag}_emblem.png")
    tile = gradient(260, 260, lsart.srgb(30, 52, 100), lsart.srgb(8, 14, 36), vignette=0.8)
    src = lsart.load(icon_path) if os.path.exists(icon_path) else logo
    ic = fit(src, 220, 220)
    lsart.over(tile, ic, (260 - ic.shape[1]) // 2, (260 - ic.shape[0]) // 2)
    lsart.over(board, tile, 1320, 690)
    lsart.save(board, os.path.join(OUT, f"Board_{tag}.png"))
    print("BOARD_OK", tag)
