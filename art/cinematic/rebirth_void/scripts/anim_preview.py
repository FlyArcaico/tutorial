# pyright: reportMissingImports=false
"""Animated preview of the void ritual (Phase 1 motion test). Renders a PNG sequence, never saves the .blend.

blender -b void_concept_v03.blend --python anim_preview.py -- <out_dir> [fps] [percent] [samples] [first] [last]

Everything is computed from the time t alone (the same approach the Roblox cinematic uses), so any frame
can be rendered on its own and the motion data can later be exported to Roblox unchanged.

Chapters (seconds):
  1  0-5    Awakening      close push-in; the core wakes from darkness
  2  5-10   Orbits         slow orbit; the three rings spin up at different speeds and tilts
  3  10-15  Energy         mid-wide; energy currents travel in from the darkness toward the crystal
  4  15-20  Accumulation   push-in; motes spiral inward, the crystal becomes brighter and more powerful
  5  20-25  Wide           the crystal alone in the vast darkness, everything working together
GPU (OptiX/CUDA) when available, otherwise CPU at Below Normal priority on 8 threads.
"""

import math
import os
import sys
import time

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import void_lib  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:]
out_dir = argv[0]
FPS = int(argv[1]) if len(argv) > 1 else 24
PERCENT = int(argv[2]) if len(argv) > 2 else 50
SAMPLES = int(argv[3]) if len(argv) > 3 else 24
DURATION = 25.0
N = int(DURATION * FPS)
FIRST = int(argv[4]) if len(argv) > 4 else 0
LAST = int(argv[5]) if len(argv) > 5 else N - 1
os.makedirs(out_dir, exist_ok=True)

if sys.platform == "win32":
    import ctypes
    k32 = ctypes.windll.kernel32
    k32.GetCurrentProcess.restype = ctypes.c_void_p
    k32.SetPriorityClass.argtypes = (ctypes.c_void_p, ctypes.c_uint32)
    k32.SetPriorityClass(k32.GetCurrentProcess(), 0x00004000)

D = bpy.data
sc = D.scenes[void_lib.SCENE]
sc.render.resolution_percentage = PERCENT
sc.cycles.samples = SAMPLES
sc.cycles.adaptive_threshold = 0.03
sc.cycles.use_denoising = True
sc.render.threads_mode = "FIXED"
sc.render.threads = 8
device = "CPU"
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        gpus = [d for d in prefs.devices if d.type == kind]
        if gpus:
            for d in prefs.devices:
                d.use = d.type == kind
            device = kind
            break
except Exception as exc:  # noqa: BLE001
    print("GPU setup failed:", exc)
sc.cycles.device = "GPU" if device != "CPU" else "CPU"
print("DEVICE", device, flush=True)

CENTER = Vector((0, 0, 0.55))
TAU = 2 * math.pi


def clamp01(x):
    return max(0.0, min(1.0, x))


def seg(t, a, b):
    return clamp01((t - a) / (b - a))


def smooth(x):
    x = clamp01(x)
    return x * x * (3 - 2 * x)


def lerp(a, b, x):
    return a + (b - a) * x


# ---------------------------------------------------------------- base transforms (captured once)
crystal_objs = [o for c in ("A4v2_CRYSTAL", "A4v3_FILIGREE") for o in D.collections[c].objects
                if o.parent is None]
rings = {n: D.objects[n] for n in ("A4v2_BandOuter", "A4v2_BandMiddle", "A4v2_BandInner")}
base = {o.name: o.matrix_world.copy() for o in crystal_objs + list(rings.values())}
motes = D.objects["V1_Motes"]
motes_base = motes.matrix_world.copy()

# Energy streams: one curve object per spline, so each can travel on its own (render-time only)
src = D.objects["V1_Wisps"]
streams = []
for i, sp in enumerate(src.data.splines):
    cu = src.data.copy()
    for j in range(len(cu.splines) - 1, -1, -1):
        if j != i:
            cu.splines.remove(cu.splines[j])
    cu.bevel_factor_mapping_start = "SPLINE"
    cu.bevel_factor_mapping_end = "SPLINE"
    o = D.objects.new("V1_Stream%d" % i, cu)
    D.collections["V1_VOID"].objects.link(o)
    o.visible_shadow = False
    streams.append(o)
src.hide_render = True
ORBIT_COUNT = 3  # the first 3 splines orbit; the rest drift in from the darkness

# Ring spin: (speed in turns/s at full power, precession tilt) - different speeds and directions
RING_SPIN = {"A4v2_BandOuter": (0.05, 1), "A4v2_BandMiddle": (-0.09, 1), "A4v2_BandInner": (0.16, -1)}


def awakening(t):
    a = 0.02 + 0.33 * smooth(seg(t, 0.8, 5.0))           # 1: the core wakes
    a += 0.12 * smooth(seg(t, 5.0, 10.0))                # 2
    a += 0.15 * smooth(seg(t, 10.0, 15.0))               # 3
    a += 0.38 * smooth(seg(t, 15.0, 19.5))               # 4: accumulation
    a += 0.04 * math.sin(t * 2.4) * smooth(seg(t, 3, 6))  # slow living pulse
    return clamp01(a)


