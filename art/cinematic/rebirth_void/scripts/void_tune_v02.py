# pyright: reportMissingImports=false
"""Void concept v02 tuning (live session, V1_* datablocks only). Saves a COPY as void_concept_v02.blend.

- motes: 650 instead of 1800, mostly very faint, none close to any camera (no bokeh blobs)
- haze: thinner and fading out away from the crystal, so the far void stays near-black
- wisps: fewer, smoother, thicker and softer (glowing ribbons, not scratches)
"""

import math
import os
import random

import bmesh
import bpy
from mathutils import Vector

SAVE_AS = r"C:\Users\Usuario\Documents\RobloxProjects\tutorial\art\cinematic\rebirth_void\source\void_concept_v02.blend"
CENTER = Vector((0, 0, 0.55))
TAU = 2 * math.pi
D = bpy.data
rng = random.Random(11)
cams = [D.objects[n].location.copy() for n in ("V1_CamHero", "V1_CamWide", "V1_CamClose")]

# motes
pts = []
while len(pts) < 650:
    d = 2.0 + 30 * rng.random() ** 1.5
    p = CENTER + Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.7))).normalized() * d
    if min((p - c).length for c in cams) < 4.5:
        continue
    pts.append((p, 0.004 + 0.008 * rng.random() + 0.0009 * d, rng.random() ** 2.2))  # most faint
bm = bmesh.new()
lay = bm.verts.layers.float.new("rnd")
for p, r, val in pts:
    geom = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
    bmesh.ops.translate(bm, verts=geom["verts"], vec=p)
    for v in geom["verts"]:
        v[lay] = val
motes = D.objects["V1_Motes"]
old = motes.data
me = D.meshes.new("V1_Motes_v02")
bm.to_mesh(me)
bm.free()
me.materials.append(old.materials[0])
motes.data = me

# haze: radial falloff from the crystal
nt = D.materials["V1_Haze"].node_tree
mr = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeMapRange")
mr.inputs["To Min"].default_value = 0.0
mr.inputs["To Max"].default_value = 0.012
tc = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeTexCoord")
ln = nt.nodes.new("ShaderNodeVectorMath")
ln.operation = "LENGTH"
nt.links.new(tc.outputs["Object"], ln.inputs[0])
fall = nt.nodes.new("ShaderNodeMapRange")
fall.interpolation_type = "SMOOTHSTEP"
fall.inputs["From Min"].default_value = 0.03   # object space: cube is 90 m wide -> 0.5 = edge
fall.inputs["From Max"].default_value = 0.32
fall.inputs["To Min"].default_value = 1.0
fall.inputs["To Max"].default_value = 0.0
nt.links.new(ln.outputs["Value"], fall.inputs["Value"])
mul = nt.nodes.new("ShaderNodeMath")
mul.operation = "MULTIPLY"
nt.links.new(mr.outputs["Result"], mul.inputs[0])
nt.links.new(fall.outputs["Result"], mul.inputs[1])
vol = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeVolumePrincipled")
nt.links.new(mul.outputs[0], vol.inputs["Density"])

# wisps: 5 smooth orbit ribbons + the 4 drifting streams kept
cu = D.objects["V1_Wisps"].data
drift = [[(p.co.x, p.co.y, p.co.z) for p in sp.points] for sp in list(cu.splines)[7:]]
cu.splines.clear()
cu.bevel_depth = 0.03
paths = []
for k in range(5):
    r0 = 1.5 + 0.45 * k
    ph = rng.random() * TAU
    tilt = (-0.25, 0.18, -0.08, 0.3, -0.15)[k]
    pts_ = []
    for i in range(120):
        u = i / 119
        a = ph + TAU * (0.45 + 0.1 * k) * u
        z = -1.0 + 2.6 * u
        p = Vector((r0 * math.cos(a), r0 * math.sin(a), z))
        p.rotate(__import__("mathutils").Euler((tilt, 0, 0)))
        pts_.append(CENTER + p)
    paths.append([(p.x, p.y, p.z) for p in pts_])
for pts_ in paths + drift:
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts_) - 1)
    for i, p in enumerate(pts_):
        sp.points[i].co = (p[0], p[1], p[2], 1)
    sp.order_u = 4
    sp.use_endpoint_u = True
lw = next(n for n in D.materials["V1_Energy"].node_tree.nodes if n.bl_idname == "ShaderNodeLayerWeight")
lw.inputs["Blend"].default_value = 0.75  # softer edges

if os.path.exists(SAVE_AS):
    raise RuntimeError("refusing to overwrite " + SAVE_AS)
bpy.ops.wm.save_as_mainfile(filepath=SAVE_AS, copy=True)
result = {"motes": len(pts), "wisps": len(cu.splines), "saved": SAVE_AS}
