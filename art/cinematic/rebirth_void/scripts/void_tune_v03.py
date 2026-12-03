# pyright: reportMissingImports=false
"""Void concept v03 (live session, V1_* only). Saves a COPY as void_concept_v03.blend.

- wisps: only 3 wide orbits (radius 3.2-4.6 m) that frame the crystal instead of crossing it,
  longer softer segments; the 4 streams drifting in from the darkness are kept
- light rays: a thin volume shaft along each spot light so the rays from the darkness read
"""

import math
import os

import bmesh
import bpy
from mathutils import Euler, Vector

SAVE_AS = r"C:\Users\Usuario\Documents\RobloxProjects\tutorial\art\cinematic\rebirth_void\source\void_concept_v03.blend"
CENTER = Vector((0, 0, 0.55))
TAU = 2 * math.pi
D = bpy.data
VOID = D.collections["V1_VOID"]

cu = D.objects["V1_Wisps"].data
drift = [[(p.co.x, p.co.y, p.co.z) for p in sp.points] for sp in list(cu.splines)[5:]]
cu.splines.clear()
cu.bevel_depth = 0.045
orbits = []
for k, (r0, tilt, ph, span) in enumerate(((3.2, 0.5, 0.6, 0.42), (3.9, -0.35, 2.9, 0.36), (4.6, 0.15, 4.8, 0.3))):
    pts = []
    for i in range(140):
        u = i / 139
        a = ph + TAU * span * u
        p = Vector((r0 * math.cos(a), r0 * math.sin(a), 0.4 * math.sin(2 * a)))
        p.rotate(Euler((tilt, 0, 0.4 * k)))
        pts.append(CENTER + p)
    orbits.append([(p.x, p.y, p.z) for p in pts])
for pts in orbits + drift:
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p[0], p[1], p[2], 1)
    sp.order_u = 4
    sp.use_endpoint_u = True
nt = D.materials["V1_Energy"].node_tree
nz = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeTexNoise")
nz.inputs["Scale"].default_value = 0.9   # longer, calmer segments

# volume shafts for the light rays
shaft = D.materials.get("V1_Shaft") or D.materials.new("V1_Shaft")
shaft.use_nodes = True
st = shaft.node_tree
st.nodes.clear()
o_ = st.nodes.new("ShaderNodeOutputMaterial")
v_ = st.nodes.new("ShaderNodeVolumePrincipled")
v_.inputs["Color"].default_value = (0.6, 0.95, 1.0, 1)
v_.inputs["Density"].default_value = 0.05
v_.inputs["Anisotropy"].default_value = 0.6
st.links.new(v_.outputs[0], o_.inputs["Volume"])
made = []
for k in range(3):
    name = "V1_RayShaft%d" % k
    if OB := D.objects.get(name):
        D.objects.remove(OB, do_unlink=True)
    spot = D.objects["V1_Ray%d" % k]
    length = (spot.location - CENTER).length * 0.92
    radius = math.tan(spot.data.spot_size / 2) * length * 1.05
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=24, radius1=0.02, radius2=radius, depth=length)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((0, 0, -length / 2)))
    me = D.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(shaft)
    ob = D.objects.new(name, me)
    VOID.objects.link(ob)
    ob.matrix_world = spot.matrix_world.copy()  # cone points down the spot's -Z axis
    ob.visible_shadow = False
    made.append(name)

if os.path.exists(SAVE_AS):
    raise RuntimeError("refusing to overwrite " + SAVE_AS)
bpy.ops.wm.save_as_mainfile(filepath=SAVE_AS, copy=True)
result = {"wisps": len(cu.splines), "shafts": made, "saved": SAVE_AS}
