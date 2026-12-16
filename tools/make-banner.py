"""Builds media/banner.tga (the settings window header) from media/banner.png.

The banner is a full painted scene, so its edges are feathered to clear: it melts into the
header instead of sitting there as a hard-edged picture. It is scaled into the top-left corner
of a 1024x512 texture; the size it uses is printed for Settings.lua.

Usage: python3 tools/make-banner.py  (needs Pillow and numpy)
"""
import numpy as np
from PIL import Image

FEATHER = 0.10  # share of the width (and height) that fades out at each edge

banner = Image.open("media/banner.png").convert("RGBA")
w, h = banner.size
out_w = 1024
out_h = round(h * out_w / w)
banner = banner.resize((out_w, out_h), Image.LANCZOS)


def ramp(n, share):
    """0..1 along n pixels: a smooth rise over the first and last share of them."""
    x = np.arange(n, dtype=np.float32) + 0.5
    edge = max(1.0, n * share)
    t = np.clip(np.minimum(x, n - x) / edge, 0, 1)
    return t * t * (3 - 2 * t)


a = np.asarray(banner, dtype=np.float32)
mask = np.outer(ramp(out_h, FEATHER * 1.5), ramp(out_w, FEATHER * 0.5))
a[..., 3] *= mask
canvas = Image.new("RGBA", (1024, 512), (0, 0, 0, 0))
canvas.paste(Image.fromarray(a.astype(np.uint8), "RGBA"), (0, 0))
canvas.save("media/banner.tga")
print("banner uses %dx%d of 1024x512" % (out_w, out_h))
