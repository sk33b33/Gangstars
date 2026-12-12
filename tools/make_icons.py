"""Builds the game icons from the title art (assets/intro/03_gangstars.png): icon.png (project icon, 512),
assets/icons/android_main_192.png, android_adaptive_fg_432.png, android_adaptive_bg_432.png.
Run: python3 -I tools/make_icons.py   (needs Pillow)."""
from PIL import Image, ImageFilter
SRC = "assets/intro/03_gangstars.png"
im = Image.open(SRC).convert("RGB")
W, H = im.size
# The logo block (crown, mountain, GANGSTARS) is the icon's subject; the sunset around it fills the square.
logo = im.crop((285, 40, 1440, 430))
# Square background: a smooth sunset gradient in the art's colours (purple sky, orange horizon, dark foreground).
STOPS = [(0.0, (88, 40, 140)), (0.45, (255, 106, 61)), (0.72, (120, 40, 90)), (1.0, (24, 12, 38))]
bg_src = Image.new("RGB", (1024, 1024))
for y in range(1024):
    t = y / 1023
    for (t0, c0), (t1, c1) in zip(STOPS, STOPS[1:]):
        if t0 <= t <= t1:
            f = (t - t0) / (t1 - t0)
            bg_src.paste(tuple(round(c0[i] * (1 - f) + c1[i] * f) for i in range(3)), (0, y, 1024, y + 1))
            break

def compose(size, logo_width, y_centre=0.47):
    bg = bg_src.resize((size, size), Image.LANCZOS)
    lw = logo_width
    lh = round(logo.height * lw / logo.width)
    l = logo.resize((lw, lh), Image.LANCZOS)
    out = bg.copy()
    out.paste(l, ((size - lw) // 2, round(size * y_centre - lh / 2)))
    return out

compose(512, 500).save("icon.png")
compose(192, 186).save("assets/icons/android_main_192.png")
# Adaptive icon: the system masks the outer third, so the logo stays inside the middle 288 px of 432.
bg = bg_src.resize((432, 432), Image.LANCZOS)
bg.save("assets/icons/android_adaptive_bg_432.png")
lw = 284
lh = round(logo.height * lw / logo.width)
l = logo.resize((lw, lh), Image.LANCZOS).convert("RGBA")
# Cut the logo out of its sky: keep the near-black outline and the white lettering, drop the sky by a luminance/colour test would be fuzzy,
# so the foreground simply carries the rectangle's rounded logo block with soft edges.
mask = Image.new("L", l.size, 255).filter(ImageFilter.GaussianBlur(0))
fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
fg.paste(l, ((432 - lw) // 2, round(432 * 0.47 - lh / 2)), mask)
fg.save("assets/icons/android_adaptive_fg_432.png")
