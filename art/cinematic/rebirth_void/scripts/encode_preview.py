"""Assemble a rendered PNG sequence into an MP4 with small chapter captions (never overwrites).

python encode_preview.py <frames_dir> <out.mp4> [fps] [preview|ritual]
"""

import glob
import os
import sys

import cv2

frames_dir, out_path = sys.argv[1], sys.argv[2]
fps = int(sys.argv[3]) if len(sys.argv) > 3 else 24
if os.path.exists(out_path):
    raise SystemExit("refusing to overwrite " + out_path)
CHAPTERS = [(0, "1  Crystal awakening"), (5, "2  Orbital mechanism"), (10, "3  Spiritual energy"),
            (15, "4  Energy accumulation"), (20, "5  The vast darkness")]
if len(sys.argv) > 4 and sys.argv[4] == "ritual":
    CHAPTERS = [(0, "1  Absolute darkness"), (4, "2  The first light"), (10, "3  The souls arrive"),
                (20, "4  The birth"), (30, "5  The awakening"), (36, "6  Accumulation"), (42, "7  Full power"),
                (46, "8  Release")]
files = sorted(glob.glob(os.path.join(frames_dir, "f*.png")))
first = cv2.imread(files[0])
h, w = first.shape[:2]
video = cv2.VideoWriter(out_path, cv2.VideoWriter_fourcc(*"mp4v"), fps, (w, h))
for path in files:
    frame = cv2.imread(path)
    t = int(os.path.basename(path)[1:5]) / fps
    label = [c for c in CHAPTERS if c[0] <= t][-1][1]
    cv2.putText(frame, label, (14, h - 14), cv2.FONT_HERSHEY_SIMPLEX, 0.45, (200, 230, 225), 1, cv2.LINE_AA)
    video.write(frame)
video.release()
print("WROTE", out_path, len(files), "frames")
