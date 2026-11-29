# Slime Ascension — prueba de concepto del equipo del Pícaro: BUFANDA (ropa por capas) y
# BRAZAL (pieza rígida). Todo original y generado por código.
#
# Uso (abre la plantilla oficial de Roblox, que trae las jaulas y el esqueleto R15):
#   blender -b art/equipment/templates/Clothing_Cage_Template.blend --python art/equipment/rogue_poc/build_poc.py -- [solo=scarf,bracer] [render]
#
# Técnicas (ver memoria "equipment-art-technique"):
#   · Geometría solo donde aporta volumen (capas de la bufanda, flecos rotos, hebillas,
#     placa, anilla). Pliegues, tramas, costuras, remaches y grabados = mapa de normales.
#   · Textura de color con canal ALFA = máscara de tinte (Roblox SurfaceAppearance en modo
#     TintMask): la tela (alfa 1) cambia de color con el tinte; cuero, metal y costuras
#     (alfa 0) no se tiñen. La tela es casi blanca con todas sus sombras pintadas, así el
#     tinte se multiplica sobre los pliegues y no queda plana.
#   · Rugosidad y metal en mapas aparte (PBR).
# Salida: art/exports/rogue_poc/ (FBX + PNG para subir) y art/equipment/rogue_poc/previews/.
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

REPO = r"C:\Users\falda\OneDrive\Documentos\RobloxProjects\tutorial"
sys.path.insert(0, os.path.join(REPO, "art", "loading_screen"))
import lsart  # noqa: E402

EXPORT = os.path.join(REPO, "art", "exports", "rogue_poc")
PREVIEW = os.path.join(REPO, "art", "equipment", "rogue_poc", "previews")
os.makedirs(EXPORT, exist_ok=True)
os.makedirs(PREVIEW, exist_ok=True)

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
ONLY = set()
RENDER = "render" in argv
for a in argv:
    if a.startswith("solo="):
        ONLY = set(a[5:].split(","))


def want(name):
    return not ONLY or name in ONLY


TEX = 1024  # resolución de las texturas


# ======================================================================================
# Pintura de texturas (numpy, imagen con la fila 0 arriba = v 1)
# ======================================================================================
class Atlas:
    """Mapas de una pieza: altura, color, máscara de tinte, rugosidad y metal."""

    def __init__(self, size=TEX):
        self.n = size
        self.height = np.zeros((size, size), np.float32)
        self.color = np.ones((size, size, 3), np.float32) * 0.5
        self.tint = np.zeros((size, size), np.float32)
        self.rough = np.full((size, size), 0.8, np.float32)
        self.metal = np.zeros((size, size), np.float32)
        self.ao_extra = np.ones((size, size), np.float32)

    def region(self, u0, v0, u1, v1):
        """Zona del atlas en coordenadas UV. Devuelve (filas, columnas, u, v locales 0..1)."""
        n = self.n
        c0, c1 = int(round(u0 * n)), int(round(u1 * n))
        r0, r1 = int(round((1 - v1) * n)), int(round((1 - v0) * n))
        rows = slice(r0, r1)
        cols = slice(c0, c1)
        h, w = r1 - r0, c1 - c0
        y, x = np.mgrid[0:h, 0:w].astype(np.float32)
        u = (x + 0.5) / w
        v = 1 - (y + 0.5) / h  # v local hacia arriba
        return rows, cols, u, v

    def save(self, name, normal_strength=6.0):
        n = self.n
        h = self.height
        gy, gx = np.gradient(h)
        # normales en espacio tangente (OpenGL, +Y arriba): u = columnas, v = hacia arriba
        nx = -gx * normal_strength * n / 256
        ny = gy * normal_strength * n / 256
        nz = np.ones_like(h)
        length = np.sqrt(nx * nx + ny * ny + nz * nz)
        normal = np.stack([nx / length, ny / length, nz / length], axis=2) * 0.5 + 0.5
        # oclusión a partir de la altura (los huecos se oscurecen un poco)
        blur = lsart.blur(h, 6)
        cavity = np.clip(1 - (blur - h) * 3.0, 0.55, 1.0)
        shade = cavity * self.ao_extra
        col = np.clip(self.color * shade[..., None], 0, 1)
        rgba = np.concatenate([col, self.tint[..., None]], axis=2)
        out = {}
        for suffix, arr in (
            ("Color", rgba),
            ("Normal", np.concatenate([normal, np.ones((n, n, 1), np.float32)], axis=2)),
            ("Roughness", np.repeat(np.clip(self.rough, 0, 1)[..., None], 3, axis=2)),
            ("Metalness", np.repeat(np.clip(self.metal, 0, 1)[..., None], 3, axis=2)),
        ):
            if arr.shape[2] == 3:
                arr = np.concatenate([arr, np.ones((n, n, 1), np.float32)], axis=2)
            path = os.path.join(EXPORT, f"{name}_{suffix}.png")
            lsart.save(arr, path)
            out[suffix] = path
        print("TEXTURES", name, list(out))
        return out


def noise(h, w, cell, seed, octaves=4):
    rng = np.random.default_rng(seed)
    total = np.zeros((h, w), np.float32)
    amp, norm = 1.0, 0.0
    for i in range(octaves):
        c = max(1, int(cell / 2**i))
        gh, gw = h // c + 2, w // c + 2
        g = rng.random((gh, gw)).astype(np.float32)
        ys = np.arange(h) / c
        xs = np.arange(w) / c
        y0 = ys.astype(int)
        x0 = xs.astype(int)
        fy = (ys - y0)[:, None]
        fx = (xs - x0)[None, :]
        fy = fy * fy * (3 - 2 * fy)
        fx = fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0]
        b = g[y0][:, x0 + 1]
        cc = g[y0 + 1][:, x0]
        d = g[y0 + 1][:, x0 + 1]
        total += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (cc * (1 - fx) + d * fx) * fy)
        norm += amp
        amp *= 0.5
    return total / norm


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def band(x, a, b, soft):
    return smoothstep(a - soft, a + soft, x) * (1 - smoothstep(b - soft, b + soft, x))


