# pyright: reportMissingImports=false
"""Phase 1 concept: the spiritual void around the A4 crystal (run inside the live Blender session).

Creates a NEW scene "V1_VoidConcept" that links the existing crystal collections unchanged
(A4v2_CRYSTAL, A4v2_BANDS, A4v3_FILIGREE) and adds only V1_* datablocks:
  - V1_VoidWorld: near-black, no horizon, faint teal/emerald nebula wisps
  - V1_Haze: large heterogeneous mist volume (catches the light rays)
  - V1_Motes: ~1800 tiny suspended particles; V1_FarLights: distant points of light
  - V1_Wisps: turquoise/emerald energy streams orbiting and drifting into the crystal
  - lights: core glow ring, 3 volumetric rays from the darkness, gold key, teal rim
  - cameras: V1_CamHero, V1_CamWide, V1_CamClose
Saves a COPY to rebirth_void/source/void_concept_v01.blend (never overwrites).
"""

import math
import os
import random

import bmesh
import bpy
from mathutils import Vector

ROOT = r"C:\Users\Usuario\Documents\RobloxProjects\tutorial\art\cinematic\rebirth_void"
SAVE_AS = os.path.join(ROOT, "source", "void_concept_v01.blend")
SCENE = "V1_VoidConcept"
CENTER = Vector((0, 0, 0.55))
TAU = 2 * math.pi
D = bpy.data
rng = random.Random(7)
log = {}

src = D.scenes["A4_Crystal_v2"] if "A4_Crystal_v2" in D.scenes else bpy.context.scene
sc = D.scenes.get(SCENE)
if sc is None:
    sc = D.scenes.new(SCENE)
for cname in ("A4v2_CRYSTAL", "A4v2_BANDS", "A4v3_FILIGREE"):
    c = D.collections[cname]
    if sc.collection.children.get(cname) is None:
        sc.collection.children.link(c)
VOID = D.collections.get("V1_VOID")
if VOID is None:
    VOID = D.collections.new("V1_VOID")
    sc.collection.children.link(VOID)
for o in list(VOID.objects):
    D.objects.remove(o, do_unlink=True)


def node(nt, kind, loc=(0, 0), **inputs):
    n = nt.nodes.new(kind)
    n.location = loc
    for k, v in inputs.items():
        n.inputs[k].default_value = v
    return n


def new_material(name):
    m = D.materials.get(name)
    if m:
        D.materials.remove(m)
    m = D.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes.clear()
    return m


def gain_node(nt, label, loc, value=1.0):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation = "MULTIPLY"
    n.label = label
    n.location = loc
    n.inputs[1].default_value = value
    return n


def obj(name, data):
    o = D.objects.new(name, data)
    VOID.objects.link(o)
    return o


# ------------------------------------------------------------------ render settings (copied, then tuned)
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.render.resolution_x, sc.render.resolution_y = 1280, 720
sc.cycles.samples = 128
sc.cycles.adaptive_threshold = 0.015
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 16
sc.cycles.transmission_bounces = 16
sc.cycles.glossy_bounces = 8
sc.cycles.volume_bounces = 1
sc.cycles.transparent_max_bounces = 24
sc.view_settings.view_transform = "AgX"
sc.view_settings.look = "AgX - Medium High Contrast"
sc.view_settings.exposure = 0.0

