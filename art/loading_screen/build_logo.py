# Slime Ascension — logo del título para la pantalla de carga (Blender -> PNG transparente).
#
# Uso (sin abrir Blender):
#   blender -b --factory-startup --python art/loading_screen/build_logo.py
#
# "SLIME": letras gordas de gel aqua brillante, redondeadas con remallado de vóxeles y con
# gotitas colgando. "REBIRTH": oro/naranja metálico biselado. Después, en 2D: contorno
# grueso oscuro, resplandor exterior y unos destellos. Salida: loading_assets/Logo_SlimeAscension_old.png
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
import lsart  # noqa: E402
import rbx_creature as rc  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
ASSETS = os.path.join(REPO, "loading_assets")
PREVIEW = os.path.join(HERE, "previews")
os.makedirs(PREVIEW, exist_ok=True)
FONTS = os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts")

random.seed(7)
rc.reset()
lin = rc.lin

FINAL_WIDTH = 1024
SUPERSAMPLE = 2

# --------------------------------------------------------------------------------------
# Letras
# --------------------------------------------------------------------------------------


def text_mesh(ch, font, size, extrude, bevel, offset):
    cu = bpy.data.curves.new("Txt", "FONT")
    cu.body = ch
    cu.font = font
    cu.size = size
    cu.extrude = extrude
    cu.bevel_depth = bevel
    cu.bevel_resolution = 5
    cu.offset = offset
    cu.align_x = "CENTER"
    cu.align_y = "BOTTOM_BASELINE"
    cu.resolution_u = 24
    ob = bpy.data.objects.new("Txt", cu)
    bpy.context.scene.collection.objects.link(ob)
    deps = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(deps))
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)
    return me


def bounds(me):
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    return min(xs), max(xs), min(ys), max(ys)


def place_word(text, font, size, extrude, bevel, offset, spacing, radius, y0, jitter=0.0, scale_jitter=0.0):
    """Coloca las letras sobre un arco (radius > 0: el centro más alto; < 0: más bajo)."""
    meshes = [text_mesh(ch, font, size, extrude, bevel, offset) for ch in text]
    widths = [bounds(me)[1] - bounds(me)[0] for me in meshes]
    total = sum(widths) + spacing * (len(text) - 1)
    x = -total / 2
    placed = []
    for i, me in enumerate(meshes):
        xmin, xmax, _, _ = bounds(me)
        cx = x + widths[i] / 2
        x += widths[i] + spacing
        a = cx / radius
        px = radius * math.sin(a)
        py = radius * math.cos(a) - radius + y0
        rot = -a + random.uniform(-jitter, jitter)
        s = 1 + random.uniform(-scale_jitter, scale_jitter)
        # centra la letra en x (el texto ya está centrado, pero por si acaso)
        shift = -(xmin + xmax) / 2
        placed.append((me, Vector((px, py, 0)), rot, s, shift))
    return placed


def to_bmesh_world(me, loc, rot, s, shift):
    bm = bmesh.new()
    bm.from_mesh(me)
    for v in bm.verts:
        x, y, z = (v.co.x + shift) * s, v.co.y * s, v.co.z * s
        c, sn = math.cos(rot), math.sin(rot)
        v.co = Vector((x * c - y * sn + loc.x, x * sn + y * c + loc.y, z))
    return bm


def drip_points(me, shift, count):
    """Puntos del borde inferior de la letra (rayos de abajo a arriba)."""
    xmin, xmax, ymin, _ = bounds(me)
    bm = bmesh.new()
    bm.from_mesh(me)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    candidates = []
    steps = 40
    for i in range(steps):
        x = xmin + (xmax - xmin) * (0.15 + 0.7 * i / (steps - 1))
        hit = tree.ray_cast(Vector((x, ymin - 1, 0)), Vector((0, 1, 0)))
        if hit[0] is not None and hit[0].y < ymin + 0.12:
            candidates.append(hit[0])
    random.shuffle(candidates)
    chosen = []
    for c in candidates:
        if all(abs(c.x - o.x) > 0.25 for o in chosen):
            chosen.append(c)
        if len(chosen) >= count:
            break
    return [Vector((p.x + shift, p.y, 0)) for p in chosen]


