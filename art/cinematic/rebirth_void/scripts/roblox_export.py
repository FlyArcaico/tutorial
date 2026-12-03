# pyright: reportMissingImports=false
"""Export the ritual_v4 crystal kit for the real-time Roblox version of the cinematic.

blender -b void_concept_v03.blend --python roblox_export.py -- <out_dir>
Writes (never overwrites: refuses if the out_dir already has files):
  <out_dir>/rebirth_kit.glb   meshes only (no materials), every mesh recentred on its own bounding box
  <out_dir>/rebirth_data.json rest matrices, recentre offsets, souls, power-flow paths, shard parameters
The .blend is never saved.
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

out_dir = sys.argv[sys.argv.index("--") + 1]
os.makedirs(out_dir, exist_ok=True)
if os.listdir(out_dir):
    raise SystemExit("refusing to write into a non-empty folder: " + out_dir)

p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ritual_v4.py")
ns = {"__name__": "ritual_export", "__file__": p}
exec(compile(open(p, encoding="utf-8").read(), p, "exec"), ns)
ns["setup"]()
R = ns["R"]
D = bpy.data

exp = D.collections.new("RBX_Export")            # in the current scene (a second scene crashes the exporter)
bpy.context.scene.collection.children.link(exp)
dg = bpy.context.evaluated_depsgraph_get()
data = {"meshes": {}}


def mat_list(m):
    return [list(row) for row in m]


def vec(v):
    return [round(x, 6) for x in v]


def add_mesh(name, bm, tri_limit=19500):
    """Recentre on the bounding box, triangulate, store; returns the local offset (Blender coords).
    A mesh over the triangle limit is split by connected pieces into <name>_Part<N> (same base, same space)."""
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    if len(bm.faces) > tri_limit:
        bm.faces.ensure_lookup_table()
        bm.verts.index_update()
        bm.faces.index_update()
        seen, islands = set(), []
        for f in bm.faces:
            if f.index in seen:
                continue
            stack, isl = [f], []
            seen.add(f.index)
            while stack:
                g = stack.pop()
                isl.append(g)
                for e in g.edges:
                    for h in e.link_faces:
                        if h.index not in seen:
                            seen.add(h.index)
                            stack.append(h)
            islands.append(isl)
        groups, cur = [], []
        for isl in sorted(islands, key=lambda i: sum(f.calc_center_median().z for f in i) / len(i)):
            if cur and sum(len(i) for i in cur) + len(isl) > tri_limit:
                groups.append(cur)
                cur = []
            cur.append(isl)
        groups.append(cur)
        data.setdefault("splits", {})[name] = []
        for k, grp in enumerate(groups):
            nb = bmesh.new()
            vmap = {}
            for isl in grp:
                for f in isl:
                    vs = []
                    for v in f.verts:
                        if v.index not in vmap:
                            vmap[v.index] = nb.verts.new(v.co)
                        vs.append(vmap[v.index])
                    nb.faces.new(vs)
            part_name = "%s_Part%d" % (name, k + 1)
            data["splits"][name].append(part_name)
            add_mesh(part_name, nb, tri_limit)
        bm.free()
        return None
    lo = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), min(v.co.z for v in bm.verts)))
    hi = Vector((max(v.co.x for v in bm.verts), max(v.co.y for v in bm.verts), max(v.co.z for v in bm.verts)))
    c = (lo + hi) / 2
    for v in bm.verts:
        v.co -= c
    me = D.meshes.new("RBX_" + name)
    bm.to_mesh(me)
    bm.free()
    if len(me.polygons) > tri_limit:
        raise SystemExit("%s has %d triangles (limit %d)" % (name, len(me.polygons), tri_limit))
    for poly in me.polygons:
        poly.use_smooth = False
    ob = D.objects.new(name, me)
    exp.objects.link(ob)
    data["meshes"][name] = {"offset": vec(c), "size": vec(hi - lo), "tris": len(me.polygons)}
    return c


def lighten_curve(o, res_u, bevel_res):
    """Fewer segments along and around a curve tube (real-time budget); the shape stays the same."""
    if o.type == "CURVE":
        o.data.resolution_u = min(o.data.resolution_u, res_u)
        o.data.bevel_resolution = min(o.data.bevel_resolution, bevel_res)
        for sp in o.data.splines:
            sp.resolution_u = min(sp.resolution_u, res_u)
        o.data.update_tag()
        bpy.context.view_layer.update()


def parts_of(key):
    return data.get("splits", {}).get(key, [key])


def set_info(key, field, value):
    for part_name in parts_of(key):
        data["meshes"][part_name][field] = value


def evaluated_bm(o, extra=None):
    """The object's final geometry (modifiers applied, curves turned into mesh) in its own local space."""
    for res_u, bevel_res in ((12, 4), (6, 2), (4, 1), (2, 0)):
        oe = o.evaluated_get(dg)
        n = len(oe.to_mesh().polygons) * 2
        oe.to_mesh_clear()
        if o.type != "CURVE" or n <= 19000:
            break
        lighten_curve(o, res_u, bevel_res)
    oe = o.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(oe, depsgraph=dg)
    bm = bmesh.new()
    bm.from_mesh(me)
    if extra is not None:
        bm.transform(extra)
    D.meshes.remove(me)
    return bm


