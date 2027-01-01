"""Old-print look for the touge map: warm grade with sepia shadows, soft bloom,
paper grain, faint noise, light chromatic aberration at the edges and a vignette.

Usage (repository root; needs Pillow and numpy):
  python3 tools/map_postprocess.py docs/maps/touge_map_raw.png docs/maps/touge_map.jpg
"""
import sys

import numpy as np
from PIL import Image, ImageFilter

SEED = 7


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def process(src, dst):
    rng = np.random.default_rng(SEED)
    img = Image.open(src).convert("RGB")
    h, w = img.size[1], img.size[0]
    a = np.asarray(img).astype(np.float32) / 255.0

    # Warm grade: lift red, drop blue, and pull shadows toward a sepia tone.
    lum = a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11
    sepia = np.stack([
        np.clip(lum * 1.08 + 0.05, 0, 1),
        np.clip(lum * 0.92 + 0.02, 0, 1),
        np.clip(lum * 0.72, 0, 1)], axis=-1)
    shadow_mix = (1.0 - smoothstep(0.15, 0.6, lum))[..., None] * 0.28
    a = a * (1.0 - shadow_mix) + sepia * shadow_mix
    a[..., 0] *= 1.04
    a[..., 2] *= 0.95

    # Soft bloom on the light areas.
    bright = np.clip((a - 0.72) / 0.28, 0, 1)
    bloom_src = Image.fromarray((bright * 255).astype(np.uint8))
    bloom = np.asarray(bloom_src.filter(ImageFilter.GaussianBlur(14))).astype(np.float32) / 255.0
    a = 1.0 - (1.0 - a) * (1.0 - bloom * 0.35)

    # Chromatic aberration: red pushed out, blue pulled in, scaled by distance from centre.
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy = (w - 1) / 2.0, (h - 1) / 2.0
    r = np.sqrt(((xx - cx) / cx) ** 2 + ((yy - cy) / cy) ** 2) / np.sqrt(2.0)
    shift = (r * 3.0 + 0.5).astype(np.float32)
    dx = ((xx - cx) / np.maximum(1e-6, np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2))) * shift
    dy = ((yy - cy) / np.maximum(1e-6, np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2))) * shift
    red = _sample(a[..., 0], xx + dx, yy + dy)
    blue = _sample(a[..., 2], xx - dx, yy - dy)
    a[..., 0] = red
    a[..., 2] = blue

    # Soft paper texture: low-frequency mottling plus fine grain.
    mottle = rng.normal(0, 1, (h // 64 + 1, w // 64 + 1)).astype(np.float32)
    mottle = np.asarray(Image.fromarray(((mottle - mottle.min()) / (np.ptp(mottle) + 1e-6) * 255).astype(np.uint8))
                        .resize((w, h), Image.BICUBIC)).astype(np.float32) / 255.0
    paper = 0.96 + mottle * 0.06
    grain = rng.normal(0, 0.022, (h, w)).astype(np.float32)[..., None]
    faint_noise = rng.normal(0, 0.008, (h, w, 3)).astype(np.float32)
    a = a * paper[..., None] + grain + faint_noise

    # Vignette.
    vig = 1.0 - 0.42 * smoothstep(0.35, 1.05, r)
    a = a * vig[..., None]

    out = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    out.save(dst, quality=92)
    print("saved", dst, out.size)


def _sample(channel, x, y):
    h, w = channel.shape
    x = np.clip(x, 0, w - 1)
    y = np.clip(y, 0, h - 1)
    x0 = np.floor(x).astype(np.int32)
    y0 = np.floor(y).astype(np.int32)
    x1 = np.minimum(x0 + 1, w - 1)
    y1 = np.minimum(y0 + 1, h - 1)
    fx = x - x0
    fy = y - y0
    top = channel[y0, x0] * (1 - fx) + channel[y0, x1] * fx
    bot = channel[y1, x0] * (1 - fx) + channel[y1, x1] * fx
    return top * (1 - fy) + bot * fy


if __name__ == "__main__":
    process(sys.argv[1], sys.argv[2])