def drip_bmesh(bm, top, length, r, depth):
    """Gota: cuello que se estrecha y un bulbo redondo al final."""
    n = 18
    for i in range(n + 1):
        t = i / n
        radius = r * (1.0 - 0.45 * math.sin(t * math.pi * 0.9))
        y = top.y + 0.05 - (length - r * 0.4) * t
        sphere(bm, Vector((top.x, y, 0)), (radius, radius, radius * depth))
    sphere(bm, Vector((top.x, top.y + 0.05 - length, 0)), (r * 1.25, r * 1.3, r * 1.15 * depth))


def sphere(bm, center, radii):
    geom = bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=1.0)
    for v in geom["verts"]:
        v.co = Vector((v.co.x * radii[0] + center.x, v.co.y * radii[1] + center.y, v.co.z * radii[2] + center.z))


def finish_object(name, bm, remesh_voxel=None, smooth_iters=0, smooth_factor=0.5):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if remesh_voxel:
        mod = ob.modifiers.new("Remesh", "REMESH")
        mod.mode = "VOXEL"
        mod.voxel_size = remesh_voxel
        mod.adaptivity = 0
    if smooth_iters:
        sm = ob.modifiers.new("Smooth", "SMOOTH")
        sm.factor = smooth_factor
        sm.iterations = smooth_iters
    if ob.modifiers:
        deps = bpy.context.evaluated_depsgraph_get()
        new = bpy.data.meshes.new_from_object(ob.evaluated_get(deps))
        ob.modifiers.clear()
        ob.data = new
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


# --------------------------------------------------------------------------------------
# Materiales
# --------------------------------------------------------------------------------------


def _ramp(nt, stops):
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    while len(els) < len(stops):
        els.new(0.5)
    for el, (pos, col) in zip(els, stops):
        el.position = pos
        el.color = (*col, 1)
    return ramp


def front_side_material(name, front_stops, side_color, y_range, rough, metallic=0.0, coat=0.0, sss=0.0, glow=None):
    """Color de frente con degradado vertical; los laterales (extrusión) más oscuros."""
    m = bpy.data.materials.new(name)
    if m.node_tree is None:
        m.use_nodes = True
    nt = m.node_tree
    p = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(coord.outputs["Object"], sep.inputs[0])
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = y_range[0]
    mr.inputs["From Max"].default_value = y_range[1]
    nt.links.new(sep.outputs["Y"], mr.inputs["Value"])
    front = _ramp(nt, front_stops)
    nt.links.new(mr.outputs["Result"], front.inputs["Fac"])

    geo = nt.nodes.new("ShaderNodeNewGeometry")
    nsep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Normal"], nsep.inputs[0])
    side_ramp = nt.nodes.new("ShaderNodeMapRange")
    side_ramp.inputs["From Min"].default_value = 0.25
    side_ramp.inputs["From Max"].default_value = 0.8
    nt.links.new(nsep.outputs["Z"], side_ramp.inputs["Value"])
    mixc = nt.nodes.new("ShaderNodeMix")
    mixc.data_type = "RGBA"
    mixc.inputs[7].default_value = (*side_color, 1)  # A
    nt.links.new(side_ramp.outputs["Result"], mixc.inputs[0])
    nt.links.new(front.outputs["Color"], mixc.inputs[7])
    mixc.inputs[6].default_value = (*side_color, 1)
    nt.links.new(front.outputs["Color"], mixc.inputs[7])
    nt.links.new(mixc.outputs[2], p.inputs["Base Color"])

    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metallic
    if coat:
        p.inputs["Coat Weight"].default_value = coat
        p.inputs["Coat Roughness"].default_value = 0.03
    if sss:
        p.inputs["Subsurface Weight"].default_value = sss
        p.inputs["Subsurface Scale"].default_value = 0.08
    if glow:
        # brillo interior: más fuerte en el centro de cada forma (de frente a la cámara)
        lw = nt.nodes.new("ShaderNodeLayerWeight")
        lw.inputs["Blend"].default_value = 0.45
        inv = nt.nodes.new("ShaderNodeMath")
        inv.operation = "SUBTRACT"
        inv.inputs[0].default_value = 1.0
        nt.links.new(lw.outputs["Facing"], inv.inputs[1])
        pw = nt.nodes.new("ShaderNodeMath")
        pw.operation = "POWER"
        pw.inputs[1].default_value = 2.5
        nt.links.new(inv.outputs[0], pw.inputs[0])
        mul = nt.nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = glow[1]
        nt.links.new(pw.outputs[0], mul.inputs[0])
        p.inputs["Emission Color"].default_value = (*glow[0], 1)
        nt.links.new(mul.outputs[0], p.inputs["Emission Strength"])
    return m