# ------------------------------------------------------------------ world: the void
w = D.worlds.get("V1_VoidWorld") or D.worlds.new("V1_VoidWorld")
w.use_nodes = True
nt = w.node_tree
nt.nodes.clear()
out = node(nt, "ShaderNodeOutputWorld", (1000, 0))
base = node(nt, "ShaderNodeBackground", (500, 200), Strength=1.0)
base.inputs["Color"].default_value = (0.0012, 0.0024, 0.0065, 1)
tc = node(nt, "ShaderNodeTexCoord", (-700, -100))
noise = node(nt, "ShaderNodeTexNoise", (-500, -100))
noise.inputs["Scale"].default_value = 1.4
noise.inputs["Detail"].default_value = 8.0
noise.inputs["Roughness"].default_value = 0.62
noise.inputs["Distortion"].default_value = 0.6
nt.links.new(tc.outputs["Generated"], noise.inputs["Vector"])
ramp = node(nt, "ShaderNodeValToRGB", (-300, -100))
cr = ramp.color_ramp
cr.elements[0].position, cr.elements[0].color = 0.52, (0, 0, 0, 1)
cr.elements[1].position, cr.elements[1].color = 0.78, (0.05, 0.9, 0.65, 1)
mid = cr.elements.new(0.64)
mid.color = (0.02, 0.35, 0.55, 1)
nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
bw = nt.nodes.new("ShaderNodeRGBToBW")
bw.location = (-50, -250)
nt.links.new(ramp.outputs["Color"], bw.inputs[0])
g = gain_node(nt, "WispGain", (150, -250), 0.02)
nt.links.new(bw.outputs[0], g.inputs[0])
wisp_bg = node(nt, "ShaderNodeBackground", (500, -100))
nt.links.new(ramp.outputs["Color"], wisp_bg.inputs["Color"])
nt.links.new(g.outputs[0], wisp_bg.inputs["Strength"])
add = node(nt, "ShaderNodeAddShader", (800, 0))
nt.links.new(base.outputs[0], add.inputs[0])
nt.links.new(wisp_bg.outputs[0], add.inputs[1])
nt.links.new(add.outputs[0], out.inputs["Surface"])
sc.world = w

# ------------------------------------------------------------------ mist volume
m = new_material("V1_Haze")
nt = m.node_tree
out = node(nt, "ShaderNodeOutputMaterial", (900, 0))
vol = node(nt, "ShaderNodeVolumePrincipled", (600, 0))
vol.inputs["Color"].default_value = (0.5, 0.85, 0.92, 1)
vol.inputs["Anisotropy"].default_value = 0.55
tc = node(nt, "ShaderNodeTexCoord", (-600, 0))
nz = node(nt, "ShaderNodeTexNoise", (-400, 0))
nz.inputs["Scale"].default_value = 0.09
nz.inputs["Detail"].default_value = 3.0
nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
mr = node(nt, "ShaderNodeMapRange", (-150, 0))
mr.interpolation_type = "SMOOTHSTEP"
mr.inputs["From Min"].default_value = 0.38
mr.inputs["From Max"].default_value = 0.68
mr.inputs["To Min"].default_value = 0.002
mr.inputs["To Max"].default_value = 0.022
nt.links.new(nz.outputs["Fac"], mr.inputs["Value"])
nt.links.new(mr.outputs["Result"], vol.inputs["Density"])
nt.links.new(vol.outputs[0], out.inputs["Volume"])
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1.0)
me = D.meshes.new("V1_Haze")
bm.to_mesh(me)
bm.free()
me.materials.append(m)
haze = obj("V1_Haze", me)
haze.location = CENTER
haze.scale = (90, 90, 60)
haze.visible_shadow = False

# ------------------------------------------------------------------ motes and far lights
def emissive_points(name, points, mat):
    bm = bmesh.new()
    rnd_layer = bm.verts.layers.float.new("rnd")
    for p, r, val in points:
        geom = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
        bmesh.ops.translate(bm, verts=geom["verts"], vec=p)
        for v in geom["verts"]:
            v[rnd_layer] = val
    me = D.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = obj(name, me)
    o.visible_shadow = False
    return o


m = new_material("V1_Mote")
nt = m.node_tree
out = node(nt, "ShaderNodeOutputMaterial", (900, 0))
em = node(nt, "ShaderNodeEmission", (650, 0))
attr = nt.nodes.new("ShaderNodeAttribute")
attr.attribute_name = "rnd"
attr.location = (-300, 0)
ramp = node(nt, "ShaderNodeValToRGB", (-50, 100))
cr = ramp.color_ramp
cr.elements[0].color = (0.35, 1.0, 0.85, 1)
cr.elements[1].color = (1.0, 0.82, 0.55, 1)   # rare warm gold motes
cr.elements[1].position = 0.97
e2 = cr.elements.new(0.6)
e2.color = (0.3, 0.75, 1.0, 1)
nt.links.new(attr.outputs["Fac"], ramp.inputs["Fac"])
nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
var = nt.nodes.new("ShaderNodeMapRange")
var.location = (-50, -150)
var.inputs["To Min"].default_value = 0.4
var.inputs["To Max"].default_value = 2.2
nt.links.new(attr.outputs["Fac"], var.inputs["Value"])
g = gain_node(nt, "MoteGain", (300, -150), 1.0)
nt.links.new(var.outputs["Result"], g.inputs[0])
nt.links.new(g.outputs[0], em.inputs["Strength"])
nt.links.new(em.outputs[0], out.inputs["Surface"])
MOTE = m

