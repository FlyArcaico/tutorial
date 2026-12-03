# pyright: reportMissingImports=false
"""Rebirth ritual v3 (ritual_v3.py): v2 + the new ending, 56 s:
  46-48 overload: the rings whirl, the heart beats faster | 48-50 the rings stop and lock into a gate
  50-51.6 cracks of light | 51.6 the crystal shatters, its heart survives | 52-54 the shards spiral down
  into a column of light | 54-56 the heart (your soul) falls down the column, the camera dives, flash
v2 header: Rebirth ritual v2 TEST (ritual_v2.py; ritual.py stays as rendered):
- first light brighter with a soft halo; energy condenses into a compact core
- birth: no polygon wireframe; light grows along the main facet ridges, a faint silhouette, cyan glass
  filling from the core outwards with an organic front
Original header: the full 50 s continuous sequence (Phase 1 motion preview).

Builds on void_concept_v03.blend and the first 25 s animation (anim_preview.py): same scene, crystal,
lighting curve (void_lib.apply_stage), ring spin, mote swirl and orbit flows. Everything new is created
at render time (V2_* objects, material copies); the .blend is never saved, so all assets stay intact.

blender -b void_concept_v03.blend --python ritual.py -- <out_dir> frames <f0,f1,..>|range <first> <last>
         [fps=24] [percent=50] [samples=24] [gpu|cpu]

Beats (s): 1 darkness 0-4 | 2 first light 4-10 | 3 souls arrive 10-20 | 4 the birth 20-30 |
           5 awakening 30-36 | 6 accumulation 36-42 | 7 full power 42-46 | 8 release 46-50
One continuous camera: smooth Hermite curve through 12 keys (no cuts, eased start and end).
Everything is a function of t only (as the Roblox cinematic will be), so frames render independently.
"""

import math
import os
import random
import sys
import time

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import void_lib  # noqa: E402

D = bpy.data
TAU = 2 * math.pi
CORE = Vector((0, 0, 0))          # the heart: where the first light appears and the crystal is born
CENTER = Vector((0, 0, 0.55))     # middle of the whole mechanism
DURATION = 56.0


# ================================================================ helpers
def clamp01(x):
    return max(0.0, min(1.0, x))


def seg(t, a, b):
    return clamp01((t - a) / (b - a))


def smooth(x):
    x = clamp01(x)
    return x * x * (3 - 2 * x)


def smoother(x):
    x = clamp01(x)
    return x * x * x * (x * (6 * x - 15) + 10)


def lerp(a, b, x):
    return a + (b - a) * x


def heartbeat(t):
    p = (t % 1.25) / 1.25
    return math.exp(-((p - 0.08) / 0.05) ** 2) + 0.6 * math.exp(-((p - 0.3) / 0.06) ** 2)


def nnew(nt, kind, **inputs):
    n = nt.nodes.new(kind)
    for k, v in inputs.items():
        n.inputs[k].default_value = v
    return n


def value_node(nt, label, v=0.0):
    n = nt.nodes.new("ShaderNodeValue")
    n.label = label
    n.outputs[0].default_value = v
    return n


def set_value(mat, label, v):
    for n in mat.node_tree.nodes:
        if n.label == label and n.bl_idname == "ShaderNodeValue":
            n.outputs[0].default_value = v


def math_node(nt, op, a=None, b=None, clamp=False):
    n = nt.nodes.new("ShaderNodeMath")
    if op == "MULTIPLY":  # void_lib.apply_stage rewrites plain MULTIPLY nodes in the glass
        op = "MULTIPLY_ADD"
        n.inputs[2].default_value = 0.0
    n.operation = op
    n.use_clamp = clamp
    for i, x in enumerate((a, b)):
        if x is None:
            continue
        if isinstance(x, (int, float)):
            n.inputs[i].default_value = x
        else:
            nt.links.new(x, n.inputs[i])
    return n.outputs[0]


def emission_material(name, color, strength=1.0):
    m = D.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nnew(nt, "ShaderNodeEmission", Strength=strength)
    em.inputs["Color"].default_value = (*color, 1)
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def output_node(nt):
    outs = [n for n in nt.nodes if n.bl_idname == "ShaderNodeOutputMaterial"]
    return next((n for n in outs if n.is_active_output), outs[0])


def wrap_reveal(mat, mask_builder, edge_color, edge_gain):
    """Surface -> mix(transparent, surface + glowing front) by a 0..1 mask; volume cut by the same mask."""
    nt = mat.node_tree
    out = output_node(nt)
    mask = mask_builder(nt)
    front = math_node(nt, "MULTIPLY", math_node(nt, "MULTIPLY", mask, math_node(nt, "SUBTRACT", 1.0, mask)), 4.0)
    em = nnew(nt, "ShaderNodeEmission")
    em.inputs["Color"].default_value = (*edge_color, 1)
    nt.links.new(math_node(nt, "MULTIPLY", front, edge_gain), em.inputs["Strength"])
    if out.inputs["Surface"].is_linked:
        src = out.inputs["Surface"].links[0].from_socket
        add = nt.nodes.new("ShaderNodeAddShader")
        nt.links.new(src, add.inputs[0])
        nt.links.new(em.outputs[0], add.inputs[1])
        mix = nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(mask, mix.inputs["Fac"])
        nt.links.new(nt.nodes.new("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1])
        nt.links.new(add.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])
    if out.inputs["Volume"].is_linked:
        vsrc = out.inputs["Volume"].links[0].from_socket
        vmix = nt.nodes.new("ShaderNodeMixShader")
        nt.links.new(math_node(nt, "GREATER_THAN", mask, 0.98), vmix.inputs["Fac"])
        nt.links.new(vsrc, vmix.inputs[2])
        nt.links.new(vmix.outputs[0], out.inputs["Volume"])


def ghost_reveal(mat, mask_builder, edge_color, edge_gain):
    """Like wrap_reveal, but the unrevealed part is a faint fresnel silhouette of light (Ghost value)."""
    wrap_reveal(mat, mask_builder, edge_color, edge_gain)
    nt = mat.node_tree
    mix = output_node(nt).inputs["Surface"].links[0].from_node
    tr = mix.inputs[1].links[0].from_node
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.35
    rim = math_node(nt, "POWER", lw.outputs["Facing"], 2.5)
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.3, 0.85, 1.0, 1)
    nt.links.new(math_node(nt, "MULTIPLY", rim, value_node(nt, "Ghost", 0.0).outputs[0]), em.inputs["Strength"])
    add = nt.nodes.new("ShaderNodeAddShader")
    nt.links.new(tr.outputs[0], add.inputs[0])
    nt.links.new(em.outputs[0], add.inputs[1])
    nt.links.new(add.outputs[0], mix.inputs[1])


