# Comprueba la exportación para Roblox: abre una escena vacía, importa el FBX (o el GLB) de
# roblox_export y saca vistas de frente, 3/4 y espalda.
#   blender -b --factory-startup --python art/goblin_warrior/verify_roblox_export.py -- art/goblin_warrior [glb]
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else ".")
USE_GLB = "glb" in argv
EXPORT = os.path.join(OUT, "roblox_export")
VIEWS = os.path.join(EXPORT, "check")
os.makedirs(VIEWS, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
if USE_GLB:
    bpy.ops.import_scene.gltf(filepath=os.path.join(EXPORT, "GoblinWarrior.glb"))
else:
    bpy.ops.import_scene.fbx(filepath=os.path.join(EXPORT, "GoblinWarrior.fbx"))

meshes = [o for o in bpy.data.objects if o.type == "MESH"]
# Roblox dibuja las MeshParts por una sola cara (DoubleSided = false), igual que el GLB. El
# FBX no guarda ese ajuste y el importador de Blender ve las dos caras: sin esto, el contorno
# (malla del revés) taparía el modelo de negro solo aquí, en Blender.
for m in bpy.data.materials:
    m.use_backface_culling = True
report = {}
for o in meshes:
    mats = [m.name for m in o.data.materials if m]
    images = sorted({n.image.name for m in o.data.materials if m and m.node_tree for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image})
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    report[o.name] = (tris, mats, images)
    if o.name.startswith("Eyelids"):
        print("[check] ERROR: hay párpados cerrados en la exportación (saldría con los ojos cerrados)")
for name, (tris, mats, images) in sorted(report.items()):
    print(f"[check] {name:14s} {tris:6d} tris  materiales={mats}  texturas={images}")
dg = bpy.context.evaluated_depsgraph_get()
pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
print(f"[check] caja: x {lo.x:.2f}..{hi.x:.2f}  y {lo.y:.2f}..{hi.y:.2f}  z {lo.z:.2f}..{hi.z:.2f}  (alto {hi.z - lo.z:.2f})")
face = sum((p.y for p in pts), 0.0) / len(pts)
print("[check] objetos:", len(meshes), " transformaciones:", {o.name: (tuple(round(x, 3) for x in o.location), tuple(round(x, 3) for x in o.rotation_euler), tuple(round(x, 3) for x in o.scale)) for o in meshes if o.name in ("Head", "LeftFoot")})

scene = bpy.context.scene
for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        scene.render.engine = engine
        break
    except TypeError:
        pass
scene.render.resolution_x, scene.render.resolution_y = 800, 1000
world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.6, 0.65, 1)
scene.world = world
for name, loc, energy in (("Key", (-6, -8, 9), 1500), ("Fill", (7, -5, 5), 500), ("Back", (2, 8, 8), 900)):
    light = bpy.data.lights.new(name, "AREA")
    light.energy = energy
    light.size = 5
    ob = bpy.data.objects.new(name, light)
    scene.collection.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (Vector((0, 0, 2.7)) - ob.location).to_track_quat("-Z", "Y").to_euler()
cam_data = bpy.data.cameras.new("Cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = (hi.z - lo.z) * 1.25
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
center = (lo + hi) / 2
suffix = "_glb" if USE_GLB else ""
for view, d in (("front", (0, -1, 0.05)), ("three_quarter", (-0.7, -0.7, 0.12)), ("back", (0, 1, 0.05))):
    cam.location = center + Vector(d).normalized() * 20
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(VIEWS, f"{view}{suffix}.png")
    bpy.ops.render.render(write_still=True)
print("[check] vistas en", VIEWS)
