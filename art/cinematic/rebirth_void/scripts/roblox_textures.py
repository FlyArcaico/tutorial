# pyright: reportMissingImports=false
"""Render the Blender-made textures of the real-time Roblox cinematic (the .blend is never saved).

blender -b void_concept_v03.blend --python roblox_textures.py -- <out_dir> [gpu|cpu]
  flame/flame_%02d.png  16 frames of the spirit flame (tail up, on black; alpha is made later from brightness)
  portal.png            the portal swirl seen from above (on black)
  crack_1..3.png        emissive masks of the cracks of light on the crystal (UVs of crack_shell.glb), 3 stages
  crack_shell.glb       the crystal's surface with UVs, recentred on its bounding box (+ crack_shell.json)
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
out_dir = args[0]
use_gpu = (args[1] if len(args) > 1 else "gpu") == "gpu"
only_cracks = len(args) > 2 and args[2] == "cracks"
os.makedirs(os.path.join(out_dir, "flame"), exist_ok=True)

p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ritual_v4.py")
ns = {"__name__": "ritual_textures", "__file__": p}
exec(compile(open(p, encoding="utf-8").read(), p, "exec"), ns)
ns["setup"]()
R = ns["R"]
D = bpy.data
sc = R.sc
set_value = ns["set_value"]


def target(name):
    path = os.path.join(out_dir, name)
    if os.path.exists(path):
        raise SystemExit("refusing to overwrite " + path)
    return path


# ---------------------------------------------------------------- a clean black studio
for o in sc.objects:
    o.hide_render = True
world = D.worlds.new("RBX_Black")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.0
sc.world = world
sc.render.engine = "CYCLES"
sc.view_settings.view_transform = "Standard"
sc.view_settings.look = "None"
sc.view_settings.exposure = 0.0
sc.render.film_transparent = False
sc.cycles.samples = 96
sc.cycles.use_denoising = True
sc.render.use_compositing = False
sc.render.image_settings.file_format = "PNG"
if use_gpu:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"
cam = R.cam
cam.data.type = "ORTHO"
cam.data.dof.use_dof = False
sc.camera = cam

if not only_cracks:
    # ---------------------------------------------------------------- spirit flame flipbook (tail up)
    fl = R.souls[0].flame
    fl.hide_render = False
    fl.location = (0, 0, 0)
    fl.rotation_euler = (0, 0, 0)
    fl.scale = (1, 1, 1)
    fl["soul_gain"] = 3.2
    cam.location = (0, -20, 1.6)
    cam.rotation_euler = (math.radians(90), 0, 0)
    cam.data.ortho_scale = 7.0
    sc.render.resolution_x = sc.render.resolution_y = 256
    sc.render.resolution_percentage = 100
    for k in range(16):
        set_value(R.flame_mat, "FlameT", k * 0.11)   # a slow loop of flicker (Roblox plays it back and forth)
        sc.render.filepath = target("flame/flame_%02d.png" % k)
        bpy.ops.render.render(write_still=True, scene=sc.name)
        print("FLAME", k, flush=True)
    fl.hide_render = True

    # ---------------------------------------------------------------- portal swirl from above
    po = R.portal
    po.hide_render = False
    po.location = (0, 0, 0)
    po.rotation_euler = (0, 0, 0)
    po.scale = (1, 1, 1)
    set_value(R.portal_mat, "PortalGain", 6.0)
    set_value(R.portal_mat, "PortalSpin", 0.0)
    cam.location = (0, 0, 10)
    cam.rotation_euler = (0, 0, 0)
    cam.data.ortho_scale = 2.05
    sc.render.resolution_x = sc.render.resolution_y = 1024
    sc.render.filepath = target("portal.png")
    bpy.ops.render.render(write_still=True, scene=sc.name)
    po.hide_render = True
    print("PORTAL", flush=True)

# ---------------------------------------------------------------- crack masks baked on the crystal's own UVs
dg = bpy.context.evaluated_depsgraph_get()
me = bpy.data.meshes.new_from_object(R.crystal.evaluated_get(dg), depsgraph=dg)
shell = D.objects.new("RBX_CrackShell", me)
csc = bpy.context.scene            # the context scene: selection, edit mode and baking work there
csc.collection.objects.link(shell)
csc.render.engine = "CYCLES"
csc.cycles.device = sc.cycles.device
shell.matrix_world = R.crystal.matrix_world.copy()
for o in bpy.context.view_layer.objects:
    o.select_set(False)
shell.select_set(True)
bpy.context.view_layer.objects.active = shell
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(40), island_margin=0.01)
bpy.ops.object.mode_set(mode="OBJECT")

cm = D.materials.new("RBX_CrackBake")
cm.use_nodes = True
nt = cm.node_tree
nt.nodes.clear()
out = nt.nodes.new("ShaderNodeOutputMaterial")
tc = nt.nodes.new("ShaderNodeTexCoord")
vo = nt.nodes.new("ShaderNodeTexVoronoi")
vo.feature = "DISTANCE_TO_EDGE"
vo.inputs["Scale"].default_value = 3.2
nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
math_node = ns["math_node"]
value_node = ns["value_node"]
line = math_node(nt, "SUBTRACT", 1.0, math_node(nt, "MULTIPLY", vo.outputs["Distance"], 32.0, clamp=True))
ln = nt.nodes.new("ShaderNodeVectorMath")
ln.operation = "LENGTH"
nt.links.new(tc.outputs["Object"], ln.inputs[0])
crack_r = value_node(nt, "CrackR", 0.0)
spread = math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", crack_r.outputs[0], ln.outputs["Value"]), 5.0, clamp=True)
em = nt.nodes.new("ShaderNodeEmission")
nt.links.new(math_node(nt, "MULTIPLY", line, spread), em.inputs["Strength"])
nt.links.new(em.outputs[0], out.inputs["Surface"])
img_node = nt.nodes.new("ShaderNodeTexImage")
nt.nodes.active = img_node
shell.data.materials.clear()
shell.data.materials.append(cm)
shell.hide_render = False
csc.cycles.samples = 16
csc.render.bake.margin = 6
for k, radius in enumerate((0.8, 1.6, 2.6), start=1):
    img = D.images.new("crack_%d" % k, 1024, 1024, alpha=False)
    img_node.image = img
    set_value(cm, "CrackR", radius)
    bpy.ops.object.bake(type="EMIT")
    img.filepath_raw = target("crack_%d.png" % k)
    img.file_format = "PNG"
    img.save()
    print("CRACK", k, flush=True)

# recentre like the kit (bounding box), keep the UVs, export alone
bm = bmesh.new()
bm.from_mesh(shell.data)
bmesh.ops.triangulate(bm, faces=bm.faces[:])
lo = Vector([min(v.co[i] for v in bm.verts) for i in range(3)])
hi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
c = (lo + hi) / 2
for v in bm.verts:
    v.co -= c
bm.to_mesh(shell.data)
bm.free()
for poly in shell.data.polygons:
    poly.use_smooth = False
shell.matrix_world.identity()
shell.name = "CrackShell"
for o in bpy.context.view_layer.objects:
    o.select_set(False)
shell.select_set(True)
bpy.ops.export_scene.gltf(filepath=target("crack_shell.glb"), export_format="GLB", use_selection=True,
                          export_materials="NONE", export_yup=True, export_apply=True)
json.dump({"offset": list(c), "size": list(hi - lo), "base": [list(r) for r in R.crystal_base]},
          open(target("crack_shell.json"), "w"))
print("DONE", flush=True)
