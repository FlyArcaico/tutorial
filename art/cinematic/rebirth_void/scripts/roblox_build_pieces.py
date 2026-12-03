# pyright: reportMissingImports=false
"""Cut the crystal skin into horizontal bands and the rings into arc sectors (for the real-time "build" reveal).

blender -b --factory-startup --python roblox_build_pieces.py -- <kit_v1_dir> <tex_v1_dir> <out_glb> <out_json>
Pieces keep the source UVs (the Roblox SurfaceAppearances still fit), are recentred on their own bounding box and
exported x10 (Roblox welds vertices closer than a few mm). JSON: per piece the centre offset and size in glTF/Roblox
axes and metres of the source mesh, plus each source mesh's size.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

kit_dir, tex_dir, out_glb, out_json = sys.argv[sys.argv.index("--") + 1:]
for p in (out_glb, out_json):
    if os.path.exists(p):
        raise SystemExit("refusing to overwrite " + p)
BANDS, SECTORS, X = 24, 36, 10.0

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=os.path.join(kit_dir, "rebirth_kit.glb"))
kit = {o.name: o for o in bpy.context.scene.objects if o.type == "MESH"}
bpy.ops.import_scene.gltf(filepath=os.path.join(tex_dir, "crack_shell.glb"))
shell = [o for o in bpy.context.scene.objects if o.type == "MESH" and o.name not in kit][0]

def gl(v):  # Blender -> glTF / Roblox axes
    return [v.x, v.z, -v.y]

data = {"sources": {}, "pieces": {}}
made = []

def split(src, key, name, key_fn, count):
    me = src.data
    vs = [src.matrix_world @ v.co for v in me.vertices]  # world == mesh local here (identity transforms expected)
    lo = Vector([min(v[i] for v in vs) for i in range(3)])
    hi = Vector([max(v[i] for v in vs) for i in range(3)])
    c = (lo + hi) / 2
    data["sources"][name] = {"size": gl(hi - lo), "count": count}
    for k in range(count):
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.transform(src.matrix_world)
        dead = [f for f in bm.faces if key_fn(f.calc_center_median() - c) != k]
        bmesh.ops.delete(bm, geom=dead, context="FACES")
        if not bm.faces:
            bm.free()
            continue
        plo = Vector([min(v.co[i] for v in bm.verts) for i in range(3)])
        phi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
        pc = (plo + phi) / 2
        for v in bm.verts:
            v.co = (v.co - pc) * X
        pname = "%s_P%02d" % (name, k)
        pm = bpy.data.meshes.new(pname)
        bm.to_mesh(pm)
        bm.free()
        ob = bpy.data.objects.new(pname, pm)
        bpy.context.scene.collection.objects.link(ob)
        made.append(ob)
        data["pieces"][pname] = {"source": name, "index": k, "offset": gl(pc - c), "size": gl(phi - plo)}

# crystal: bands by height (Blender Z), bottom = 0
zs = [(shell.matrix_world @ v.co).z for v in shell.data.vertices]
zlo, zhi = min(zs), max(zs)
mid = (zlo + zhi) / 2
split(shell, None, "Skin", lambda d: min(BANDS - 1, max(0, int((d.z + mid - zlo) / (zhi - zlo) * BANDS))), BANDS)
# rings: sectors by angle in the ring plane (Blender XY)
for name in ("RingInner", "RingMiddle", "RingOuter", "RingMiddleRunes", "RingOuterRunes"):
    if name in kit:
        split(kit[name], None, name,
              lambda d: min(SECTORS - 1, int(((math.atan2(d.y, d.x) / (2 * math.pi)) % 1.0) * SECTORS)), SECTORS)

for o in bpy.context.scene.objects:
    o.select_set(o in made)
bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=True, export_materials="NONE")
json.dump(data, open(out_json, "w"), indent=1)
print("PIECES", len(made), flush=True)
