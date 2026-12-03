# pyright: reportMissingImports=false
"""Bake the approved ring look (A4v2_AgedGold + A4v2_RuneChannel) onto the ring meshes Roblox already uses.

blender -b a4_crystal_v2_wip11.blend --python bake_rings_v4.py -- <kit_v1_dir> <out_dir> [size=2048] [samples=128]
The kit ring meshes have TILED UVs (u = 0..U around the ring), which cannot hold a bake. Each mesh gets a new,
non-overlapping UV: the ring is cut into N angular sectors laid out as N rows (N ~ sqrt(length / profile), so texels
are square). Geometry, names, pivots and sizes are unchanged. Then each target is baked selected-to-active from its
wip11 band: what Cycles sees looking straight at each texel (brushed gold, rune channel, reflections of the scene).
Writes <name>_bake_<size>.png per ring (view transform applied) and rings_uv_v4.glb with the re-UVed meshes.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
kit_dir, out_dir = os.path.abspath(argv[0]), os.path.abspath(argv[1])
SIZE = int(argv[2]) if len(argv) > 2 else 2048
SAMPLES = int(argv[3]) if len(argv) > 3 else 128
CAGE = float(argv[4]) if len(argv) > 4 else 0.03
ONLY = argv[5].split(",") if len(argv) > 5 else None
os.makedirs(out_dir, exist_ok=True)

TARGETS = {  # kit mesh -> wip11 band it comes from
    "RingInner": "A4v2_BandInner",
    "RingMiddle": "A4v2_BandMiddle",
    "RingOuter": "A4v2_BandOuter",
    "RingMiddleRunes": "A4v2_BandMiddle",
    "RingOuterRunes": "A4v2_BandOuter",
}

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = SAMPLES
prefs = bpy.context.preferences.addons["cycles"].preferences
prefs.compute_device_type = "OPTIX"
prefs.get_devices()
for d in prefs.devices:
    d.use = d.type == "OPTIX"
sc.cycles.device = "GPU"

before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=os.path.join(kit_dir, "rebirth_kit.glb"))
kit = {o.name: o for o in bpy.data.objects if o not in before and o.type == "MESH"}
for o in bpy.data.objects:
    if o not in before and o.name not in TARGETS:
        o.hide_render = True
        o.hide_set(True)


def local_center(ob):
    lo = Vector([min(v.co[i] for v in ob.data.vertices) for i in range(3)])
    hi = Vector([max(v.co[i] for v in ob.data.vertices) for i in range(3)])
    return (lo + hi) / 2, hi - lo


def relayout(ob):
    """Tiled ring UV (u around, v across) -> N rows of sectors, no overlap."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.active
    us = [l[uv].uv.x for f in bm.faces for l in f.loops]
    U = max(us) - min(us)
    u0 = min(us)
    _, dims = local_center(ob)
    circ = math.pi * max(dims.x, dims.y, dims.z)
    # profile length = mesh area / circumference
    area = sum(f.calc_area() for f in bm.faces)
    prof = area / circ
    n = max(1, round(math.sqrt(circ / prof)))
    pad = 0.004
    worst = 0.0
    for f in bm.faces:
        uc = sum(l[uv].uv.x for l in f.loops) / len(f.loops) - u0
        k = min(n - 1, int(uc / U * n))
        for l in f.loops:
            su = ((l[uv].uv.x - u0) / U * n - k)
            worst = max(worst, -su, su - 1)
            su = min(max(su, 0.0), 1.0)
            sv = min(max(l[uv].uv.y, 0.0), 1.0)
            l[uv].uv = Vector((pad + su * (1 - 2 * pad), (k + pad + sv * (1 - 2 * pad)) / n))
    bm.to_mesh(me)
    bm.free()
    print("UV %-16s rows=%d circ=%.2f prof=%.3f overflow=%.3f" % (ob.name, n, circ, prof, worst), flush=True)


def smart_uv(ob):
    """Gold rings: their tiled UV also stacks the inner/outer/side faces (~9 layers) -> fresh unwrap."""
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.hide_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004, area_weight=0.0,
                             correct_aspect=True, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    print("UV %-16s smart project" % ob.name, flush=True)


