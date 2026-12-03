# pyright: reportMissingImports=false
"""v3: CLEAN cuts for the real-time "build" reveal (v1 grouped whole triangles -> zigzag band edges).

blender -b --factory-startup --python roblox_build_pieces_v3.py -- <kit_v1_dir> <tex_v1_dir> <out_glb> <out_json>
The crystal skin is bisected at exact horizontal planes (BANDS slices) and the rings at exact radial planes
(SECTORS wedges), like the clip line of the Blender render. bmesh bisect interpolates UVs, so the Roblox
SurfaceAppearances still fit. Pieces are recentred on their own bounding box and exported x10 (Roblox welds
vertices closer than a few mm). Same JSON layout as v1 (sources + pieces: offset/size in glTF/Roblox axes, metres).
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
kit_dir, tex_dir, out_glb, out_json = args[:4]
rings_glb = args[4] if len(args) > 4 else None  # optional: re-UVed rings (bake_rings_v4.py) replace the kit ones
for p in (out_glb, out_json):
    if os.path.exists(p):
        raise SystemExit("refusing to overwrite " + p)
BANDS, SECTORS, X = 64, 72, 10.0

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=os.path.join(kit_dir, "rebirth_kit.glb"))
kit = {o.name: o for o in bpy.context.scene.objects if o.type == "MESH"}
if rings_glb:
    seen = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=rings_glb)
    for o in bpy.context.scene.objects:
        if o not in seen and o.type == "MESH":
            base = o.name.split(".")[0]
            kit[base] = o
bpy.ops.import_scene.gltf(filepath=os.path.join(tex_dir, "crack_shell.glb"))
shell = [o for o in bpy.context.scene.objects if o.type == "MESH" and o not in kit.values() and o.name.startswith("CrackShell")][0]


def gl(v):  # Blender -> glTF / Roblox axes
    return [v.x, v.z, -v.y]


data = {"sources": {}, "pieces": {}}
made = []


def world_bm(src):
    bm = bmesh.new()
    bm.from_mesh(src.data)
    bm.transform(src.matrix_world)
    return bm


def bbox(verts):
    lo = Vector([min(v.co[i] for v in verts) for i in range(3)])
    hi = Vector([max(v.co[i] for v in verts) for i in range(3)])
    return lo, hi


def keep_half(bm, co, no):
    """Cut bm at the plane (co, no) and keep the side the normal points to."""
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, clear_inner=True, dist=1e-6)


def emit(bm, name, k, c):
    if not bm.faces:
        bm.free()
        return
    lo, hi = bbox(bm.verts)
    pc = (lo + hi) / 2
    for v in bm.verts:
        v.co = (v.co - pc) * X
    pname = "%s_P%02d" % (name, k)
    pm = bpy.data.meshes.new(pname)
    bm.to_mesh(pm)
    bm.free()
    ob = bpy.data.objects.new(pname, pm)
    bpy.context.scene.collection.objects.link(ob)
    made.append(ob)
    data["pieces"][pname] = {"source": name, "index": k, "offset": gl(pc - c), "size": gl(hi - lo)}


def source_info(src, name, count):
    bm = world_bm(src)
    lo, hi = bbox(bm.verts)
    bm.free()
    data["sources"][name] = {"size": gl(hi - lo), "count": count}
    return lo, hi, (lo + hi) / 2


# crystal: exact horizontal slices (Blender Z), bottom = 0
lo, hi, c = source_info(shell, "Skin", BANDS)
for k in range(BANDS):
    z0 = lo.z + (hi.z - lo.z) * k / BANDS
    z1 = lo.z + (hi.z - lo.z) * (k + 1) / BANDS
    bm = world_bm(shell)
    if k > 0:
        keep_half(bm, Vector((0, 0, z0)), Vector((0, 0, 1)))
    if k < BANDS - 1:
        keep_half(bm, Vector((0, 0, z1)), Vector((0, 0, -1)))
    emit(bm, "Skin", k, c)

# rings: exact wedges by angle in the ring plane (Blender XY, around the ring's own centre)
for name in ("RingInner", "RingMiddle", "RingOuter", "RingMiddleRunes", "RingOuterRunes"):
    if name not in kit:
        continue
    lo, hi, c = source_info(kit[name], name, SECTORS)
    for k in range(SECTORS):
        a0 = 2 * math.pi * k / SECTORS
        a1 = 2 * math.pi * (k + 1) / SECTORS
        bm = world_bm(kit[name])
        # keep a0 <= angle <= a1: in front of the a0 ray's left normal, behind the a1 ray's left normal
        keep_half(bm, c, Vector((-math.sin(a0), math.cos(a0), 0)))
        keep_half(bm, c, Vector((math.sin(a1), -math.cos(a1), 0)))
        emit(bm, name, k, c)

for o in bpy.context.scene.objects:
    o.select_set(o in made)
bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=True, export_materials="NONE")
json.dump(data, open(out_json, "w"), indent=1)
tris = sum(len(o.data.polygons) for o in made)
print("PIECES", len(made), "FACES", tris, flush=True)