# ---------------------------------------------------------------- crystal, heart, filigree, ridges
for key, o in (("Crystal", R.crystal), ("Heart", R.heart), ("Nucleus", R.nucleus), ("FiligreeRope", R.rope),
               ("FiligreeWire", R.wire), ("Beads", R.beads)):
    if o.type == "CURVE":
        o.data.bevel_factor_end = 1.0
    bm = evaluated_bm(o)
    if key == "Beads" and len(bm.faces) > 9000:   # 10k beads of granulation: keep every one, lower its sphere
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(20), verts=bm.verts[:], edges=bm.edges[:])
    add_mesh(key, bm)
    set_info(key, "base", mat_list(R.base[o.name]))

ridge = bmesh.new()
for o in R.edge_objs:
    o.data.bevel_factor_end = 1.0
    b = evaluated_bm(o, extra=R.crystal_base.inverted() @ o.matrix_world)  # into the crystal's own space
    me = D.meshes.new("tmp")
    b.to_mesh(me)
    b.free()
    ridge.from_mesh(me)
    D.meshes.remove(me)
add_mesh("Ridges", ridge)
set_info("Ridges", "base", mat_list(R.crystal_base))

# ---------------------------------------------------------------- the three rings + the outer ring's jewels
names = {"A4v2_BandInner": "RingInner", "A4v2_BandMiddle": "RingMiddle", "A4v2_BandOuter": "RingOuter"}
for src, key in names.items():
    # gold body and the rune channel become two parts (each keeps its UVs for its own textures)
    ring = R.rings[src]
    slot = {"A4v2_AgedGold": 0, "A4v2_RuneChannel": 1}  # slot order of the source rings (setup() copies the materials)
    for suffix, mat_name in (("", "A4v2_AgedGold"), ("Runes", "A4v2_RuneChannel")):
        bm = evaluated_bm(ring)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != slot[mat_name]], context="FACES")
        part_key = key + suffix
        if not bm.faces:   # the inner rings have no rune channel
            bm.free()
            continue
        add_mesh(part_key, bm)
        set_info(part_key, "base", mat_list(R.base[src]))
        if suffix:
            set_info(part_key, "parent", key)
outer = R.rings["A4v2_BandOuter"]
for kind, prefix in (("OuterBezels", "A4v2_Bezel"), ("OuterGems", "A4v2_Gem")):
    acc = bmesh.new()
    for k in range(4):
        o = D.objects[prefix + str(k)]
        b = evaluated_bm(o, extra=outer.matrix_world.inverted() @ o.matrix_world)
        me = D.meshes.new("tmp")
        b.to_mesh(me)
        b.free()
        acc.from_mesh(me)
        D.meshes.remove(me)
    add_mesh(kind, acc)
    set_info(kind, "parent", "RingOuter")   # lives in the outer ring's local space

