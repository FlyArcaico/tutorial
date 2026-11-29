# Slime Ascension — utilidades para el arte 2D de la pantalla de carga (renders de Blender -> PNG).
#
# Imágenes como arrays numpy (alto, ancho, 4) en valores sRGB 0..1, de arriba a abajo,
# con alfa "recto" (sin premultiplicar), igual que los PNG.
import math
import os

import bpy
import numpy as np


# --------------------------------------------------------------------------------------
# Escena y render
# --------------------------------------------------------------------------------------


def setup_cycles(samples=192, width=1024, height=1024, transparent=True):
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for backend in ("OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = backend
            prefs.get_devices()
            if any(d.type == backend for d in prefs.devices):
                for d in prefs.devices:
                    d.use = d.type == backend
                s.cycles.device = "GPU"
                break
        except TypeError:
            pass
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.render.film_transparent = transparent
    try:
        s.cycles.film_transparent_glass = True
    except AttributeError:
        pass
    s.render.resolution_x = width
    s.render.resolution_y = height
    s.render.resolution_percentage = 100
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA"
    s.render.image_settings.color_depth = "8"
    s.view_settings.view_transform = "Standard"
    s.view_settings.look = "None"
    s.render.filter_size = 1.2


def world_hdri(name="studio.exr", strength=1.0, rotation=0.0):
    world = bpy.data.worlds.new("World")
    bpy.context.scene.world = world
    if world.node_tree is None:
        world.use_nodes = True
    nt = world.node_tree
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    env = nt.nodes.new("ShaderNodeTexEnvironment")
    path = os.path.join(bpy.utils.system_resource("DATAFILES"), "studiolights", "world", name)
    env.image = bpy.data.images.load(path)
    mapping = nt.nodes.new("ShaderNodeMapping")
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping.inputs["Rotation"].default_value = (0, 0, rotation)
    nt.links.new(coord.outputs["Generated"], mapping.inputs["Vector"])
    nt.links.new(mapping.outputs["Vector"], env.inputs["Vector"])
    nt.links.new(env.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = strength
    return world


def area_light(name, loc, target, energy, size, color=(1, 1, 1), size_y=None):
    from mathutils import Vector

    light = bpy.data.lights.new(name, "AREA")
    light.energy = energy
    light.color = color
    if size_y:
        light.shape = "RECTANGLE"
        light.size = size
        light.size_y = size_y
    else:
        light.size = size
    ob = bpy.data.objects.new(name, light)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    return ob


def render_to(path):
    s = bpy.context.scene
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


# --------------------------------------------------------------------------------------
# Imágenes
# --------------------------------------------------------------------------------------


def load(path):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    buf = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(buf)
    bpy.data.images.remove(img)
    return np.flipud(buf.reshape(h, w, 4)).copy()


def save(arr, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    h, w = arr.shape[:2]
    img = bpy.data.images.new("tmp_save", w, h, alpha=True)
    img.alpha_mode = "STRAIGHT"
    img.pixels.foreach_set(np.flipud(np.clip(arr, 0, 1)).astype(np.float32).ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    return path


def blank(h, w, color=(0, 0, 0), alpha=0.0):
    a = np.zeros((h, w, 4), dtype=np.float32)
    a[..., :3] = color
    a[..., 3] = alpha
    return a


def srgb(r, g, b):
    return (r / 255, g / 255, b / 255)


def over(dst, src, x=0, y=0, opacity=1.0):
    """Pega src encima de dst con la esquina superior izquierda en (x, y). Modifica dst."""
    H, W = dst.shape[:2]
    h, w = src.shape[:2]
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(W, x + w), min(H, y + h)
    if x1 <= x0 or y1 <= y0:
        return dst
    s = src[y0 - y : y1 - y, x0 - x : x1 - x]
    d = dst[y0:y1, x0:x1]
    sa = s[..., 3:4] * opacity
    da = d[..., 3:4]
    oa = sa + da * (1 - sa)
    rgb = (s[..., :3] * sa + d[..., :3] * da * (1 - sa)) / np.maximum(oa, 1e-6)
    d[..., :3] = np.where(oa > 0, rgb, d[..., :3])
    d[..., 3:4] = oa
    return dst


def add(dst, src, x=0, y=0, opacity=1.0):
    """Mezcla aditiva (luz) sobre un fondo opaco."""
    H, W = dst.shape[:2]
    h, w = src.shape[:2]
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(W, x + w), min(H, y + h)
    if x1 <= x0 or y1 <= y0:
        return dst
    s = src[y0 - y : y1 - y, x0 - x : x1 - x]
    dst[y0:y1, x0:x1, :3] = np.clip(dst[y0:y1, x0:x1, :3] + s[..., :3] * s[..., 3:4] * opacity, 0, 1)
    return dst


def solid_from_mask(mask, color):
    out = np.zeros(mask.shape + (4,), dtype=np.float32)
    out[..., :3] = color
    out[..., 3] = np.clip(mask, 0, 1)
    return out


def pad(arr, p):
    return np.pad(arr, ((p, p), (p, p), (0, 0)))


def dilate(mask, radius):
    """Máximo en un disco (contorno grueso con bordes suaves)."""
    r = int(math.ceil(radius))
    out = mask.copy()
    H, W = mask.shape
    padded = np.pad(mask, r)
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            d = math.hypot(dx, dy)
            if d > radius + 0.5:
                continue
            weight = min(1.0, radius + 0.5 - d)
            shifted = padded[r + dy : r + dy + H, r + dx : r + dx + W]
            np.maximum(out, shifted * weight, out=out)
    return out


def _box_1d(a, r, axis):
    if r < 1:
        return a
    c = np.cumsum(np.pad(a, [(r + 1, r) if i == axis else (0, 0) for i in range(a.ndim)], mode="edge"), axis=axis)
    n = a.shape[axis]
    hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
    lo = np.take(c, np.arange(0, n), axis=axis)
    return (hi - lo) / (2 * r + 1)


def blur(a, radius):
    """Desenfoque casi gaussiano (3 pasadas de caja) sobre un array 2D o 3D."""
    r = max(1, int(radius / 1.7))
    for _ in range(3):
        a = _box_1d(a, r, 0)
        a = _box_1d(a, r, 1)
    return a


def downsample(arr, f):
    """Reduce f veces promediando con alfa premultiplicado (bordes nítidos y limpios)."""
    h, w = arr.shape[:2]
    h2, w2 = h // f, w // f
    a = arr[: h2 * f, : w2 * f]
    pm = a[..., :3] * a[..., 3:4]
    pm = pm.reshape(h2, f, w2, f, 3).mean(axis=(1, 3))
    al = a[..., 3].reshape(h2, f, w2, f).mean(axis=(1, 3))
    out = np.zeros((h2, w2, 4), dtype=np.float32)
    out[..., :3] = pm / np.maximum(al[..., None], 1e-6)
    out[..., 3] = al
    return out


def resize(arr, w, h):
    """Escalado bilineal (premultiplicado)."""
    H, W = arr.shape[:2]
    ys = (np.arange(h) + 0.5) * H / h - 0.5
    xs = (np.arange(w) + 0.5) * W / w - 0.5
    y0 = np.clip(np.floor(ys).astype(int), 0, H - 1)
    x0 = np.clip(np.floor(xs).astype(int), 0, W - 1)
    y1 = np.clip(y0 + 1, 0, H - 1)
    x1 = np.clip(x0 + 1, 0, W - 1)
    fy = np.clip(ys - y0, 0, 1)[:, None, None]
    fx = np.clip(xs - x0, 0, 1)[None, :, None]
    pm = arr.copy()
    pm[..., :3] *= pm[..., 3:4]
    top = pm[y0][:, x0] * (1 - fx) + pm[y0][:, x1] * fx
    bot = pm[y1][:, x0] * (1 - fx) + pm[y1][:, x1] * fx
    out = top * (1 - fy) + bot * fy
    out[..., :3] /= np.maximum(out[..., 3:4], 1e-6)
    return out.astype(np.float32)


def crop_to_content(arr, margin=4, threshold=0.004):
    ys, xs = np.where(arr[..., 3] > threshold)
    y0, y1 = max(0, ys.min() - margin), min(arr.shape[0], ys.max() + margin + 1)
    x0, x1 = max(0, xs.min() - margin), min(arr.shape[1], xs.max() + margin + 1)
    return arr[y0:y1, x0:x1].copy()


def outline_and_glow(art, outline_px, outline_color, glow_px, glow_color, glow_strength=0.8):
    """Contorno grueso oscuro + resplandor exterior suave detrás del arte."""
    p = int(outline_px + glow_px * 2 + 4)
    art = pad(art, p)
    alpha = art[..., 3]
    outline = dilate(alpha, outline_px)
    glow = np.clip(blur(dilate(alpha, outline_px + glow_px * 0.25), glow_px) * glow_strength, 0, 1)
    result = solid_from_mask(glow, glow_color)
    over(result, solid_from_mask(outline, outline_color))
    over(result, art)
    return result
