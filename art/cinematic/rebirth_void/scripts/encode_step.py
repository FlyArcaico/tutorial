"""Encode a sparse frame sequence (e.g. every 2nd frame of a 24 fps timeline) into an MP4 with captions.

python encode_step.py <frames_dir> <out.mp4> <timeline_fps> <step> [first_frame]
Frames are named fNNNN by their 24 fps timeline index; the video plays at timeline_fps/step, so timing is real.
"""

import glob
import os
import sys

import cv2

frames_dir, out_path = sys.argv[1], sys.argv[2]
tl_fps, step = int(sys.argv[3]), int(sys.argv[4])
first = int(sys.argv[5]) if len(sys.argv) > 5 else 0
if os.path.exists(out_path):
    raise SystemExit("refusing to overwrite " + out_path)
CHAPTERS = [(0, "1  Darkness"), (4, "2  The first light"), (10, "3  The souls arrive"), (20, "4  The birth"),
            (30, "5  The awakening"), (36, "6  Accumulation"), (42, "7  Full power"), (46, "8  Overload"),
            (48, "9  The gate"), (50, "10  Cracks of light"), (51.6, "11  The shatter"), (52.6, "12  The portal"),
            (54, "13  Your soul falls")]
files = [f for f in sorted(glob.glob(os.path.join(frames_dir, "f*.png")))
         if int(os.path.basename(f)[1:5]) >= first]
h, w = cv2.imread(files[0]).shape[:2]
video = cv2.VideoWriter(out_path, cv2.VideoWriter_fourcc(*"mp4v"), tl_fps / step, (w, h))
idx = [int(os.path.basename(f)[1:5]) for f in files]
cache = {}
k = 0
while first + k * step <= idx[-1]:
    want = first + k * step
    k += 1
    best = max(i for i, n in enumerate(idx) if n <= want)  # sparser parts hold the latest frame
    path = files[best]
    if path not in cache:
        cache.clear()
        cache[path] = cv2.imread(path)
    frame = cache[path].copy()
    t = want / tl_fps
    label = [c for c in CHAPTERS if c[0] <= t][-1][1]
    cv2.putText(frame, label, (8, h - 8), cv2.FONT_HERSHEY_SIMPLEX, 0.35, (200, 230, 225), 1, cv2.LINE_AA)
    video.write(frame)
video.release()
print("WROTE", out_path, k, "frames from", len(files), "renders")