# --------------------------------------------------------------------------------------
# Construcción
# --------------------------------------------------------------------------------------

black = bpy.data.fonts.load(os.path.join(FONTS, "seguibl.ttf"))  # Segoe UI Black: muy gorda
serif = bpy.data.fonts.load(os.path.join(FONTS, "palab.ttf"))  # Palatino Bold: toque de fantasía

# SLIME: gel
slime_letters = place_word(
    "SLIME", black, 1.75, extrude=0.16, bevel=0.13, offset=-0.09, spacing=0.14, radius=7.5, y0=0.0,
    jitter=0.05, scale_jitter=0.04,
)
bm = bmesh.new()
drip_counts = [1, 1, 1, 2, 1]
for (me, loc, rot, s, shift), count in zip(slime_letters, drip_counts):
    for p in drip_points(me, shift, count):
        local = bmesh.new()
        drip_bmesh(local, p, random.uniform(0.3, 0.6), random.uniform(0.065, 0.085), 1.6)
        tmp = bpy.data.meshes.new("drip")
        local.to_mesh(tmp)
        local.free()
        dbm = to_bmesh_world(tmp, loc, rot, s, 0.0)
        dbm.to_mesh(tmp)
        dbm.free()
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    lbm = to_bmesh_world(me, loc, rot, s, shift)
    tmp = bpy.data.meshes.new("letter")
    lbm.to_mesh(tmp)
    lbm.free()
    bm.from_mesh(tmp)
    bpy.data.meshes.remove(tmp)
slime_ob = finish_object("SLIME", bm, remesh_voxel=0.009, smooth_iters=16, smooth_factor=0.65)
sx = [v.co.y for v in slime_ob.data.vertices]
SLIME_MAT = front_side_material(
    "SlimeGel",
    front_stops=(
        (0.0, lin(0, 105, 195)),
        (0.45, lin(0, 170, 245)),
        (0.8, lin(50, 215, 255)),
        (1.0, lin(185, 250, 255)),
    ),
    side_color=lin(4, 50, 120),
    y_range=(min(sx) + 0.25, max(sx)),
    rough=0.08,
    coat=1.0,
    sss=0.25,
    glow=(lin(110, 240, 255), 0.35),
)
rc.give(slime_ob, SLIME_MAT)

# REBIRTH: oro
rebirth_letters = place_word(
    "REBIRTH", serif, 0.95, extrude=0.12, bevel=0.035, offset=0.0, spacing=0.05, radius=-16.0, y0=-1.0,
    jitter=0.0,
)
bm = bmesh.new()
for me, loc, rot, s, shift in rebirth_letters:
    lbm = to_bmesh_world(me, loc + Vector((0.35, 0, 0)), rot, s, shift)
    tmp = bpy.data.meshes.new("letter")
    lbm.to_mesh(tmp)
    lbm.free()
    bm.from_mesh(tmp)
    bpy.data.meshes.remove(tmp)
rebirth_ob = finish_object("REBIRTH", bm)
rebirth_ob.location.z = 0.45
rebirth_ob.rotation_euler.z = math.radians(-2.5)
ry = [v.co.y for v in rebirth_ob.data.vertices]
GOLD = front_side_material(
    "Gold",
    front_stops=(
        (0.0, lin(235, 110, 15)),
        (0.4, lin(255, 170, 35)),
        (0.75, lin(255, 220, 95)),
        (1.0, lin(255, 245, 180)),
    ),
    side_color=lin(165, 70, 12),
    y_range=(min(ry), max(ry)),
    rough=0.3,
    metallic=1.0,
)
rc.give(rebirth_ob, GOLD)

# --------------------------------------------------------------------------------------
# Luces, cámara y render
# --------------------------------------------------------------------------------------

