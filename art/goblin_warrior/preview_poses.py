# Vista previa de las animaciones del Goblin Guerrero (las del juego) en Blender.
# Lee src/client/GoblinWarriorPoses.json y las articulaciones de
# src/server/MonsterRigs/GoblinWarrior.luau, abre goblin_warrior_roblox.blend y saca una
# imagen por fotograma clave en art/goblin_warrior/previews/anim/.
#   blender -b --factory-startup --python art/goblin_warrior/preview_poses.py -- art/goblin_warrior
import json
import math
import os
import re
import sys

import bpy
from mathutils import Euler, Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else ".")
REPO = os.path.abspath(os.path.join(OUT, "..", ".."))
ONLY = argv[1:]  # nombres de animaciones (opcional)

poses = json.load(open(os.environ.get("POSES", os.path.join(REPO, "src", "client", "GoblinWarriorPoses.json")), encoding="utf-8"))
rig = open(os.path.join(REPO, "src", "server", "MonsterRigs", "GoblinWarrior.luau"), encoding="utf-8").read()
JOINTS = []
for name, p0, p1, x, y, z in re.findall(
    r'Name = "(\w+)", Part0 = "(\w+)", Part1 = "(\w+)", Position = Vector3\.new\(([-\d.]+), ([-\d.]+), ([-\d.]+)\)', rig
):
    JOINTS.append((name, p0, p1, Vector((float(x), float(y), float(z)))))
JOINT_OF = {child: (name, parent, pos) for name, parent, child, pos in JOINTS}
ATTACHED = {"Sword": "RightHand", "Shield": "LeftHand"}

bpy.ops.wm.open_mainfile(filepath=os.path.join(OUT, "goblin_warrior_roblox.blend"))
parts = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
rest = {name: o.matrix_world.copy() for name, o in parts.items()}


def frame_pose(frame):
    pose = dict(poses["Stance"])
    pose.update(frame["Pose"])
    return pose


def apply(pose):
    cache = {}

    def posed(part):
        if part in cache:
            return cache[part]
        name, parent, pivot = JOINT_OF[part]
        rot = Euler([math.radians(a) for a in pose.get(name, (0, 0, 0))], "XYZ").to_matrix().to_4x4()
        local = Matrix.Translation(pivot) @ rot @ Matrix.Translation(-pivot)
        if name == "Root":
            local = Matrix.Translation(Vector(pose.get("RootMove", (0, 0, 0)))) @ local
        base = Matrix.Identity(4) if parent == "HumanoidRootPart" else posed(parent)
        cache[part] = base @ local
        return cache[part]

    for name, ob in parts.items():
        ob.matrix_world = posed(ATTACHED.get(name, name)) @ rest[name]


scene = bpy.context.scene
for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        scene.render.engine = engine
        break
    except TypeError:
        pass
scene.render.resolution_x, scene.render.resolution_y = 600, 700
for m in bpy.data.materials:
    m.use_backface_culling = True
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
cam_data.ortho_scale = 8.5
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
center = Vector((0, -0.6, 2.8))
outdir = os.path.join(OUT, "previews", "anim")
os.makedirs(outdir, exist_ok=True)
views = {"front": (0, -1, 0.15), "side": (-1, -0.25, 0.15)}
for anim_name, anim in poses["Animations"].items():
    if ONLY and anim_name not in ONLY:
        continue
    for index, frame in enumerate(anim["Frames"]):
        apply(frame_pose(frame))
        for view, d in views.items():
            cam.location = center + Vector(d).normalized() * 20
            cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(outdir, f"{anim_name}_{index}_{frame['Time']:.2f}_{view}.png")
            bpy.ops.render.render(write_still=True)
print("[poses] listo:", outdir)