def ring_power(t):
    return 0.15 + 0.5 * smooth(seg(t, 4.5, 9.0)) + 0.9 * smooth(seg(t, 15.0, 20.0))


def ring_angle(t, speed):
    # integral of speed * ring_power(t) dt (numerically, deterministic in t)
    steps = max(1, int(t * 20))
    dt = t / steps
    return sum(speed * ring_power((k + 0.5) * dt) for k in range(steps)) * dt * TAU


def look(cam, pos, target, lens):
    cam.location = pos
    cam.rotation_euler = (target - pos).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    cam.data.dof.focus_distance = (target - pos).length


def orbit_pos(az_deg, el_deg, dist, target=CENTER):
    az, el = math.radians(az_deg), math.radians(el_deg)
    return target + Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el))) * dist


def camera(t):
    cam = D.objects["V1_CamHero"]
    sc.camera = cam
    cam.data.dof.aperture_fstop = 4.0
    if t < 5:  # 1 close push-in on the core
        u = smooth(seg(t, 0, 5))
        look(cam, orbit_pos(lerp(14, 20, u), lerp(4, 2, u), lerp(3.6, 2.9, u)), CENTER + Vector((0, 0, -0.3)), 70)
        cam.data.dof.aperture_fstop = 2.8
    elif t < 10:  # 2 slow orbit around the mechanism
        u = smooth(seg(t, 5, 10))
        look(cam, orbit_pos(lerp(-35, 25, u), lerp(14, 6, u), 7.2), CENTER, 45)
    elif t < 15:  # 3 mid-wide, energy arriving
        u = smooth(seg(t, 10, 15))
        look(cam, orbit_pos(lerp(40, 55, u), lerp(-6, -2, u), lerp(14, 12.5, u)), CENTER, 35)
        cam.data.dof.aperture_fstop = 6.0
    elif t < 20:  # 4 push-in during the accumulation
        u = smooth(seg(t, 15, 20))
        look(cam, orbit_pos(lerp(-10, 8, u), lerp(8, 3, u), lerp(9.0, 6.6, u)), CENTER + Vector((0, 0, -0.05)), 50)
    else:  # 5 the vast darkness
        u = smooth(seg(t, 20, 25))
        look(cam, orbit_pos(lerp(18, 24, u), lerp(-9, -12, u), lerp(24, 30, u)), CENTER + Vector((0, 0, 1.0)), 32)
        cam.data.dof.aperture_fstop = 8.0


def apply(t):
    a = awakening(t)
    void_lib.apply_stage(a)
    # crystal: slow float and turn
    float_m = Matrix.Translation(Vector((0, 0, 0.07 * math.sin(t * 0.9))))
    yaw = Matrix.Translation(CENTER) @ Matrix.Rotation(t * 0.06, 4, "Z") @ Matrix.Translation(-CENTER)
    for o in crystal_objs:
        o.matrix_world = float_m @ yaw @ base[o.name]
    # rings: spin about their own axis + slow shared precession
    prec = Matrix.Translation(CENTER) @ Matrix.Rotation(t * 0.035, 4, "Z") @ Matrix.Translation(-CENTER)
    for name, ring in rings.items():
        speed, _ = RING_SPIN[name]
        ring.matrix_world = float_m @ prec @ base[name] @ Matrix.Rotation(ring_angle(t, speed), 4, "Z")
    # energy streams: glowing comets travelling along their paths toward the crystal
    flow = smooth(seg(t, 9.0, 12.0))
    for i, o in enumerate(streams):
        cu = o.data
        if i < ORBIT_COUNT:
            speed, length, phase = 0.11 + 0.03 * i, 0.35, i * 0.37
        else:
            speed, length, phase = 0.16 + 0.02 * (i % 3), 0.22, (i * 0.29) % 1.0
        head = (phase + speed * max(0.0, t - 9.0) * (1 + 1.2 * smooth(seg(t, 15, 20)))) % 1.15
        cu.bevel_factor_end = clamp01(head)
        cu.bevel_factor_start = clamp01(head - length * flow)
        o.hide_render = flow <= 0.01
    # spirit motes: drift, then spiral inward during the accumulation
    pull = smooth(seg(t, 13.0, 21.0))
    s = lerp(1.0, 0.55, pull)
    swirl = 0.02 * t + 0.6 * pull
    m = Matrix.Translation(CENTER) @ Matrix.Rotation(swirl, 4, "Z") @ Matrix.Scale(s, 4) @ Matrix.Translation(-CENTER)
    motes.matrix_world = m @ motes_base
    camera(t)


start = time.time()
for f in range(FIRST, LAST + 1):
    path = os.path.join(out_dir, "f%04d.png" % f)
    if os.path.exists(path):
        continue  # resumable
    apply(f / FPS)
    sc.render.filepath = path
    t0 = time.time()
    bpy.ops.render.render(write_still=True, scene=sc.name)
    print("FRAME %d %.1fs" % (f, time.time() - t0), flush=True)
print("DONE %d frames in %.0fs" % (LAST - FIRST + 1, time.time() - start), flush=True)
