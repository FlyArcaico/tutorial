# Logo concepts (scratch). Usage: blender -b --factory-startup --python concepts.py -- A|B|C [fast]
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

REPO = r"C:\Users\falda\OneDrive\Documentos\RobloxProjects\tutorial"
sys.path.insert(0, os.path.join(REPO, "art", "loading_screen"))
sys.path.insert(0, os.path.join(REPO, "art", "lib"))
import lsart  # noqa: E402
import numpy as np  # noqa: E402
import rbx_creature as rc  # noqa: E402

OUT = os.path.dirname(os.path.abspath(__file__))
argv = sys.argv[sys.argv.index("--") + 1 :]
CONCEPT = argv[0]
FAST = "fast" in argv
OPTS = dict(a.split("=", 1) for a in argv if "=" in a)
TOP = OPTS.get("top", "SLIME")
SUB = OPTS.get("sub", "REBIRTH")
NAME = OPTS.get("name", CONCEPT)
FONTS = r"C:\Windows\Fonts"
lin = rc.lin
rc.reset()


def font(name):
    return bpy.data.fonts.load(os.path.join(FONTS, name))


def link(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def text(body, fnt, size, extrude, bevel, spacing=1.0, small_caps=False, offset=0.0):
    cu = bpy.data.curves.new("T", "FONT")
    cu.body = body
    cu.font = fnt
    cu.size = size
    cu.extrude = extrude
    cu.bevel_depth = bevel
    cu.bevel_resolution = 4
    cu.offset = offset
    cu.space_character = spacing
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.resolution_u = 20
    if small_caps:
        cu.small_caps_scale = 0.78
        for i in range(len(body)):
            cu.body_format[i].use_small_caps = True
    return link(bpy.data.objects.new("T_" + body, cu))


def to_mesh(ob):
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(deps))
    new = link(bpy.data.objects.new(ob.name + "_mesh", me))
    new.matrix_world = ob.matrix_world.copy()
    bpy.data.objects.remove(ob)
    return new


def ramp(nt, stops):
    r = nt.nodes.new("ShaderNodeValToRGB")
    els = r.color_ramp.elements
    while len(els) < len(stops):
        els.new(0.5)
    for el, (pos, col) in zip(els, stops):
        el.position = pos
        el.color = (*col, 1)
    return r