def cloth_weave(u, v, su, sv):
    """Trama de tela fina (altura pequeña)."""
    return 0.5 + 0.5 * np.sin(u * su * 2 * np.pi) * np.sin(v * sv * 2 * np.pi)


def stitches(along, across, spacing, line, width, length=0.55):
    """Puntadas: guiones a lo largo de una línea (along = coord. a lo largo, across = distancia)."""
    dash = (np.mod(along / spacing, 1.0) < length).astype(np.float32)
    return dash * smoothstep(width, width * 0.4, np.abs(across - line))


# ======================================================================================
# Ayudas de malla
# ======================================================================================
def new_object(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def add_quad_grid(bm, uv_layer, points, uvs, closed_u=False):
    """points[i][j] = Vector (i a lo largo, j alrededor). uvs igual con (u, v). Devuelve caras."""
    rows = len(points)
    cols = len(points[0])
    verts = [[bm.verts.new(p) for p in row] for row in points]
    faces = []
    jmax = cols if closed_u else cols - 1
    for i in range(rows - 1):
        for j in range(jmax):
            j2 = (j + 1) % cols
            f = bm.faces.new((verts[i][j], verts[i][j2], verts[i + 1][j2], verts[i + 1][j]))
            u_j = uvs[i][j][0]
            u_j2 = uvs[i][j2][0] if not (closed_u and j2 == 0) else uvs[i][j][0] + (uvs[i][1][0] - uvs[i][0][0])
            u_j2b = uvs[i + 1][j2][0] if not (closed_u and j2 == 0) else u_j2
            for loop, (uu, vv) in zip(
                f.loops,
                ((u_j, uvs[i][j][1]), (u_j2, uvs[i][j2][1]), (u_j2b, uvs[i + 1][j2][1]), (uvs[i + 1][j][0], uvs[i + 1][j][1])),
            ):
                loop[uv_layer].uv = (uu, vv)
            faces.append(f)
    return verts, faces


def solidify(ob, thickness, offset=-1.0):
    mod = ob.modifiers.new("Solid", "SOLIDIFY")
    mod.thickness = thickness
    mod.offset = offset
    mod.use_even_offset = True
    mod.use_rim = True
    mod.use_quality_normals = True
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    ob.select_set(False)


def recalc_normals(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def smooth_by_angle(ob, degrees):
    """Sombreado suave con aristas vivas por encima del ángulo (pliegues suaves, bordes nítidos)."""
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(degrees))
    ob.select_set(False)


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    return ob


def triangles(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def lerp_keys(keys, t):
    """keys = [(t, value), ...] interpolación suave."""
    for (t0, a), (t1, b) in zip(keys[:-1], keys[1:]):
        if t <= t1:
            s = (t - t0) / (t1 - t0) if t1 > t0 else 0
            s = s * s * (3 - 2 * s)
            return a + (b - a) * s
    return keys[-1][1]


def material(name, maps, dye=(1, 1, 1)):
    """Material de vista previa en Blender (igual que en Roblox: tinte multiplicado por alfa)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]

    def tex(path, non_color):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(path, check_existing=True)
        if non_color:
            node.image.colorspace_settings.name = "Non-Color"
        node.image.alpha_mode = "CHANNEL_PACKED"
        return node

    color = tex(maps["Color"], False)
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    nt.links.new(color.outputs["Alpha"], mix.inputs["Factor"])
    nt.links.new(color.outputs["Color"], mix.inputs[6])
    mix.inputs[7].default_value = (*dye, 1)
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    normal = tex(maps["Normal"], True)
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(normal.outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    rough = tex(maps["Roughness"], True)
    nt.links.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
    metal = tex(maps["Metalness"], True)
    nt.links.new(metal.outputs["Color"], bsdf.inputs["Metallic"])
    return mat, mix


# ======================================================================================
# BUFANDA DEL PÍCARO (ropa por capas, sobre el maniquí de la plantilla: Z arriba, frente -Y)
# ======================================================================================
SCARF_N = 44  # vértices alrededor del cuello
SCARF_T = [i / 15 for i in range(16)]

# Perfil del cuello alto (t = 0 abajo sobre los hombros, 1 arriba tapando la boca)
Z0, Z1 = 1.36, 1.97
RX = [(0, 0.52), (0.2, 0.5), (0.45, 0.47), (0.7, 0.4), (0.85, 0.38), (1.0, 0.36)]  # estrecha: en el cuerpo de bloques los hombros anchos son brazos
RYF = [(0, 0.47), (0.2, 0.45), (0.45, 0.42), (0.7, 0.51), (0.85, 0.56), (1.0, 0.6)]
RYB = [(0, 0.38), (0.2, 0.36), (0.45, 0.34), (0.7, 0.31), (0.85, 0.3), (1.0, 0.3)]
WRAPS = [0.36, 0.7]  # bordes entre las vueltas (en diagonal: la tela se enrolla en espiral)


def wrap_edge(k, theta):
    return WRAPS[k] + 0.16 * math.sin(theta + k * 2.4)


def top_height(theta):
    """Borde superior: alto delante (tapa la boca) y más bajo detrás."""
    c = -math.cos(theta) * 0.5 + 0.5  # 1 delante, 0 detrás
    return 1.84 + 0.2 * c**1.6


def scarf_point(t, theta):
    # theta = 0 detrás (costura escondida), pi delante (-Y)
    rx = lerp_keys(RX, t)
    ryf = lerp_keys(RYF, t)
    ryb = lerp_keys(RYB, t)
    # bultos irregulares de cada vuelta y borde superior enrollado
    bulge = 0.0
    edges = [0.0] + [wrap_edge(k, theta) for k in range(len(WRAPS))] + [1.0]
    for k, (a, b) in enumerate(zip(edges[:-1], edges[1:])):
        if a <= t <= b:
            s = (t - a) / max(1e-3, b - a)
            bulge = math.sin(math.pi * s) ** 0.8 * (1 + 0.35 * math.sin(3 * theta + k * 1.3))
    bulge += 0.7 * max(0.0, (t - 0.9) / 0.1)
    scale = 1 + 0.065 * bulge
    x = rx * scale * math.sin(theta)
    c = -math.cos(theta)  # delante = +1
    y = -(ryf if c > 0 else ryb) * scale * c
    z = Z0 + (top_height(theta) - Z0) * t
    if t < 0.15:  # cae sobre los hombros
        z -= (0.15 - t) / 0.15 * 0.04 * abs(math.sin(theta)) ** 1.5
    return Vector((x, y - 0.015, z))


def chest_front(z):
    return lerp_keys([(0.85, -0.41), (1.0, -0.40), (1.2, -0.35), (1.4, -0.31)], z)


def back_y(z):
    return lerp_keys([(0.7, 0.215), (0.8, 0.221), (1.0, 0.249), (1.2, 0.26), (1.45, 0.27)], z)


def build_scarf():
    pieces = []

    # --- Cuello alto (UV: u alrededor, v de 0.36 a 1) ---
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    pts, uvs = [], []
    for t in SCARF_T:
        row, urow = [], []
        for j in range(SCARF_N):
            theta = 2 * math.pi * j / SCARF_N
            row.append(scarf_point(t, theta))
            urow.append((j / SCARF_N, 0.36 + 0.64 * t))
        pts.append(row)
        uvs.append(urow)
    add_quad_grid(bm, uv, pts, uvs, closed_u=True)
    cowl = new_object("Cowl", bm)
    solidify(cowl, 0.05, -1.0)
    pieces.append(cowl)

    # --- Pico delantero (bandana) con flecos rotos (UV u 0..0.45, v 0..0.26) ---
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows, cols = 10, 9
    pts, uvs = [], []
    for i in range(rows):
        s = i / (rows - 1)  # 0 arriba, 1 en la punta
        z = 1.44 - 0.5 * s
        half = 0.3 * (1 - s) ** 0.85 + 0.015
        cx = -0.06 + 0.07 * s
        row, urow = [], []
        for j in range(cols):
            a = j / (cols - 1) * 2 - 1
            x = cx + a * half
            zz = z
            if i == rows - 1 or (abs(a) > 0.7 and i > rows * 0.55):
                zz -= 0.035 * ((j * 7 + i * 3) % 4) / 3  # rotos
            y = chest_front(zz) - 0.055 - 0.03 * (1 - abs(a)) * (1 - s) - 0.012 * math.sin(a * 3.1 + s * 4)
            row.append(Vector((x, y, zz)))
            urow.append((0.0 + 0.45 * (a * 0.5 + 0.5), 0.26 * (1 - s)))
        pts.append(row)
        uvs.append(urow)
    add_quad_grid(bm, uv, pts, uvs)
    front = new_object("FrontFlap", bm)
    solidify(front, 0.03, 1.0)
    pieces.append(front)

    # --- Cola trasera sobre el hombro derecho (UV u 0.45..0.9, v 0..0.26) ---
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows, cols = 11, 5
    pts, uvs = [], []
    for i in range(rows):
        s = i / (rows - 1)
        z = 1.42 - 0.66 * s
        half = 0.13 - 0.03 * s
        cx = 0.2 + 0.1 * s + 0.03 * math.sin(s * 5)
        row, urow = [], []
        for j in range(cols):
            a = j / (cols - 1) * 2 - 1
            zz = z
            if i == rows - 1:
                zz -= 0.05 * ((j * 5) % 3) / 2
            y = back_y(zz) + 0.06 + 0.025 * (1 - abs(a)) + 0.01 * math.sin(a * 2.5 + s * 6)
            row.append(Vector((cx + a * half, y, zz)))
            urow.append((0.45 + 0.45 * (a * 0.5 + 0.5), 0.26 * (1 - s)))
        pts.append(row)
        uvs.append(urow)
    add_quad_grid(bm, uv, pts, uvs)
    tail = new_object("BackTail", bm)
    solidify(tail, 0.03, -1.0)
    pieces.append(tail)

    # --- Broche de metal en rombo (geometría: brilla y tiene volumen) ---
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    theta_b = math.pi * 0.8
    surface = scarf_point(0.5, theta_b)
    outward = Vector((math.sin(theta_b), -(-math.cos(theta_b)), 0)).normalized()
    center = surface + outward * 0.03
    w, hgt, depth = 0.075, 0.11, 0.035
    side = Vector((outward.y, -outward.x, 0)).normalized()
    tips = [
        center + side * w,
        center + Vector((0, 0, hgt)),
        center - side * w,
        center - Vector((0, 0, hgt)),
    ]
    front_tip = center + outward * depth
    back_tip = center - outward * depth * 0.5
    vf = bm.verts.new(front_tip)
    vb = bm.verts.new(back_tip)
    vt = [bm.verts.new(p) for p in tips]
    for k in range(4):
        a, b = vt[k], vt[(k + 1) % 4]
        for apex, order in ((vf, (a, b)), (vb, (b, a))):
            f = bm.faces.new((apex, order[0], order[1]))
            for loop, (uu, vv) in zip(f.loops, ((0.955, 0.06), (0.93, 0.01), (0.98, 0.01))):
                loop[uv].uv = (uu, vv)
    brooch = new_object("Brooch", bm)
    pieces.append(brooch)

    scarf = join(pieces, "RogueScarf")
    recalc_normals(scarf)
    smooth_by_angle(scarf, 42)
    return scarf, center


def paint_scarf():
    at = Atlas()
    n = at.n

    # Cuello alto: dos vueltas en diagonal, ribete de cuero arriba
    rows, cols, u, v = at.region(0, 0.36, 1, 1)
    theta = u * 2 * np.pi
    t = v
    h = np.zeros_like(u)
    edges = [np.zeros_like(u)] + [WRAPS[k] + 0.16 * np.sin(theta + k * 2.4) for k in range(len(WRAPS))] + [np.ones_like(u)]
    seam_dist = np.full_like(u, 9.0)
    for k, (a, b) in enumerate(zip(edges[:-1], edges[1:])):
        inside = (t >= a) & (t <= b)
        s = np.clip((t - a) / np.maximum(b - a, 1e-3), 0, 1)
        h = np.where(inside, np.sin(np.pi * s) ** 0.7, h)
        if 0 < k:
            seam_dist = np.minimum(seam_dist, np.abs(t - a))
    # pliegues de tela fruncida: diagonales, irregulares, más marcados en el centro de cada vuelta
    warp = 2.2 * noise(*u.shape, 96, 3)
    folds = np.sin((u * 11 + t * 2.4) * 2 * np.pi + warp) * 0.5 + 0.5
    folds2 = np.sin((u * 19 - t * 4) * 2 * np.pi + 1.6 * noise(*u.shape, 64, 7)) * 0.5 + 0.5
    folds = folds**1.6
    h = h + 0.38 * folds * h + 0.14 * folds2 * h
    h += 0.025 * cloth_weave(u, t, 150, 80)
    # ribete de cuero en el borde de arriba (no se tiñe)
    binding = smoothstep(0.935, 0.95, t)
    h = h * (1 - binding) + binding * (1.15 + 0.08 * noise(*u.shape, 6, 11))
    bind_st = stitches(u * 80, t, 0.1, 0.925, 0.0035)
    # dobladillo con puntadas a lo largo de cada borde de vuelta
    hem = np.zeros_like(u)
    for k in range(len(WRAPS)):
        edge = WRAPS[k] + 0.16 * np.sin(theta + k * 2.4)
        hem = np.maximum(hem, stitches(u * 50, t, 0.12, edge - 0.03, 0.004))
    h -= 0.06 * hem + 0.06 * bind_st
    at.height[rows, cols] = h * 0.9

    tone = 0.94 - 0.05 * noise(*u.shape, 40, 5)
    crease = smoothstep(0.045, 0.0, seam_dist)  # sombra honda donde una vuelta pisa la otra
    shade = (0.58 + 0.42 * np.clip(h, 0, 1) ** 0.75) * (1 - 0.5 * crease)
    cloth = np.repeat((tone * shade)[..., None], 3, axis=2)
    leather = np.array([0.2, 0.125, 0.08])[None, None] * (0.8 + 0.3 * noise(*u.shape, 3, 13))[..., None]
    thread = np.array([0.18, 0.13, 0.09], np.float32)
    col = cloth * (1 - binding[..., None]) + leather * binding[..., None]
    stitch_mask = np.maximum(hem, bind_st)
    col = col * (1 - stitch_mask[..., None]) + thread * stitch_mask[..., None]
    at.color[rows, cols] = col
    at.tint[rows, cols] = np.clip(1 - binding - stitch_mask, 0, 1)
    at.rough[rows, cols] = 0.92 - 0.35 * binding
    at.metal[rows, cols] = 0
    # Interior / bordes del cuello (tela en sombra)
    rows, cols, u, v = at.region(0, 0.26, 1, 0.36)
    at.color[rows, cols] = 0.8
    at.tint[rows, cols] = 1
    at.height[rows, cols] = 0.04 * cloth_weave(u, v, 260, 20)

    # Pico delantero y cola: pliegues verticales, dobladillo y borde deshilachado
    for (u0, u1, seed) in ((0.0, 0.45, 21), (0.45, 0.9, 31)):
        rows, cols, u, v = at.region(u0, 0.0, u1, 0.26)
        folds = np.sin((u * 3.2 + 0.25 * v) * 2 * np.pi + 2 * noise(*u.shape, 64, seed)) * 0.5 + 0.5
        h = 0.7 * folds ** 1.5 + 0.05 * cloth_weave(u, v, 120, 160)
        fray = smoothstep(0.12, 0.0, v) * noise(*u.shape, 4, seed + 1)
        hem = np.maximum(stitches(v * 30, u, 0.12, 0.06, 0.006), stitches(v * 30, u, 0.12, 0.94, 0.006))
        h -= 0.1 * hem + 0.3 * fray
        at.height[rows, cols] = h
        tone = 0.92 - 0.05 * noise(*u.shape, 24, seed + 2)
        cloth = (0.6 + 0.4 * folds ** 0.8) * tone * (1 - 0.35 * smoothstep(0.15, 0.0, v))
        col = np.stack([cloth, cloth, cloth], axis=2)
        col = col * (1 - hem[..., None]) + np.array([0.22, 0.15, 0.1]) * hem[..., None]
        studs = np.zeros_like(u)
        if seed == 21:  # tachuelas de metal en el pico delantero (como en la referencia)
            for sv in (0.82, 0.64, 0.46):
                studs = np.maximum(studs, smoothstep(0.035, 0.0, np.abs(u - 0.5) * 0.45 / 0.26 + np.abs(v - sv) - 0.025))
            h = h + 0.8 * studs
            at.height[rows, cols] = h
            col = col * (1 - studs[..., None]) + np.array([0.74, 0.72, 0.68]) * studs[..., None]
        at.color[rows, cols] = col
        at.tint[rows, cols] = np.clip(1 - hem - studs, 0, 1)
        at.rough[rows, cols] = 0.9 - 0.55 * studs
        at.metal[rows, cols] = studs

    # Muestras de metal (anilla) y cuero
    rows, cols, u, v = at.region(0.92, 0.0, 1.0, 0.09)
    at.color[rows, cols] = np.array([0.52, 0.5, 0.47])
    at.metal[rows, cols] = 1
    at.rough[rows, cols] = 0.32
    at.tint[rows, cols] = 0
    at.height[rows, cols] = 0.1 * noise(*u.shape, 4, 41)
    return at.save("RogueScarf", normal_strength=5.0)


def fit_outer_cage(outer, scarf, margin=0.025):
    """La jaula exterior debe cubrir la bufanda: se empujan sus vértices hacia fuera (sin
    borrar ni añadir ninguno: Roblox empareja las jaulas por índice y UV)."""
    deps = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    bm.from_mesh(scarf.data)
    bm.transform(scarf.matrix_world)
    tree = BVHTree.FromBMesh(bm)
    me = outer.data
    mw = outer.matrix_world
    mwi = mw.inverted()
    moved = 0
    for vert in me.vertices:
        world = mw @ vert.co
        normal = (mw.to_3x3() @ vert.normal).normalized()
        # rayo hacia fuera desde un poco dentro del cuerpo
        start = world - normal * 0.3
        hit = tree.ray_cast(start, normal, 1.2)
        best = None
        while hit[0] is not None:
            best = hit[0]
            hit = tree.ray_cast(hit[0] + normal * 0.002, normal, 1.2)
        if best is not None:
            depth = (best - world).dot(normal)
            if depth > -margin:
                target = best + normal * margin
                vert.co = mwi @ target
                moved += 1
    bm.free()
    del deps
    print("OUTER CAGE vertices movidos:", moved, "de", len(me.vertices))
    return moved


def skin_to(ob, armature, bone):
    ob.parent = armature
    ob.matrix_parent_inverse = armature.matrix_world.inverted()
    group = ob.vertex_groups.new(name=bone)
    group.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = armature


def export_fbx(path, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        apply_scale_options="FBX_SCALE_UNITS",
        path_mode="COPY",
        embed_textures=True,
        add_leaf_bones=False,
        object_types={"ARMATURE", "MESH", "EMPTY"},
        mesh_smooth_type="OFF",
        use_mesh_modifiers=False,
    )
    print("EXPORTED", path)


# ======================================================================================
# BRAZAL DEL PÍCARO (pieza rígida pegada al antebrazo: eje del brazo = Z, fuera = +X)
# Medidas del antebrazo R15 de bloques (complexión Normal): 1.001 x 1.1175 x 1.002
# ======================================================================================
ARM_HALF = 0.501
ARM_LEN = 1.1175


def rounded_rect(s, hx, hy, r):
    """Punto del contorno de un rectángulo redondeado (s de 0 a 1, empieza fuera = +X)."""
    sx, sy = hx - r, hy - r
    straight = [2 * sy, 2 * sx, 2 * sy, 2 * sx]
    arc = math.pi / 2 * r
    total = sum(straight) + 4 * arc
    d = s * total
    corners = [((sx, -sy), (0, 1)), ((sx, sy), (-1, 0)), ((-sx, sy), (0, -1)), ((-sx, -sy), (1, 0))]
    start_angles = [0, math.pi / 2, math.pi, 1.5 * math.pi]
    for k in range(4):
        (cx, cy), (dx, dy) = corners[k]
        if d <= straight[k]:
            px, py = cx + r * math.cos(start_angles[k]), cy + r * math.sin(start_angles[k])
            return px + dx * d, py + dy * d
        d -= straight[k]
        if d <= arc:
            a = start_angles[k] + d / r
            ncx, ncy = corners[k][0][0] + dx * straight[k], corners[k][0][1] + dy * straight[k]
            return ncx + r * math.cos(a), ncy + r * math.sin(a)
        d -= arc
    return hx, -sy


def tube(name, zs, halves, uv_rect, n=40, radius=0.21, thickness=0.045, wobble=None):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    u0, v0, u1, v1 = uv_rect
    pts, uvs = [], []
    for i, (z, half) in enumerate(zip(zs, halves)):
        row, urow = [], []
        for j in range(n):
            s = j / n
            x, y = rounded_rect(s, half, half, radius)
            if wobble:
                k = wobble(i, j)
                x *= k
                y *= k
            row.append(Vector((x, y, z)))
            urow.append((u0 + (u1 - u0) * s, v0 + (v1 - v0) * i / (len(zs) - 1)))
        pts.append(row)
        uvs.append(urow)
    add_quad_grid(bm, uv, pts, uvs, closed_u=True)
    ob = new_object(name, bm)
    solidify(ob, thickness, 1.0)
    return ob


def box(name, center, size, uv_rect):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    res = bmesh.ops.create_cube(bm, size=1.0)
    for vert in res["verts"]:
        vert.co = Vector((vert.co.x * size[0], vert.co.y * size[1], vert.co.z * size[2])) + Vector(center)
    u0, v0, u1, v1 = uv_rect
    for face in bm.faces:
        for loop, (uu, vv) in zip(face.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop[uv].uv = (u0 + (u1 - u0) * uu, v0 + (v1 - v0) * vv)
    return new_object(name, bm)


def build_bracer():
    pieces = []
    z_bot = -ARM_LEN / 2  # muñeca
    # funda de cuero, un poco más ancha hacia el codo
    zs = [z_bot + 0.09, z_bot + 0.16, z_bot + 0.32, z_bot + 0.48, z_bot + 0.64, z_bot + 0.78, z_bot + 0.9, z_bot + 0.97]
    halves = [0.532, 0.535, 0.541, 0.549, 0.56, 0.574, 0.592, 0.605]
    pieces.append(tube("Sleeve", zs, halves, (0, 0.40, 1, 1.0), n=40, thickness=0.04))
    # venda de tela en la muñeca (se tiñe)
    zs = [z_bot + 0.0, z_bot + 0.05, z_bot + 0.1, z_bot + 0.13]
    halves = [0.522, 0.53, 0.534, 0.53]
    pieces.append(tube("Wrap", zs, halves, (0, 0.28, 1, 0.40), n=40, thickness=0.03))
    # dos correas con hebilla
    for k, (zc, rect) in enumerate(((z_bot + 0.3, (0, 0.20, 1, 0.26)), (z_bot + 0.72, (0, 0.12, 1, 0.18)))):
        half = lerp_keys([(z_bot + 0.09, 0.532), (z_bot + 0.97, 0.605)], zc) + 0.045
        pieces.append(tube(f"Strap{k}", [zc - 0.05, zc + 0.05], [half, half], rect, n=40, thickness=0.022))
        # hebilla de metal (marco de 4 barras) en el lado de fuera
        bx = half + 0.03
        for (cy, cz, sy, sz) in ((0, zc + 0.075, 0.2, 0.025), (0, zc - 0.075, 0.2, 0.025), (0.09, zc, 0.025, 0.17), (-0.09, zc, 0.025, 0.17)):
            pieces.append(box(f"Buckle{k}", (bx, cy, cz), (0.035, sy, sz), (0.4, 0.0, 0.5, 0.1)))
        # punta de la correa saliendo de la hebilla
        pieces.append(box(f"StrapTip{k}", (half + 0.012, -0.2, zc), (0.02, 0.16, 0.085), (0.52, 0.0, 0.62, 0.1)))
    # placa de metal curvada en el lado de fuera, entre las correas
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    pts, uvs = [], []
    for i in range(7):
        s = i / 6
        z = z_bot + 0.39 + 0.25 * s
        row, urow = [], []
        for j in range(7):
            a = j / 6 * 2 - 1
            bulge = 0.035 * (1 - a * a) * math.sin(math.pi * s) ** 0.5
            x = lerp_keys([(z_bot + 0.09, 0.532), (z_bot + 0.97, 0.605)], z) + 0.045 + bulge
            row.append(Vector((x, a * 0.33, z)))
            urow.append((0.35 * (a * 0.5 + 0.5), 0.1 * s))
        pts.append(row)
        uvs.append(urow)
    add_quad_grid(bm, uv, pts, uvs)
    plate = new_object("Plate", bm)
    solidify(plate, 0.025, -1.0)
    pieces.append(plate)
    bracer = join(pieces, "RogueBracer_R")
    recalc_normals(bracer)
    smooth_by_angle(bracer, 50)
    return bracer


def paint_bracer():
    at = Atlas()

    # Funda de cuero: grano, paneles con costuras, bordes gastados
    rows, cols, u, v = at.region(0, 0.40, 1, 1.0)
    grain = noise(*u.shape, 3, 3) * 0.5 + noise(*u.shape, 1, 4) * 0.2 + noise(*u.shape, 40, 6) * 0.3
    panel_lines = np.minimum(np.abs(u - 0.25), np.abs(u - 0.75))
    seam_groove = smoothstep(0.012, 0.0, panel_lines)
    edge_v = np.minimum(v, 1 - v)
    bevel = smoothstep(0.0, 0.05, edge_v)
    st = np.maximum(stitches(v * 18, u, 0.07, 0.235, 0.004), stitches(v * 18, u, 0.07, 0.265, 0.004))
    st = np.maximum(st, np.maximum(stitches(v * 18, u, 0.07, 0.735, 0.004), stitches(v * 18, u, 0.07, 0.765, 0.004)))
    st = np.maximum(st, np.maximum(stitches(u * 90, v, 0.1, 0.04, 0.008), stitches(u * 90, v, 0.1, 0.96, 0.008)))
    tooling = 0.5 + 0.5 * np.sin((u * 8 + v * 3) * 2 * np.pi)  # repujado sutil
    h = 0.6 * bevel + 0.05 * grain + 0.04 * tooling * bevel - 0.3 * seam_groove - 0.1 * st
    at.height[rows, cols] = h
    wear = smoothstep(0.08, 0.0, edge_v) * 0.4 + 0.25 * noise(*u.shape, 24, 9)
    base = np.array([0.3, 0.19, 0.12], np.float32)
    col = base[None, None] * (0.8 + 0.35 * grain)[..., None] + np.array([0.09, 0.065, 0.045]) * wear[..., None]
    col = col * (1 - seam_groove[..., None] * 0.4)
    col = col * (1 - st[..., None]) + np.array([0.62, 0.52, 0.38]) * st[..., None]
    at.color[rows, cols] = col
    at.tint[rows, cols] = 0
    at.rough[rows, cols] = 0.55 + 0.2 * grain - 0.15 * wear

    # Venda de tela (se tiñe): vueltas en diagonal
    rows, cols, u, v = at.region(0, 0.28, 1, 0.40)
    wraps = np.mod(v * 3 + u * 1.0, 1.0)
    h = np.sin(np.pi * wraps) ** 0.6 + 0.05 * cloth_weave(u, v, 220, 40)
    at.height[rows, cols] = 0.8 * h
    tone = (0.62 + 0.36 * np.sin(np.pi * wraps) ** 0.5) * (0.95 - 0.05 * noise(*u.shape, 16, 12))
    at.color[rows, cols] = np.stack([tone, tone, tone], axis=2)
    at.tint[rows, cols] = 1
    at.rough[rows, cols] = 0.92

    # Correas: cuero más claro, agujeros, costuras en los bordes
    for (v0, v1, seed) in ((0.20, 0.26, 51), (0.12, 0.18, 61)):
        rows, cols, u, v = at.region(0, v0, 1, v1)
        grain = noise(*u.shape, 2, seed) * 0.6 + noise(*u.shape, 30, seed + 1) * 0.4
        st = np.maximum(stitches(u * 120, v, 0.1, 0.16, 0.035), stitches(u * 120, v, 0.1, 0.84, 0.035))
        holes = smoothstep(0.018, 0.0, np.hypot(np.mod(u * 26, 1.0) - 0.5, (v - 0.5) * 0.6) - 0.12) * (u > 0.35) * (u < 0.65)
        h = 0.5 * smoothstep(0.0, 0.2, np.minimum(v, 1 - v)) + 0.1 * grain - 0.15 * st - 0.5 * holes
        at.height[rows, cols] = h
        col = np.array([0.44, 0.28, 0.16])[None, None] * (0.85 + 0.3 * grain)[..., None]
        col = col * (1 - st[..., None]) + np.array([0.7, 0.6, 0.45]) * st[..., None]
        col *= (1 - 0.8 * holes)[..., None]
        at.color[rows, cols] = col
        at.tint[rows, cols] = 0
        at.rough[rows, cols] = 0.5

    # Placa de metal: remaches, rombo grabado y bordes biselados
    rows, cols, u, v = at.region(0, 0, 0.35, 0.10)
    ex = np.minimum(u, 1 - u)
    ey = np.minimum(v, 1 - v)
    bevel = smoothstep(0.0, 0.08, np.minimum(ex, ey))
    rivet = np.zeros_like(u)
    for (ru, rv) in ((0.1, 0.18), (0.9, 0.18), (0.1, 0.82), (0.9, 0.82)):
        d = np.hypot((u - ru) * 3.3, v - rv)
        rivet = np.maximum(rivet, smoothstep(0.09, 0.0, d))
    diamond = np.abs(u - 0.5) * 3.3 / 1.0 + np.abs(v - 0.5)
    engrave = smoothstep(0.03, 0.0, np.abs(diamond - 0.32)) + smoothstep(0.03, 0.0, np.abs(diamond - 0.2))
    scratches = noise(*u.shape, 3, 77)
    h = 0.6 * bevel + 0.5 * rivet ** 0.5 - 0.25 * engrave + 0.03 * scratches
    at.height[rows, cols] = h
    steel = np.array([0.6, 0.6, 0.62])
    gold = np.array([0.85, 0.66, 0.32])
    col = steel[None, None] * (0.85 + 0.2 * scratches)[..., None]
    col = col * (1 - engrave[..., None]) + gold * engrave[..., None]
    col = col * (1 - rivet[..., None]) + np.array([0.75, 0.72, 0.68]) * rivet[..., None]
    at.color[rows, cols] = col
    at.metal[rows, cols] = 1
    at.rough[rows, cols] = 0.3 + 0.15 * scratches
    at.tint[rows, cols] = 0

    # Muestras: metal de hebilla, cuero de la punta de correa
    rows, cols, u, v = at.region(0.4, 0, 0.5, 0.1)
    at.color[rows, cols] = np.array([0.72, 0.7, 0.66])
    at.metal[rows, cols] = 1
    at.rough[rows, cols] = 0.3
    at.height[rows, cols] = 0.3 * smoothstep(0.0, 0.2, np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v)))
    rows, cols, u, v = at.region(0.52, 0, 0.62, 0.1)
    at.color[rows, cols] = np.array([0.36, 0.22, 0.13])
    at.rough[rows, cols] = 0.5
    return at.save("RogueBracer", normal_strength=6.0)


# ======================================================================================
# Vista previa (Eevee) con varios tintes
# ======================================================================================
def setup_render():
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    scene.render.resolution_x = 900
    scene.render.resolution_y = 900
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("W") if not scene.world else scene.world
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.07, 0.12, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    for name, loc, energy, color in (
        ("Key", (-3, -4, 5), 900, (1, 0.95, 0.9)),
        ("Rim", (3, 4, 4), 600, (0.6, 0.8, 1)),
        ("Fill", (4, -3, 1), 250, (0.9, 0.9, 1)),
    ):
        data = bpy.data.lights.new(name, "AREA")
        data.energy = energy
        data.size = 3
        data.color = color
        light = bpy.data.objects.new(name, data)
        light.location = loc
        scene.collection.objects.link(light)
        direction = Vector((0, 0, 1.2)) - Vector(loc)
        light.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 70
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def render_views(cam, target, distance, views, prefix, dye_nodes, dyes):
    for dye_name, dye in dyes:
        for node in dye_nodes:
            node.inputs[7].default_value = (*dye, 1)
        for view_name, angle, height in views:
            a = math.radians(angle)
            cam.location = Vector((math.sin(a) * distance, -math.cos(a) * distance, target.z + height))
            cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
            path = os.path.join(PREVIEW, f"{prefix}_{dye_name}_{view_name}.png")
            bpy.context.scene.render.filepath = path
            bpy.ops.render.render(write_still=True)
            print("RENDER", path)


# ======================================================================================
# Ejecutar
# ======================================================================================
armature = bpy.data.objects["Armature"]
inner = bpy.data.objects["YourClothingName_InnerCage"]
outer = bpy.data.objects["YourClothingName_OuterCage"]
stand_in = bpy.data.objects["std_cage_deformable"]
stand_in.hide_render = True
# La plantilla trae estos objetos en colecciones fuera de la escena activa: se enlazan
for ob in (armature, inner.parent, inner, outer):
    if ob.name not in bpy.context.view_layer.objects:
        bpy.context.scene.collection.objects.link(ob)
    ob.hide_set(False)
    ob.hide_viewport = False
    ob.hide_select = False

report = {}
scarf_maps = bracer_maps = None

if want("scarf"):
    scarf, clasp = build_scarf()
    scarf_maps = paint_scarf()
    report["scarf_tris"] = triangles(scarf)
    inner.name = "RogueScarf_InnerCage"
    outer.name = "RogueScarf_OuterCage"
    fit_outer_cage(outer, scarf)
    skin_to(scarf, armature, "UpperTorso")
    mat, _ = material("RogueScarf_Mat", scarf_maps)
    scarf.data.materials.append(mat)
    export_fbx(os.path.join(EXPORT, "RogueScarf.fbx"), [armature, scarf, inner.parent, inner, outer])

if want("bracer"):
    bracer = build_bracer()
    bracer_maps = paint_bracer()
    report["bracer_tris"] = triangles(bracer)
    mat, _ = material("RogueBracer_Mat", bracer_maps)
    bracer.data.materials.append(mat)
    # el izquierdo es el espejo del derecho (la placa siempre por fuera)
    left = bracer.copy()
    left.data = bracer.data.copy()
    left.name = "RogueBracer_L"
    left.data.name = "RogueBracer_L"
    bpy.context.scene.collection.objects.link(left)
    bm = bmesh.new()
    bm.from_mesh(left.data)
    for vert in bm.verts:
        vert.co.x = -vert.co.x
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(left.data)
    bm.free()
    export_fbx(os.path.join(EXPORT, "RogueBracer_R.fbx"), [bracer])
    export_fbx(os.path.join(EXPORT, "RogueBracer_L.fbx"), [left])

print("REPORT", report)

if RENDER:
    cam = setup_render()
    body_mat = bpy.data.materials.new("Body")
    body_mat.diffuse_color = (0.85, 0.7, 0.58, 1)
    body_mat.use_nodes = True
    body_mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.82, 0.62, 0.48, 1)
    dyes = [("Midnight", (0.11, 0.14, 0.26)), ("Crimson", (0.55, 0.08, 0.1)), ("Sand", (0.72, 0.6, 0.42))]
    if want("scarf"):
        body = inner.copy()
        body.data = inner.data.copy()
        body.parent = None
        body.matrix_world = inner.matrix_world
        bpy.context.scene.collection.objects.link(body)
        body.data.materials.clear()
        body.data.materials.append(body_mat)
        for ob in (inner, outer, armature):
            ob.hide_render = True
        scarf.modifiers["Armature"].show_render = False
        dye_nodes = [n for n in scarf.data.materials[0].node_tree.nodes if n.bl_idname == "ShaderNodeMix"]
        render_views(cam, Vector((0, 0, 1.45)), 4.2, [("front", 0, 0.25), ("side", 90, 0.25), ("back", 180, 0.25), ("three_quarter", 35, 0.4)], "scarf", dye_nodes, dyes)
        body.hide_render = True
        scarf.hide_render = True
    if want("bracer"):
        arm = bpy.data.objects.new("ArmBox", bpy.data.meshes.new("ArmBox"))
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for vert in bm.verts:
            vert.co = Vector((vert.co.x * 1.001, vert.co.y * 1.002, vert.co.z * ARM_LEN))
        bm.to_mesh(arm.data)
        bm.free()
        bevel = arm.modifiers.new("Bevel", "BEVEL")
        bevel.width = 0.1
        bevel.segments = 4
        arm.data.materials.append(body_mat)
        bpy.context.scene.collection.objects.link(arm)
        for ob in (left,):
            ob.hide_render = True
        offset = Vector((0, 0, 1.2))
        bracer.location = offset
        arm.location = offset
        dye_nodes = [n for n in bracer.data.materials[0].node_tree.nodes if n.bl_idname == "ShaderNodeMix"]
        render_views(cam, offset, 4.0, [("outer", 90, 0.3), ("front", 0, 0.3), ("inner", 270, 0.3), ("three_quarter", 45, 0.8)], "bracer", dye_nodes, dyes)