def organic_mask(label, band, wobble):
    """Radial reveal whose front is broken up by noise, so it grows like a living thing."""
    def build(nt):
        tc = nt.nodes.new("ShaderNodeTexCoord")
        ln = nt.nodes.new("ShaderNodeVectorMath")
        ln.operation = "LENGTH"
        nt.links.new(tc.outputs["Object"], ln.inputs[0])
        nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 2.2
        nz.inputs["Detail"].default_value = 3.0
        nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
        d = math_node(nt, "ADD", ln.outputs["Value"], math_node(nt, "MULTIPLY", nz.outputs["Fac"], wobble))
        rv = value_node(nt, label).outputs[0]
        return math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", rv, d), 1.0 / band, clamp=True)
    return build


def add_cracks(mat):
    """Glowing fracture lines (Voronoi cell edges) spreading from the heart outward: CrackR, CrackGain."""
    nt = mat.node_tree
    out = output_node(nt)
    src = out.inputs["Surface"].links[0].from_socket
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.feature = "DISTANCE_TO_EDGE"
    vo.inputs["Scale"].default_value = 3.2
    nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
    line = math_node(nt, "SUBTRACT", 1.0, math_node(nt, "MULTIPLY", vo.outputs["Distance"], 32.0, clamp=True))
    ln = nt.nodes.new("ShaderNodeVectorMath")
    ln.operation = "LENGTH"
    nt.links.new(tc.outputs["Object"], ln.inputs[0])
    spread = math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", value_node(nt, "CrackR", 0.0).outputs[0],
                                                 ln.outputs["Value"]), 5.0, clamp=True)
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.55, 0.95, 1.0, 1)
    nt.links.new(math_node(nt, "MULTIPLY", math_node(nt, "MULTIPLY", line, spread),
                           value_node(nt, "CrackGain", 0.0).outputs[0]), em.inputs["Strength"])
    add = nt.nodes.new("ShaderNodeAddShader")
    nt.links.new(src, add.inputs[0])
    nt.links.new(em.outputs[0], add.inputs[1])
    nt.links.new(add.outputs[0], out.inputs["Surface"])


def radial_mask(label, band):
    """1 inside a sphere of radius <label> around the object origin, soft edge of width band."""
    def build(nt):
        tc = nt.nodes.new("ShaderNodeTexCoord")
        ln = nt.nodes.new("ShaderNodeVectorMath")
        ln.operation = "LENGTH"
        nt.links.new(tc.outputs["Object"], ln.inputs[0])
        r = value_node(nt, label).outputs[0]
        return math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", r, ln.outputs["Value"]), 1.0 / band, clamp=True)
    return build


def sweep_mask(label, band):
    """1 where the angle around the object's local Z is below the sweep value (0..1)."""
    def build(nt):
        tc = nt.nodes.new("ShaderNodeTexCoord")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(tc.outputs["Object"], sep.inputs[0])
        ang = math_node(nt, "ARCTAN2", sep.outputs["Y"], sep.outputs["X"])
        norm = math_node(nt, "MULTIPLY", math_node(nt, "ADD", ang, math.pi), 1.0 / TAU)
        s = value_node(nt, label).outputs[0]
        return math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", s, norm), 1.0 / band, clamp=True)
    return build


# ================================================================ setup (render-time only)
class Rig:
    pass


R = Rig()