# ---------------------------------------------------------------- shards: the crystal's facets, each its own part
shards = []
me0 = R.shards.data
for k, (idx, c, n, axis, spin, vel, turns, r1, r2) in enumerate(R.shard_faces):
    bm = bmesh.new()
    vs = [bm.verts.new(R.shard_rest[i] - c) for i in idx]
    bm.faces.new(vs)
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.014)
    for v in bm.verts:
        v.co += n * 0.007   # centred on the facet like the render's solidify (offset 0)
    off = add_mesh("Shard%03d" % k, bm)
    shards.append({"c": vec(c + off), "n": vec(n), "axis": vec(axis), "spin": spin, "vel": vel,
                   "turns": turns, "r1": r1, "r2": r2})
data["shards"] = shards

# ---------------------------------------------------------------- motion data
data["center"] = vec(ns["CENTER"])
data["core"] = vec(ns["CORE"])
data["crystal_base"] = mat_list(R.crystal_base)
data["souls"] = [{"ts": s.ts, "dur": s.dur, "axis": vec(s.axis), "b1": vec(s.b1), "b2": vec(s.b2), "r0": s.r0,
                  "theta0": s.theta0, "turns": s.turns, "h0": s.h0, "mf": s.mf, "mp": s.mp, "ma": s.ma,
                  "size": s.size, "bright": s.bright, "flicker": s.flicker, "fph": s.fph} for s in R.souls]
data["flows"] = [[vec(q) for q in f.path] for f in R.flow_fx]
data["cam_keys"] = [list(k) for k in ns["CAM_KEYS"]]
data["cam_fix"] = list(ns["CAM_FIX"])
data["rings"] = {names[k]: {"sweep": list(v[:2]), "speed": v[2], "portal_spin": ns["PORTAL_SPIN"][k],
                            "portal_delay": ns["PORTAL_DELAY"][k]} for k, v in ns["RINGS"].items()}
data["consts"] = {"SHATTER": ns["SHATTER"], "GATE_AZ": ns["GATE_AZ"], "PORTAL_Z": ns["PORTAL_Z"],
                  "DURATION": ns["DURATION"]}

# camera sampled at 24 fps straight from the render's own function (the exact same shot)
cam = []
for f in range(int(ns["DURATION"] * 24) + 1):
    t = f / 24
    ns["camera"](t, Vector((0, 0, 0.07 * math.sin(t * 0.9) * ns["smooth"](ns["seg"](t, 20, 30)))))
    m = Matrix.LocRotScale(R.cam.location, R.cam.rotation_euler.to_quaternion(), None)  # matrix_world is stale here
    fov = 2 * math.atan(R.cam.data.sensor_width / 2 / R.cam.data.lens) if R.cam.data.sensor_fit != "VERTICAL" else None
    # Roblox's FieldOfView is vertical: 16:9 frame
    vfov = 2 * math.atan(math.tan(fov / 2) * 9 / 16)
    cam.append(vec(list(m.translation) + list(m.to_quaternion()) + [math.degrees(vfov)]))
data["camera"] = cam

for o in bpy.context.view_layer.objects:
    o.select_set(False)
for o in exp.objects:
    o.select_set(True)
if True:
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, "rebirth_kit.glb"), export_format="GLB",
                              use_selection=True, export_materials="NONE", export_yup=True,
                              export_apply=True, export_normals=True)
json.dump(data, open(os.path.join(out_dir, "rebirth_data.json"), "w"), indent=0)
print("EXPORTED", len(data["meshes"]), "meshes,", len(shards), "shards,", len(data["souls"]), "souls,",
      len(data["flows"]), "flows; tris:", {k: v["tris"] for k, v in data["meshes"].items() if not k.startswith("Shard")})
