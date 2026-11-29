# Renderiza los goblins del proyecto (modelos propios) como sprites PNG transparentes
# para pintarlos en los fondos de la pantalla de carga.
# Uso: blender -b --factory-startup --python render_goblins.py -- <archivo.blend> <salida.png> <angulo_grados> [alto_px]
import math
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1 :]
SRC, OUT, ANGLE = argv[0], argv[1], float(argv[2])
HEIGHT = int(argv[3]) if len(argv) > 3 else 700

bpy.ops.wm.open_mainfile(filepath=SRC)
scene = bpy.context.scene
for o in scene.objects:
    if o.name == "Ground" or (o.type == "MESH" and o.hide_render):
        o.hide_render = True

meshes = [o for o in scene.objects if o.type == "MESH" and not o.hide_render]
pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
center = (lo + hi) / 2
size = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)

cam_data = bpy.data.cameras.new("SpriteCam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = size * 1.12
cam = bpy.data.objects.new("SpriteCam", cam_data)
scene.collection.objects.link(cam)
a = math.radians(ANGLE)
dist = size * 4
# un poco desde arriba (cámara a 12°) para el aire de "plano general" del paisaje
cam.location = center + Vector((math.sin(a) * dist, -math.cos(a) * dist, dist * math.tan(math.radians(12))))
direction = center - cam.location
cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
scene.camera = cam

# EEVEE respeta la "cara oculta" (backface culling) del contorno negro de los modelos;
# Cycles no, y el contorno taparía al goblin entero
for mat in bpy.data.materials:
    mat.use_backface_culling = True
scene.render.engine = "BLENDER_EEVEE"
scene.render.film_transparent = True
scene.render.resolution_x = HEIGHT
scene.render.resolution_y = HEIGHT
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
scene.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("GOBLIN_OK", OUT)
