# Slime Ascension — Goblin Guerrero (modelo de Blender)
#
# Uso (sin abrir Blender):
#   blender -b --factory-startup --python art/goblin_warrior/build_goblin_warrior.py -- art/goblin_warrior
#   (añade "design" al final para solo sacar vistas previas del diseño, sin exportar)
#
# Mismo estilo que el Goblin de nivel 1 (anime realista, contorno), pero más alto, fibroso y
# seguro de sí mismo: calvo, orejas largas hacia atrás, ojos rasgados y enfadados, nariz
# afilada, colmillos inferiores, armadura de cuero de la tribu, espada corta y escudo.
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import rbx_creature as rc  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else ".")
DESIGN_ONLY = "design" in argv
# "roblox": copia lista para importar en Roblox (carpeta roblox_export y
# goblin_warrior_roblox.blend). No toca la versión terminada (v5) ni sus vistas previas.
ROBLOX = "roblox" in argv
ROBLOX_HEIGHT = 5.5  # studs de alto al importar (1 unidad de Blender = 1 stud)
ROBLOX_BUDGET = 0.65  # menos triángulos en las piezas grandes (es un enemigo, salen varios)
PREVIEW = os.path.join(OUT, "previews")
os.makedirs(PREVIEW, exist_ok=True)
REPO = os.path.abspath(os.path.join(OUT, "..", ".."))
random.seed(21)
rc.reset()

lin, mix = rc.lin, rc.mix

# --------------------------------------------------------------------------------------
# Materiales
# --------------------------------------------------------------------------------------

SKIN_BASE = lin(124, 150, 56)
SKIN_DARK = lin(78, 98, 36)
SKIN_LIGHT = lin(160, 178, 88)
SKIN = rc.material("Skin", vertex_color=True, rough=0.55, sss=0.12, bump=(70, 0.05))
INNER_EAR = rc.material("InnerEar", lin(176, 112, 70), rough=0.6, sss=0.2)
LEATHER = rc.worn_material("Leather", lin(108, 66, 40), lin(66, 40, 25), scale=7, rough=0.55)
LEATHER_DARK = rc.worn_material("LeatherDark", lin(72, 44, 28), lin(46, 28, 18), scale=7, rough=0.55)
CLOTH = rc.worn_material("Cloth", lin(178, 156, 112), lin(120, 98, 66), scale=9, rough=0.95)
CLOTH_DARK = rc.worn_material("ClothDark", lin(118, 92, 62), lin(80, 60, 40), scale=9, rough=0.95)
IRON = rc.worn_material("Iron", lin(120, 118, 114), lin(72, 64, 56), scale=12, rough=0.4)
IRON_DARK = rc.worn_material("IronDark", lin(82, 80, 78), lin(52, 46, 40), scale=12, rough=0.45)
BLADE = rc.worn_material("Blade", lin(176, 174, 168), lin(132, 92, 58), scale=9, rough=0.3)  # acero con óxido
BLADE_EDGE = rc.material("BladeEdge", lin(226, 226, 220), rough=0.2)
CORD = rc.worn_material("Cord", lin(150, 120, 84), lin(100, 78, 52), scale=14, rough=0.9)
WOOD = rc.worn_material("Wood", lin(104, 70, 44), lin(54, 36, 24), scale=6, rough=0.85)  # madera gastada
RED_CLOTH = rc.worn_material("RedCloth", lin(132, 32, 34), lin(78, 18, 20), scale=8, rough=0.9)
PANTS = rc.worn_material("Pants", lin(70, 50, 36), lin(44, 30, 22), scale=8, rough=0.95)
HAIR = rc.worn_material("Hair", lin(238, 238, 242), lin(172, 178, 200), scale=10, rough=0.6)  # blanco con sombras gris azulado
BONE_PAINT = rc.material("BonePaint", lin(214, 198, 160), rough=0.8)
IVORY = rc.material("Ivory", lin(238, 230, 205), rough=0.35)
LINE = rc.material("Line", lin(28, 20, 14), rough=0.6)
SHINE = rc.material("Shine", (1, 1, 1), rough=0.1, emission=4)
EYEBALL = rc.eyeball_material(
    "EyeBall",
    sclera=lin(236, 228, 196),
    rim=lin(90, 60, 10),
    iris_dark=lin(176, 130, 24),
    iris_light=lin(244, 206, 78),
    pupil=lin(14, 10, 6),
    pupil_size=0.962,
)

# Textura algo menos granulada (mismos colores): menos detalle en el ruido de las manchas
# y relieve de la piel más suave
for _m in bpy.data.materials:
    if _m.node_tree:
        for _n in _m.node_tree.nodes:
            if _n.type == "TEX_NOISE":
                _n.inputs["Detail"].default_value = min(_n.inputs["Detail"].default_value, 3.0)
            elif _n.type == "BUMP":
                _n.inputs["Strength"].default_value *= 0.5

PART = {}
HULLED = set()
SWORD, SHIELD = [], []  # piezas aparte (se sueldan a la mano / al antebrazo en el juego)


def assign(part, *objs):
    PART.setdefault(part, []).extend(objs)


def outline(ob):
    HULLED.add(ob.name)
    return ob


# --------------------------------------------------------------------------------------
# Contorno limpio (inverted hull). El contorno es una copia de cada pieza un poco más gorda
# y con las caras al revés. Con un grosor fijo, donde una pieza queda DEBAJO de otra (pelo
# bajo el pañuelo, cuello bajo la bufanda, piel bajo el peto...) esa copia atraviesa la pieza
# de encima y asoma como esquirlas negras, y en los huecos cóncavos (entre mechones, arrugas
# de la cara) se cruza consigo misma. Aquí el grosor se calcula vértice a vértice:
#   - se afina hasta 0 si hacia fuera hay otra pieza encima (o muy cerca),
#   - se afina en los huecos cóncavos de la propia pieza,
#   - y se suaviza entre vecinos para que la línea no tenga dientes.
# El grosor base depende del tamaño de la pieza (las piezas pequeñas, línea más fina).
# --------------------------------------------------------------------------------------
HULL_BASE = 0.02
HULL_STEPS = (1.0, 0.8, 0.62, 0.46, 0.32, 0.2, 0.1, 0.0)
NO_COLLIDE = ("BlinkLids", "BlinkLines")  # párpados cerrados: ocultos en el juego


def _world_tree(ob):
    me = ob.data
    mw = ob.matrix_world
    verts = [mw @ v.co for v in me.vertices]
    tree = BVHTree.FromPolygons(verts, [tuple(p.vertices) for p in me.polygons])
    lo = Vector((min(v.x for v in verts), min(v.y for v in verts), min(v.z for v in verts)))
    hi = Vector((max(v.x for v in verts), max(v.y for v in verts), max(v.z for v in verts)))
    return tree, lo, hi


def resolve_crossings(ob, obstacles, direction_fn, step=0.003, iterations=40, reach=0.05):
    """Mueve un poco (en la dirección dada) los vértices de los triángulos de `ob` que
    atraviesan a otra pieza, hasta que no quede ninguno. Devuelve los cruces que quedan."""
    from mathutils.kdtree import KDTree

    trees = [_world_tree(o)[0] for o in obstacles if o is not ob]
    me = ob.data
    bad = set()
    for _ in range(iterations):
        kd = KDTree(len(me.vertices))
        for v in me.vertices:
            kd.insert(v.co, v.index)
        kd.balance()
        mine = _world_tree(ob)[0]
        bad = set()
        for tree in trees:
            for i, _j in mine.overlap(tree):
                bad.update(me.polygons[i].vertices)
        if not bad:
            return 0
        # cada vértice de la zona se mueve con un peso que baja con la distancia al cruce:
        # la pieza se desplaza entera (sus dos caras) y sin escalones
        weight = {}
        for vi in bad:
            for _co, j, dist in kd.find_range(me.vertices[vi].co, reach):
                weight[j] = max(weight.get(j, 0.0), 1.0 - dist / reach)
        for vi, w in weight.items():
            v = me.vertices[vi]
            if direction_fn is None:  # alejarse de la superficie más cercana de lo que estorba
                best = None
                for tree in trees:
                    loc, nrm, _i, dist = tree.find_nearest(v.co, 0.3)
                    if loc is not None and (best is None or dist < best[0]):
                        best = (dist, nrm)
                d = best[1] if best else Vector((0, 0, 0))
            else:
                d = direction_fn(v.co)
            v.co += d * step * w
        me.update()
    return len(bad)


def clean_hull_offsets(hulled, game_objects):
    info = {o.name: _world_tree(o) for o in game_objects if o.type == "MESH" and not o.name.startswith(NO_COLLIDE)}
    result = {}
    stats = {"vértices": 0, "afinados": 0, "a cero": 0}
    for ob in hulled:
        self_tree, lo, hi = info[ob.name]
        dims = sorted(hi - lo)
        t = max(0.009, min(HULL_BASE, 0.1 * dims[1]))
        pad = Vector((0.08, 0.08, 0.08))
        others = [
            tree for name, (tree, olo, ohi) in info.items()
            if name != ob.name and all(olo[i] <= hi[i] + pad[i] and ohi[i] >= lo[i] - pad[i] for i in range(3))
        ]
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.transform(ob.matrix_world)
        bm.normal_update()
        bm.verts.ensure_lookup_table()
        # Normales suavizadas (las piezas reducidas tienen normales irregulares)
        normals = []
        for v in bm.verts:
            n = v.normal.copy()
            for e in v.link_edges:
                n += e.other_vert(v).normal * 0.5
            normals.append(n.normalized() if n.length > 1e-6 else v.normal.copy())
        scale = []
        for v, n in zip(bm.verts, normals):
            p = v.co
            chosen = 0.0
            for s in HULL_STEPS:
                o = t * s
                if o == 0:
                    break
                q = p + n * o
                if any(tree.ray_cast(p + n * 1e-4, n, o + 0.006)[0] is not None for tree in others):
                    continue  # otra pieza encima: la copia la atravesaría
                if any(tree.find_nearest(q, 0.55 * o)[0] is not None for tree in others):
                    continue  # pegada a otra pieza: aquí no va línea
                d = self_tree.find_nearest(q)[3]
                if d is not None and d < 0.6 * o:
                    continue  # hueco cóncavo de la propia pieza
                chosen = s
                break
            scale.append(chosen)
        # Suavizado: primero se toma el mínimo con los vecinos (la línea se afina antes de
        # llegar al choque) y luego se promedia (sin escalones)
        for _ in range(1):
            scale = [min([scale[v.index]] + [scale[e.other_vert(v).index] for e in v.link_edges]) for v in bm.verts]
        for _ in range(2):
            scale = [
                (scale[v.index] + sum(scale[e.other_vert(v).index] for e in v.link_edges)) / (1 + len(v.link_edges))
                for v in bm.verts
            ]
        result[ob.name] = [n * (t * s) for n, s in zip(normals, scale)]
        stats["vértices"] += len(scale)
        stats["afinados"] += sum(1 for s in scale if s < 0.95)
        stats["a cero"] += sum(1 for s in scale if s < 0.05)
        bm.free()
    print("[warrior] CONTORNO:", stats)
    return result



# --------------------------------------------------------------------------------------
# Cuerpo
# --------------------------------------------------------------------------------------

sk = rc.Skeleton()
node = sk.node

# Columna: un poco inclinada hacia delante, pecho ancho
node("pelvis", (0, 0.02, 1.72), (0.27, 0.21))
node("waist", (0, 0.0, 1.92), (0.25, 0.2))
node("belly", (0, -0.02, 2.04), (0.26, 0.2))
node("chest", (0, -0.07, 2.36), (0.34, 0.23))
node("upper", (0, -0.1, 2.58), (0.33, 0.21))
node("neck", (0, -0.2, 2.95), 0.13)

# Dirección del mango en cada mano: espada hacia delante y abajo; asa del escudo hacia delante
GRIP_AXIS = {-1: Vector((-0.05, -0.75, -0.66)).normalized(), 1: Vector((-0.4, -0.88, -0.25)).normalized()}
GRIP_POINT = {}
for side, s in ((1, "L"), (-1, "R")):
    # Brazos fibrosos: hombro, bíceps, codo, antebrazo, muñeca, mano
    node("sh" + s, (side * 0.44, -0.1, 2.6), 0.15)
    node("bi" + s, (side * 0.54, -0.08, 2.36), 0.14)
    node("el" + s, (side * 0.59, -0.07, 2.1), 0.095)
    node("fa" + s, (side * 0.63, -0.12, 1.88), 0.12)
    node("wr" + s, (side * 0.65, -0.19, 1.63), 0.075)
    node("ha" + s, (side * 0.66, -0.23, 1.49), (0.1, 0.085))
    hand = sk.pos("ha" + s)
    # Puño cerrado alrededor de una empuñadura que cruza la palma (como se coge de verdad
    # una espada o el asa de un escudo): los cuatro dedos rodean el mango por fuera y por
    # debajo y el pulgar cierra por dentro
    g = GRIP_AXIS[side]
    P = hand + Vector((0, 0, -0.075))
    GRIP_POINT[side] = P
    u = Vector((0, 0, 1))
    u = (u - g * u.dot(g)).normalized()  # hacia la palma
    out = g.cross(u).normalized()
    if out.x * side < 0:
        out = -out  # dorso de la mano hacia fuera
    for k in range(4):
        c = P + g * (0.05 - 0.034 * k)  # el índice, junto a la guarda
        r = 0.031 - 0.002 * k
        for tag, ang, rr in (("k", 60, 1.0), ("m", 150, 0.95), ("t", 232, 0.85)):
            a = math.radians(ang)
            node(f"{tag}{k}{s}", c + (u * math.cos(a) + out * math.sin(a)) * 0.062, r * rr)
    node("tb" + s, hand - out * 0.06 + g * 0.03, 0.034)
    a = math.radians(300)
    node("th" + s, P + (u * math.cos(a) + out * math.sin(a)) * 0.06 + g * 0.07, 0.027)
    # Piernas: postura abierta y algo flexionada
    node("hip" + s, (side * 0.19, 0.02, 1.6), 0.17)
    node("thi" + s, (side * 0.25, -0.04, 1.28), 0.18)
    node("kn" + s, (side * 0.29, -0.1, 0.96), 0.12)
    node("ca" + s, (side * 0.3, -0.03, 0.66), 0.13)
    node("an" + s, (side * 0.3, 0.03, 0.3), 0.125)  # tobillo dentro de la bota
    node("he" + s, (side * 0.3, 0.1, 0.11), 0.1)
    node("ba" + s, (side * 0.3, -0.19, 0.1), (0.135, 0.095))
    node("to" + s, (side * 0.3, -0.3, 0.09), (0.12, 0.085))