points = []
for i in range(1800):
    d = 1.6 + 26 * rng.random() ** 1.8          # denser near the crystal
    v = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.7))).normalized() * d
    r = 0.004 + 0.012 * rng.random() + 0.0012 * d
    points.append((CENTER + v, r, rng.random()))
emissive_points("V1_Motes", points, MOTE)

far = []
for i in range(46):
    d = 55 + 70 * rng.random()
    v = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.9))).normalized() * d
    far.append((CENTER + v, 0.12 + 0.3 * rng.random(), rng.random() * 0.9))
fl = emissive_points("V1_FarLights", far, MOTE)

# ------------------------------------------------------------------ energy wisps
m = new_material("V1_Energy")
nt = m.node_tree
out = node(nt, "ShaderNodeOutputMaterial", (1100, 0))
mix = node(nt, "ShaderNodeMixShader", (850, 0))
tr = node(nt, "ShaderNodeBsdfTransparent", (600, 120))
em = node(nt, "ShaderNodeEmission", (600, -80))
tc = node(nt, "ShaderNodeTexCoord", (-800, 0))
nz = node(nt, "ShaderNodeTexNoise", (-600, 0))
nz.inputs["Scale"].default_value = 2.2
nz.inputs["Detail"].default_value = 4.0
nz.inputs["Distortion"].default_value = 1.4
nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
dash = node(nt, "ShaderNodeMapRange", (-380, 0))
dash.interpolation_type = "SMOOTHSTEP"
dash.inputs["From Min"].default_value = 0.42
dash.inputs["From Max"].default_value = 0.7
nt.links.new(nz.outputs["Fac"], dash.inputs["Value"])
lw = node(nt, "ShaderNodeLayerWeight", (-380, -200))
lw.inputs["Blend"].default_value = 0.5
inv = nt.nodes.new("ShaderNodeMath")
inv.operation = "SUBTRACT"
inv.location = (-180, -200)
inv.inputs[0].default_value = 1.0
nt.links.new(lw.outputs["Facing"], inv.inputs[1])
alpha = nt.nodes.new("ShaderNodeMath")
alpha.operation = "MULTIPLY"
alpha.location = (50, -50)
nt.links.new(dash.outputs["Result"], alpha.inputs[0])
nt.links.new(inv.outputs[0], alpha.inputs[1])
nt.links.new(alpha.outputs[0], mix.inputs["Fac"])
cramp = node(nt, "ShaderNodeValToRGB", (50, 150))
cramp.color_ramp.elements[0].color = (0.1, 0.95, 0.6, 1)   # emerald
cramp.color_ramp.elements[1].color = (0.35, 0.95, 1.0, 1)  # turquoise
nt.links.new(nz.outputs["Fac"], cramp.inputs["Fac"])
nt.links.new(cramp.outputs["Color"], em.inputs["Color"])
g = gain_node(nt, "WispGain", (300, -200), 3.0)
nt.links.new(alpha.outputs[0], g.inputs[0])
nt.links.new(g.outputs[0], em.inputs["Strength"])
nt.links.new(tr.outputs[0], mix.inputs[1])
nt.links.new(em.outputs[0], mix.inputs[2])
nt.links.new(mix.outputs[0], out.inputs["Surface"])
m.blend_method = "BLEND" if hasattr(m, "blend_method") else None

cu = D.curves.new("V1_Wisps", "CURVE")
cu.dimensions = "3D"
cu.bevel_depth = 0.012
cu.bevel_resolution = 2
cu.resolution_u = 4
paths = []
for k in range(7):  # orbiting streams
    r0 = 1.25 + 0.28 * k
    turns = 0.55 + 0.12 * k
    ph = rng.random() * TAU
    tilt = rng.uniform(-0.35, 0.35)
    pts = []
    for i in range(90):
        u = i / 89
        a = ph + TAU * turns * u
        r = r0 * (1 + 0.08 * math.sin(5 * u + k))
        z = -1.4 + 3.6 * u + 0.25 * math.sin(3 * a)
        p = Vector((r * math.cos(a), r * math.sin(a), z))
        p.rotate(__import__("mathutils").Euler((tilt, 0, 0)))
        pts.append(CENTER + p)
    paths.append(pts)
