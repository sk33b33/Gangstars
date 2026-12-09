#!/usr/bin/env python3
"""Makes a 16:9 version of a square or portrait picture for the opening splash, without scaling the picture itself.

The sharp original sits in the middle at its own size; the rest of the 1920x1080 frame continues the picture's own edge colours
outwards (edge pixels repeated, then blurred smooth) and the original's edge is feathered into it. Usage:
    python3 tools/make_intro_landscape.py <in> <out.jpg> [width height [zoom]]   (zoom 1.0 = the picture's own size)
"""
import sys
import numpy as np
from PIL import Image, ImageFilter

src, dst = sys.argv[1], sys.argv[2]
W, H = (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else (1920, 1080)
FEATHER = 56
ZOOM = float(sys.argv[5]) if len(sys.argv) > 5 else 1.0
im = Image.open(src).convert("RGB")
if ZOOM != 1.0:
    im = im.resize((round(im.width * ZOOM), round(im.height * ZOOM)), Image.LANCZOS)
# the backdrop: the picture's border ring repeated outwards to fill the frame, then blurred very smooth
x, y = (W - im.width) // 2, (H - im.height) // 2
pad = ((y, H - im.height - y), (x, W - im.width - x), (0, 0))
back = Image.fromarray(np.pad(np.asarray(im), pad, mode="edge")).filter(ImageFilter.GaussianBlur(110))
# the sharp original, at its own size, with feathered edges
mask = Image.new("L", im.size, 0)
inner = Image.new("L", (im.width - 2 * FEATHER, im.height - 2 * FEATHER), 255)
mask.paste(inner, (FEATHER, FEATHER))
mask = mask.filter(ImageFilter.GaussianBlur(FEATHER / 2.2))
back.paste(im, (x, y), mask)
back.save(dst, quality=95, subsampling=0)
print(dst, back.size)
