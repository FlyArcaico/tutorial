"""bake_finish.py <raw.png> <out_color.png> <out_emit.png>: 1024 ColorMap + luminance emissive mask."""
import sys

from PIL import Image

raw, out_color, out_emit = sys.argv[1:4]
im = Image.open(raw).convert("RGB")
if im.size != (1024, 1024):
    im = im.resize((1024, 1024), Image.LANCZOS)
im.save(out_color)
im.convert("L").save(out_emit)
print("OK", out_color, out_emit)