lsart.world_hdri("studio.exr", strength=1.3, rotation=math.radians(30))
lsart.area_light("Key", (-5, 4, 9), (0, 0, 0), 900, 4)
lsart.area_light("Strip", (0, 6, 5), (0, 0.4, 0), 700, 14, size_y=0.6)  # brillo largo arriba
lsart.area_light("Softbox", (0, -6, 14), (0, 0, 0), 1500, 12)  # lo reflejan los frentes planos (oro brillante)
lsart.area_light("Rim", (3, 5, -4), (0, 0, 0), 1200, 3, color=(0.7, 0.95, 1.0))
lsart.area_light("Fill", (6, -5, 6), (0, 0, 0), 250, 6, color=(1.0, 0.85, 0.7))

deps = bpy.context.evaluated_depsgraph_get()
pts = [o.matrix_world @ v.co for o in (slime_ob, rebirth_ob) for v in o.data.vertices]
xmin, xmax = min(p.x for p in pts), max(p.x for p in pts)
ymin, ymax = min(p.y for p in pts), max(p.y for p in pts)
center = Vector(((xmin + xmax) / 2, (ymin + ymax) / 2, 0))
width, height = (xmax - xmin) * 1.06, (ymax - ymin) * 1.12

cam_data = bpy.data.cameras.new("Cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = width
cam = bpy.data.objects.new("Cam", cam_data)
bpy.context.scene.collection.objects.link(cam)
tilt = math.radians(13)  # un poco desde abajo: se ve el grosor de las letras
cam.location = center + Vector((0, -math.sin(tilt) * 20, math.cos(tilt) * 20))
cam.rotation_euler = (tilt, 0, 0)
bpy.context.scene.camera = cam

render_w = int(FINAL_WIDTH * SUPERSAMPLE * 0.9)
render_h = int(render_w * height / width)
lsart.setup_cycles(samples=256, width=render_w, height=render_h)
if "layout" in sys.argv:
    bpy.context.scene.cycles.samples = 16
raw_path = lsart.render_to(os.path.join(PREVIEW, "logo_raw.png"))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "logo.blend"))

# --------------------------------------------------------------------------------------
# 2D: contorno, resplandor y destellos
# --------------------------------------------------------------------------------------


def sparkle(size, color):
    """Destello de 4 puntas."""
    h = w = size
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx = cy = (size - 1) / 2
    dx, dy = np.abs(xx - cx) / (size / 2), np.abs(yy - cy) / (size / 2)
    star = np.clip(1 - (np.sqrt(dx) + np.sqrt(dy)) * 1.0, 0, 1) ** 0.8
    core = np.clip(1 - np.hypot(dx, dy) * 4, 0, 1)
    a = np.clip(star + core, 0, 1)
    return lsart.solid_from_mask(a, color)


import numpy as np  # noqa: E402

art = lsart.load(raw_path)
S = SUPERSAMPLE
logo = lsart.outline_and_glow(
    art,
    outline_px=9 * S,
    outline_color=lsart.srgb(10, 18, 42),
    glow_px=22 * S,
    glow_color=lsart.srgb(70, 215, 255),
    glow_strength=0.75,
)
# destellos sobre las letras de gel
H, W = logo.shape[:2]
for fx, fy, size in ((0.22, 0.2, 70), (0.73, 0.16, 54), (0.88, 0.62, 44)):
    sp = sparkle(size * S, (1, 1, 1))
    lsart.over(logo, sp, int(W * fx - sp.shape[1] / 2), int(H * fy - sp.shape[0] / 2), opacity=0.95)
logo = lsart.crop_to_content(logo, margin=4 * S)
logo = lsart.downsample(logo, S)
if logo.shape[1] > FINAL_WIDTH:
    logo = lsart.resize(logo, FINAL_WIDTH, int(logo.shape[0] * FINAL_WIDTH / logo.shape[1]))
out = lsart.save(logo, os.path.join(ASSETS, "Logo_SlimeAscension_old.png"))

# Vista previa sobre fondo oscuro (para revisar)
bg = lsart.blank(logo.shape[0] + 80, logo.shape[1] + 80, lsart.srgb(20, 28, 52), 1.0)
lsart.over(bg, logo, 40, 40)
lsart.save(bg, os.path.join(PREVIEW, "logo_on_dark.png"))
print("LOGO_OK", out, logo.shape)