edges_named = [("pelvis", "waist"), ("waist", "belly"), ("belly", "chest"), ("chest", "upper"), ("upper", "neck")]
for s in ("L", "R"):
    edges_named += [
        ("upper", "sh" + s),
        ("sh" + s, "bi" + s),
        ("bi" + s, "el" + s),
        ("el" + s, "fa" + s),
        ("fa" + s, "wr" + s),
        ("wr" + s, "ha" + s),
        ("ha" + s, "tb" + s),
        ("tb" + s, "th" + s),
        ("pelvis", "hip" + s),
        ("hip" + s, "thi" + s),
        ("thi" + s, "kn" + s),
        ("kn" + s, "ca" + s),
        ("ca" + s, "an" + s),
        ("an" + s, "he" + s),
        ("an" + s, "ba" + s),
        ("ba" + s, "to" + s),
    ]
    for k in range(4):
        edges_named += [("ha" + s, f"k{k}{s}"), (f"k{k}{s}", f"m{k}{s}"), (f"m{k}{s}", f"t{k}{s}")]
# Cuerpo entero (para los remaches) y moldes por zonas para ajustar la ropa: así la ropa
# del torso no se pega a los brazos que cuelgan al lado (luego se borran)
body = sk.segment("Body", edges_named)
torso_mold = sk.segment(
    "TorsoMold",
    [("pelvis", "waist"), ("waist", "belly"), ("belly", "chest"), ("chest", "upper"), ("upper", "neck"), ("pelvis", "hipL"), ("pelvis", "hipR")],
)
arm_mold, leg_mold = {}, {}
for s in ("L", "R"):
    arm_mold[s] = sk.segment("ArmMold" + s, [("sh" + s, "bi" + s), ("bi" + s, "el" + s), ("el" + s, "fa" + s), ("fa" + s, "wr" + s)])
    leg_mold[s] = sk.segment("LegMold" + s, [("kn" + s, "ca" + s), ("ca" + s, "an" + s)])
HANDS = {1: sk.pos("haL"), -1: sk.pos("haR")}


def body_color(p):
    if p.z < 0.45:  # tobillo dentro de la bota: color de la bota por si asoma
        return lin(72, 44, 28)
    if 0.84 < p.z < 1.3 and abs(p.x) > 0.12:  # el pantalón llega hasta debajo de la rodilla
        return lin(66, 47, 34)
    c = rc.skin_noise(p, SKIN_BASE, SKIN_DARK)
    # Pecho y abdomen algo más claros; manos más oscuras
    if p.y < -0.05:
        c = mix(c, SKIN_LIGHT, 0.35 * math.exp(-(((p.z - 2.3) / 0.35) ** 2)))
    near_hand = max(math.exp(-(((p - HANDS[s]).length / 0.2) ** 2)) for s in (1, -1))
    return mix(c, SKIN_DARK, 0.5 * near_hand)


# Un solo cuerpo continuo (malla Skin con subdivisión) que luego se corta en las piezas
# R15 por las articulaciones: las piezas encajan sin huecos y la piel pasa de una a otra
# sin escalones. Cada cara va a la pieza del hueso más cercano; un pequeño margen hace que
# las piezas se solapen un poco para que no se abran huecos al doblar las articulaciones.
PART_BONES = {
    "LowerTorso": [("pelvis", "waist"), ("pelvis", "hipL"), ("pelvis", "hipR")],
    "UpperTorso": [("waist", "belly"), ("belly", "chest"), ("chest", "upper"), ("upper", "neck"), ("upper", "shL"), ("upper", "shR")],
}
for s, prefix in (("L", "Left"), ("R", "Right")):
    PART_BONES[prefix + "UpperArm"] = [("sh" + s, "bi" + s), ("bi" + s, "el" + s)]
    PART_BONES[prefix + "LowerArm"] = [("el" + s, "fa" + s), ("fa" + s, "wr" + s)]
    PART_BONES[prefix + "Hand"] = [("wr" + s, "ha" + s), ("ha" + s, "tb" + s), ("tb" + s, "th" + s)] + [
        e for k in range(4) for e in (("ha" + s, f"k{k}{s}"), (f"k{k}{s}", f"m{k}{s}"), (f"m{k}{s}", f"t{k}{s}"))
    ]
    PART_BONES[prefix + "UpperLeg"] = [("hip" + s, "thi" + s), ("thi" + s, "kn" + s)]
    PART_BONES[prefix + "LowerLeg"] = [("kn" + s, "ca" + s), ("ca" + s, "an" + s)]
    PART_BONES[prefix + "Foot"] = [("an" + s, "he" + s), ("an" + s, "ba" + s), ("ba" + s, "to" + s)]
PART_MATERIAL = {}
for prefix in ("Left", "Right"):
    PART_MATERIAL[prefix + "UpperLeg"] = PANTS
    PART_MATERIAL[prefix + "Foot"] = LEATHER_DARK  # el pie es la bota


def _bone_distance(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def split_body(source, margin=0.035):
    me = source.data
    bones = {part: [(sk.pos(a), sk.pos(b)) for a, b in edges] for part, edges in PART_BONES.items()}
    owners = {part: set() for part in bones}
    primary = {part: set() for part in bones}
    for poly in me.polygons:
        c = poly.center
        dist = {part: min(_bone_distance(c, a, b) for a, b in segs) for part, segs in bones.items()}
        best = min(dist.values())
        for part, d in dist.items():
            if d <= best + margin:
                owners[part].add(poly.index)
            if d == best:
                primary[part].add(poly.index)
    pieces = {}
    for part, keep in owners.items():
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        main = bm.faces.layers.int.new("main")
        for f in bm.faces:
            f[main] = 1 if f.index in primary[part] else 0
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        # El solape (caras de la pieza vecina) se mete un poco hacia dentro: en reposo no
        # se ve (sin parpadeos entre dos superficies iguales) y al doblar tapa el hueco
        bm.normal_update()
        inset = [v for v in bm.verts if all(f[main] == 0 for f in v.link_faces)]
        for v in inset:
            v.co -= v.normal * 0.012
        pieces[part] = rc.smooth(rc.bm_object(part + "Skin", bm))
    return pieces


skin_body = sk.segment("SkinBody", edges_named)
for part, ob in split_body(skin_body).items():
    material = PART_MATERIAL.get(part, SKIN)
    if material is SKIN:
        rc.paint(ob, body_color)
    rc.give(ob, material)
    outline(ob)
    assign(part, ob)
rc.remove(skin_body)

# --------------------------------------------------------------------------------------
# Cabeza: calva, alargada, barbilla afilada, ceño en V, nariz afilada, orejas hacia atrás
# --------------------------------------------------------------------------------------

C = Vector((0, -0.27, 3.3))

bm = rc.uv_sphere(64, 32)
for v in bm.verts:
    x, y, z = v.co
    X = x * 0.4
    Y = y * 0.44
    Z = z * 0.5
    if z < -0.15:  # mandíbula que se estrecha hacia una barbilla afilada
        X *= 1 - 0.5 * min(1, (-z - 0.15) / 0.85)
    if y < 0:  # boca un poco adelantada
        Y -= 0.09 * (-y) * math.exp(-(((z + 0.45) / 0.35) ** 2))
    if y < 0 and z > 0.35:  # frente inclinada
        Y += 0.08 * (z - 0.35) * (-y)
    if y > 0 and z > -0.3:  # cráneo más grande por detrás
        Y += 0.09 * y * (z + 0.3)
    if y < 0.2 and abs(x) > 0.35:  # pómulos marcados y sienes algo hundidas
        X *= 1 + 0.07 * math.exp(-(((z + 0.1) / 0.14) ** 2)) - 0.04 * math.exp(-(((z - 0.3) / 0.12) ** 2))
    if z > 0.2:  # cráneo un poco más ancho y plano arriba (menos huevo)
        X *= 1 + 0.05 * (z - 0.2)
    v.co = C + Vector((X, Y, Z))
head_base = rc.bm_object("HeadBase", bm)


def face_point(x, z, ob=None):
    p = rc.ray(ob or head_base, (x, C.y - 3, z), (0, 1, 0))
    return p if p is not None else Vector((x, C.y - 0.45, z))


parts = [head_base]
# Nariz afilada que baja hacia delante
nose_tip = face_point(0, C.z - 0.06)
parts.append(rc.ellipsoid("Nose", nose_tip + Vector((0, -0.06, -0.01)), (0.055, 0.11, 0.06), rot=(math.radians(-38), 0, 0)))
for side in (1, -1):
    parts.append(rc.ellipsoid("Nostril", nose_tip + Vector((side * 0.04, -0.015, -0.045)), (0.035, 0.04, 0.032)))
bridge = face_point(0, C.z + 0.08)
parts.append(rc.ellipsoid("Bridge", bridge + Vector((0, 0.01, -0.02)), (0.05, 0.05, 0.13), rot=(math.radians(-22), 0, 0)))
for side in (1, -1):
    # Ceño en V: las cejas bajan hacia el centro (cara de enfado)
    brow = face_point(side * 0.12, C.z + 0.13)
    parts.append(
        rc.ellipsoid("Brow", brow + Vector((0, 0.03, 0)), (0.17, 0.068, 0.052), rot=(0, math.radians(-side * 30), 0))
    )
for side in (1, -1):
    # Pómulos afilados
    cheek = face_point(side * 0.24, C.z - 0.07)
    parts.append(rc.ellipsoid("Cheek", cheek + Vector((0, 0.07, 0)), (0.1, 0.055, 0.05), rot=(0, math.radians(side * 18), 0)))
    # Dos arrugas verticales entre las cejas (ceño fruncido)
    furrow = face_point(side * 0.04, C.z + 0.17)
    parts.append(rc.ellipsoid("Furrow", furrow + Vector((0, 0.012, 0)), (0.022, 0.025, 0.06), rot=(0, math.radians(side * 12), 0)))
# Hocico: la boca sobresale un poco, como en la referencia
muzzle = face_point(0, C.z - 0.3)
parts.append(rc.ellipsoid("Muzzle", muzzle + Vector((0, 0.07, 0.0)), (0.17, 0.055, 0.085)))
chin = face_point(0, C.z - 0.46)
parts.append(rc.ellipsoid("Chin", chin + Vector((0, 0.04, 0.0)), (0.06, 0.05, 0.06)))

EAR_ROOT_X, EAR_L = 0.35, 1.1


def ear_point(side, a, y, z, inner=False):
    """Oreja larga y afilada que va hacia fuera y hacia atrás, subiendo un poco."""
    h = 0.2 * (1 - a**1.3) + 0.005
    t = 0.05 * (1 - 0.55 * a)
    X = a * EAR_L
    Z = z * h + 0.3 * a * a
    if inner:
        Y = -t + 0.03 * math.sin(math.pi * a) - 0.004 + y * 0.006
    else:
        Y = y * t
        if y < 0:
            Y += 0.03 * (1 - abs(z)) * math.sin(math.pi * a)
    Y += 0.32 * a * a  # hacia atrás
    return Vector((side * (EAR_ROOT_X + X * 0.9), C.y + 0.06 + Y, C.z + 0.04 + Z))


for side in (1, -1):
    bm = rc.uv_sphere(32, 16)
    for v in bm.verts:
        x, y, z = v.co
        v.co = ear_point(side, (x + 1) / 2, y, z)
    if side < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    parts.append(rc.bm_object("Ear", bm))

head = rc.join("Head", parts)
rc.remesh(head, 0.011, 3000)
EAR_TIP_X = EAR_ROOT_X + EAR_L * 0.9


def head_color(p):
    c = rc.skin_noise(p, SKIN_BASE, SKIN_DARK)
    c = mix(c, SKIN_DARK, 0.55 * max(0, (abs(p.x) - 0.6) / (EAR_TIP_X - 0.6)))  # puntas de las orejas
    c = mix(c, SKIN_DARK, 0.3 * max(0, min(1, (p.z - (C.z + 0.3)) / 0.25)))  # coronilla
    for side in (1, -1):  # sombra alrededor de los ojos (mirada dura)
        eye = Vector((side * 0.16, C.y - 0.38, C.z + 0.05))
        c = mix(c, SKIN_DARK, 0.5 * math.exp(-(((p - eye).length / 0.12) ** 2)))
    if p.y < C.y - 0.2:  # arrugas pintadas en la cara (solo por delante)
        creases = []
        for side in (1, -1):
            creases.append(((side * 0.075, C.z - 0.1), (side * 0.19, C.z - 0.34), 0.016, 0.45))  # nariz-boca
            creases.append(((side * 0.03, C.z + 0.1), (side * 0.05, C.z + 0.24), 0.012, 0.4))  # ceño
            creases.append(((side * 0.1, C.z - 0.02), (side * 0.24, C.z - 0.03), 0.014, 0.3))  # ojeras
        for side_z in (0.3, 0.36):  # frente
            creases.append(((-0.12, C.z + side_z), (0.12, C.z + side_z), 0.01, 0.18))
        for (ax, az), (bx, bz), width, amount in creases:
            ab = Vector((bx - ax, bz - az))
            ap = Vector((p.x - ax, p.z - az))
            t = max(0.0, min(1.0, ap.dot(ab) / ab.length_squared))
            dist = (ap - ab * t).length
            c = mix(c, SKIN_DARK, amount * math.exp(-((dist / width) ** 2)))
    return c


rc.paint(head, head_color)
rc.give(head, SKIN)
outline(head)
assign("Head", head)

inner = []
for side in (1, -1):
    bm = rc.uv_sphere(20, 10)
    for v in bm.verts:
        x, y, z = v.co
        v.co = ear_point(side, 0.1 + 0.72 * (x + 1) / 2, y, z * 0.55, inner=True)
    if side < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    inner.append(rc.bm_object("InnerEar", bm))
inner_ears = rc.smooth(rc.give(rc.join("InnerEars", inner), INNER_EAR))
assign("Head", inner_ears)

# Ojos rasgados de mirada dura: párpado superior bajo e inclinado hacia dentro y párpado
# inferior. Los párpados cerrados (para parpadear) van en una pieza aparte, oculta.
EYE_R = 0.102
lids_open, lashes, shines, closed = [], [], [], []
for side in (1, -1):
    hit = face_point(side * 0.172, C.z + 0.05, head)
    center = hit + Vector((0, 0.04, 0))
    look = Vector((side * -0.06, -1, -0.02)).normalized()
    bm = rc.uv_sphere(32, 16, EYE_R)
    eyeball = rc.bm_object("Eye" + ("L" if side > 0 else "R"), bm)
    eyeball.location = center
    eyeball.rotation_mode = "QUATERNION"
    eyeball.rotation_quaternion = Vector((0, -1, 0)).rotation_difference(look)
    rc.smooth(rc.give(eyeball, EYEBALL))
    assign("Head", eyeball)
    shine = (look + Vector((side * 0.3, 0, 0.45))).normalized() * EYE_R * 1.03
    shines.append(rc.ellipsoid("Shine", center + shine, (0.014, 0.008, 0.014)))

    lid_r = EYE_R * 1.1
    for upper, cut, tilt in ((True, 0.3, -side * 22), (False, -0.6, side * 8)):
        m_lid = Matrix.Translation(center) @ Euler((math.radians(-6), math.radians(tilt), 0)).to_matrix().to_4x4()
        bm = rc.uv_sphere(28, 14, lid_r)
        if upper:
            doomed = [v for v in bm.verts if v.co.z < cut * lid_r]
        else:
            doomed = [v for v in bm.verts if v.co.z > cut * lid_r]
        bmesh.ops.delete(bm, geom=doomed, context="VERTS")
        bmesh.ops.transform(bm, matrix=m_lid, verts=bm.verts)
        lid = rc.thicken(rc.bm_object("Lid", bm), 0.012, subdiv=0)
        lids_open.append(lid)
        if upper:
            rr = math.sqrt(1 - cut * cut) * lid_r * 1.02
            pts = [
                m_lid @ Vector((rr * math.cos(math.radians(a)), rr * math.sin(math.radians(a)), cut * lid_r))
                for a in range(200, 345, 8)
            ]
            lashes.append(rc.tube("Lash", pts, 0.011))
    # Párpado cerrado (parpadeo): cubre el ojo entero por delante
    bm = rc.uv_sphere(24, 12, lid_r * 1.04)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > 0.2 * lid_r], context="VERTS")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center), verts=bm.verts)
    closed.append(rc.thicken(rc.bm_object("Blink", bm), 0.01, subdiv=0))
    closed.append(
        rc.tube(
            "BlinkLine",
            [center + Vector((side * -0.07 + side * 0.14 * i / 6, -lid_r * 1.08, -0.01 - 0.012 * math.sin(math.pi * i / 6))) for i in range(7)],
            0.009,
        )
    )

