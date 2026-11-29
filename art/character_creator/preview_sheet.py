# Hoja de revisión: todas las piezas sobre fondo azul noche (solo para mirar, no se sube).
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ccart import OUT, lsart  # noqa: E402

names = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
W, H = 1400, 900
sheet = lsart.blank(H, W, color=lsart.srgb(14, 22, 48), alpha=1.0)
x, y, row_h = 10, 10, 0
for n in names:
    img = lsart.load(os.path.join(OUT, n))
    h, w = img.shape[:2]
    if w > 660:
        img = lsart.resize(img, 660, int(h * 660 / w))
        h, w = img.shape[:2]
    if x + w > W:
        x, y, row_h = 10, y + row_h + 10, 0
    lsart.over(sheet, img, x, y)
    x += w + 10
    row_h = max(row_h, h)
lsart.save(sheet, os.path.join(OUT, "_ui_sheet.png"))
print("SAVED _ui_sheet.png")