for k in range(4):  # energy drifting in from the darkness toward the crystal
    a0 = rng.random() * TAU
    start = Vector((math.cos(a0) * 22, math.sin(a0) * 22, rng.uniform(-6, 8)))
    side = Vector((-math.sin(a0), math.cos(a0), 0)) * rng.uniform(5, 9)
    pts = []
    for i in range(80):
        u = i / 79
        p = start.lerp(Vector((0, 0, 0)), u) + side * math.sin(math.pi * u) * (1 - u)
        p = p * (1 - 0.92 * u ** 3) if u > 0.9 else p
        pts.append(CENTER + p)
    paths.append(pts)
for pts in paths:
    sp = cu.splines.new("NURBS")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p.x, p.y, p.z, 1)
    sp.order_u = 4
    sp.use_endpoint_u = True
cu.materials.append(m)
wisps = obj("V1_Wisps", cu)
wisps.visible_shadow = False

# ------------------------------------------------------------------ lights
def light(name, kind, loc, energy, color, target=None, **kw):
    ld = D.lights.get(name) or D.lights.new(name, kind)
    ld.type = kind
    ld.energy = energy
    ld.color = color
    for k, v in kw.items():
        setattr(ld, k, v)
    o = obj(name, ld)
    o.location = loc
    if target is not None:
        o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    o.visible_camera = False
    return o


for k in range(4):
    a = TAU * k / 4 + math.pi / 4
    light("V1_CoreGlow%d" % k, "POINT", CENTER + Vector((math.cos(a) * 1.7, math.sin(a) * 1.7, 0.2 * (-1) ** k)),
          30, (0.3, 1.0, 0.82), shadow_soft_size=0.35)
ray_dirs = [(-14, 9, 22), (12, 14, 18), (3, -12, 24)]
for k, p in enumerate(ray_dirs):
    light("V1_Ray%d" % k, "SPOT", CENTER + Vector(p), 5000, (0.55, 1.0, 0.92), target=CENTER,
          spot_size=math.radians(7 + 2 * k), spot_blend=0.4, shadow_soft_size=0.4)
light("V1_GoldKey", "AREA", CENTER + Vector((-2.6, -3.4, 2.8)), 60, (1.0, 0.8, 0.55), target=CENTER, size=2.0)
light("V1_RimTeal", "AREA", CENTER + Vector((2.8, 3.2, 1.6)), 150, (0.35, 0.95, 1.0), target=CENTER, size=3.0)


# ------------------------------------------------------------------ cameras
def camera(name, loc, target, lens, fstop, focus):
    cd = D.cameras.get(name) or D.cameras.new(name)
    cd.lens = lens
    cd.clip_end = 400
    cd.dof.use_dof = True
    cd.dof.aperture_fstop = fstop
    cd.dof.focus_distance = focus
    o = obj(name, cd)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    return o


def cam_at(name, loc, target, lens, fstop):
    return camera(name, loc, target, lens, fstop, (Vector(target) - Vector(loc)).length)


cam_at("V1_CamHero", CENTER + Vector((2.3, -6.4, 0.9)), CENTER + Vector((0, 0, 0.05)), 50, 4.0)
cam_at("V1_CamWide", CENTER + Vector((7.5, -24, -3.5)), CENTER + Vector((0, 0, 1.2)), 32, 8.0)
cam_at("V1_CamClose", CENTER + Vector((0.8, -2.55, 0.25)), CENTER + Vector((0, 0, -0.45)), 85, 2.8)
sc.camera = D.objects["V1_CamHero"]

log["scene"] = sc.name
log["objects"] = len(VOID.objects)
if os.path.exists(SAVE_AS):
    raise RuntimeError("refusing to overwrite " + SAVE_AS)
os.makedirs(os.path.dirname(SAVE_AS), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=SAVE_AS, copy=True)
log["saved"] = SAVE_AS
result = log