lids = rc.smooth(rc.join("Lids", lids_open))
rc.paint(lids, lambda p: mix(SKIN_BASE, SKIN_DARK, 0.4))
assign("Head", rc.give(lids, SKIN))
assign("Head", rc.smooth(rc.give(rc.join("EyeLash", lashes), LINE)))
assign("Head", rc.smooth(rc.give(rc.join("EyeShine", shines), SHINE)))
blink_line = [o for o in closed if o.name.startswith("BlinkLine")]
blink_lid = rc.smooth(rc.join("BlinkLids", [o for o in closed if not o.name.startswith("BlinkLine")]))
rc.paint(blink_lid, lambda p: mix(SKIN_BASE, SKIN_DARK, 0.4))
rc.give(blink_lid, SKIN)
blink_lines = rc.smooth(rc.give(rc.join("BlinkLines", blink_line), LINE))
EYELIDS = [blink_lid, blink_lines]

# Boca seria con las comisuras hacia abajo y dos colmillos inferiores
mouth_pts = []
for i in range(9):
    x = -0.12 + 0.24 * i / 8  # tan ancha como el hocico: si no, las puntas caen en las mejillas
    z = C.z - 0.3 - 0.05 * (x / 0.12) ** 2
    mouth_pts.append(face_point(x, z, head) + Vector((0, 0.006, 0)))
assign("Head", rc.give(rc.tube("Mouth", mouth_pts, 0.013), LINE))
fangs = []
for side in (1, -1):
    fx = side * 0.075
    lip_z = C.z - 0.3 - 0.05 * (fx / 0.12) ** 2
    # La base se hunde en el labio de abajo (no asoma por debajo de la barbilla) y el
    # colmillo sube por delante del labio de arriba, corto
    base = face_point(fx, lip_z - 0.03, head) + Vector((0, 0.004, 0))
    fangs.append(rc.cone("Fang", base, (side * 0.12, -0.3, 1), 0.11, 0.036, seg=12))
assign("Head", rc.subdivide(rc.give(rc.join("Fangs", fangs), IVORY), 1))

# Pañuelo rojo atado a la cabeza (más bajo por detrás), con dobladillo, nudo y dos
# puntas que cuelgan; mechones de pelo gris lavanda que asoman por debajo
SCARF_FRONT_Z, SCARF_BACK_Z = C.z + 0.39, C.z - 0.02  # algo más alto delante: deja ver el flequillo


def scarf_cut(y):
    t = max(0.0, min(1.0, (y - (C.y - 0.45)) / 0.95))
    return SCARF_FRONT_Z + (SCARF_BACK_Z - SCARF_FRONT_Z) * t


def surface_dir(a_deg):
    a = math.radians(a_deg)
    return Vector((math.sin(a), -math.cos(a), 0))


def skull_radius(a_deg):
    a = math.radians(a_deg)
    return 1 / math.sqrt((math.sin(a) / 0.41) ** 2 + (math.cos(a) / 0.46) ** 2)


def skull_point(a_deg, z):
    """Punto de la piel del cráneo a esa altura y ángulo (0 = frente, 90 = izquierda),
    sin meterse por la oreja (las orejas están fundidas con la cabeza)."""
    direction = surface_dir(a_deg)
    center = Vector((0, C.y, z))
    hit = rc.ray(head, center, direction)
    limit = skull_radius(a_deg)
    if hit is None or (hit - center).length > limit:
        hit = center + direction * limit
    return hit, direction


def scalp_point(angle_deg, lift=0.0, dz=0.0):
    """Punto del cráneo en el borde del pañuelo."""
    z = scarf_cut(C.y - math.cos(math.radians(angle_deg)) * 0.45) + dz
    p, direction = skull_point(angle_deg, z)
    return p + direction * lift, direction


# --------------------------------------------------------------------------------------
# Pelo blanco despeinado que sale de DEBAJO del pañuelo (como el goblin de la referencia
# anime). Se construye igual que el pelo del Goblin de nivel 1: una sola pieza maciza.
#   1) Casco: copia de la piel del cráneo (sin orejas ni cara) con grosor.
#   2) Mechones: púas gruesas, en punta y curvadas, que siguen la forma de la cabeza y
#      nacen dentro del casco, bajo el pañuelo.
#   3) Todo se funde en una malla (remallado por vóxeles) y se le resta la cabeza un pelín
#      inflada: no queda pelo dentro de la cabeza ni de las orejas, que salen limpias.
# --------------------------------------------------------------------------------------
HAIRLINE = [(0, 0.37), (25, 0.35), (40, 0.28), (55, 0.12), (68, 0.06), (90, -0.03), (115, -0.1), (140, -0.2), (180, -0.27)]


def hairline(a_deg):
    a = abs(((a_deg + 180) % 360) - 180)
    for (a0, z0), (a1, z1) in zip(HAIRLINE, HAIRLINE[1:]):
        if a <= a1:
            t = (a - a0) / (a1 - a0)
            return C.z + z0 + (z1 - z0) * t
    return C.z + HAIRLINE[-1][1]


def head_angle(p):
    return math.degrees(math.atan2(p.x, -(p.y - C.y)))


# 1) Casco
shell = head.copy()
shell.data = head.data.copy()
shell.name = "HairShell"
scene_col = bpy.context.scene.collection
scene_col.objects.link(shell)
bm = bmesh.new()
bm.from_mesh(shell.data)
doomed = []
for v in bm.verts:
    a = head_angle(v.co)
    flat = Vector((v.co.x, v.co.y - C.y, 0)).length
    if v.co.z < hairline(a) or flat > skull_radius(a) * 1.04:  # cara, cuello y orejas fuera
        doomed.append(v)
bmesh.ops.delete(bm, geom=doomed, context="VERTS")
bm.to_mesh(shell.data)
bm.free()
for attr in list(shell.data.color_attributes):
    shell.data.color_attributes.remove(attr)
so = shell.modifiers.new("Thick", "SOLIDIFY")
so.thickness = 0.075
so.offset = 0.2  # sobre todo hacia dentro: por fuera solo sobresale ~2 cm
rc.bake(shell)


# 2) Mechones
def spike(name, a0, z0, z1, da=0.0, radius=0.06, flick=0.03, bulge=0.018):
    pts, radii = [], []
    n = 8
    for i in range(n):
        t = i / (n - 1)
        a = a0 + da * t * t
        z = z0 + (z1 - z0) * t
        p, direction = skull_point(a, z)
        taper = (1 - t) ** 1.25  # se afina pronto: cada mechón acaba en una punta clara
        grow = min(1.0, t / 0.3) ** 0.6  # fino en la raíz (bajo el pañuelo: no hace bultos)
        lift = 0.004 + radius * taper * grow * 0.55 + bulge * math.sin(math.pi * t) + flick * t**3
        pts.append(p + direction * lift)
        radii.append(max(0.04, taper * max(0.25, grow)))
    return rc.tube(name, pts, radius, radii=radii, resolution=3)


random.seed(17)
spikes = []
root_z = lambda a: scarf_cut(C.y - math.cos(math.radians(a)) * 0.45) + 0.05  # nacen bajo el pañuelo
# Flequillo: 7 mechones gruesos y en punta, de largo y ángulo distintos, algo solapados,
# que acaban justo por encima de las cejas (las cejas suben hacia fuera: los de los lados,
# más cortos). Nunca tapan los ojos.
for a, tip, da, r in ((-48, 0.3, -14, 0.08), (-33, 0.255, 8, 0.086), (-17, 0.215, -9, 0.086), (-1, 0.19, 7, 0.09), (15, 0.222, -7, 0.086), (31, 0.252, 10, 0.084), (47, 0.31, 13, 0.078)):
    spikes.append(spike("Bang", a + random.uniform(-2, 2), root_z(a), C.z + tip, da=da, radius=r, flick=0.06))
for side in (1, -1):
    # Sienes y delante de la oreja, hasta el pómulo / la mandíbula
    for a, tip, da, r in ((50, 0.02, -12, 0.075), (61, -0.1, -10, 0.08), (72, -0.18, -6, 0.072)):
        spikes.append(spike("Side", side * a, root_z(side * a), C.z + tip, da=side * da, radius=r, flick=0.08))
    # Detrás de la oreja, más largos y abiertos
    for a, tip, da, r in ((108, -0.22, 10, 0.08), (122, -0.3, 8, 0.085), (137, -0.36, 6, 0.08)):
        spikes.append(spike("Side", side * a, root_z(side * a), C.z + tip, da=side * da, radius=r, flick=0.1))
# Nuca: puntas separadas que se abren en abanico
for a in (150, 165, 180, 195, 210):
    tip = -0.42 - random.uniform(0.0, 0.08)
    spikes.append(spike("Nape", a, root_z(a), C.z + tip, da=(a - 180) * 0.35, radius=0.08, flick=0.12))

# 3) Una sola pieza: fundir, alisar y quitar lo que quede dentro de la cabeza/orejas
hair = rc.join("Hair", [shell] + spikes)
rc.remesh(hair, 0.011, 3200)  # funde mechones y casco; el alisado del remallado es suave
cutter = head.copy()
cutter.data = head.data.copy()
cutter.name = "HairCutter"
scene_col.objects.link(cutter)
bm = bmesh.new()
bm.from_mesh(cutter.data)
bm.normal_update()
for v in bm.verts:
    v.co += v.normal * 0.008
bm.to_mesh(cutter.data)
bm.free()
# Normales coherentes hacia fuera en las dos mallas: si el pelo queda "del revés", el corte
# cree que todo lo de fuera es pelo y envuelve la cara entera
for _ob in (hair, cutter):
    _bm = bmesh.new()
    _bm.from_mesh(_ob.data)
    bmesh.ops.recalc_face_normals(_bm, faces=_bm.faces)
    _bm.to_mesh(_ob.data)
    _bm.free()
