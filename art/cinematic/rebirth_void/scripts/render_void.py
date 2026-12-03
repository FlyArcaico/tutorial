# pyright: reportMissingImports=false
"""Background renders of the void concept (never saves the .blend, never overwrites a render).

blender -b void_concept_vNN.blend --python render_void.py -- <out_dir> <tag> <shots> [preview|final]
shots: comma list of Camera@awakening, e.g. Hero@0.1,Hero@1,Wide@0.6  (camera = suffix after "V1_Cam")
Runs at Below Normal priority on 8 threads so the editor stays responsive.
"""

import os
import sys
import time

import bpy

if sys.platform == "win32":
    import ctypes
    k32 = ctypes.windll.kernel32
    k32.GetCurrentProcess.restype = ctypes.c_void_p
    k32.SetPriorityClass.argtypes = (ctypes.c_void_p, ctypes.c_uint32)
    k32.SetPriorityClass(k32.GetCurrentProcess(), 0x00004000)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import void_lib  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:]
out_dir, tag, shots = argv[0], argv[1], argv[2].split(",")
mode = argv[3] if len(argv) > 3 else "preview"
samples, percent = {"preview": (48, 50), "final": (128, 100)}[mode]
os.makedirs(out_dir, exist_ok=True)
sc = bpy.data.scenes[void_lib.SCENE]
sc.cycles.samples = samples
sc.render.resolution_percentage = percent
sc.render.threads_mode = "FIXED"
sc.render.threads = 8
sc.cycles.device = "CPU"

for shot in shots:
    cam, level = shot.split("@")
    path = os.path.join(out_dir, "%s_%s_a%03d.png" % (tag, cam.lower(), round(float(level) * 100)))
    if os.path.exists(path):
        raise RuntimeError("refusing to overwrite " + path)
    void_lib.apply_stage(float(level))
    sc.camera = bpy.data.objects["V1_Cam" + cam]
    sc.render.filepath = path
    t = time.time()
    bpy.ops.render.render(write_still=True, scene=sc.name)
    print("RENDERED %s in %.0fs" % (path, time.time() - t), flush=True)
