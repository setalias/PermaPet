"""Builds media/button.tga (the minimap button: the gold paw in the teal arrow) from
tools/button-art.png, the same way ForeverKit's tools/make-icons.py makes the addon icons:
crop to the subject, downscale in linear light, light sharpening. 64x64, 32-bit.

Usage: python3 tools/make-button.py  (needs Pillow and numpy)
"""
import numpy as np
from PIL import Image, ImageFilter

OUT = 64
PAD = 0.03


def shrink(im, size):
    a = (np.asarray(im, np.float32) / 255) ** 2.2
    out = np.dstack([np.asarray(Image.fromarray(a[..., i], "F").resize((size, size), Image.BOX)) for i in range(3)])
    return Image.fromarray((np.clip(out, 0, 1) ** (1 / 2.2) * 255 + 0.5).astype(np.uint8), "RGB")


art = Image.open("tools/button-art.png").convert("RGB")
lum = np.asarray(art.convert("L").filter(ImageFilter.GaussianBlur(2)), np.float32)
ys, xs = np.where(lum > 26)
x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
w, h = art.size
side = min(max(x1 - x0, y1 - y0) / (1 - 2 * PAD), w, h)
cx = min(max((x0 + x1) / 2, side / 2), w - side / 2)
cy = min(max((y0 + y1) / 2, side / 2), h - side / 2)
art = art.crop(tuple(int(round(v)) for v in (cx - side / 2, cy - side / 2, cx + side / 2, cy + side / 2)))
mid = shrink(art.resize((OUT * 4, OUT * 4), Image.LANCZOS), OUT * 2)
mid = mid.filter(ImageFilter.UnsharpMask(radius=1.6, percent=55, threshold=0))
im = shrink(mid, OUT).filter(ImageFilter.UnsharpMask(radius=0.7, percent=60, threshold=0))
im.convert("RGBA").save("media/button.tga")
