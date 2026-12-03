# pyright: reportMissingImports=false
"""Bake the approved Cycles crystal look onto the mesh Roblox already uses (CrystalSkin = crack_shell.glb UVs).

blender -b void_concept_v03.blend --python bake_crystal_v4.py -- <tex_v1_dir> <out_dir> [t=44.0] [size=2048] [samples=256]
Builds the real cinematic scene with ritual_v4.setup()/apply(t) (nothing is saved), puts the shell exactly on the
crystal, and bakes selected-to-active from the glass crystal: each texel = what Cycles sees looking straight into
that facet (refraction of the heart, the back facets, the filigree, the void). Outputs (view transform applied,
like the renders): crystal_bake_color.png (ColorMap) and crystal_bake_emit.png (luminance, for the emissive mask),
both downscaled to 1024 (Roblox SurfaceAppearance limit).
"""
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ritual_v4 as rv  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:]
tex_dir, out_dir = os.path.abspath(argv[0]), os.path.abspath(argv[1])
T = float(argv[2]) if len(argv) > 2 else 44.0
SIZE = int(argv[3]) if len(argv) > 3 else 2048
SAMPLES = int(argv[4]) if len(argv) > 4 else 256
os.makedirs(out_dir, exist_ok=True)

if "A4v2_Crystal" in bpy.data.objects and "V1_VoidConcept" not in bpy.data.scenes:
    # the approved A4 crystal scene (a4_crystal_v2_wip11.blend): the look of the reference renders
    sc = bpy.context.scene
    crystal = bpy.data.objects["A4v2_Crystal"]
else:
    rv.setup()
    rv.apply(T)
    sc = rv.R.sc
    crystal = rv.R.crystal
sc.render.engine = "CYCLES"
sc.cycles.samples = SAMPLES
prefs = bpy.context.preferences.addons["cycles"].preferences
prefs.compute_device_type = "OPTIX"
prefs.get_devices()
for d in prefs.devices:
    d.use = d.type == "OPTIX"
sc.cycles.device = "GPU"

before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=os.path.join(tex_dir, "crack_shell.glb"))
shell = [o for o in bpy.data.objects if o not in before and o.type == "MESH"][0]
shell.matrix_world = crystal.matrix_world.copy()
# (the shell was exported recentred on its bounding box; the crystal's origin is not its centre)
lo = Vector([min(v.co[i] for v in crystal.data.vertices) for i in range(3)])
hi = Vector([max(v.co[i] for v in crystal.data.vertices) for i in range(3)])
shell.matrix_world = crystal.matrix_world @ Matrix.Translation((lo + hi) / 2)
# the shell must not block the light inside the crystal: invisible to every ray, still bakeable
for attr in ("visible_camera", "visible_diffuse", "visible_glossy", "visible_transmission", "visible_volume_scatter",
             "visible_shadow"):
    setattr(shell, attr, False)

img = bpy.data.images.new("crystal_bake", SIZE, SIZE, float_buffer=True)
mat = bpy.data.materials.new("BakeTarget")
mat.use_nodes = True
node = mat.node_tree.nodes.new("ShaderNodeTexImage")
node.image = img
mat.node_tree.nodes.active = node
shell.data.materials.clear()
shell.data.materials.append(mat)

for o in bpy.context.view_layer.objects:
    o.select_set(False)
crystal.hide_set(False)
crystal.select_set(True)
shell.select_set(True)
bpy.context.view_layer.objects.active = shell
print("BAKE start t=%.1f size=%d samples=%d" % (T, SIZE, SAMPLES), flush=True)
bpy.ops.object.bake(type="COMBINED", use_selected_to_active=True, cage_extrusion=0.02, max_ray_distance=0.08,
                    margin=16, use_clear=True)
px0 = img.pixels[:]
print("BAKE done max=%.4f mean=%.4f" % (max(px0), sum(px0) / len(px0)), flush=True)


raw = os.path.join(out_dir, "crystal_bake_color_%d.png" % SIZE)
img.file_format = "PNG"
img.save_render(raw, scene=sc)  # applies the scene view transform (same look as the renders)
print("WROTE", raw, flush=True)
# (1024 ColorMap + luminance emissive mask: scripts/bake_finish.py, outside Blender)