def unroll(ob):
    """Gold rings: their tiled UV stacks the inner/outer/side faces (~9 layers). Unroll the ring from its geometry:
    faces are sorted into strips (outer, inner, top, bottom: by normal), u = angle around the ring, v = height
    (outer/inner) or radius (top/bottom), in metres; the ring is cut into N sectors laid out as N rows."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uvl = bm.loops.layers.uv.active
    zs = [v.co.z for v in bm.verts]
    rs = [math.hypot(v.co.x, v.co.y) for v in bm.verts]
    zlo, zhi, rlo, rhi = min(zs), max(zs), min(rs), max(rs)
    R = (rlo + rhi) / 2
    circ = 2 * math.pi * R
    cats = {"out": (zlo, zhi), "in": (zlo, zhi), "top": (rlo, rhi), "bot": (rlo, rhi)}
    widths = {c: hi - lo for c, (lo, hi) in cats.items()}
    gap = 0.004
    prof = sum(widths.values()) + gap * 4
    n = max(1, round(math.sqrt(circ / prof)))
    sector = 2 * math.pi / n
    # widest face in angle: the spill allowance at the sector edges
    spill = 0.0
    face_cat = {}
    for f in bm.faces:
        c = f.calc_center_median()
        nz = f.normal.z
        radial = f.normal.x * c.x + f.normal.y * c.y
        face_cat[f] = "top" if nz > 0.7 else "bot" if nz < -0.7 else ("out" if radial >= 0 else "in")
        tc = math.atan2(c.y, c.x)
        for l in f.loops:
            d = (math.atan2(l.vert.co.y, l.vert.co.x) - tc + math.pi) % (2 * math.pi) - math.pi
            spill = max(spill, abs(d))
    span = sector + 2 * spill
    offs, acc = {}, gap
    for c in ("out", "top", "in", "bot"):
        offs[c] = acc
        acc += widths[c] + gap
    for f in bm.faces:
        cat = face_cat[f]
        c = f.calc_center_median()
        tc = math.atan2(c.y, c.x) % (2 * math.pi)
        k = min(n - 1, int(tc / sector))
        lo, _ = cats[cat]
        for l in f.loops:
            co = l.vert.co
            d = (math.atan2(co.y, co.x) - tc + math.pi) % (2 * math.pi) - math.pi
            th = tc + d
            u = (th - k * sector + spill) / span
            across = (co.z if cat in ("out", "in") else math.hypot(co.x, co.y)) - lo
            if cat in ("in", "bot"):
                u = 1 - u  # (mirror so no strip is seen backwards)
            v = (k + (offs[cat] + across) / acc) / n
            l[uvl].uv = Vector((u, v))
    bm.to_mesh(me)
    bm.free()
    print("UV %-16s unrolled rows=%d circ=%.2f prof=%.3f spill=%.3f" % (ob.name, n, circ, acc, spill / span), flush=True)


for name, band_name in TARGETS.items():
    ob, band = kit[name], bpy.data.objects[band_name]
    if name.endswith("Runes"):
        relayout(ob)
    else:
        unroll(ob)
    c_kit, _ = local_center(ob)
    c_band, _ = local_center(band)
    ob.matrix_world = band.matrix_world @ Matrix.Translation(c_band - c_kit)
    for attr in ("visible_camera", "visible_diffuse", "visible_glossy", "visible_transmission",
                 "visible_volume_scatter", "visible_shadow"):
        setattr(ob, attr, False)

GOLD_DIFFUSE = os.environ.get("GOLD_DIFFUSE", "1") == "1"
if GOLD_DIFFUSE:
    # metal cannot be baked "seen from the front" (its reflections depend on each triangle's angle and pick up
    # the crystal): bake the gold's colour and light as diffuse; Roblox adds the metallic highlights live
    for nd in bpy.data.materials["A4v2_AgedGold"].node_tree.nodes:
        if nd.type == "BSDF_PRINCIPLED":
            nd.inputs["Metallic"].default_value = 0.0
            for link in list(nd.inputs["Metallic"].links):
                bpy.data.materials["A4v2_AgedGold"].node_tree.links.remove(link)
            nd.inputs["Roughness"].default_value = 1.0
            for link in list(nd.inputs["Roughness"].links):
                bpy.data.materials["A4v2_AgedGold"].node_tree.links.remove(link)
            if "Specular IOR Level" in nd.inputs:
                nd.inputs["Specular IOR Level"].default_value = 0.0

for name, band_name in TARGETS.items():
    if ONLY and name not in ONLY:
        continue
    ob, band = kit[name], bpy.data.objects[band_name]
    img = bpy.data.images.new(name + "_bake", SIZE, SIZE, float_buffer=True)
    mat = bpy.data.materials.new("Bake_" + name)
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = img
    mat.node_tree.nodes.active = node
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.hide_set(False)
    band.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    print("BAKE", name, flush=True)
    bpy.ops.object.bake(type="COMBINED", use_selected_to_active=True, cage_extrusion=CAGE, max_ray_distance=CAGE * 3,
                        margin=8, use_clear=True)
    px = img.pixels[:]
    print("BAKED %s mean=%.3f" % (name, sum(px) / len(px)), flush=True)
    path = os.path.join(out_dir, "%s_bake_%d.png" % (name, SIZE))
    img.file_format = "PNG"
    img.save_render(path, scene=sc)

# re-UVed meshes, unchanged geometry and local frames (identity transforms on export)
for o in bpy.context.view_layer.objects:
    o.select_set(False)
for name in TARGETS:
    ob = kit[name]
    ob.matrix_world = Matrix.Identity(4)
    ob.data.materials.clear()
    ob.hide_set(False)
    ob.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "rings_uv_v4.glb"), export_format="GLB",
                          use_selection=True, export_materials="NONE")
print("WROTE", out_dir, flush=True)