cut = hair.modifiers.new("Cut", "BOOLEAN")
cut.operation = "DIFFERENCE"
cut.object = cutter
cut.solver = "MANIFOLD"
rc.bake(hair)
rc.remove(cutter)
bm = bmesh.new()
bm.from_mesh(hair.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
loose = [v for v in bm.verts if not v.link_faces]
bmesh.ops.delete(bm, geom=loose, context="VERTS")
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(hair.data)
bm.free()
rc.smooth(hair)
rc.give(hair, HAIR)
assign("Head", outline(hair))

# --------------------------------------------------------------------------------------
# Pañuelo ENCIMA del pelo: se ajusta a la superficie del pelo; el dobladillo y el nudo se
# empujan hacia fuera hasta que no tocan el pelo
# --------------------------------------------------------------------------------------
bpy.context.view_layer.update()
HAIR_BVH = BVHTree.FromObject(hair, bpy.context.evaluated_depsgraph_get())


def outside_hair(p, direction, clearance, step=0.004, max_push=0.25):
    q = Vector(p)
    for _ in range(int(max_push / step)):
        loc, normal, _i, dist = HAIR_BVH.find_nearest(q)
        if loc is None or ((q - loc).dot(normal) > 0 and dist >= clearance):
            return q
        q = q + direction * step
    return q


bm = rc.uv_sphere(48, 24)
for v in bm.verts:
    v.co = C + Vector((v.co.x * 0.5, v.co.y * 0.56, v.co.z * 0.6))
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < scarf_cut(v.co.y)], context="VERTS")
cap = rc.wrap_on(rc.bm_object("Headscarf", bm), hair, 0.006, 0.03)
# Si algún punto del pañuelo quedó dentro de un mechón, se empuja hacia fuera
for v in cap.data.vertices:
    radial = Vector((v.co.x, v.co.y - C.y, v.co.z - C.z)).normalized()
    v.co = outside_hair(v.co, radial, 0.005, step=0.002)
assign("Head", outline(rc.give(cap, RED_CLOTH)))
hem = []
bins = 90
lowest = {}
for v in cap.data.vertices:
    k = int(((head_angle(v.co) / 360.0) % 1.0) * bins)
    if k not in lowest or v.co.z < lowest[k].z:
        lowest[k] = v.co.copy()
for k in range(bins):
    if k in lowest:
        q = lowest[k]
        radial = Vector((q.x, q.y - C.y, 0)).normalized()
        hem.append(outside_hair(q + radial * 0.012, radial, 0.034, step=0.002))
# Línea del dobladillo suavizada (sin escalones) y otra vez fuera del pelo
smoothed = []
n_hem = len(hem)
for i in range(n_hem):
    window = [hem[(i + k) % n_hem] for k in range(-3, 4)]
    avg = sum(window, Vector()) / len(window)
    radial = Vector((avg.x, avg.y - C.y, 0)).normalized()
    smoothed.append(outside_hair(avg, radial, 0.034, step=0.002))
hem = smoothed + [smoothed[0]]
assign("Head", outline(rc.give(rc.tube("ScarfHem", hem, 0.026, resolution=2), RED_CLOTH)))
knot_p, back = scalp_point(180, 0.03)
knot_at = outside_hair(knot_p, back, 0.06)
knot = [rc.ellipsoid("Knot", knot_at + Vector((sx * 0.045, 0, 0.01)), (0.06, 0.05, 0.05)) for sx in (1, -1)]
tails = []
for sx in (1, -1):
    pts = [knot_at]
    for off in (Vector((sx * 0.06, 0.1, -0.12)), Vector((sx * 0.1, 0.16, -0.3)), Vector((sx * 0.12, 0.17, -0.42))):
        q = knot_at + off
        pts.append(outside_hair(q, Vector((0, 1, 0)), 0.05))
    tails.append(rc.tube("ScarfTail", pts, 0.045, radii=[1.0, 0.85, 0.7, 0.4], resolution=3))
assign("Head", outline(rc.give(rc.join("ScarfKnot", knot + tails), RED_CLOTH)))


# --------------------------------------------------------------------------------------
# Comprobación de choques (se imprime en la consola)
# --------------------------------------------------------------------------------------
def _bvh(obs):
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    return [BVHTree.FromObject(o, dg) for o in obs]


def count_inside(points, obs, tolerance=0.002):
    trees = _bvh(obs)
    inside = 0
    for p in points:
        for tree in trees:
            loc, normal, _i, dist = tree.find_nearest(p)
            if loc is not None and (p - loc).dot(normal) < -tolerance and dist < 0.3:
                inside += 1
                break
    return inside


def min_distance(points, obs):
    trees = _bvh(obs)
    best = 9.0
    for p in points:
        for tree in trees:
            loc, _n, _i, dist = tree.find_nearest(p)
            if loc is not None:
                best = min(best, dist)
    return best


hair_pts = [v.co.copy() for v in hair.data.vertices]
eye_objs = [o for o in PART["Head"] if o.name.startswith(("EyeL", "EyeR", "Lids"))]
HAIR_REPORT = {
    "pelo dentro de cabeza/orejas": count_inside(hair_pts, [head]),
    "pañuelo dentro del pelo": count_inside([v.co.copy() for v in cap.data.vertices], [hair]),
    "dobladillo dentro del pelo": count_inside([v.co.copy() for v in bpy.data.objects["ScarfHem"].data.vertices], [hair]),
    "distancia mínima pelo-ojos": round(min_distance(hair_pts, eye_objs), 4),
    "vértices del pelo": len(hair.data.vertices),
    "pelo sobre la cara (debe ser 0)": sum(1 for v in hair.data.vertices if v.co.z < C.z + 0.1 and v.co.y < C.y - 0.3 and abs(v.co.x) < 0.2),
}
bm = bmesh.new()
bm.from_mesh(hair.data)
HAIR_REPORT["aristas no-manifold del pelo"] = sum(1 for e in bm.edges if not e.is_manifold)
bm.free()
print("[warrior] PELO:", HAIR_REPORT)


HEAD_SCALE = 0.74
HEAD_PIVOT = sk.pos("neck") + Vector((0, -0.02, 0.0))
HEAD_DROP = Vector((0, 0.02, -0.1))  # la cabeza baja un poco para apoyarse bien en el cuello
head_matrix = (
    Matrix.Translation(HEAD_PIVOT + HEAD_DROP) @ Matrix.Scale(HEAD_SCALE, 4) @ Matrix.Translation(-HEAD_PIVOT)
)
for ob in PART["Head"] + EYELIDS:
    ob.matrix_world = head_matrix @ ob.matrix_world
C = HEAD_PIVOT + HEAD_DROP + (C - HEAD_PIVOT) * HEAD_SCALE

# --------------------------------------------------------------------------------------
# Equipo: túnica, peto de cuero con correas, hombreras, cinturón, falda, brazales, botas
# --------------------------------------------------------------------------------------

# Túnica de tela debajo del peto
tunic = rc.ring("Tunic", (0, -0.04, 2.15), (0, 0, 1), 0.6, 0.55, seg=40, rows=6)
assign("UpperTorso", outline(rc.give(rc.wrap_on(tunic, torso_mold, 0.006, 0.014), LEATHER_DARK)))

# Peto de cuero (algo más ancho por delante) y cuello de cuero
# Peto de cuero: pieza aparte, rígida y lisa, separada del cuerpo con una holgura fija.
# Se mide con rayos desde el eje del torso hacia fuera (primero la piel de verdad, también
# la túnica); luego se "tensa" como una sábana: nunca entra en los huecos (entre los
# pectorales, los abdominales...), así no copia los músculos. Arriba tiene escote delante y
# detrás y sisas a los lados (por donde salen los brazos).
VEST_CLEAR = 0.045  # de la piel a la cara de fuera (la de dentro queda a ~2 cm)
VEST_THICK = 0.026
VEST_BOTTOM = 2.0  # justo por encima de la hebilla del cinturón
VEST_AXIS_Y = -0.06
_body_tree = _world_tree(body)[0]
_mold_tree = _world_tree(torso_mold)[0]
_tunic_tree = _world_tree(next(o for o in PART["UpperTorso"] if o.name == "Tunic"))[0]


def vest_top(a):
    # paneles anchos delante y detrás (caben las placas) y sisas solo a los lados
    c = math.cos(a)
    if c >= 0:  # delante: sisa algo más abierta (por delante del hombro sobresale el brazo)
        f = max(0.0, min(1.0, (c - 0.4) / 0.33))
    else:  # detrás: panel más ancho (cabe la placa de la espalda)
        f = max(0.0, min(1.0, (-c - 0.25) / 0.45))
    f = f * f * (3 - 2 * f)
    return 2.33 + (0.31 if c >= 0 else 0.36) * f  # 2.64 delante, 2.69 detrás, 2.33 bajo los brazos


def torso_dir(a):
    return Vector((math.sin(a), -math.cos(a), 0))


def skin_radius(a, z, extra_trees=()):
    """Distancia desde el eje del torso hasta la piel (sin meterse en los brazos)."""
    center = Vector((0, VEST_AXIS_Y, z))
    d = torso_dir(a)
    best = 0.15
    hit = _body_tree.ray_cast(center, d, 1.0)
    mold = _mold_tree.ray_cast(center, d, 1.0)
    limit = (mold[3] + 0.11) if mold[0] is not None else 0.5
    if hit[0] is not None:
        best = min(hit[3], limit)
    elif mold[0] is not None:
        best = mold[3]
    for tree, pad in extra_trees:
        h = tree.ray_cast(center, d, 1.0)
        if h[0] is not None and h[3] < limit + 0.05:
            best = max(best, h[3] + pad)
    return best


SEGV, ROWSV = 64, 18
need = [[0.0] * SEGV for _ in range(ROWSV)]
zs = [[0.0] * SEGV for _ in range(ROWSV)]
for k in range(SEGV):
    a = 2 * math.pi * k / SEGV
    for r in range(ROWSV):
        z = VEST_BOTTOM + (vest_top(a) - VEST_BOTTOM) * r / (ROWSV - 1)
        zs[r][k] = z
        need[r][k] = skin_radius(a, z, ((_tunic_tree, 0.016),)) + VEST_CLEAR
rad = [row[:] for row in need]
for _ in range(40):  # tensar: media de los vecinos, pero nunca por dentro de lo necesario
    new = [row[:] for row in rad]
    for r in range(ROWSV):
        for k in range(SEGV):
            nb = [rad[r][(k + 1) % SEGV], rad[r][(k - 1) % SEGV]] + [rad[r + dr][k] for dr in (1, -1) if 0 <= r + dr < ROWSV]
            new[r][k] = max(sum(nb) / len(nb), need[r][k])
    rad = new
bm = bmesh.new()
grid = [[bm.verts.new(Vector((0, VEST_AXIS_Y, zs[r][k])) + torso_dir(2 * math.pi * k / SEGV) * rad[r][k]) for k in range(SEGV)] for r in range(ROWSV)]
for r in range(ROWSV - 1):
    for k in range(SEGV):
        k2 = (k + 1) % SEGV
        bm.faces.new((grid[r][k], grid[r][k2], grid[r + 1][k2], grid[r + 1][k]))
bm.normal_update()
if sum(f.normal.dot(Vector((f.calc_center_median().x, f.calc_center_median().y - VEST_AXIS_Y, 0))) for f in bm.faces) < 0:
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
vest_outer = rc.bm_object("VestOuterMold", bm.copy())
vest = rc.bm_object("Vest", bm)
so = vest.modifiers.new("Thick", "SOLIDIFY")
so.thickness = VEST_THICK
so.offset = -1  # hacia dentro: la cara de fuera es la medida
so.use_even_offset = True
sub = vest.modifiers.new("Sub", "SUBSURF")
sub.levels = 1
sub.render_levels = 1
rc.bake(vest)
rc.smooth(vest)
assign("UpperTorso", outline(rc.give(vest, LEATHER)))

# Molde para todo lo que va ENCIMA del peto (placas, cordón, correas, cuello): la cara de
# fuera del peto donde lo hay y, fuera de él, el molde del torso de antes
garment_mold = torso_mold.copy()
garment_mold.data = torso_mold.data.copy()
garment_mold.name = "GarmentMold"
bpy.context.scene.collection.objects.link(garment_mold)
rc.subdivide(garment_mold, 2)  # denso: sus triángulos no deben cortar la curva del peto
_outer_tree = _world_tree(vest)[0]  # el peto ya alisado (con su grosor)
for v in garment_mold.data.vertices:
    p = garment_mold.matrix_world @ v.co
    flat = Vector((p.x, p.y - VEST_AXIS_Y, 0))
    if flat.length < 1e-4:
        continue
    d = flat.normalized()
    a = math.atan2(d.x, -d.y)
    center = Vector((0, VEST_AXIS_Y, p.z))
    r = flat.length  # fuera del peto: el molde del torso de siempre (como en la v4)
    h = _outer_tree.ray_cast(center + d * 1.0, -d, 1.0)  # desde fuera: la cara de fuera
    if h[0] is not None:
        r = max(r, 1.0 - h[3])
    v.co = garment_mold.matrix_world.inverted() @ (center + d * r)
garment_mold.data.update()
rc.remove(vest_outer)


def edge_trim(name, ob, top=True, bins=64, lift=0.01, radius=0.024):
    """Ribete de cuero enrollado por el borde de arriba (o de abajo) de una pieza que rodea
    el torso: marca bien dónde acaba la armadura."""
    center = Vector((0, VEST_AXIS_Y, 0))
    best = {}
    for v in ob.data.vertices:
        p = ob.matrix_world @ v.co
        k = int(((math.atan2(p.x - center.x, -(p.y - center.y)) / (2 * math.pi)) % 1.0) * bins)
        if k not in best or (p.z > best[k].z if top else p.z < best[k].z):
            best[k] = p
    pts = []
    for k in range(bins):
        if k in best:
            p = best[k]
            outward = Vector((p.x - center.x, p.y - center.y, 0)).normalized()
            pts.append(p + outward * lift + Vector((0, 0, -0.008 if top else 0.008)))
    pts.append(pts[0])
    return rc.give(rc.tube(name, pts, radius, resolution=2), LEATHER_DARK)


