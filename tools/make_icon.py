"""Draws the project icon (icon.png, 512 x 512): Table Mountain at dusk over a row of Cape Flats houses. Art as code: edit and rerun.
Run:  python3 tools/make_icon.py   (needs Pillow)"""
import os
import random

from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 4                    # draw at 4x and shrink for smooth edges
W = H = 512 * S
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
img = Image.new("RGB", (W, H))
px = ImageDraw.Draw(img)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


# Sky: deep blue at the top, through violet and pink, to a hot orange at the horizon.
stops = [(0.0, (22, 30, 70)), (0.35, (110, 76, 140)), (0.6, (236, 120, 112)), (1.0, (252, 190, 96))]
horizon = int(H * 0.68)
for y in range(H):
    t = min(y / horizon, 1.0)
    for i in range(len(stops) - 1):
        if stops[i][0] <= t <= stops[i + 1][0]:
            u = (t - stops[i][0]) / (stops[i + 1][0] - stops[i][0])
            px.line([(0, y), (W, y)], fill=lerp(stops[i][1], stops[i + 1][1], u))
            break

# A low sun and a few stars.
random.seed(7)
for _ in range(40):
    x, y = random.randint(0, W), random.randint(0, int(H * 0.3))
    r = random.choice([2, 3, 4]) * S // 2
    px.ellipse([x - r, y - r, x + r, y + r], fill=(235, 235, 250))
sun = Image.new("RGB", (W, H), (0, 0, 0))
sd = ImageDraw.Draw(sun)
sd.ellipse([W * 0.62 - 150 * S, horizon - 130 * S, W * 0.62 + 150 * S, horizon + 170 * S], fill=(255, 190, 110))
sun = sun.filter(ImageFilter.GaussianBlur(40 * S))
img = Image.blend(img, Image.composite(sun, img, sun.convert("L")), 0.55)
px = ImageDraw.Draw(img)

# Table Mountain: a long flat top with a steep face, Devil's Peak on the left, Lion's Head and Signal Hill on the right.
top = int(H * 0.30)
base = horizon + int(H * 0.02)
mountain = [(0, base), (0, int(H * 0.50)), (W * 0.05, int(H * 0.46)), (W * 0.10, int(H * 0.40)), (W * 0.14, int(H * 0.37)), (W * 0.19, int(H * 0.35)),
            (W * 0.24, top + 8 * S), (W * 0.28, top), (W * 0.62, top - 2 * S), (W * 0.67, top + 6 * S), (W * 0.70, int(H * 0.40)),
            (W * 0.76, int(H * 0.45)), (W * 0.80, int(H * 0.41)), (W * 0.84, int(H * 0.40)), (W * 0.88, int(H * 0.45)), (W * 0.94, int(H * 0.52)),
            (W, int(H * 0.55)), (W, base)]
px.polygon(mountain, fill=(40, 33, 66))
px.line(mountain[3:19], fill=(250, 170, 110), width=3 * S)   # the last of the sun on the skyline
# Gullies: darker folds down the face, lit edge on the right of each ridge.
for gx in [0.36, 0.46, 0.57]:
    x = W * gx
    px.polygon([(x - 8 * S, top + 4 * S), (x + 12 * S, top + 4 * S), (x + 30 * S, base), (x - 20 * S, base)], fill=(33, 28, 58))
    px.polygon([(x + 12 * S, top + 4 * S), (x + 20 * S, top + 4 * S), (x + 40 * S, base), (x + 30 * S, base)], fill=(52, 44, 82))

# The tablecloth: cloud spilling over the edge.
cloud = Image.new("RGBA", (W, H), (0, 0, 0, 0))
cd = ImageDraw.Draw(cloud)
for cx, cy, r in [(0.50, 0.305, 26), (0.56, 0.305, 30), (0.62, 0.315, 26), (0.65, 0.35, 22), (0.58, 0.345, 22)]:
    cd.ellipse([W * cx - r * S, H * cy - r * S * 0.55, W * cx + r * S, H * cy + r * S * 0.55], fill=(255, 235, 235, 235))
cloud = cloud.filter(ImageFilter.GaussianBlur(5 * S))
img.paste(cloud, (0, 0), cloud)
px = ImageDraw.Draw(img)

# The suburb: a row of flat-roofed and hip-roofed houses in silhouette with lit windows, and a taxi-yellow street light.
ground = H * 0.80
px.rectangle([0, base, W, H], fill=(30, 26, 46))
x = -10 * S
random.seed(3)
while x < W:
    w = random.randint(46, 78) * S
    h = random.randint(34, 56) * S
    y0 = ground - h + random.randint(-6, 8) * S
    px.rectangle([x, y0, x + w, ground + 40 * S], fill=(24, 20, 38))
    if random.random() < 0.55:   # hip roof
        px.polygon([(x - 4 * S, y0), (x + w + 4 * S, y0), (x + w * 0.78, y0 - 16 * S), (x + w * 0.22, y0 - 16 * S)], fill=(20, 16, 32))
    else:
        px.rectangle([x - 3 * S, y0 - 4 * S, x + w + 3 * S, y0], fill=(20, 16, 32))
    for wx in (0.2, 0.62):
        if random.random() < 0.7:
            px.rectangle([x + w * wx, y0 + 12 * S, x + w * wx + 12 * S, y0 + 24 * S], fill=(255, 205, 110))
    x += w + random.randint(4, 12) * S
# A street light and a power pole.
lx = int(W * 0.84)
px.rectangle([lx, ground - 120 * S, lx + 4 * S, ground + 40 * S], fill=(16, 14, 26))
px.rectangle([lx - 26 * S, ground - 122 * S, lx + 4 * S, ground - 116 * S], fill=(16, 14, 26))
px.ellipse([lx - 34 * S, ground - 120 * S, lx - 20 * S, ground - 108 * S], fill=(255, 220, 130))

# Title.
img = img.resize((512, 512), Image.LANCZOS)
d = ImageDraw.Draw(img)
font = None
for path in ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf"]:
    if os.path.exists(path):
        font = ImageFont.truetype(path, 58)
        break
if font is None:
    font = ImageFont.load_default(size=58)
text = "GANGSTARS"
bb = d.textbbox((0, 0), text, font=font)
tx = (512 - (bb[2] - bb[0])) // 2
ty = 420
d.text((tx + 3, ty + 3), text, font=font, fill=(10, 8, 20))
d.text((tx, ty), text, font=font, fill=(255, 215, 94))
img.save(os.path.join(ROOT, "icon.png"))
print("icon.png", img.size)