def setup():
    sc = D.scenes[void_lib.SCENE]
    R.sc = sc
    void = D.collections["V1_VOID"]

    def add(o):
        void.objects.link(o)
        o.visible_shadow = False
        return o

    # --- crystal parts and their base transforms
    R.crystal = D.objects["A4v2_Crystal"]
    R.heart = D.objects["A4v3_Heart"]
    R.nucleus = D.objects["A4v3_HeartNucleus"]
    R.rope = D.objects["A4v3_FiligreeRope"]
    R.wire = D.objects["A4v3_FiligreeWire"]
    R.beads = D.objects["A4v3_Granulation"]
    R.rings = {n: D.objects[n] for n in ("A4v2_BandInner", "A4v2_BandMiddle", "A4v2_BandOuter")}
    R.ring_kids = [o for o in D.objects if o.parent == R.rings["A4v2_BandOuter"]]
    # light along the main facet ridges only (flat triangle diagonals skipped), growing outward from the core
    bm = bmesh.new()
    bm.from_mesh(R.crystal.data)
    ridges = []
    for e in bm.edges:
        ang = math.degrees(e.calc_face_angle(0.0))
        if ang < 9.0:
            continue
        a, b = e.verts[0].co.copy(), e.verts[1].co.copy()
        if a.length > b.length:
            a, b = b, a
        ridges.append((a, b, ang))
    bm.free()
    R.edge_objs, R.edge_mats = [], []
    for name, lo, hi, depth, gain_scale in (("Main", 17.0, 999.0, 0.003, 1.0),):
        cu = D.curves.new("V2_Ridges" + name, "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = depth
        cu.bevel_resolution = 1
        cu.bevel_factor_mapping_end = "SPLINE"
        for a, b, ang in ridges:
            if lo <= ang < hi:
                sp = cu.splines.new("POLY")
                sp.points.add(1)
                sp.points[0].co = (a.x, a.y, a.z, 1)
                sp.points[1].co = (b.x, b.y, b.z, 1)
        m = emission_material("V2_RidgeLight" + name, (0.3, 0.85, 1.0), 1.0)
        wrap_reveal(m, organic_mask("RevealE", 0.3, 0.15), (0.75, 0.95, 1.0), 5.0)
        em = next(n for n in m.node_tree.nodes if n.bl_idname == "ShaderNodeEmission")
        g = value_node(m.node_tree, "EdgeGain", 0.0)
        m.node_tree.links.new(math_node(m.node_tree, "MULTIPLY", g.outputs[0], gain_scale), em.inputs["Strength"])
        cu.materials.append(m)
        R.edge_mats.append(m)
        R.edge_objs.append(add(D.objects.new("V2_Ridges" + name, cu)))
    R.edges = R.edge_objs[0]
    R.floaters = [R.crystal, *R.edge_objs, R.heart, R.nucleus, R.rope, R.wire, R.beads]
    R.base = {o.name: o.matrix_world.copy() for o in R.floaters + list(R.rings.values())}
    for o in R.edge_objs:
        R.base[o.name] = R.crystal.matrix_world.copy()

    # --- the crystal is born from the core outwards (render-time material edits)
    R.glass = D.materials["A4v3_CrystalGlass"]
    ghost_reveal(R.glass, organic_mask("RevealG", 0.45, 0.22), (0.2, 0.75, 1.0), 0.9)
    bead_mat = D.materials["A4v3_FiligreeGold"].copy()
    bead_mat.name = "V2_BeadGold"
    wrap_reveal(bead_mat, radial_mask("RevealB", 0.2), (1.0, 0.85, 0.5), 8.0)
    R.beads.material_slots[0].link = "OBJECT"
    R.beads.material_slots[0].material = bead_mat
    R.bead_mat = bead_mat
    for o in (R.rope, R.wire):
        o.data.bevel_factor_mapping_end = "SPLINE"
    # rings drawn as arcs of light, then filled with gold
    R.ring_mats = {}
    for name, ring in R.rings.items():
        mats = []
        for i, slot in enumerate(ring.material_slots):
            m = slot.material.copy()
            m.name = "V2_%s_%d" % (name, i)
            wrap_reveal(m, sweep_mask("Sweep", 0.035), (1.0, 0.86, 0.55), 14.0)
            slot.link = "OBJECT"
            slot.material = m
            mats.append(m)
        R.ring_mats[name] = mats

    # --- the first light (seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.025)
    me = D.meshes.new("V2_Seed")
    bm.to_mesh(me)
    bm.free()
    R.seed_mat = emission_material("V2_SeedMat", (0.55, 1.0, 0.92), 30.0)
    me.materials.append(R.seed_mat)
    R.seed = add(D.objects.new("V2_Seed", me))
    gm = D.materials.new("V2_SeedGlowMat")
    gm.use_nodes = True
    nt = gm.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.3, 1.0, 0.85, 1)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    ln = nt.nodes.new("ShaderNodeVectorMath")
    ln.operation = "LENGTH"
    nt.links.new(tc.outputs["Object"], ln.inputs[0])
    fall = math_node(nt, "POWER", math_node(nt, "SUBTRACT", 1.0, math_node(nt, "MULTIPLY", ln.outputs["Value"], 1.0, clamp=True), clamp=True), 4.5)
    nt.links.new(math_node(nt, "MULTIPLY", fall, value_node(nt, "SeedGain", 0.0).outputs[0]), em.inputs["Strength"])
    nt.links.new(em.outputs[0], out.inputs["Volume"])
    R.seed_glow_mat = gm
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    me = D.meshes.new("V2_SeedGlow")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(gm)
    R.seed_glow = add(D.objects.new("V2_SeedGlow", me))
    ld = D.lights.new("V2_SeedLight", "POINT")
    ld.color = (0.35, 1.0, 0.85)
    ld.shadow_soft_size = 0.2
    R.seed_light = add(D.objects.new("V2_SeedLight", ld))
    R.seed_light.visible_camera = False

    # --- souls: individual spirit entities (head + flowing veil), varied size, brightness and motion
    head_mat = D.materials.new("V2_SoulHead")
    head_mat.use_nodes = True
    nt = head_mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    hue = nt.nodes.new("ShaderNodeAttribute")
    hue.attribute_type = "OBJECT"
    hue.attribute_name = "soul_hue"
    gainattr = nt.nodes.new("ShaderNodeAttribute")
    gainattr.attribute_type = "OBJECT"
    gainattr.attribute_name = "soul_gain"
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].color = (0.25, 1.0, 0.7, 1)       # emerald
    cr.elements[1].color = (0.85, 1.0, 0.95, 1)      # pale, almost white soul
    mid = cr.elements.new(0.55)
    mid.color = (0.3, 0.85, 1.0, 1)                  # turquoise
    nt.links.new(hue.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    nt.links.new(gainattr.outputs["Fac"], em.inputs["Strength"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    veil_mat = head_mat.copy()
    veil_mat.name = "V2_SoulVeil"
    nt = veil_mat.node_tree
    out = output_node(nt)
    em = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeEmission")
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.6
    alpha = math_node(nt, "SUBTRACT", 1.0, lw.outputs["Facing"])
    gattr = next(n for n in nt.nodes if n.bl_idname == "ShaderNodeAttribute" and n.attribute_name == "soul_gain")
    nt.links.new(math_node(nt, "MULTIPLY", gattr.outputs["Fac"], 0.12), em.inputs["Strength"])
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(math_node(nt, "MULTIPLY", alpha, 0.55), mix.inputs["Fac"])
    nt.links.new(nt.nodes.new("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])

    rng = random.Random(23)
    R.souls = []
    n_souls = 54
    for i in range(n_souls):
        q = (i + rng.random() * 0.6) / n_souls
        s = Rig()
        s.ts = 9.5 + 18.0 * math.sqrt(q)                 # sparse at first, more and more during the birth
        s.dur = rng.uniform(5.5, 9.5)
        axis = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
        b1 = axis.orthogonal().normalized()
        s.axis, s.b1, s.b2 = axis, b1, axis.cross(b1)
        s.r0 = rng.uniform(11, 26)
        s.r_orb = rng.uniform(0.55, 1.5)
        s.theta0 = rng.random() * TAU
        s.turns = rng.uniform(0.35, 1.3) * rng.choice((1, -1))
        s.h0 = rng.uniform(-0.6, 0.6) * s.r0
        s.mf, s.mp, s.ma = rng.uniform(1.0, 3.2), rng.random() * TAU, rng.uniform(0.4, 2.2)
        s.size = rng.choice((0.018, 0.025, 0.035, 0.05, 0.07)) * rng.uniform(0.8, 1.2)
        s.bright = rng.uniform(1.5, 9) * (1.5 if s.size > 0.045 else 1.0)
        s.flicker = rng.uniform(0.0, 0.45)
        s.fph = rng.random() * TAU
        s.veil_len = rng.uniform(0.35, 0.9)
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=s.size)
        me = D.meshes.new("V2_SoulHead%02d" % i)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(head_mat)
        s.head = add(D.objects.new("V2_SoulHead%02d" % i, me))
        s.head["soul_hue"] = rng.random()
        s.head["soul_gain"] = 0.0
        cu = D.curves.new("V2_SoulVeil%02d" % i, "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = s.size * 0.45
        cu.bevel_resolution = 2
        cu.use_fill_caps = False
        sp = cu.splines.new("POLY")
        sp.points.add(23)
        cu.materials.append(veil_mat)
        s.veil = add(D.objects.new("V2_SoulVeil%02d" % i, cu))
        s.veil["soul_hue"] = s.head["soul_hue"]
        s.veil["soul_gain"] = 0.0
        R.souls.append(s)

    # --- orbit flows from the first animation (stabilised energy after the birth)
    src = D.objects["V1_Wisps"]
    src.hide_render = True
    R.flows = []
    for i in range(3):
        cu = src.data.copy()
        for j in range(len(cu.splines) - 1, -1, -1):
            if j != i:
                cu.splines.remove(cu.splines[j])
        cu.bevel_factor_mapping_start = "SPLINE"
        cu.bevel_factor_mapping_end = "SPLINE"
        R.flows.append(add(D.objects.new("V2_Flow%d" % i, cu)))

    # --- light shafts rebuilt: widening away from the spot, soft fade before the crystal (no hard cap)
    shaft = D.materials["V1_Shaft"]
    nt = shaft.node_tree
    vol = nt.nodes["Principled Volume"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    fade = nt.nodes.new("ShaderNodeMapRange")
    fade.interpolation_type = "SMOOTHSTEP"
    fade.inputs["From Min"].default_value = 0.0
    fade.inputs["From Max"].default_value = 0.5
    nt.links.new(sep.outputs["Z"], fade.inputs["Value"])
    dens = value_node(nt, "ShaftDensity", 0.0)
    nt.links.new(math_node(nt, "MULTIPLY", dens.outputs[0], fade.outputs["Result"]), vol.inputs["Density"])
    for k in range(3):
        o = D.objects["V1_RayShaft%d" % k]
        spot = D.objects["V1_Ray%d" % k]
        length = (spot.location - CENTER).length * 0.95
        radius = math.tan(spot.data.spot_size / 2) * length
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=28, radius1=radius, radius2=0.05, depth=length)
        bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((0, 0, -length / 2)))
        me = D.meshes.new("V2_RayShaft%d" % k)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(shaft)
        o.data = me

    # --- release: an expanding shell of light
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    me = D.meshes.new("V2_Shock")
    bm.to_mesh(me)
    bm.free()
    sm = D.materials.new("V2_ShockMat")
    sm.use_nodes = True
    nt = sm.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.45, 1.0, 0.88, 1)
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.25
    rim = math_node(nt, "POWER", lw.outputs["Facing"], 3.0)
    g = value_node(nt, "ShockGain", 0.0)
    nt.links.new(math_node(nt, "MULTIPLY", rim, g.outputs[0]), em.inputs["Strength"])
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(rim, mix.inputs["Fac"])
    nt.links.new(nt.nodes.new("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    me.materials.append(sm)
    R.shock = add(D.objects.new("V2_Shock", me))
    R.shock_mat = sm

    R.shock.hide_render = True

    # cracks of light inside the glass (shared by the crystal and its shards)
    add_cracks(R.glass)

    # shards: the crystal's own facets, split apart (positions written every frame after the shatter)
    bm = bmesh.new()
    bm.from_mesh(R.crystal.data)
    bmesh.ops.split_edges(bm, edges=bm.edges[:])
    me = D.meshes.new("V3_Shards")
    bm.to_mesh(me)
    bm.free()
    for m in R.crystal.data.materials:
        me.materials.append(m)
    R.shards = add(D.objects.new("V3_Shards", me))
    sol = R.shards.modifiers.new("Thick", "SOLIDIFY")
    sol.thickness = 0.014
    sol.offset = 0.0
    R.shard_rest = [v.co.copy() for v in me.vertices]
    rng = random.Random(7)
    R.shard_faces = []
    for p in me.polygons:
        idx = list(p.vertices)
        c = sum((R.shard_rest[i] for i in idx), Vector()) / len(idx)
        axis = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
        R.shard_faces.append((idx, c, p.normal.copy(), axis, rng.uniform(4, 11) * rng.choice((1, -1)),
                              rng.uniform(0.7, 2.1), rng.uniform(1.0, 2.2) * rng.choice((1, -1)), rng.random(),
                              rng.random()))
    R.shards.hide_render = True

    # the column of light: soft outer glow + hot inner core
    colm = D.materials.new("V3_ColumnMat")
    colm.use_nodes = True
    nt = colm.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.5
    soft = math_node(nt, "POWER", math_node(nt, "SUBTRACT", 1.0, lw.outputs["Facing"]), 2.0)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (2.5, 2.5, 0.12)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.noise_dimensions = "4D"
    nz.inputs["Scale"].default_value = 3.0
    nz.inputs["Detail"].default_value = 2.0
    nt.links.new(mp.outputs["Vector"], nz.inputs["Vector"])
    nt.links.new(value_node(nt, "ColFlow", 0.0).outputs[0], nz.inputs["W"])
    streak = math_node(nt, "ADD", 0.45, math_node(nt, "MULTIPLY", nz.outputs["Fac"], 1.1))
    mul = nt.nodes.new("ShaderNodeAttribute")
    mul.attribute_type = "OBJECT"
    mul.attribute_name = "col_mul"
    gain = math_node(nt, "MULTIPLY", value_node(nt, "ColGain", 0.0).outputs[0], mul.outputs["Fac"])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.45, 0.95, 1.0, 1)
    nt.links.new(math_node(nt, "MULTIPLY", math_node(nt, "MULTIPLY", soft, streak), gain), em.inputs["Strength"])
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(math_node(nt, "MULTIPLY", soft, 0.9), mix.inputs["Fac"])
    nt.links.new(nt.nodes.new("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    R.col_mat = colm
    R.columns = []
    for name, rad, mulv in (("V3_Column", 0.62, 1.0), ("V3_ColumnCore", 0.16, 3.5)):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=False, segments=40, radius1=1.0, radius2=1.0, depth=1.0)
        bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((0, 0, -0.5)))
        me = D.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(colm)
        o = add(D.objects.new(name, me))
        o["col_mul"] = mulv
        o.hide_render = True
        R.columns.append((o, rad))

    # the light of the shatter
    ld = D.lights.new("V3_BurstLight", "POINT")
    ld.color = (0.55, 1.0, 0.95)
    ld.shadow_soft_size = 0.5
    R.burst_light = add(D.objects.new("V3_BurstLight", ld))
    R.burst_light.visible_camera = False

    R.motes = D.objects["V1_Motes"]
    R.motes_base = R.motes.matrix_world.copy()
    R.exposure0 = sc.view_settings.exposure
    R.crystal_base = R.base[R.crystal.name]
    R.cam = D.objects["V1_CamHero"]
    sc.camera = R.cam


# ================================================================ timeline
def soul_pos(s, t):
    u = (t - s.ts) / s.dur
    u = max(0.0, min(1.0, u))
    approach = smooth(seg(u, 0.0, 0.78))
    merge = smooth(seg(u, 0.82, 1.0))
    rad = (s.r0 - s.r_orb) * (1 - approach) ** 2 + s.r_orb * (1 - merge)
    th = s.theta0 + TAU * s.turns * (approach + 0.6 * u)
    meander = s.ma * math.sin(TAU * s.mf * u + s.mp) * (1 - approach)
    p = s.b1 * (rad * math.cos(th)) + s.b2 * (rad * math.sin(th)) + s.axis * (s.h0 * (1 - approach) ** 1.5 + meander)
    return CORE + p


def awakening_level(t):
    a = 0.06 * smooth(seg(t, 20, 24)) + 0.24 * smooth(seg(t, 24, 30))   # birth: light arrives with the form
    a += 0.25 * smooth(seg(t, 30, 36))                                   # awakening
    a += 0.30 * smooth(seg(t, 36, 42))                                   # accumulation
    a += 0.15 * smooth(seg(t, 42, 45))                                   # full power
    a += 0.03 * math.sin(t * 2.4) * smooth(seg(t, 30, 34))
    return clamp01(a)


# rings: (start of the arc of light, end), spin speed in turns/s at full power
RINGS = {"A4v2_BandInner": (25.6, 28.0, 0.16), "A4v2_BandMiddle": (26.6, 29.0, -0.09),
         "A4v2_BandOuter": (27.6, 30.0, 0.05)}


def ring_power(t):
    p = 0.0 + 0.55 * smooth(seg(t, 30.0, 35.0)) + 0.9 * smooth(seg(t, 36.0, 44.0)) + 0.6 * smooth(seg(t, 45, 47))
    p += 5.5 * smooth(seg(t, 46.0, 47.8)) ** 1.5           # overload: the rings whirl
    return p * (1 - smooth(seg(t, 47.75, 48.35)))           # and stop dead


def ring_angle(t, speed):
    steps = max(1, int(t * 10))
    dt = t / steps
    return sum(speed * ring_power((k + 0.5) * dt) for k in range(steps)) * dt * TAU


# camera keys: t, azimuth, elevation, distance, lens, f-stop, target height
CAM_KEYS = [
    (0, 10, 2, 48, 40, 8, 0.0),
    (4, 12, 2, 46, 40, 8, 0.0),
    (10, 17, 3, 27, 40, 6, 0.0),
    (16, 25, 4, 15, 42, 5.6, 0.0),
    (20, 36, 6, 9.5, 45, 5, 0.1),
    (25, 68, 9, 7.6, 48, 4.5, 0.3),
    (30, 106, 7, 8.6, 50, 4, 0.35),
    (33, 124, 4, 7.4, 85, 2.8, 0.05),
    (36, 146, 11, 8.2, 50, 4, 0.5),
    (42, 186, 5, 6.6, 50, 4, 0.5),
    (46, 212, -9, 22, 32, 8, 0.9),
    (48, 203, -1, 10.5, 38, 5, 0.5),
    (50, 205, 2, 7.2, 42, 4, 0.4),
]


def hermite(t):
    ks = CAM_KEYS
    if t <= ks[0][0]:
        return list(ks[0][1:])
    if t >= ks[-1][0]:
        return list(ks[-1][1:])
    i = max(k for k in range(len(ks) - 1) if ks[k][0] <= t)
    t0, t1 = ks[i][0], ks[i + 1][0]
    h = t1 - t0
    u = (t - t0) / h
    vals = []
    for j in range(1, 7):
        def val(k):
            v = ks[k][j]
            return math.log(v) if j == 3 else v   # distance interpolated in log space
        p0, p1 = val(i), val(i + 1)

        def slope(k):
            if k == 0 or k == len(ks) - 1:
                return 0.0  # ease in at the start and out at the end
            return (val(k + 1) - val(k - 1)) / (ks[k + 1][0] - ks[k - 1][0])
        m0, m1 = slope(i) * h, slope(i + 1) * h
        u2, u3 = u * u, u * u * u
        v = (2 * u3 - 3 * u2 + 1) * p0 + (u3 - 2 * u2 + u) * m0 + (-2 * u3 + 3 * u2) * p1 + (u3 - u2) * m1
        vals.append(math.exp(v) if j == 3 else v)
    return vals


CAM_FIX = (40.0, 0.0, 0.2)  # awakening close-up correction (d_azimuth, d_elevation, d_distance %), 28.5-35.9 s only


def camera(t, float_off):
    az, el, dist, lens, fstop, tz = hermite(t)
    w = smooth(seg(t, 28.5, 30.5)) * (1 - smooth(seg(t, 34.0, 35.9)))  # zero outside: other frames unchanged
    az += CAM_FIX[0] * w
    el += CAM_FIX[1] * w
    dist *= 1 + CAM_FIX[2] * w
    target = CORE + Vector((0, 0, tz)) + float_off
    a, e = math.radians(az), math.radians(el)
    pos = target + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * dist
    if t > 49.0:  # the ending: watch the shatter, then follow the falling heart down the column
        hp = heart_pos(t)
        az2 = 205 + 3.0 * (t - 50)
        el2 = 2 + 4 * smooth(seg(t, 50, 52.2)) + 24 * smooth(seg(t, 52.2, 54.4)) + 44 * smooth(seg(t, 54.4, 56))
        d2 = math.exp(lerp(math.log(7.2), math.log(10.0), smooth(seg(t, 50.8, 52.6))))
        d2 = math.exp(lerp(math.log(d2), math.log(2.6), smooth(seg(t, 54.0, 56.0))))
        tgt2 = hp + Vector((0, 0, 0.4 * (1 - smooth(seg(t, 52.5, 54.5)))))
        a2, e2 = math.radians(az2), math.radians(el2)
        pos2 = tgt2 + Vector((math.sin(a2) * math.cos(e2), -math.cos(a2) * math.cos(e2), math.sin(e2))) * d2
        w = smooth(seg(t, 49.0, 50.6))
        pos = pos.lerp(pos2, w)
        target = target.lerp(tgt2, w)
        lens = lerp(lens, lerp(42, 36, smooth(seg(t, 50.8, 52.6))), w)
        dist = (target - pos).length
    cam = R.cam
    cam.location = pos
    cam.rotation_euler = (target - pos).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    cam.data.dof.use_dof = True
    cam.data.dof.aperture_fstop = fstop
    cam.data.dof.focus_distance = max(0.3, dist)


def heart_drop(t):
    return -3.6 * max(0.0, t - 54.0) ** 2


def heart_pos(t):
    return CORE + Vector((0, 0, 0.07 * math.sin(t * 0.9) + heart_drop(t)))


def crystal_matrix(t):
    fo = Vector((0, 0, 0.07 * math.sin(t * 0.9)))
    yaw = Matrix.Translation(CENTER) @ Matrix.Rotation(0.06 * max(0.0, t - 20), 4, "Z") @ Matrix.Translation(-CENTER)
    return Matrix.Translation(fo) @ yaw @ R.crystal_base


SHATTER = 51.6
GATE_AZ = 205.0


def apply(t):
    sc = R.sc
    a = awakening_level(t)
    void_lib.apply_stage(a)

    # 1 darkness: only a handful of the faintest motes; they wake slowly with the first light
    mote_gain = lerp(0.05, 0.35, smooth(seg(t, 4, 14))) + 2.4 * a ** 1.5
    void_lib._set(void_lib._math_node("V1_Mote", "MoteGain"), mote_gain)

    # crystal float (starts as the form appears) and slow turn
    life = smooth(seg(t, 20, 30))
    float_off = Vector((0, 0, 0.07 * math.sin(t * 0.9) * life))
    over = smooth(seg(t, 46.0, 47.8)) * (1 - smooth(seg(t, 47.8, 48.3)))
    float_off += Vector((math.sin(t * 61.0) + math.sin(t * 37.3), math.sin(t * 53.1), 0)) * 0.008 * over
    float_m = Matrix.Translation(float_off)
    yaw = Matrix.Translation(CENTER) @ Matrix.Rotation(0.06 * max(0.0, t - 20), 4, "Z") @ Matrix.Translation(-CENTER)

    # 2 the first light: far away, a slow heartbeat; it swells as the souls gather
    seed_on = smooth(seg(t, 4.0, 6.5)) * (1 - smooth(seg(t, 21.0, 23.5)))
    gather = smooth(seg(t, 12, 22))
    beat = heartbeat(t)
    R.seed.hide_render = seed_on < 0.01
    R.seed.location = CORE + float_off
    far = 1 - smooth(seg(t, 10, 18))            # bigger while far away, so it reads on a phone screen
    R.seed.scale = Vector.Fill(3, lerp(1.6, 2.6, gather) + 1.6 * far)
    R.seed_mat.node_tree.nodes["Emission"].inputs["Strength"].default_value = seed_on * (45 + 15 * beat + 120 * gather)
    R.seed_glow.location = CORE + float_off
    # soft halo far away; then the energy compresses: the glow shrinks while it gets far brighter
    R.seed_glow.scale = Vector.Fill(3, lerp(1.1, 0.42, gather) + 0.9 * far)
    R.seed_glow.hide_render = seed_on < 0.01
    set_value(R.seed_glow_mat, "SeedGain", seed_on * (1.6 + 0.8 * beat + 26 * gather ** 1.5))
    R.seed_light.location = CORE + float_off
    R.seed_light.data.energy = seed_on * (2 + 30 * gather + 4 * beat)

    # 4 the birth: core -> edges of light -> emerald glass -> filigree -> beads -> rings
    core_grow = smoother(seg(t, 20.0, 23.0))
    for o in (R.heart, R.nucleus):
        o.hide_render = core_grow < 0.03  # Cycles aborts on near-zero-scale volume meshes
    edge_r = lerp(0.0, 2.4, smoother(seg(t, 21.3, 25.5)))
    edge_gain = 5.0 * smooth(seg(t, 21.3, 22.3)) * (1 - 0.85 * smooth(seg(t, 24.0, 26.8))) * (1 - smooth(seg(t, 28.0, 30.0)))
    grow = smoother(seg(t, 21.3, 24.8))
    for o, m in zip(R.edge_objs, R.edge_mats):
        o.hide_render = edge_gain <= 0.001
        o.data.bevel_factor_end = max(0.002, grow)
        set_value(m, "RevealE", edge_r)
        set_value(m, "EdgeGain", edge_gain)
    set_value(R.glass, "RevealG", lerp(0.0, 2.5, smoother(seg(t, 22.6, 28.0))))
    set_value(R.glass, "Ghost", 1.2 * smooth(seg(t, 21.8, 23.0)) * (1 - smooth(seg(t, 27.0, 29.0))))
    R.crystal.hide_render = t < 21.8
    fil = smoother(seg(t, 25.0, 28.5))
    for o in (R.rope, R.wire):
        o.hide_render = fil <= 0.002
        o.data.bevel_factor_end = max(0.002, fil)
    R.beads.hide_render = t < 26.0
    set_value(R.bead_mat, "RevealB", lerp(0.0, 2.2, smoother(seg(t, 26.0, 29.5))))
    for name, ring in R.rings.items():
        t0, t1, _speed = RINGS[name]
        sweep = smoother(seg(t, t0, t1)) * 1.05
        ring.hide_render = sweep <= 0.001
        for m in R.ring_mats[name]:
            set_value(m, "Sweep", sweep)
    for o in R.ring_kids:
        o.hide_render = t < 30.0

    # transforms: float + turn; heart grows from a point; rings spin once alive
    for o in R.floaters:
        m = float_m @ yaw @ R.base[o.name]
        if o in (R.heart, R.nucleus):
            m = m @ Matrix.Scale(max(core_grow, 0.03), 4)
        o.matrix_world = m
    prec = Matrix.Translation(CENTER) @ Matrix.Rotation(0.035 * max(0.0, t - 26), 4, "Z") @ Matrix.Translation(-CENTER)
    for name, ring in R.rings.items():
        m = float_m @ prec @ R.base[name] @ Matrix.Rotation(ring_angle(t, RINGS[name][2]), 4, "Z")
        lock = smoother(seg(t, 47.9, 49.3))
        if lock > 0:
            loc, rot, scl = m.decompose()
            ga = math.radians(GATE_AZ)
            gate = Vector((math.sin(ga), -math.cos(ga), 0)).to_track_quat("Z", "Y")
            m = Matrix.LocRotScale(loc, rot.slerp(gate, lock), scl)
        ring.matrix_world = m

    # 3 souls: individual entities drifting in, circling, merging into the core
    for s in R.souls:
        alive = s.ts <= t <= s.ts + s.dur + 0.3
        s.head.hide_render = not alive
        s.veil.hide_render = not alive
        if not alive:
            continue
        u = (t - s.ts) / s.dur
        fade = smooth(seg(u, 0.0, 0.12)) * (1 - smooth(seg(u, 0.88, 1.0)))
        flick = 1 + s.flicker * math.sin(t * 7.3 + s.fph) * math.sin(t * 2.1 + s.fph)
        g = s.bright * fade * flick * (1 + 0.8 * smooth(seg(t, 20, 28)))   # more intense as the crystal forms
        head = soul_pos(s, t)
        s.head.location = head
        s.head["soul_gain"] = g
        s.veil["soul_gain"] = g
        pts = s.veil.data.splines[0].points
        n = len(pts)
        for k in range(n):
            tk = max(s.ts, t - s.veil_len * k / (n - 1))
            p = soul_pos(s, tk)
            pts[k].co = (p.x, p.y, p.z, 1)
            pts[k].radius = (1 - k / (n - 1)) ** 1.6

    # 5 the energy stabilises into calm orbits around the crystal
    flow_on = smooth(seg(t, 30, 33)) * (1 - smooth(seg(t, 46, 47)))
    for i, o in enumerate(R.flows):
        o.hide_render = flow_on <= 0.01
        head = (i * 0.37 + (0.11 + 0.03 * i) * max(0.0, t - 30) * (1 + 1.2 * smooth(seg(t, 36, 42)))) % 1.15
        o.data.bevel_factor_end = clamp01(head)
        o.data.bevel_factor_start = clamp01(head - 0.35 * flow_on)

    # 6 accumulation: motes spiral inward; 8 release: they burst outward
    pull = smooth(seg(t, 36.0, 44.0))
    burst = smoother(seg(t, SHATTER, 54.0))
    scale = lerp(lerp(1.0, 0.55, pull), 2.2, burst)
    swirl = 0.02 * t + 0.6 * pull
    R.motes.matrix_world = (Matrix.Translation(CENTER) @ Matrix.Rotation(swirl, 4, "Z") @ Matrix.Scale(scale, 4)
                            @ Matrix.Translation(-CENTER) @ R.motes_base)
    set_value(D.materials["V1_Shaft"], "ShaftDensity", 0.06 * smooth(seg(t, 38, 44)) * (1 - smooth(seg(t, 47, 49))))

    # 7 overload: the heart beats faster and faster; 8 lock: stillness
    nuc = D.materials.get("A4v3_HeartNucleus")
    ph = TAU * (1.4 * max(0.0, t - 46) + 0.55 * max(0.0, t - 46) ** 2)
    pulse = (0.5 + 0.5 * math.sin(ph)) ** 3
    boost = 70 * smooth(seg(t, 45.5, 47.0)) + 90 * pulse * smooth(seg(t, 46, 47.5)) * (1 - smooth(seg(t, 48.0, 48.6)))
    boost += 60 * smooth(seg(t, 50.0, SHATTER)) + 140 * smooth(seg(t, SHATTER - 0.2, SHATTER + 0.3))
    if nuc:
        nuc.node_tree.nodes["Emission"].inputs["Strength"].default_value += boost

    # 9 cracks of light spread from the heart; the glass stays revealed everywhere from now on
    if t > 49.5:
        set_value(R.glass, "RevealG", 100.0)
    set_value(R.glass, "CrackR", lerp(0.0, 2.6, smoother(seg(t, 50.0, 51.5))))
    crack = 28 * smooth(seg(t, 50.0, 50.6)) * (1 + 0.35 * math.sin(t * 31))
    crack = crack * (1 - 0.4 * smooth(seg(t, SHATTER, 52.6))) + 30 * smooth(seg(t, 53.0, 55.0))
    set_value(R.glass, "CrackGain", crack)

    # 10 the shatter: the crystal becomes its own facets; the heart survives
    broken = t >= SHATTER
    for o in (R.crystal, R.rope, R.wire, R.beads):
        if broken:
            o.hide_render = True
    R.shards.hide_render = not (SHATTER <= t <= 55.9)
    if not R.shards.hide_render:
        M = crystal_matrix(SHATTER)
        Mr = M.to_3x3()
        heart_c = heart_pos(SHATTER)
        co = [0.0] * (3 * len(R.shard_rest))
        for idx, c, n, axis, spin, vel, turns, r1, r2 in R.shard_faces:
            cw = M @ c
            nw = (Mr @ n).normalized()
            d = (cw - heart_c).normalized() + 0.3 * nw
            d.normalize()
            b = 1 - (1 - seg(t, SHATTER, SHATTER + 1.1)) ** 3
            p1 = cw + d * vel * b
            u2 = smoother(seg(t, 52.3 + 0.5 * r1, 55.3))
            th = math.atan2(p1.y, p1.x) + TAU * turns * u2
            rad = lerp(p1.xy.length, 0.25 + 0.4 * r2, u2)
            z = lerp(p1.z, -2.0 - 16.0 * (0.3 + 0.7 * r2) * u2, u2)
            pos = Vector((rad * math.cos(th), rad * math.sin(th), z))
            fade = 1 - smooth(seg(t, 54.6 + 0.5 * r1, 55.8))
            rot = Matrix.Rotation(spin * (t - SHATTER) * (1 - 0.5 * u2), 3, axis)
            k = max(fade, 0.06)
            for i in idx:
                v = pos + rot @ (Mr @ (R.shard_rest[i] - c)) * k
                co[3 * i:3 * i + 3] = (v.x, v.y, v.z)
        R.shards.data.vertices.foreach_set("co", co)
        R.shards.data.update()

    # the burst of light at the shatter
    burst_e = 0.0 if t < SHATTER else math.exp(-(t - SHATTER) / 0.35)
    R.burst_light.location = heart_pos(t)
    R.burst_light.data.energy = 4000 * burst_e + 400 * smooth(seg(t, 52.5, 55))

    # 11 the column of light forms from the falling shards and reaches down into the darkness
    grow = smoother(seg(t, 52.5, 54.3))
    for o, rad in R.columns:
        o.hide_render = grow < 0.01
        o.location = CORE + Vector((0, 0, -0.15))
        o.scale = (rad * (0.3 + 0.7 * grow), rad * (0.3 + 0.7 * grow), 70.0 * grow + 0.01)
    set_value(R.col_mat, "ColGain", 4.0 * grow + 10 * smooth(seg(t, 55.0, 56.0)))
    set_value(R.col_mat, "ColFlow", -1.6 * t)

    # 12 your soul: the heart falls down the column; the camera follows; flash
    drop = Vector((0, 0, heart_drop(t)))
    for o in (R.heart, R.nucleus):
        o.matrix_world = Matrix.Translation(drop) @ o.matrix_world
    soul = smooth(seg(t, SHATTER - 0.3, SHATTER + 0.8))
    if soul > 0.01:
        R.seed_glow.hide_render = False
        R.seed_glow.location = heart_pos(t)
        R.seed_glow.scale = Vector.Fill(3, 0.75)
        set_value(R.seed_glow_mat, "SeedGain", soul * (7 + 3 * heartbeat(t)))
        R.seed_light.location = heart_pos(t)
        R.seed_light.data.energy = soul * 120

    flash = 0.0 if t < SHATTER else 1.1 * math.exp(-(t - SHATTER) / 0.3)
    dip = -0.35 * smooth(seg(t, 48.3, 49.0)) * (1 - smooth(seg(t, 49.6, 50.2)))   # the held breath
    sc.view_settings.exposure = R.exposure0 + dip + flash + 4.5 * smooth(seg(t, 55.0, 56.0)) ** 1.5

    camera(t, float_off)


# ================================================================ render CLI
def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    out_dir, mode = argv[0], argv[1]
    if mode == "frames":
        frames = [int(x) for x in argv[2].split(",")]
        rest = argv[3:]
    else:
        frames = list(range(int(argv[2]), int(argv[3]) + 1))
        rest = argv[4:]
    fps = int(rest[0]) if len(rest) > 0 else 24
    percent = int(rest[1]) if len(rest) > 1 else 50
    samples = int(rest[2]) if len(rest) > 2 else 24
    use_gpu = (rest[3] if len(rest) > 3 else "gpu") == "gpu"
    os.makedirs(out_dir, exist_ok=True)
    if sys.platform == "win32":
        import ctypes
        k32 = ctypes.windll.kernel32
        k32.GetCurrentProcess.restype = ctypes.c_void_p
        k32.SetPriorityClass.argtypes = (ctypes.c_void_p, ctypes.c_uint32)
        k32.SetPriorityClass(k32.GetCurrentProcess(), 0x00004000)
    setup()
    sc = R.sc
    sc.render.resolution_percentage = percent
    sc.cycles.samples = samples
    sc.cycles.adaptive_threshold = 0.03
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 8
    if use_gpu:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = d.type == "OPTIX"
    sc.cycles.device = "GPU" if use_gpu else "CPU"
    start = time.time()
    for f in frames:
        path = os.path.join(out_dir, "f%04d.png" % f)
        if os.path.exists(path):
            continue  # resumable
        apply(f / fps)
        sc.render.filepath = path
        t0 = time.time()
        bpy.ops.render.render(write_still=True, scene=sc.name)
        print("FRAME %d %.1fs" % (f, time.time() - t0), flush=True)
    print("DONE %d frames in %.0fs" % (len(frames), time.time() - start), flush=True)


if __name__ == "__main__":
    main()
