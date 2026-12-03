# pyright: reportMissingImports=false
"""Shared helpers for the Rebirth void concept (Phase 1).

apply_stage(a): one "awakening" value 0..1 drives every light level in the void scene, so the
same file can preview the start (almost nothing), the middle and the peak of the ritual.
Used by the render script only (changes are never saved).
"""

import bpy

SCENE = "V1_VoidConcept"


def _math_node(mat_name, label):
    m = bpy.data.materials.get(mat_name)
    if m is None:
        return None
    for n in m.node_tree.nodes:
        if n.label == label:
            return n
    return None


def _set(node, value, index=1):
    if node is not None:
        node.inputs[index].default_value = value


def apply_stage(a):
    a = max(0.0, min(1.0, a))
    ob = bpy.data.objects
    # crystal heart (shared crystal materials; render-time only)
    nuc = bpy.data.materials.get("A4v3_HeartNucleus")
    if nuc:
        nuc.node_tree.nodes["Emission"].inputs["Strength"].default_value = 1.5 + 24 * a ** 1.3
    for n in bpy.data.materials["A4v3_CrystalGlass"].node_tree.nodes:
        if n.bl_idname == "ShaderNodeMath" and n.operation == "MULTIPLY":
            n.inputs[1].default_value = 0.05 + 0.7 * a ** 1.5
    # void: everything ramps steeply, so the start is almost nothing and the peak clearly peaks
    _set(_math_node("V1_Energy", "WispGain"), 4.5 * a ** 2)
    shaft = bpy.data.materials.get("V1_Shaft")
    if shaft:
        shaft.node_tree.nodes["Principled Volume"].inputs["Density"].default_value = 0.06 * a ** 1.5
    _set(_math_node("V1_Mote", "MoteGain"), 0.35 + 2.4 * a ** 1.5)
    w = bpy.data.worlds["V1_VoidWorld"]
    for n in w.node_tree.nodes:
        if n.label == "WispGain":
            n.inputs[1].default_value = 0.002 + 0.025 * a ** 2
    for k in range(4):
        ob["V1_CoreGlow%d" % k].data.energy = 70 * a ** 2
    for k in range(3):
        ob["V1_Ray%d" % k].data.energy = 14000 * a ** 2
    ob["V1_GoldKey"].data.energy = 150 * a ** 1.6
    ob["V1_RimTeal"].data.energy = 6 + 320 * a ** 1.5