trim_top = edge_trim("VestTrimTop", vest, top=True)
resolve_crossings(trim_top, [body], lambda co: (Vector((co.x, co.y - VEST_AXIS_Y, 0)).normalized() + Vector((0, 0, 0.5))).normalized(), step=0.002, iterations=40, reach=0.08)
assign("UpperTorso", outline(trim_top))
assign("UpperTorso", outline(edge_trim("VestTrimBottom", vest, top=False)))
collar = rc.ring("Collar", (0, -0.14, 2.7), (0, -0.25, 1), 0.45, 0.09, seg=32, rows=3)
assign("UpperTorso", outline(rc.give(rc.wrap_on(collar, garment_mold, 0.05, 0.03), LEATHER_DARK)))

def body_patch(name, x0, x1, z0, z1, offset, thickness, back=False, cols=10, rows=7, corner=0.35):
    """Placa que sigue la superficie del torso (se proyecta desde delante o detrás),
    con las esquinas redondeadas. Devuelve la placa y su contorno (para el ribete)."""
    direction = Vector((0, -1 if back else 1, 0))
    start_y = 3 if back else -3

    def at(x, z, extra=0.0):
        # Si el rayo no toca el torso (borde de la placa), se acerca al centro hasta tocarlo
        # separación medida por la normal del peto (no solo hacia delante): en los costados,
        # donde el peto se curva, la placa no se mete en él
        bpy.context.view_layer.update()
        for k in range(12):
            ok, loc, nor, _i = garment_mold.ray_cast(Vector((x * (1 - 0.06 * k), start_y, z)), direction)
            if ok:
                return loc + nor.normalized() * (offset + extra)
        return None

    def rounded(u, v):
        # cuadrado -> rectángulo con esquinas redondeadas
        k = corner
        cu, cv = max(0.0, abs(u) - (1 - k)) / k, max(0.0, abs(v) - (1 - k)) / k
        if cu > 0 and cv > 0:
            r = math.hypot(cu, cv)
            if r > 1:
                u = math.copysign((1 - k) + k * cu / r, u)
                v = math.copysign((1 - k) + k * cv / r, v)
        return u, v

    def uv_to_xz(u, v):
        u, v = rounded(u, v)
        return x0 + (x1 - x0) * (u + 1) / 2, z0 + (z1 - z0) * (v + 1) / 2

    verts, faces = [], []
    for r in range(rows):
        for c in range(cols):
            x, z = uv_to_xz(c / (cols - 1) * 2 - 1, r / (rows - 1) * 2 - 1)
            q = at(x, z)
            verts.append(q if q is not None else Vector((0, -start_y * 0.1, z)))
    for r in range(rows - 1):
        for c in range(cols - 1):
            i = r * cols + c
            faces.append((i, i + 1, i + cols + 1, i + cols) if not back else (i, i + cols, i + cols + 1, i + 1))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    plate = rc.thicken(rc.link(name, me), thickness, subdiv=1)
    border = []
    steps = 36
    for k in range(steps + 1):
        a = 2 * math.pi * k / steps
        u, v = math.cos(a), math.sin(a)
        m = max(abs(u), abs(v))
        x, z = uv_to_xz(u / m * 0.98, v / m * 0.98)
        q = at(x, z, thickness * 0.5)
        if q is not None:
            border.append(q)
    return plate, border


def trimmed_plate(name, x0, x1, z0, z1, offset, back=False, material=LEATHER, rivet_at=()):
    plate, border = body_patch(name, x0, x1, z0, z1, offset, 0.028, back=back)
    assign("UpperTorso", outline(rc.give(plate, material)))
    trim = rc.tube(name + "Trim", border, 0.016, resolution=2)
    assign("UpperTorso", rc.give(trim, LEATHER_DARK))
    studs = []
    for x, z in rivet_at:
        hit = rc.ray(garment_mold, (x, 3 if back else -3, z), (0, -1 if back else 1, 0))
        if hit:
            studs.append(rc.ellipsoid("PlateRivet", hit + Vector((0, 1 if back else -1, 0)) * (offset + 0.035), (0.02, 0.016, 0.02)))
    if studs:
        assign("UpperTorso", rc.give(rc.join(name + "Rivets", studs), IRON))


# Peto: dos placas de pecho, tres bandas solapadas en el vientre y una placa en la espalda
for side in (1, -1):
    xa, xb = sorted((side * 0.035, side * 0.29))
    trimmed_plate(
        "Pec" + ("L" if side > 0 else "R"), xa, xb, 2.27, 2.6, 0.05,
        rivet_at=[(side * 0.07, 2.31), (side * 0.25, 2.31), (side * 0.25, 2.55)],
    )
for k, (z0, z1, off) in enumerate(((2.13, 2.26, 0.062), (2.03, 2.16, 0.056), (2.025, 2.09, 0.05))):
    trimmed_plate(
        f"Belly{k}", -0.27 + 0.02 * k, 0.27 - 0.02 * k, z0, z1, off,
        rivet_at=[(-0.22 + 0.02 * k, (z0 + z1) / 2), (0.22 - 0.02 * k, (z0 + z1) / 2)],
    )
trimmed_plate("BackPlate", -0.27, 0.27, 2.1, 2.62, 0.05, back=True, rivet_at=[(-0.22, 2.15), (0.22, 2.15), (-0.22, 2.57), (0.22, 2.57)])

# Cordón que ata las dos placas del pecho por el centro
lace = []
for k in range(6):
    z = 2.31 + k * 0.045
    x = 0.04 if k % 2 == 0 else -0.04
    hit = rc.ray(garment_mold, (x, -3, z), (0, 1, 0))
    if hit:
        lace.append(hit + Vector((0, -0.072, 0)))
if len(lace) > 2:
    assign("UpperTorso", rc.give(rc.tube("Lace", lace, 0.011, resolution=2), CORD))

# Correas cruzadas en X por encima del peto, con hebilla donde se cruzan
straps = []
for tilt in (1, -1):
    strap = rc.ring("Strap", (0, -0.07, 2.36), (tilt * math.tan(math.radians(38)), 0, 1), 0.65, 0.085, seg=40, rows=2)
    straps.append(rc.wrap_on(strap, garment_mold, 0.084, 0.018, subdiv=0))
assign("UpperTorso", outline(rc.give(rc.join("Straps", straps), LEATHER_DARK)))
cross = rc.ray(garment_mold, (0, -3, 2.36), (0, 1, 0)) or Vector((0, -0.3, 2.36))
cross = cross + Vector((0, -0.109, 0))
frame = []
for a, b in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
    frame.append(rc.cylinder("StrapBuckle", cross + Vector((a[0] * 0.055, 0, a[1] * 0.055)), cross + Vector((b[0] * 0.055, 0, b[1] * 0.055)), 0.012, seg=8))
assign("UpperTorso", rc.give(rc.join("StrapBuckle", frame), IRON))


# Hombreras: tres láminas de hierro solapadas, cada una con el borde enrollado y remaches.
# Cada lámina se empuja hacia fuera lo justo para no meterse en el brazo ni en la lámina de
# debajo (se construyen de abajo arriba: la de arriba tapa el borde de la de abajo).
PAULDRON_LAYERS = ((0.225, 0.03, 0.02, 26), (0.205, -0.07, 0.08, 44), (0.185, -0.16, 0.125, 60))
PAULDRON_CLEAR = 0.012


def _outside(trees, q, clearance):
    for tree in trees:
        loc, nrm, _i, dist = tree.find_nearest(q, 0.3)
        if loc is not None and ((q - loc).dot(nrm) <= 0 or dist < clearance):
            return False
    return True


def pauldron(side, prefix):
    from mathutils.kdtree import KDTree

    sh = sk.pos("sh" + ("L" if side > 0 else "R"))
    stack = [_world_tree(body)[0]]
    pieces = []
    for layer in (2, 1, 0):
        radius, drop, out, tilt = PAULDRON_LAYERS[layer]
        m = (
            Matrix.Translation(sh + Vector((side * out, 0.0, 0.03 + drop)))
            @ Euler((0, math.radians(side * tilt), 0)).to_matrix().to_4x4()
            @ Matrix.Diagonal((radius * 1.0, radius * 1.1, radius * 0.8, 1))
        )
        center = m @ Vector((0, 0, 0))
        bm = rc.uv_sphere(28, 14, 1)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.05], context="VERTS")
        bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
        kd = KDTree(len(bm.verts))
        moves = []
        for i, v in enumerate(bm.verts):
            kd.insert(v.co, i)
            q = v.co.copy()
            for _ in range(6):
                moved_now = False
                for tree in stack:
                    loc, nrm, _i, dist = tree.find_nearest(q, 0.3)
                    if loc is not None and ((q - loc).dot(nrm) <= 0 or dist < PAULDRON_CLEAR):
                        q = loc + nrm * PAULDRON_CLEAR
                        moved_now = True
                if not moved_now:
                    break
            moves.append(q - v.co)
            v.co = q
        kd.balance()
        # Una pasada de suavizado de los empujes (sin bultos sueltos)
        bm.verts.ensure_lookup_table()
        smooth_moves = []
        for v in bm.verts:
            nb = [moves[v.index]] + [moves[e.other_vert(v).index] for e in v.link_edges]
            avg = sum(nb, Vector()) / len(nb)
            smooth_moves.append(avg if avg.length > moves[v.index].length else moves[v.index])
        for v, mv, orig in zip(bm.verts, smooth_moves, moves):
            v.co += mv - orig
            moves[v.index] = mv

        def moved(p):
            _co, idx, _d = kd.find(p)
            return p + moves[idx]

        bm.normal_update()
        outer = BVHTree.FromPolygons([v.co + v.normal * 0.026 for v in bm.verts], [tuple(x.index for x in f.verts) for f in bm.faces])
        plate = rc.bm_object(f"{prefix}Pauldron{layer}", bm)
        so = plate.modifiers.new("Thick", "SOLIDIFY")
        so.thickness = 0.026
        so.offset = 1  # el grosor hacia fuera (hacia dentro se metería en el brazo)
        sub = plate.modifiers.new("Sub", "SUBSURF")
        sub.levels = 1
        sub.render_levels = 1
        rc.bake(plate)
        rc.smooth(plate)
        lower_plates = [p for p in pieces if "Rim" not in p.name and "Studs" not in p.name]
        resolve_crossings(plate, [body] + lower_plates, lambda co, c=center: (co - c).normalized(), iterations=120)
        pieces.append(outline(rc.give(plate, IRON)))
        # solo la mitad de fuera del borde (la de dentro queda contra el brazo y parecía un alambre)
        rim_pts = [moved(m @ Vector((side * math.cos(a), math.sin(a), -0.035))) + (m @ Vector((side * math.cos(a), math.sin(a), 0)) - center).normalized() * 0.012 for a in (math.radians(-80 + 160 * k / 16) for k in range(17))]
        pieces.append(rc.give(rc.tube(f"{prefix}PauldronRim{layer}", rim_pts, 0.016, resolution=2), IRON_DARK))
        studs = []
        for k in range(5):
            a = math.radians(-60 + k * 30)
            base = m @ Vector((math.cos(a) * 0.9 * side, math.sin(a) * 0.9, 0.12))
            outward = (base - center).normalized()
            studs.append(rc.ellipsoid("Stud", moved(base) + outward * 0.05, (0.019, 0.019, 0.015)))
        pieces.append(rc.give(rc.join(f"{prefix}PauldronStuds{layer}", studs), IRON_DARK))
        resolve_crossings(pieces[-2], [body] + lower_plates, lambda co, c=center: (co - c).normalized(), iterations=80)  # borde
        stack.append(outer)
    # Correa de cuero que sujeta la hombrera al brazo
    bi = sk.pos("bi" + ("L" if side > 0 else "R"))
    band = rc.ring("PauldronStrap", bi + Vector((0, 0, 0.08)), Vector((side * 0.25, 0, 1)), 0.2, 0.05, seg=24, rows=2)
    pieces.append(rc.give(rc.wrap_on(band, arm_mold["L" if side > 0 else "R"], 0.025, 0.018, subdiv=0), LEATHER_DARK))
    torso_side = list(PART["UpperTorso"])
    # Por la axila la correa se metía en el costado: ese trozo (que no se ve) se quita
    strap_ob = pieces[-1]
    mine = _world_tree(strap_ob)[0]
    doomed = set()
    for o in [body] + torso_side + [p for p in pieces if p is not strap_ob]:
        for i, _j in mine.overlap(_world_tree(o)[0]):
            doomed.add(i)
    if doomed:
        bm = bmesh.new()
        bm.from_mesh(strap_ob.data)
        bm.faces.ensure_lookup_table()
        grow = set(doomed)
        for i in doomed:
            for v in bm.faces[i].verts:
                grow.update(f.index for f in v.link_faces)
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in grow], context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(strap_ob.data)
        bm.free()
    assign(prefix + "UpperArm", *pieces)


pauldron(1, "Left")
pauldron(-1, "Right")


# --------------------------------------------------------------------------------------
# Pañuelo del cuello (burdeos): una tela enrollada alrededor del cuello, ENCIMA del cuello
# de cuero del peto, y un pico en V que cae sobre el pecho y acaba por encima de la hebilla.
# Se coloca lanzando rayos contra todo lo que hay debajo (cuello, cuello del peto, ribete,
# placas, correas, hombreras) y dejando una holgura fija; luego se alisa sin volver a
# meterse y se baja donde quedaría pegado a la barbilla.
# --------------------------------------------------------------------------------------
NECK_CLEAR = 0.014
under_objs = [o for o in PART["UpperTorso"]] + [
    o for prefix in ("Left", "Right") for o in PART[prefix + "UpperArm"] if "Pauldron" in o.name or o.name.endswith("Skin")
]
under_trees = [_world_tree(o)[0] for o in under_objs]
head_trees = [_world_tree(o)[0] for o in PART["Head"]]


def first_hit(origin, direction, trees, max_dist=5.0):
    best = None
    for tree in trees:
        loc, _n, _i, dist = tree.ray_cast(origin, direction, max_dist)
        if loc is not None and (best is None or dist < best[1]):
            best = (loc, dist)
    return best


