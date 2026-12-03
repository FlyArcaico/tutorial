# pyright: reportMissingImports=false
"""Bake the cut-emerald look of the crystal onto the crack shell's UVs (the real-time crystal "skin").

blender -b --factory-startup --python roblox_crystal_skin.py -- <tex_dir> [gpu|cpu]
Reads <tex_dir>/crack_shell.glb (same mesh and UVs the Roblox kit already has) and writes, never overwriting:
  crystal_color.png  the facets: dark emerald to mint, a few near-white "table" facets, brighter toward the heart
  crystal_emit.png   emissive mask: the bright facets and the glow around the heart (Roblox lights it by itself)
"""
import math
import os
import random
import sys

import bmesh
import bpy

args = sys.argv[sys.argv.index("--") + 1:]
tex_dir = args[0]
use_gpu = (args[1] if len(args) > 1 else "gpu") == "gpu"


def target(name):
    path = os.path.join(tex_dir, name)
    if os.path.exists(path):
        raise SystemExit("refusing to overwrite " + path)
    return path


suffix = args[2] if len(args) > 2 else ""
out_color, out_emit = target("crystal_color%s.png" % suffix), target("crystal_emit%s.png" % suffix)

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=os.path.join(tex_dir, "crack_shell.glb"))
shell = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
me = shell.data

# one random value per facet (FACE domain): the brilliant-cut sparkle
rng = random.Random(7)
attr = me.attributes.new("facet", "FLOAT", "FACE")
for k in range(len(me.polygons)):
    attr.data[k].value = rng.random()
zs = [v.co.z for v in me.vertices]
lo, hi = min(zs), max(zs)
heart_z = lo + 0.33 * (hi - lo)   # the heart sits in the lower third of the drop

sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 8
sc.render.bake.margin = 8
if use_gpu:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    for d in prefs.devices:
        d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU"

mat = bpy.data.materials.new("SkinBake")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
N, L = nt.nodes.new, nt.links.new
out = N("ShaderNodeOutputMaterial")
em = N("ShaderNodeEmission")
L(em.outputs[0], out.inputs["Surface"])
fa = N("ShaderNodeAttribute")
fa.attribute_type = "GEOMETRY"
fa.attribute_name = "facet"
tc = N("ShaderNodeTexCoord")
sep = N("ShaderNodeSeparateXYZ")
L(tc.outputs["Object"], sep.inputs[0])


def math_node(op, a, b=None):
    n = N("ShaderNodeMath")
    n.operation = op
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            L(v, n.inputs[i])
    return n.outputs[0]


# glow around the heart: distance from (0, 0, heart_z) in object space
off = N("ShaderNodeVectorMath")
off.operation = "SUBTRACT"
L(tc.outputs["Object"], off.inputs[0])
off.inputs[1].default_value = (0, 0, heart_z)
ln = N("ShaderNodeVectorMath")
ln.operation = "LENGTH"
L(off.outputs[0], ln.inputs[0])
radius = 0.32 * (hi - lo)
core = math_node("POWER", math_node("MAXIMUM", math_node("SUBTRACT", 1.0, math_node("DIVIDE", ln.outputs["Value"], radius)), 0.0), 1.6)
sparkle = math_node("POWER", fa.outputs["Fac"], 3.5)          # most facets dark, some bright
table = math_node("GREATER_THAN", fa.outputs["Fac"], 0.93)      # a few near-white facets

ramp = N("ShaderNodeValToRGB")   # facet value -> emerald
cr = ramp.color_ramp
cr.elements[0].position, cr.elements[0].color = 0.0, (0.012, 0.075, 0.05, 1)
cr.elements[1].position, cr.elements[1].color = 0.62, (0.10, 0.48, 0.33, 1)
e = cr.elements.new(0.86)
e.color = (0.30, 0.80, 0.60, 1)
e = cr.elements.new(1.0)
e.color = (0.78, 1.0, 0.92, 1)
mix_in = math_node("ADD", math_node("MULTIPLY", sparkle, 0.8), math_node("MULTIPLY", core, 0.25))
L(math_node("MINIMUM", math_node("ADD", mix_in, math_node("MULTIPLY", table, 0.3)), 1.0), ramp.inputs[0])

emit_val = math_node("MINIMUM", math_node("ADD", math_node("ADD", math_node("MULTIPLY", sparkle, 0.3),
                                                             math_node("MULTIPLY", table, 0.5)),
                                          math_node("MULTIPLY", core, 0.7)), 1.0)
switch = N("ShaderNodeMix")   # Factor 0 = colour, 1 = emissive mask (set before each bake)
switch.data_type = "RGBA"
switch.name = "Switch"
L(ramp.outputs["Color"], switch.inputs[6])
L(emit_val, switch.inputs[7])
L(switch.outputs[2], em.inputs["Color"])

img_node = N("ShaderNodeTexImage")
nt.nodes.active = img_node
me.materials.clear()
me.materials.append(mat)

for o in bpy.context.view_layer.objects:
    o.select_set(False)
shell.select_set(True)
bpy.context.view_layer.objects.active = shell
for fac, path in ((0.0, out_color), (1.0, out_emit)):
    switch.inputs[0].default_value = fac
    img = bpy.data.images.new(os.path.basename(path), 1024, 1024, alpha=False)
    img_node.image = img
    bpy.ops.object.bake(type="EMIT")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    print("BAKED", path, flush=True)
print("DONE", math.isfinite(heart_z), flush=True)