def shaded(name, stops, side, y_range, rough=0.3, metallic=1.0, coat=0.0, sss=0.0, glow=None, flat=False):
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
    front = ramp(nt, stops)
    nt.links.new(mr.outputs["Result"], front.inputs["Fac"])
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    nsep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Normal"], nsep.inputs[0])
    sr = nt.nodes.new("ShaderNodeMapRange")
    sr.inputs["From Min"].default_value = 0.3
    sr.inputs["From Max"].default_value = 0.85
    nt.links.new(nsep.outputs["Z"], sr.inputs["Value"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    nt.links.new(sr.outputs["Result"], mix.inputs[0])
    mix.inputs[6].default_value = (*side, 1)
    nt.links.new(front.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = metallic
    if coat:
        p.inputs["Coat Weight"].default_value = coat
        p.inputs["Coat Roughness"].default_value = 0.03
    if sss:
        p.inputs["Subsurface Weight"].default_value = sss
        p.inputs["Subsurface Scale"].default_value = 0.08
    if glow:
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


def emissive(name, color, strength):
    m = bpy.data.materials.new(name)
    if m.node_tree is None:
        m.use_nodes = True
    p = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Emission Color"].default_value = (*color, 1)
    p.inputs["Emission Strength"].default_value = strength
    return m


def give(ob, mat):
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return ob


GOLD_STOPS = ((0.0, lin(190, 95, 25)), (0.45, lin(240, 170, 60)), (0.8, lin(255, 225, 140)), (1.0, lin(255, 246, 205)))
GOLD_SIDE = lin(120, 60, 18)
SILVER_STOPS = ((0.0, lin(120, 135, 160)), (0.5, lin(200, 212, 228)), (1.0, lin(250, 252, 255)))
SILVER_SIDE = lin(70, 80, 100)


def gold(y_range, rough=0.22):
    return shaded("Gold", GOLD_STOPS, GOLD_SIDE, y_range, rough=rough)


def silver(y_range, rough=0.2):
    return shaded("Silver", SILVER_STOPS, SILVER_SIDE, y_range, rough=rough)


def gem_material():
    m = shaded(
        "Gem",
        ((0.0, lin(0, 70, 150)), (0.5, lin(20, 170, 230)), (1.0, lin(170, 245, 255))),
        lin(0, 40, 100),
        (-0.6, 0.6),
        rough=0.05,
        metallic=0.0,
        coat=1.0,
        glow=(lin(90, 230, 255), 1.4),
    )
    return m


def bm_obj(name, bm, flat=False):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = not flat
    return link(bpy.data.objects.new(name, me))


def spike(bm, angle, r0, r1, w, d):
    """Rayo afilado (sección de rombo) del radio r0 al r1."""
    c, s = math.cos(angle), math.sin(angle)
    rm = r0 + (r1 - r0) * 0.28

    def P(r, t, z):
        return bm.verts.new((r * c - t * s, r * s + t * c, z))

    inner, outer = P(r0, 0, 0), P(r1, 0, 0)
    a, b = P(rm, w, 0), P(rm, -w, 0)
    f, k = P(rm, 0, d), P(rm, 0, -d)
    for tri in ((inner, a, f), (inner, f, b), (inner, b, k), (inner, k, a), (outer, f, a), (outer, b, f), (outer, k, b), (outer, a, k)):
        bm.faces.new(tri)


def teardrop(bm, height, width, segments=8, rings=10, depth=1.0, power=1.0):
    """Gota de cristal facetada, punta arriba, centrada en el origen."""
    prev = None
    top = bm.verts.new((0, height / 2, 0))
    bottom = None
    ring_list = []
    for i in range(1, rings):
        t = math.pi * i / rings
        y = math.cos(t) * height / 2
        r = math.sin(t) * (math.sin(t / 2) ** power) * width / 2
        ring = []
        for j in range(segments):
            a = 2 * math.pi * j / segments
            ring.append(bm.verts.new((math.cos(a) * r, y, math.sin(a) * r * depth)))
        ring_list.append(ring)
    bottom = bm.verts.new((0, -height / 2, 0))
    for j in range(segments):
        bm.faces.new((top, ring_list[0][j], ring_list[0][(j + 1) % segments]))
        bm.faces.new((bottom, ring_list[-1][(j + 1) % segments], ring_list[-1][j]))
    for a, b in zip(ring_list, ring_list[1:]):
        for j in range(segments):
            bm.faces.new((a[j], b[j], b[(j + 1) % segments], a[(j + 1) % segments]))


def curve_path(name, pts, radius, cyclic=True):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 4
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for p, co in zip(sp.points, pts):
        p.co = (co[0], co[1], co[2] if len(co) > 2 else 0, 1)
    sp.use_cyclic_u = cyclic
    return link(bpy.data.objects.new(name, cu))


def circle_pts(r, n=128, cx=0, cy=0, z=0):
    return [(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n), z) for i in range(n)]


def droplet_pts(h, w, n=160, cy=0, z=0):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        pts.append((math.sin(t) * math.sin(t / 2) * w / 2 * 1.3, cy + math.cos(t) * h / 2, z))
    return pts


def bar(name, a, b, radius):
    return rc.cylinder(name, a, b, radius, seg=12)


def bounds(objs):
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return (min(p.x for p in pts), max(p.x for p in pts), min(p.y for p in pts), max(p.y for p in pts))


# --------------------------------------------------------------------------------------
# Concepts
# --------------------------------------------------------------------------------------
emblem_objs = []

if CONCEPT == "A":
    # Royal Crest: emblema de cristal con corona de rayos + título clásico en oro
    serif = font("constanb.ttf")
    title = text("Slime Ascension", serif, 1.0, 0.08, 0.008, spacing=1.12, small_caps=True)
    give(title, gold((-0.4, 0.4)))
    bm = bmesh.new()
    cy = 1.62
    for i in range(16):
        ang = math.pi / 2 + i * math.pi / 8
        if i == 8:
            continue  # sin rayo hacia el título
        long = i % 4 == 0
        mid = i % 2 == 0
        r1 = 1.75 if long else (1.3 if mid else 1.08)
        spike(bm, ang, 0.86, r1, 0.075 if long else 0.05, 0.05)
    for v in bm.verts:
        v.co.y += cy
    rays = give(bm_obj("Rays", bm, flat=True), gold((cy - 1.7, cy + 1.7), rough=0.18))
    ring = give(curve_path("Ring", circle_pts(0.86, cy=cy), 0.055), gold((cy - 0.9, cy + 0.9)))
    ring2 = give(curve_path("Ring2", circle_pts(0.72, cy=cy), 0.022), silver((cy - 0.8, cy + 0.8)))
    bm = bmesh.new()
    teardrop(bm, 1.05, 0.95, segments=10, rings=9, depth=0.6)
    for v in bm.verts:
        v.co.y += cy - 0.04
        v.co.z += 0.08
    gem = give(bm_obj("Gem", bm, flat=True), gem_material())
    emblem_objs = [rays, ring, ring2, gem]
    # divisor bajo el título
    tb = bounds([title])
    y = -0.5
    half = (tb[1] - tb[0]) / 2
    for sgn in (-1, 1):
        xa, xb = sorted((sgn * 0.22, sgn * half * 0.82))
        give(bar("Line", (xa, y, 0), (xb, y, 0), 0.016), silver((y - 0.1, y + 0.1)))
    bm = bmesh.new()
    for ang in (0, math.pi):
        spike(bm, ang, 0.0, 0.2, 0.09, 0.05)
    for v in bm.verts:
        v.co.y += y
    give(bm_obj("Diamond", bm, flat=True), gold((y - 0.2, y + 0.2), rough=0.15))
    POST = dict(outline=2.5, glow_color=lsart.srgb(255, 200, 110), glow=18, glow_strength=0.35, shadow=True)

elif CONCEPT == "B":
    # Living Gel: "SLIME" de gel vivo + "REBIRTH" en plata sobre placa + círculo mágico
    black = font("seguibl.ttf")
    serif = font("constanb.ttf")
    slime = text(TOP, black, 1.7, 0.16, 0.12, spacing=1.04, offset=-0.085)
    slime = to_mesh(slime)
    mod = slime.modifiers.new("Remesh", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = 0.012
    sm = slime.modifiers.new("Smooth", "SMOOTH")
    sm.factor = 0.6
    sm.iterations = 12
    for p in slime.data.polygons:
        p.use_smooth = True
    give(
        slime,
        shaded(
            "Gel",
            ((0.0, lin(0, 95, 190)), (0.45, lin(0, 175, 245)), (0.8, lin(60, 220, 255)), (1.0, lin(190, 250, 255))),
            lin(4, 45, 115),
            (-0.6, 0.6),
            rough=0.08,
            metallic=0.0,
            coat=1.0,
            sss=0.25,
            glow=(lin(110, 240, 255), 0.4),
        ),
    )
    sb = bounds([slime])
    y = sb[2] - 0.38
    reb = text(SUB, serif, 0.5, 0.04, 0.012, spacing=1.55 if len(SUB) <= 7 else 1.3)
    reb.location = (0, y, 0.35)
    give(reb, silver((-0.25, 0.25)))
    rb = bounds([reb])
    plate = rc.box("Plate", (0, y, 0.2), ((rb[1] - rb[0]) + 0.9, 0.62, 0.12))
    bev = plate.modifiers.new("Bevel", "BEVEL")
    bev.width = 0.05
    bev.segments = 4
    give(plate, shaded("Plate", ((0, lin(4, 8, 22)), (1, lin(12, 22, 50))), lin(3, 6, 16), (y - 0.3, y + 0.3), rough=0.85, metallic=0.0))
    for sgn in (-1, 1):  # remates dorados
        give(bar("Trim", ((rb[1] - rb[0]) / 2 * sgn * 0 + -((rb[1] - rb[0]) + 0.9) / 2, y + sgn * 0.31, 0.27), (((rb[1] - rb[0]) + 0.9) / 2, y + sgn * 0.31, 0.27), 0.022), gold((y - 0.4, y + 0.4)))
    # círculo mágico detrás
    cy = (sb[2] + sb[3]) / 2 - 0.25
    R = 2.1
    glow_mat = emissive("Rune", lin(80, 210, 255), 4.0)
    for r, w in ((R, 0.025), (R - 0.16, 0.012), (R * 0.62, 0.01)):
        give(curve_path("Circle", circle_pts(r, cy=cy, z=-0.6), w), glow_mat)
    bm = bmesh.new()
    for i in range(48):
        a = 2 * math.pi * i / 48
        rr = R - 0.08
        size = 0.035 if i % 4 else 0.06
        geom = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=size)
        for v in geom["verts"]:
            v.co += Vector((math.cos(a) * rr, cy + math.sin(a) * rr, -0.6))
    give(bm_obj("Dots", bm), glow_mat)
    # hexagrama fino
    for k in range(2):
        pts = [(R * 0.62 * math.cos(math.pi / 2 + k * math.pi + i * 2 * math.pi / 3), cy + R * 0.62 * math.sin(math.pi / 2 + k * math.pi + i * 2 * math.pi / 3), -0.6) for i in range(3)]
        give(curve_path("Tri", pts, 0.008), glow_mat)
    POST = dict(outline=8, glow_color=lsart.srgb(70, 215, 255), glow=22, glow_strength=0.6, shadow=False)

else:
    # Sigil: emblema de gota con orbe + rótulo horizontal fino y espaciado
    thin = font("constan.ttf")
    cy = 0.0
    drop = give(curve_path("Drop", droplet_pts(2.5, 1.7, cy=cy), 0.06), gold((-1.3, 1.3)))
    inner = give(curve_path("Inner", droplet_pts(1.75, 1.15, cy=cy - 0.2), 0.02), silver((-1.0, 1.0)))
    orb = rc.ellipsoid("Orb", (0, cy - 0.5, 0.05), (0.32, 0.32, 0.25), seg=32, rings=16)
    give(orb, gem_material())
    # creciente de renacimiento: arco plateado alrededor del orbe
    arc = [(0.55 * math.cos(a), cy - 0.5 + 0.55 * math.sin(a), 0) for a in np.linspace(math.radians(200), math.radians(340), 40)]
    give(curve_path("Arc", arc, 0.025, cyclic=False), silver((-1, 0)))
    bm = bmesh.new()
    for k in range(4):
        spike(bm, k * math.pi / 2, 0.0, 0.3 if k % 2 else 0.17, 0.06, 0.04)
    for v in bm.verts:
        v.co.y += cy + 1.55
    give(bm_obj("Star", bm, flat=True), gold((cy + 1.2, cy + 1.9), rough=0.35))
    emblem_objs = [o for o in bpy.context.scene.objects]
    eb = bounds(emblem_objs)
    x0 = eb[1] + 0.6
    s1 = text("SLIME", thin, 1.25, 0.05, 0.012, spacing=1.32)
    give(s1, silver((-0.45, 0.45)))
    w1 = bounds([s1])[1] - bounds([s1])[0]
    s1.location = (x0 + w1 / 2, cy + 0.42, 0)
    s2 = text("REBIRTH", thin, 0.6, 0.04, 0.01, spacing=1.6)
    give(s2, gold((-0.25, 0.25)))
    w2 = bounds([s2])[1] - bounds([s2])[0]
    s2.scale = (w1 / w2,) * 3
    s2.location = (x0 + w1 / 2, cy - 0.62, 0)
    y = cy - 0.12
    give(bar("Rule", (x0 + 0.12, y, 0), (x0 + w1, y, 0), 0.012), gold((y - 0.1, y + 0.1)))
    bm = bmesh.new()
    for ang in (0, math.pi):
        spike(bm, ang, 0.0, 0.11, 0.06, 0.03)
    for v in bm.verts:
        v.co += Vector((x0, y, 0))
    give(bm_obj("Dia", bm, flat=True), gold((y - 0.2, y + 0.2), rough=0.15))
    POST = dict(outline=2.5, glow_color=lsart.srgb(120, 220, 255), glow=16, glow_strength=0.25, shadow=True)

# --------------------------------------------------------------------------------------
# Render
# --------------------------------------------------------------------------------------
lsart.world_hdri("studio.exr", strength=1.2, rotation=math.radians(30))
lsart.area_light("Key", (-5, 5, 9), (0, 0, 0), 800, 4)
lsart.area_light("Strip", (0, 7, 6), (0, 0.5, 0), 500, 14, size_y=0.6)
soft = lsart.area_light("Softbox", (0, -2, 16), (0, 0, 0), 1400, 14)
soft.visible_camera = False
lsart.area_light("Rim", (4, 5, -4), (0, 0, 0), 900, 3, color=(0.75, 0.95, 1.0))

SS = 2


def render(objs, path, target_w):
    b = bounds(objs)
    w, h = (b[1] - b[0]) * 1.08, (b[3] - b[2]) * 1.12
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(w, h)
    cam = link(bpy.data.objects.new("Cam", cam_data))
    cam.location = ((b[0] + b[1]) / 2, (b[2] + b[3]) / 2, 20)
    bpy.context.scene.camera = cam
    rw = int(target_w * SS)
    rh = int(rw * h / w)
    if h > w:
        rh = int(target_w * SS)
        rw = int(rh * w / h)
    lsart.setup_cycles(samples=24 if FAST else 160, width=rw, height=rh)
    lsart.render_to(path)
    bpy.data.objects.remove(cam)
    return lsart.load(path)


def post(art, p):
    S = SS
    pad = 60 * S
    art = lsart.pad(art, pad)
    alpha = art[..., 3]
    result = lsart.blank(*alpha.shape, (0, 0, 0), 0.0)
    if p["shadow"]:
        sh = np.roll(lsart.blur(alpha, 10 * S), 6 * S, axis=0) * 0.75
        lsart.over(result, lsart.solid_from_mask(sh, lsart.srgb(4, 8, 20)))
    base = alpha
    if p["outline"]:
        base = lsart.dilate(alpha, p["outline"] * S)
    glow = np.clip(lsart.blur(base, p["glow"] * S) * p["glow_strength"] * 1.6, 0, 1)
    lsart.over(result, lsart.solid_from_mask(glow, p["glow_color"]))
    if p["outline"]:
        lsart.over(result, lsart.solid_from_mask(base, lsart.srgb(10, 18, 42)))
    lsart.over(result, art)
    result = lsart.crop_to_content(result, margin=4 * S)
    return lsart.downsample(result, S)


tag = NAME
art = render(list(bpy.context.scene.objects.__iter__().__class__ and [o for o in bpy.context.scene.objects if o.type in ("MESH", "FONT", "CURVE")]), os.path.join(OUT, f"raw_{tag}.png"), 1300)
logo = post(art, POST)
if logo.shape[1] > 1024:
    logo = lsart.resize(logo, 1024, int(logo.shape[0] * 1024 / logo.shape[1]))
lsart.save(logo, os.path.join(OUT, f"Concept_{tag}_logo.png"))

if emblem_objs:
    for o in bpy.context.scene.objects:
        if o.type in ("MESH", "FONT", "CURVE") and o not in emblem_objs:
            o.hide_render = True
    em = render(emblem_objs, os.path.join(OUT, f"raw_{tag}_emblem.png"), 480)
    em = post(em, dict(POST, outline=0))
    lsart.save(em, os.path.join(OUT, f"Concept_{tag}_emblem.png"))
print("CONCEPT_OK", tag)
