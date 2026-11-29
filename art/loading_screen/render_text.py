# Texto dorado en 3D (Blender) con bisel y metal pulido, fondo transparente.
# Uso: blender -b --factory-startup --python render_text.py -- "<texto>" <salida.png> [fuente.ttf] [ancho_px]
import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lsart  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1 :]
TEXT, OUT = argv[0], argv[1]
FONT = argv[2] if len(argv) > 2 else r"C:\Windows\Fonts\constanb.ttf"
WIDTH = int(argv[3]) if len(argv) > 3 else 900

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)

curve = bpy.data.curves.new("Txt", "FONT")
curve.body = TEXT
curve.font = bpy.data.fonts.load(FONT)
curve.align_x = "CENTER"
curve.align_y = "CENTER"
curve.size = 1.0
curve.space_character = 1.18
curve.extrude = 0.06
curve.bevel_depth = 0.022
curve.bevel_resolution = 4
ob = bpy.data.objects.new("Txt", curve)
bpy.context.scene.collection.objects.link(ob)

# oro pulido: degradado vertical (claro arriba, cálido abajo) + metal
mat = bpy.data.materials.new("Gold")
mat.use_nodes = True
nt = mat.node_tree
bsdf = nt.nodes["Principled BSDF"]
bsdf.inputs["Metallic"].default_value = 0.75
bsdf.inputs["Roughness"].default_value = 0.3
coord = nt.nodes.new("ShaderNodeTexCoord")
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
ramp = nt.nodes.new("ShaderNodeValToRGB")
nt.links.new(coord.outputs["Object"], sep.inputs[0])
mapr = nt.nodes.new("ShaderNodeMapRange")
mapr.inputs["From Min"].default_value = -0.4
mapr.inputs["From Max"].default_value = 0.45
nt.links.new(sep.outputs["Y"], mapr.inputs["Value"])
nt.links.new(mapr.outputs["Result"], ramp.inputs["Fac"])
els = ramp.color_ramp.elements
els[0].position, els[0].color = 0.0, (0.62, 0.32, 0.06, 1)
els[1].position, els[1].color = 1.0, (1.0, 0.93, 0.62, 1)
mid = els.new(0.55)
mid.color = (0.95, 0.66, 0.2, 1)
nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
ob.data.materials.append(mat)

lsart.world_hdri("studio.exr", strength=1.3, rotation=math.radians(30))
lsart.area_light("Key", (-4, 4, 8), (0, 0, 0), 600, 4)
lsart.area_light("Rim", (3, 5, -2), (0, 0, 0), 400, 3, color=(0.8, 0.95, 1.0))
lsart.area_light("Front", (0, -1, 9), (0, 0, 0), 300, 10)

bpy.context.view_layer.update()
dims = ob.dimensions
cam_data = bpy.data.cameras.new("Cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = max(dims.x, dims.y * 3) * 1.12
cam = bpy.data.objects.new("Cam", cam_data)
bpy.context.scene.collection.objects.link(cam)
cam.location = (0, 0, 10)
bpy.context.scene.camera = cam
h = int(WIDTH * max(dims.y * 1.7, 0.1) / (cam_data.ortho_scale))
lsart.setup_cycles(samples=128, width=WIDTH, height=max(64, h))
lsart.render_to(OUT)
print("TEXT_OK", OUT)
