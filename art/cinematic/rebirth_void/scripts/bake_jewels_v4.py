# pyright: reportMissingImports=false
"""Bake the approved look of the filigree wires, the granulation beads, the outer ring's gems and bezels onto the
meshes Roblox already uses (same geometry, names and local frames; new UVs).

blender -b a4_crystal_v2_wip11.blend --python bake_jewels_v4.py -- <kit_v1_dir> <out_dir> [size=2048] [samples=128] [only=a,b]
Kit meshes live in the local space of their Blender object, recentred by the Offset stored in RebirthKitData
(Blender coords): world = parent.matrix_world @ Translation(offset). Gold is baked as diffuse (a metal's reflection
depends on each triangle's angle: see bake_rings_v4.py); the gems keep their full Cycles look (like the crystal).
Writes <name>_bake_<size>.png and jewels_uv_v4_x10.glb (x10: Roblox welds sub-3 mm vertices into spikes).
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
kit_dir, out_dir = os.path.abspath(argv[0]), os.path.abspath(argv[1])
SIZE = int(argv[2]) if len(argv) > 2 else 2048
SAMPLES = int(argv[3]) if len(argv) > 3 else 128
ONLY = argv[4].split(",") if len(argv) > 4 else None
os.makedirs(out_dir, exist_ok=True)

# kit mesh -> (source objects, frame object, offset in that frame [Blender coords], kind, cage)
TARGETS = {
    "FiligreeWire_Part1": (["A4v3_FiligreeWire"], "A4v3_FiligreeWire", (0, 0, 0.236), "gold", 0.004),
    "FiligreeWire_Part2": (["A4v3_FiligreeWire"], "A4v3_FiligreeWire", (0, 0, 1.2825), "gold", 0.004),
    "Beads": (["A4v3_Granulation"], "A4v3_Granulation", (0, 0.0316, 0.4194), "gold", 0.003),
    "OuterBezels": (["A4v2_Bezel%d" % k for k in range(4)], "A4v2_BandOuter", (0, 0, 0), "gold", 0.01),
    "OuterGems": (["A4v2_Gem%d" % k for k in range(4)], "A4v2_BandOuter", (0, 0, 0), "gem", 0.01),
}
GOLD_MATS = ("A4v2_AgedGold", "A4v3_FiligreeGold")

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
    if o not in before:
        o.hide_render = o.name not in TARGETS  # (targets stay renderable, but invisible to every ray below)
        o.hide_set(o.name not in TARGETS)


def make_diffuse(mat_name):
    """Gold as diffuse: its colour and the scene light, no view-dependent reflection."""
    mat = bpy.data.materials.get(mat_name)
    if not mat:
        return
    for nd in mat.node_tree.nodes:
        if nd.type == "BSDF_PRINCIPLED":
            for sock, val in (("Metallic", 0.0), ("Roughness", 1.0)):
                for link in list(nd.inputs[sock].links):
                    mat.node_tree.links.remove(link)
                nd.inputs[sock].default_value = val
            if "Specular IOR Level" in nd.inputs:
                nd.inputs["Specular IOR Level"].default_value = 0.0


def weld(ob, kind):
    """The kit export is flat-shaded: every triangle has its own vertices, so any unwrap shatters into one island
    per triangle. Weld first; gems/bezels keep hard facets (sharp edges by angle), wires and beads go smooth."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    smooth = kind == "gold" and not ob.name.startswith("OuterBezels")
    for f in bm.faces:
        f.smooth = smooth
    if not smooth:
        for e in bm.edges:
            if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(30):
                e.smooth = False
    bm.to_mesh(ob.data)
    bm.free()


def unwrap(ob):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.hide_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    if not ob.data.uv_layers:
        ob.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.003, area_weight=0.0,
                             correct_aspect=True, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")


for m in GOLD_MATS:
    make_diffuse(m)

done = []
for name, (sources, frame, offset, kind, cage) in TARGETS.items():
    if ONLY and name not in ONLY:
        continue
    ob = kit[name]
    weld(ob, kind)
    unwrap(ob)
    ob.matrix_world = bpy.data.objects[frame].matrix_world @ Matrix.Translation(Vector(offset))
    for attr in ("visible_camera", "visible_diffuse", "visible_glossy", "visible_transmission",
                 "visible_volume_scatter", "visible_shadow"):
        setattr(ob, attr, False)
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
    for s in sources:
        bpy.data.objects[s].select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    print("BAKE", name, kind, flush=True)
    bpy.ops.object.bake(type="COMBINED", use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=cage * 3,
                        margin=8, use_clear=True)
    px = img.pixels[:]
    print("BAKED %s mean=%.3f" % (name, sum(px) / len(px)), flush=True)
    img.file_format = "PNG"
    img.save_render(os.path.join(out_dir, "%s_bake_%d.png" % (name, SIZE)), scene=sc)
    done.append(ob)

# re-UVed meshes in their own local frame, x10
for o in bpy.context.view_layer.objects:
    o.select_set(False)
for ob in done:
    ob.matrix_world = Matrix.Identity(4)
    ob.data.transform(Matrix.Scale(10.0, 4))  # in the vertices (a node scale may not reach Roblox)
    ob.data.materials.clear()
    ob.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "jewels_uv_v4_x10.glb"), export_format="GLB",
                          use_selection=True, export_materials="NONE", export_apply=True)
print("WROTE", out_dir, flush=True)