def head_clear(p, clearance):
    return all(tree.find_nearest(p, clearance)[0] is None for tree in head_trees)


def grid_mesh(name, rows, closed=False):
    """Malla de cuadriláteros a partir de filas de puntos (closed: cada fila es un anillo)."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in row] for row in rows]
    n = len(rows[0])
    for r in range(len(rows) - 1):
        for c in range(n if closed else n - 1):
            c2 = (c + 1) % n
            bm.faces.new((vs[r][c], vs[r][c2], vs[r + 1][c2], vs[r + 1][c]))
    return bm


def solid_cloth(ob, thickness):
    so = ob.modifiers.new("Thick", "SOLIDIFY")
    so.thickness = thickness
    so.offset = 1
    so.use_even_offset = True
    sub = ob.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    sub.render_levels = 1
    rc.bake(ob)
    return rc.smooth(ob)


def face_outward(bm, outward_of):
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    f = bm.faces[len(bm.faces) // 2]
    if f.normal.dot(outward_of(f.calc_center_median())) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)


# Pico en V sobre el pecho (va por debajo de la vuelta del cuello)
DRAPE_TOP, DRAPE_TIP, DRAPE_HALF = 2.68, 2.46, 0.2
cols, rows_n = 11, 12
req = [[0.0] * cols for _ in range(rows_n)]
pos = [[None] * cols for _ in range(rows_n)]
for r in range(rows_n):
    t = r / (rows_n - 1)
    half = DRAPE_HALF * (1 - t) ** 0.95 + 0.004
    z = DRAPE_TOP - (DRAPE_TOP - DRAPE_TIP) * t
    for c in range(cols):
        u = c / (cols - 1) * 2 - 1
        x = u * half + 0.015 * t
        hit = first_hit(Vector((x, -3, z)), Vector((0, 1, 0)), under_trees)
        req[r][c] = (hit[0].y if hit else -0.4) - NECK_CLEAR
        pos[r][c] = (x, z)
# Alisado tipo "sábana": la tela se apoya en lo más alto y no se mete en los huecos
ys = [row[:] for row in req]
for _ in range(14):
    new = [row[:] for row in ys]
    for r in range(rows_n):
        for c in range(cols):
            nb = [ys[r][c]] + [ys[r + dr][c + dc] for dr, dc in ((1, 0), (-1, 0), (0, 1), (0, -1)) if 0 <= r + dr < rows_n and 0 <= c + dc < cols]
            new[r][c] = min(sum(nb) / len(nb), req[r][c])
    ys = new
drape_rows = []
for r in range(rows_n):
    t = r / (rows_n - 1)
    row = []
    for c in range(cols):
        u = c / (cols - 1) * 2 - 1
        x, z = pos[r][c]
        fold = 0.012 * (0.5 + 0.5 * math.cos(u * math.pi * 1.6 + 0.4)) * (1 - 0.6 * t)  # pliegues suaves hacia la punta
        p = Vector((x, ys[r][c] - fold, z))
        for _ in range(30):  # que no toque la barbilla
            if head_clear(p, 0.03):
                break
            p.z -= 0.005
        row.append(p)
    drape_rows.append(row)
bm = grid_mesh("NeckerchiefDrape", drape_rows)
face_outward(bm, lambda p: Vector((0, -1, 0)))
drape = solid_cloth(rc.bm_object("NeckerchiefDrape", bm), 0.022)
assign("UpperTorso", outline(rc.give(drape, RED_CLOTH)))
under_trees.append(_world_tree(drape)[0])

# Vuelta alrededor del cuello: un rollo de tela liso (tubo grueso) apoyado sobre el cuello
# de cuero del peto; por delante pasa por debajo de la barbilla
ring_c = Vector((0, -0.15, 2.77))
ring_ax = Vector((0, -0.25, 1)).normalized()
ring_front = -ring_ax.cross(Vector((1, 0, 0))).normalized()
ROLL_R = 0.048
neck_trees = [_world_tree(o)[0] for o in PART["UpperTorso"] if o.name in ("UpperTorsoSkin", "Collar", "Tunic", "Vest", "VestTrimTop", "Straps")] + [under_trees[-1]]
SEG = 40
path = []
for k in range(SEG):
    a = 2 * math.pi * k / SEG
    radial = Vector((math.sin(a), 0, 0)) + ring_front * math.cos(a)
    hit = first_hit(ring_c + radial * 0.45, -radial, neck_trees, 0.45)
    r = (0.45 - hit[1]) if hit else 0.22
    path.append([a, radial, r])
# radio suave (media en un cuarto de vuelta) y nunca por dentro de lo que hay debajo
need = [r for _a, _rad, r in path]
for _ in range(6):
    smooth_r = [sum(need[(k + j) % SEG] for j in range(-3, 4)) / 7 for k in range(SEG)]
    need = [max(sm, path[k][2]) for k, sm in enumerate(smooth_r)]
pts = []
for k, (a, radial, _r) in enumerate(path):
    p = ring_c + radial * (need[k] + ROLL_R + NECK_CLEAR)
    for _ in range(40):  # por debajo de la barbilla
        if head_clear(p, ROLL_R + 0.02):
            break
        p += Vector((0, 0, -0.004))
    pts.append(p)
for _ in range(3):  # sin escalones
    pts = [(pts[(k - 1) % SEG] + pts[k] * 2 + pts[(k + 1) % SEG]) / 4 for k in range(SEG)]
pts.append(pts[0])
radii = [1.0 + 0.12 * math.sin(3 * 2 * math.pi * k / SEG) for k in range(SEG)] + [1.0]  # tela, no un tubo perfecto
neckerchief = rc.tube("Neckerchief", pts, ROLL_R, radii=radii, resolution=3)
assign("UpperTorso", outline(rc.give(neckerchief, RED_CLOTH)))
below_cloth = [o for o in under_objs if o not in (drape, neckerchief) and "Pauldron" not in o.name]
for _ in range(3):
    resolve_crossings(neckerchief, PART["Head"], lambda co: Vector((0, 0, -1)), iterations=100)
    resolve_crossings(drape, PART["Head"], lambda co: Vector((0, 0, -1)), iterations=100)
    resolve_crossings(drape, below_cloth, lambda co: Vector((0, -1, 0)))
    resolve_crossings(neckerchief, below_cloth + [drape], lambda co: Vector((co.x, co.y - ring_c.y, 0)).normalized(), iterations=60)
for _o in [o for prefix in ("Left", "Right") for o in PART[prefix + "UpperArm"] if "Pauldron" in o.name and "Strap" not in o.name]:
    resolve_crossings(_o, [neckerchief, drape], lambda co: Vector((1 if co.x > 0 else -1, 0, 0.3)).normalized(), iterations=80)

def crossings(group_a, group_b):
    """Triángulos que se cruzan entre dos grupos de piezas (0 = ninguna atraviesa a otra)."""
    trees_b = [_world_tree(o)[0] for o in group_b]
    total = 0
    for o in group_a:
        ta = _world_tree(o)[0]
        total += sum(len(ta.overlap(tb)) for tb in trees_b)
    return total


def crossing_detail(group_a, group_b):
    out = {}
    for o in group_a:
        ta = _world_tree(o)[0]
        for ob in group_b:
            n = len(ta.overlap(_world_tree(ob)[0]))
            if n:
                out[f"{o.name}/{ob.name}"] = n
    return out


pauldron_objs = [o for prefix in ("Left", "Right") for o in PART[prefix + "UpperArm"] if "Pauldron" in o.name]
print("[warrior] CRUCES:", {
    "pañuelo del cuello / cuerpo, peto, hombreras": crossings([neckerchief, drape], [o for o in under_objs if o not in (neckerchief, drape)]),
    "pañuelo del cuello / cabeza": crossings([neckerchief, drape], PART["Head"]),
    "vuelta / pico del pañuelo": crossings([neckerchief], [drape]),
    "hombreras / cuerpo": crossings(pauldron_objs, [body]),
    "pelo / cabeza": crossings([hair], [o for o in PART["Head"] if o is not hair and not o.name.startswith(("Headscarf", "ScarfHem", "ScarfKnot"))]),
    "pañuelo de la cabeza / pelo": crossings([o for o in PART["Head"] if o.name.startswith(("Headscarf", "ScarfHem", "ScarfKnot"))], [hair]),
    "distancia mínima pañuelo-cabeza": round(min_distance([v.co.copy() for o in (neckerchief, drape) for v in o.data.vertices], PART["Head"]), 4),
})
torso_all = [o for o in PART["UpperTorso"] + PART["LowerTorso"] if o.type == "MESH"]
torso_x = {}
for i, o in enumerate(torso_all):
    d = {k: v for k, v in crossing_detail([o], torso_all[i + 1:]).items() if not k.split("/")[1].startswith(k.split("/")[0].replace("Trim", "").replace("Rivets", "")) and not k.split("/")[0].startswith(k.split("/")[1].replace("Trim", "").replace("Rivets", ""))}
    torso_x.update(d)
print("[warrior] DETALLE:", crossing_detail([neckerchief, drape], [o for o in under_objs if o not in (neckerchief, drape)] + PART["Head"] + [body]))

# Cinturón grueso con hebilla de hierro y bolsa
belt = rc.ring("Belt", (0, -0.0, 1.86), (0, -0.08, 1), 0.55, 0.13, seg=40, rows=3)
assign("LowerTorso", outline(rc.give(rc.wrap_on(belt, torso_mold, 0.03, 0.04), LEATHER_DARK)))
buckle_hit = rc.ray(belt, (0, -3, 1.86), (0, 1, 0)) or Vector((0, -0.3, 1.86))
bc = buckle_hit + Vector((0, -0.03, 0))
buckle = []
corners = [(-0.1, -0.085), (0.1, -0.085), (0.1, 0.085), (-0.1, 0.085)]
for (ax, az), (bx, bz) in zip(corners, corners[1:] + corners[:1]):
    buckle.append(rc.cylinder("BuckleFrame", bc + Vector((ax, 0, az)), bc + Vector((bx, 0, bz)), 0.02, seg=8))
for ax, az in corners:
    buckle.append(rc.ellipsoid("BuckleCorner", bc + Vector((ax, 0, az)), (0.024, 0.024, 0.024), seg=8, rings=4))
buckle.append(rc.cylinder("BucklePin", bc + Vector((-0.1, -0.005, 0)), bc + Vector((0.035, -0.012, 0)), 0.011, seg=6))
assign("LowerTorso", outline(rc.give(rc.join("Buckle", buckle), IRON)))
# Punta del cinturón que cuelga tras la hebilla
tongue = rc.box("BeltTongue", bc + Vector((0.14, 0.0, -0.08)), (0.09, 0.025, 0.2), rot=(0, math.radians(-12), 0))
assign("LowerTorso", outline(rc.give(tongue, LEATHER_DARK)))
belt_studs = []
for k in range(14):
    a = 2 * math.pi * k / 14
    if abs(math.sin(a)) < 0.25 and math.cos(a) < 0:  # no tapar la hebilla
        continue
    origin = Vector((math.sin(a) * 3, -math.cos(a) * 3, 1.86))
    hit = rc.ray(belt, origin, -origin + Vector((0, 0, 1.86)))
    if hit:
        belt_studs.append(rc.ellipsoid("BeltStud", hit + (hit - Vector((0, 0, hit.z))).normalized() * 0.01, (0.018, 0.018, 0.018), seg=8, rings=4))
assign("LowerTorso", rc.give(rc.join("BeltStuds", belt_studs), IRON))
pouch = rc.smooth(rc.give(rc.ellipsoid("Pouch", (-0.3, -0.06, 1.72), (0.08, 0.07, 0.11), rot=(0, 0, math.radians(-20))), LEATHER))
assign("LowerTorso", outline(pouch))


def flap(name, angle_deg, width, length, top=1.8, push=0.0, wave=0.012):
    """Tira de la falda: cuelga del cinturón alrededor de la cadera, con el borde roto."""
    a = math.radians(angle_deg)
    out = Vector((math.sin(a), -math.cos(a), 0))
    across = Vector((math.cos(a), math.sin(a), 0))
    cols, rows = 6, 8
    verts, faces = [], []
    for r in range(rows):
        t = r / (rows - 1)
        for c in range(cols):
            u = c / (cols - 1) * 2 - 1
            radius = 0.3 + 0.1 * t + push
            base = Vector((out.x * radius * 1.02, out.y * radius * 0.85, 0))
            z = top - t * length
            if r == rows - 1:
                z += 0.05 * abs(math.sin(u * 6.1 + angle_deg)) + random.uniform(-0.035, 0.02)
            p = base + across * (u * width / 2 * (1 + 0.1 * t)) + out * (wave * math.sin(u * 5 + t * 3))
            p.z = z
            verts.append(p)
    for r in range(rows - 1):
        for c in range(cols - 1):
            i = r * cols + c
            faces.append((i, i + 1, i + cols + 1, i + cols))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    return rc.thicken(rc.link(name, me), 0.022, subdiv=1)


skirt = []
for angle, width, length, mat, push in (
    (0, 0.34, 0.68, RED_CLOTH, 0.03),  # tela delantera, la más larga
    (-38, 0.3, 0.5, LEATHER, 0.0),
    (38, 0.3, 0.5, LEATHER, 0.0),
    (-80, 0.3, 0.5, CLOTH, 0.0),
    (80, 0.3, 0.5, CLOTH, 0.0),
    (-130, 0.32, 0.5, LEATHER, 0.0),
    (130, 0.32, 0.5, LEATHER, 0.0),
    (180, 0.36, 0.6, CLOTH_DARK, 0.02),
):
    piece = outline(rc.give(flap(f"Skirt{angle}", angle, width, length, push=push), mat))
    skirt.append(piece)
assign("LowerTorso", *skirt)

# La piel del torso que queda tapada (o casi) por la armadura se pinta del color del cuero:
# así, si en algún punto asoma entre las piezas, no se ve una franja verde
def hide_skin_under_armor(part, reach=0.05):
    skin = next(o for o in PART[part] if o.name == part + "Skin")
    armor = [o for name in ("UpperTorso", "LowerTorso") for o in PART[name] if not o.name.endswith("Skin") and o.type == "MESH"]
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(o, dg) for o in armor]
    me = skin.data
    me.update()
    col = me.color_attributes["Col"]
    covered_color = (*lin(60, 38, 25), 1.0)
    for i, v in enumerate(me.vertices):
        n = v.normal
        for tree in trees:
            if tree.ray_cast(v.co, -n, reach)[0] is not None:  # la armadura queda por debajo: la piel asoma
                col.data[i].color = covered_color
                break


# El torso bajo el peto queda de piel normal (antes se pintaba de marrón y la mezcla de
# colores hacía que el cuero pareciera pintado sobre la piel). Las caras de piel tapadas del
# todo por el peto se quitan: así nunca pueden asomar ni parpadear.
def remove_skin_under_vest():
    skin = next(o for o in PART["UpperTorso"] if o.name == "UpperTorsoSkin")
    vtree = _world_tree(vest)[0]
    bm = bmesh.new()
    bm.from_mesh(skin.data)
    bm.normal_update()
    covered = set()
    for v in bm.verts:
        flat = Vector((v.co.x, v.co.y - VEST_AXIS_Y, 0))
        if flat.length < 1e-4:
            continue
        a = math.atan2(flat.x, -flat.y)
        if not (VEST_BOTTOM + 0.06 < v.co.z < vest_top(a) - 0.06):
            continue
        if vtree.ray_cast(v.co + v.normal * 1e-3, v.normal, 0.12)[0] is not None and vtree.ray_cast(v.co, flat.normalized(), 0.12)[0] is not None:
            covered.add(v.index)
    doomed = [f for f in bm.faces if all(v.index in covered for v in f.verts)]
    bmesh.ops.delete(bm, geom=doomed, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(skin.data)
    bm.free()
    return len(doomed)


_vest_top = [o for o in PART["UpperTorso"] if o.name.startswith(("Pec", "Belly", "BackPlate", "Lace", "Straps", "StrapBuckle", "Collar", "Neckerchief"))]
print("[warrior] PETO:", {
    "peto / piel del torso y brazos": crossing_detail([vest], [o for p in ("UpperTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm") for o in PART[p] if o.name.endswith("Skin")] + [body]),
    "peto / túnica": crossings([vest], [o for o in PART["UpperTorso"] if o.name == "Tunic"]),
    "piezas de encima / peto": crossing_detail(_vest_top, [vest]),
    "peto y ribetes / cinturón": crossing_detail([o for o in PART["UpperTorso"] if o.name.startswith("Vest")], [o for o in PART["LowerTorso"] if o.name in ("Belt", "Buckle", "BeltStuds")]),
    "ribetes / piel": crossing_detail([o for o in PART["UpperTorso"] if o.name.startswith("VestTrim")], [body]),
})
print("[warrior] PETO: caras de piel quitadas bajo el peto:", remove_skin_under_vest())
hide_skin_under_armor("LowerTorso")

# Brazales de cuero con correas (antebrazos) y botas altas con correas
for side, s, prefix in ((1, "L", "Left"), (-1, "R", "Right")):
    el, wr = sk.pos("el" + s), sk.pos("wr" + s)
    bracer = rc.ring("Bracer", el.lerp(wr, 0.62), wr - el, 0.2, (wr - el).length * 0.62, seg=28, rows=4)
    assign(prefix + "LowerArm", outline(rc.give(rc.wrap_on(bracer, arm_mold[s], 0.02, 0.03), LEATHER)))
    bands = [
        rc.wrap_on(rc.ring("Band", el.lerp(wr, t), (wr - el) + Vector((0, 0.05 * side, 0)), 0.2, 0.04, seg=24, rows=2), arm_mold[s], 0.035, 0.016, subdiv=0)
        for t in (0.42, 0.68, 0.9)
    ]
    assign(prefix + "LowerArm", rc.give(rc.join(prefix + "BracerBands", bands), LEATHER_DARK))

    kn, an = sk.pos("kn" + s), sk.pos("an" + s)
    shaft = rc.ring("BootShaft", kn.lerp(an, 0.68), an - kn, 0.25, (an - kn).length * 1.08, seg=28, rows=7)
    assign(prefix + "LowerLeg", outline(rc.give(rc.wrap_on(shaft, leg_mold[s], 0.022, 0.03), LEATHER_DARK)))
    cuff = rc.ring("BootCuff", kn.lerp(an, 0.17), an - kn, 0.28, 0.1, seg=28, rows=2)
    assign(prefix + "LowerLeg", outline(rc.give(rc.wrap_on(cuff, leg_mold[s], 0.045, 0.03, subdiv=0), LEATHER)))
    wraps = [
        rc.wrap_on(rc.ring("BootWrap", kn.lerp(an, t), (an - kn) + Vector((0.12 * side, 0.1, 0)), 0.25, 0.045, seg=24, rows=2), leg_mold[s], 0.042, 0.016, subdiv=0)
        for t in (0.38, 0.6, 0.8)
    ]
    assign(prefix + "LowerLeg", rc.give(rc.join(prefix + "BootWraps", wraps), LEATHER))

# --------------------------------------------------------------------------------------
# Espada corta goblin (mano derecha) y escudo redondo (antebrazo izquierdo)
# --------------------------------------------------------------------------------------

grip = GRIP_POINT[-1]
d = GRIP_AXIS[-1]  # el mango cruza el puño; la hoja sale hacia delante y abajo
# Filos arriba y abajo (como se coge una espada), girada un poco para que se vea la cara
w = Vector((0, 0, 1)) * 0.8 + Vector((1, 0, 0)) * 0.6
w = (w - d * w.dot(d)).normalized()
thick_axis = d.cross(w).normalized()

# Hoja: recta por el lomo, filo curvo que se ensancha hacia la punta y punta recortada,
# con alguna mella en el filo
outline_pts = [(0.1, -0.1), (0.5, -0.12), (0.9, -0.135), (1.12, -0.11), (1.34, 0.0), (1.12, 0.1), (0.9, 0.11), (0.5, 0.1), (0.1, 0.09)]
chipped = []
for u, v in outline_pts:
    if abs(v) > 0.08 and 0.3 < u < 1.0:
        v -= math.copysign(random.choice((0.0, 0.0, 0.014)), v)
    chipped.append((u, v))
bm = bmesh.new()
verts = [bm.verts.new(grip + d * u + w * v) for u, v in chipped]
bm.faces.new(verts)
blade = rc.bm_object("Blade", bm)
blade = rc.thicken(blade, 0.045, subdiv=0)
# Afilar el filo: los vértices del lado del filo se acercan al plano central
for vtx in blade.data.vertices:
    rel = vtx.co - grip
    if abs(rel.dot(w)) > 0.06:
        center_offset = rel.dot(thick_axis)
        vtx.co -= thick_axis * center_offset * 0.75
SWORD.append(outline(rc.give(blade, BLADE)))
# Detalles de la hoja: acanaladura central (las dos caras) y filos claros
for face_side in (1, -1):
    fuller = [grip + d * u + thick_axis * face_side * 0.02 for u in (0.16, 0.45, 0.75, 0.95)]
    SWORD.append(rc.give(rc.tube("Fuller", fuller, 0.013, resolution=2), IRON_DARK))
for edge_side in (1, -1):
    edge = [(u, v) for u, v in chipped if v * edge_side > 0] + [(1.34, 0.0)]
    edge.sort()
    pts = [grip + d * u + w * (v - math.copysign(0.006, v)) for u, v in edge]
    SWORD.append(rc.give(rc.tube("Edge", pts, 0.007, resolution=2), BLADE_EDGE))
# Guarda curvada hacia la hoja, con los extremos ensanchados
gc = grip + d * 0.11
guard_pts = [gc + w * t * 0.21 + d * (0.045 * t * t) for t in (-1, -0.5, 0, 0.5, 1)]
guard = rc.tube("Guard", guard_pts, 0.03, radii=[1.45, 0.85, 1.1, 0.85, 1.45], resolution=3)
ricasso = rc.box("Ricasso", gc + d * 0.02, (0.075, 0.075, 0.075))
ricasso.matrix_world = Matrix.Translation(gc + d * 0.02) @ Matrix((w, thick_axis, d)).transposed().to_4x4() @ Matrix.Translation(-(gc + d * 0.02))
SWORD.append(outline(rc.give(rc.join("Hilt", [guard, ricasso]), IRON)))
# Empuñadura con tira de cuero en espiral y pomo facetado con pincho
handle = rc.cylinder("Handle", grip - d * 0.15, grip + d * 0.1, 0.034, seg=12)
SWORD.append(rc.give(handle, LEATHER_DARK))
helix = []
for k in range(40):
    t = k / 39
    a = t * 2 * math.pi * 5
    helix.append(grip + d * (-0.14 + 0.23 * t) + (w * math.cos(a) + thick_axis * math.sin(a)) * 0.04)
SWORD.append(rc.give(rc.tube("GripWrap", helix, 0.011, resolution=1), LEATHER))
pommel = rc.ellipsoid("Pommel", grip - d * 0.19, (0.055, 0.055, 0.055), seg=8, rings=4)
spike = rc.cone("PommelSpike", grip - d * 0.23, -d, 0.07, 0.026, seg=8)
SWORD.append(outline(rc.give(rc.join("PommelParts", [pommel, spike]), IRON)))

# Escudo redondo de tablas gastadas, algo abombado, con borde ancho de hierro abollado,
# remaches y un umbo (bola de hierro) en el centro
shield_grip, shield_g = GRIP_POINT[1], GRIP_AXIS[1]
shield_normal = Vector((1, -0.25, 0)).normalized()  # el puño lo sujeta por detrás; mira hacia fuera
shield_normal = (shield_normal - shield_g * shield_normal.dot(shield_g)).normalized()
shield_center = shield_grip + shield_normal * 0.13
s_up = Vector((0, 0, 1))
s_up = (s_up - shield_normal * s_up.dot(shield_normal)).normalized()
s_right = s_up.cross(shield_normal).normalized()
SHIELD_R, SHIELD_DOME, SHIELD_THICK = 0.46, 0.06, 0.05
SHIELD_BASIS = Matrix((s_right, s_up, shield_normal)).transposed().to_4x4()


def dome(u, v):
    return SHIELD_DOME * max(0.0, 1 - (u * u + v * v) / SHIELD_R**2)


def shield_at(u, v, lift=0.0):
    """Punto sobre la cara del escudo (lift = altura sobre la madera)."""
    return shield_center + s_right * u + s_up * v + shield_normal * (dome(u, v) + SHIELD_THICK + lift)


def oriented(name, bm, at):
    bmesh.ops.transform(bm, matrix=Matrix.Translation(at) @ SHIELD_BASIS, verts=bm.verts)
    return rc.smooth(rc.bm_object(name, bm))


# Tabla abombada
bm = bmesh.new()
rings, seg = 8, 40
center_v = bm.verts.new(shield_center + shield_normal * SHIELD_DOME)
grid = []
for r in range(1, rings + 1):
    rr = SHIELD_R * r / rings
    grid.append([bm.verts.new(shield_center + (s_right * math.cos(2 * math.pi * k / seg) + s_up * math.sin(2 * math.pi * k / seg)) * rr + shield_normal * dome(rr, 0)) for k in range(seg)])
for k in range(seg):
    bm.faces.new((center_v, grid[0][k], grid[0][(k + 1) % seg]))
for r in range(rings - 1):
    for k in range(seg):
        j = (k + 1) % seg
        bm.faces.new((grid[r][k], grid[r + 1][k], grid[r + 1][j], grid[r][j]))
board = rc.thicken(rc.bm_object("ShieldBoard", bm), SHIELD_THICK, subdiv=0)
board = rc.smooth(board)
SHIELD.append(outline(rc.give(board, WOOD)))

# Juntas de las tablas y arañazos
planks, scratches = [], []
for k in (-2, -1, 0, 1, 2):
    u = k * 0.16 + 0.08
    span = math.sqrt(max(0.0, (SHIELD_R - 0.06) ** 2 - u * u))
    if span > 0.05:
        planks.append(rc.tube("Plank", [shield_at(u, v, 0.002) for v in (-span, -span / 3, span / 3, span)], 0.008, resolution=1))
random.seed(11)
for _ in range(9):
    ang, rad = random.uniform(0, 2 * math.pi), random.uniform(0.12, 0.33)
    u0, v0 = rad * math.cos(ang), rad * math.sin(ang)
    du, dv = random.uniform(-0.12, 0.12), random.uniform(-0.12, 0.12)
    scratches.append(rc.tube("Scratch", [shield_at(u0, v0, 0.003), shield_at(u0 + du * 0.5, v0 + dv * 0.5 + 0.01, 0.003), shield_at(u0 + du, v0 + dv, 0.003)], 0.005, resolution=1))
SHIELD.append(rc.give(rc.join("ShieldPlanks", planks + scratches), LEATHER_DARK))

# Borde ancho de hierro, abollado
rim_pts = []
for k in range(49):
    a = 2 * math.pi * k / 48
    rr = SHIELD_R - 0.005 + (random.uniform(-0.012, 0.006) if 0 < k < 48 else 0)
    rim_pts.append(shield_at(rr * math.cos(a), rr * math.sin(a), -0.01))
rim = rc.tube("ShieldRim", rim_pts, 0.05, resolution=2)
SHIELD.append(outline(rc.give(rim, IRON)))
studs = []
for k in range(14):
    a = 2 * math.pi * k / 14
    studs.append(rc.ellipsoid("ShieldStud", shield_at((SHIELD_R - 0.085) * math.cos(a), (SHIELD_R - 0.085) * math.sin(a), 0.006), (0.02, 0.02, 0.02), seg=10, rings=5))
# Umbo: media bola de hierro con un aro y cuatro remaches
bm = rc.uv_sphere(28, 14, 1)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.02], context="VERTS")
bmesh.ops.scale(bm, vec=(0.13, 0.13, 0.09), verts=bm.verts)
boss = oriented("ShieldBoss", bm, shield_at(0, 0, -0.005))
boss_ring = rc.tube("BossRing", [shield_at(0.15 * math.cos(2 * math.pi * k / 24), 0.15 * math.sin(2 * math.pi * k / 24), 0.004) for k in range(25)], 0.022, resolution=2)
for k in range(4):
    a = math.pi / 4 + k * math.pi / 2
    studs.append(rc.ellipsoid("BossStud", shield_at(0.19 * math.cos(a), 0.19 * math.sin(a), 0.006), (0.022, 0.022, 0.022), seg=10, rings=5))
SHIELD.append(outline(rc.give(rc.join("ShieldBossParts", [boss, boss_ring]), IRON)))
SHIELD.append(rc.give(rc.join("ShieldMetal", studs), IRON_DARK))
# Asa de cuero que pasa por dentro del puño, sujeta al escudo con dos soportes de hierro
SHIELD.append(rc.give(rc.cylinder("ShieldGrip", shield_grip - shield_g * 0.1, shield_grip + shield_g * 0.1, 0.03, seg=10), LEATHER_DARK))
brackets = [
    rc.cylinder("ShieldBracket", shield_grip + shield_g * t, shield_grip + shield_g * t + shield_normal * 0.125, 0.022, seg=8)
    for t in (-0.095, 0.095)
]
SHIELD.append(rc.give(rc.join("ShieldBrackets", brackets), IRON_DARK))

for mold in [body, torso_mold, garment_mold] + list(arm_mold.values()) + list(leg_mold.values()):
    rc.remove(mold)

# --------------------------------------------------------------------------------------
# Puntos de giro (R15) y exportación
# --------------------------------------------------------------------------------------

ROOT_CENTER = Vector((0, 0.02, 1.72))
JOINTS = [
    ("Root", "HumanoidRootPart", "LowerTorso", sk.pos("pelvis")),
    ("Waist", "LowerTorso", "UpperTorso", sk.pos("waist")),
    ("Neck", "UpperTorso", "Head", sk.pos("neck")),
]
for s, prefix in (("L", "Left"), ("R", "Right")):
    JOINTS += [
        (prefix + "Shoulder", "UpperTorso", prefix + "UpperArm", sk.pos("sh" + s)),
        (prefix + "Elbow", prefix + "UpperArm", prefix + "LowerArm", sk.pos("el" + s)),
        (prefix + "Wrist", prefix + "LowerArm", prefix + "Hand", sk.pos("wr" + s)),
        (prefix + "Hip", "LowerTorso", prefix + "UpperLeg", sk.pos("hip" + s)),
        (prefix + "Knee", prefix + "UpperLeg", prefix + "LowerLeg", sk.pos("kn" + s)),
        (prefix + "Ankle", prefix + "LowerLeg", prefix + "Foot", sk.pos("an" + s)),
    ]

if DESIGN_ONLY:
    for ob in EYELIDS:  # en el diseño, los ojos abiertos
        ob.hide_render = True
    rc.preview_scene()
    rc.render(os.path.join(PREVIEW, "design_three_quarter.png"), (-7.5, -9.5, 4.0), (0, -0.2, 2.15), 4.9)
    rc.render(os.path.join(PREVIEW, "design_head.png"), (-3.2, -8, 3.9), C, 1.6)
    rc.render(os.path.join(PREVIEW, "design_front.png"), (0, -12, 2.15), (0, 0, 2.15), 4.9)
    rc.render(os.path.join(PREVIEW, "design_side.png"), (12, 0, 2.15), (0, -0.2, 2.15), 4.9)
    print("[warrior] diseño listo")
    raise SystemExit(0)

if True:
    # Sin parpadeo: fuera los párpados cerrados (al importar en Roblox Studio se ven todas
    # las piezas y el goblin salía con los ojos cerrados)
    for ob in EYELIDS:
        rc.remove(ob)
    EYELIDS = []
EXTRAS = {
    "Eyelids": {"objects": EYELIDS, "attach": "Head", "hidden": True},
    "Sword": {"objects": SWORD, "attach": "RightHand", "hidden": False},
    "Shield": {"objects": SHIELD, "attach": "LeftHand", "hidden": False},
}
del EXTRAS["Eyelids"]
final = rc.export_game_model(
    "GoblinWarrior",
    PART,
    HULLED,
    JOINTS,
    ROOT_CENTER,
    OUT,
    REPO,
    default_budget=260,
    budgets={k: (int(v * ROBLOX_BUDGET) if ROBLOX and v >= 600 else v) for k, v in {
        **{f"Skirt{a}": 150 for a in (0, -38, 38, -80, 80, -130, 130, 180)},
        # Cuerpo continuo cortado en piezas (más triángulos en manos y torso)
        "LowerTorsoSkin": 900,
        "UpperTorsoSkin": 1600,
        **{f"{p}{piece}Skin": n for p in ("Left", "Right") for piece, n in (("UpperArm", 700), ("LowerArm", 600), ("Hand", 1200), ("UpperLeg", 500), ("LowerLeg", 500), ("Foot", 500))},
        "Head": 3200,
        "LowerTorso": 700,
        "UpperTorso": 900,
        "Tunic": 500,
        "Vest": 1600,
        "Belt": 300,
        "LeftHand": 500,
        "RightHand": 500,
        "LeftFoot": 500,
        "RightFoot": 500,
        "Blade": 500,
        "Hair": 3400,
        "VestTrimTop": 600,
        "VestTrimBottom": 400,
        "ShieldBossParts": 400,
        "Headscarf": 800,
        "ScarfHem": 400,
        "ScarfKnot": 300,
        "GripWrap": 400,
        "Guard": 300,
        "ShieldBoard": 300,
        "ShieldRim": 400,
        "Neckerchief": 900,
        "Straps": 800,
        "NeckerchiefDrape": 500,
        **{f"{p}Pauldron{k}": n for p in ("Left", "Right") for k, n in ((0, 400), (1, 360), (2, 300))},
        "EyeL": 500,
        "EyeR": 500,
    }.items()},
    uv_boost={"EyeL": 3.0, "EyeR": 3.0, "Head": 1.5, "Lids": 1.5, "BlinkLids": 1.5},
    extras=EXTRAS,
    hull_offsets=clean_hull_offsets,
    export_subdir="roblox_export" if ROBLOX else "export",
    export_scale=(ROBLOX_HEIGHT / 3.556) if ROBLOX else 1.0,  # 3.556 = altura en la v5 (pies-coronilla)
    apply_transforms=ROBLOX,
)
if "Eyelids" in final:
    final["Eyelids"].hide_render = True
    final["Eyelids"].hide_set(True)  # también en la vista de Blender: si no, parece que tiene los ojos cerrados

if ROBLOX:
    # Fuera todo lo que no es el modelo (luces, suelo, cámaras, datos sin usar)
    for ob in list(bpy.data.objects):
        if ob.name not in final:
            bpy.data.objects.remove(ob)
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    heights = [(ob.matrix_world @ v.co).z for ob in final.values() for v in ob.data.vertices]
    print(f"[warrior] ROBLOX: alto {max(heights) - min(heights):.2f} studs, pies en z={min(heights):.3f}")
    export_dir = os.path.join(OUT, "roblox_export")
    for ob in bpy.data.objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = final["Head"]
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(export_dir, "GoblinWarrior.glb"),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
    )
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "goblin_warrior_roblox.blend"))
    print("[warrior] ROBLOX listo")
    raise SystemExit(0)

rc.preview_scene()
rc.render(os.path.join(PREVIEW, "three_quarter.png"), (-7.5, -9.5, 4.0), (0, -0.2, 2.15), 4.9)
rc.render(os.path.join(PREVIEW, "head.png"), (-3.2, -8, 3.9), C, 1.6)
rc.render(os.path.join(PREVIEW, "front.png"), (0, -12, 2.15), (0, 0, 2.15), 4.9)
rc.render(os.path.join(PREVIEW, "side.png"), (12, 0, 2.15), (0, -0.2, 2.15), 4.9)
rc.render(os.path.join(PREVIEW, "back.png"), (0, 12, 2.15), (0, 0, 2.15), 4.9)
# Vistas de comprobación (v3): cabeza y cuerpo entero desde todos los lados
V3 = os.path.join(PREVIEW, "v5")
os.makedirs(V3, exist_ok=True)
HEAD_VIEWS = {"front": (0, -1, 0), "three_quarter_left": (0.7, -0.7, 0.15), "three_quarter_right": (-0.7, -0.7, 0.15), "side_left": (1, 0, 0), "side_right": (-1, 0, 0), "back": (0, 1, 0.1), "top": (0.0, -0.05, 1)}
for view, direction in HEAD_VIEWS.items():
    d3 = Vector(direction).normalized()
    rc.render(os.path.join(V3, f"head_{view}.png"), C + d3 * 8, C, 2.3)
    body_target = Vector((0, 0, 2.0)) if view != "top" else Vector((0, 0, 2.0))
    rc.render(os.path.join(V3, f"full_{view}.png"), body_target + d3 * 12, body_target, 4.9)
# Primeros planos del torso desde todos los lados (sisas, costados, espalda)
for view, direction in (("front", (0, -1, 0)), ("three_quarter_left", (0.7, -0.7, 0.1)), ("three_quarter_right", (-0.7, -0.7, 0.1)), ("side_left", (1, 0, 0)), ("side_right", (-1, 0, 0)), ("back", (0, 1, 0.05))):
    d3 = Vector(direction).normalized()
    torso_t = Vector((0, -0.08, 2.35))
    rc.render(os.path.join(V3, f"torso_{view}.png"), torso_t + d3 * 8, torso_t, 1.6)
# Primeros planos de la cara y del pecho
for view, direction in (("front", (0, -1, 0)), ("three_quarter_left", (0.7, -0.7, 0.1)), ("three_quarter_right", (-0.7, -0.7, 0.1))):
    d3 = Vector(direction).normalized()
    rc.render(os.path.join(V3, f"face_{view}.png"), C + d3 * 8, C + Vector((0, 0, 0.05)), 1.15)
    chest = Vector((0, -0.2, 2.55))
    rc.render(os.path.join(V3, f"chest_{view}.png"), chest + d3 * 8, chest, 1.5)


def viewport_culling():
    # En la vista de Blender (modo sólido) también se ocultan las caras de atrás: así el
    # contorno se ve igual que en el juego
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                if space.type == "VIEW_3D":
                    space.shading.show_backface_culling = True


viewport_culling()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "goblin_warrior_v5.blend"))

# --------------------------------------------------------------------------------------
# Pose de combate (solo para las vistas previas: el modelo se exporta en pose neutra y en
# el juego la pose la da la animación de reposo en guardia, con estos mismos ángulos)
# --------------------------------------------------------------------------------------
COMBAT_POSE = {  # grados (X, Y, Z) en ejes de Blender; X negativo = hacia delante
    "Root": (0, 0, -22),
    "Waist": (10, 0, 12),
    "Neck": (-8, 0, 12),
    "LeftShoulder": (-30, 0, -55),
    "LeftElbow": (-70, 0, 0),
    "LeftWrist": (0, 0, 0),
    "RightShoulder": (-22, 20, -30),
    "RightElbow": (-62, 0, 0),
    "RightWrist": (-25, 0, -20),
    "LeftHip": (-22, -9, 0),
    "LeftKnee": (28, 0, 0),
    "LeftAnkle": (-6, 0, 0),
    "RightHip": (14, 10, 0),
    "RightKnee": (24, 0, 0),
    "RightAnkle": (-14, 0, 0),
}
JOINT_OF = {child: (name, parent, Vector(pos)) for name, parent, child, pos in JOINTS}


def safe_render(*args):
    try:
        rc.render(*args)
    except RuntimeError as err:
        print("[warrior] AVISO: no se pudo guardar la imagen (¿está abierta en otro programa?):", err)


def posed_matrix(part, cache={}):
    if part in cache:
        return cache[part]
    name, parent, pivot = JOINT_OF[part]
    rot = Euler([math.radians(a) for a in COMBAT_POSE.get(name, (0, 0, 0))]).to_matrix().to_4x4()
    local = Matrix.Translation(pivot) @ rot @ Matrix.Translation(-pivot)
    base = Matrix.Identity(4) if parent == "HumanoidRootPart" else posed_matrix(parent)
    cache[part] = base @ local
    return cache[part]


ATTACHED = {"Sword": "RightHand", "Shield": "LeftHand", "Eyelids": "Head"}
for part, ob in final.items():
    ob.matrix_world = posed_matrix(ATTACHED.get(part, part)) @ ob.matrix_world
bpy.context.view_layer.update()
lowest = min((ob.matrix_world @ v.co).z for key in ("LeftFoot", "RightFoot") for ob in [final[key]] for v in ob.data.vertices)
for ob in final.values():
    ob.matrix_world = Matrix.Translation((0, 0, -lowest)) @ ob.matrix_world
safe_render(os.path.join(PREVIEW, "pose_three_quarter.png"), (-7.5, -9.5, 3.6), (0, -0.2, 1.9), 4.9)
safe_render(os.path.join(PREVIEW, "pose_front.png"), (0, -12, 1.9), (0, 0, 1.9), 4.9)
safe_render(os.path.join(PREVIEW, "pose_side.png"), (12, 0, 1.9), (0, -0.2, 1.9), 4.9)
safe_render(os.path.join(PREVIEW, "pose_head.png"), (-3.2, -8, 3.6), (0, -0.4, 2.9), 1.9)
# Copia aparte con la pose, para verla en Blender (la del juego queda en pose neutra)
viewport_culling()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "goblin_warrior_v5_pose.blend"))
print("[warrior] listo")
