"""Generate the tileable albedo and normal maps used by the main menu garage.

Run from the repository root:
    python3 tools/make_menu_textures.py

Requires numpy and Pillow. Output goes to assets/menu/garage/.
Noise is periodic (FFT-filtered), so every texture tiles without seams.
Normal maps use the OpenGL convention that Godot expects: +Y points up
in the image, which is toward smaller row indices.
"""

from pathlib import Path

import numpy as np
from PIL import Image

N = 512
OUT = Path(__file__).resolve().parents[1] / "assets" / "menu" / "garage"


def periodic_noise(seed: int, cutoff: float, stretch: tuple[float, float] = (1.0, 1.0)) -> np.ndarray:
    """Band-limited white noise, normalised to zero mean and unit variance."""
    rng = np.random.default_rng(seed)
    white = rng.standard_normal((N, N))
    freq = np.fft.fftfreq(N)
    fx = freq[None, :] * stretch[0]
    fy = freq[:, None] * stretch[1]
    kernel = np.exp(-((np.sqrt(fx * fx + fy * fy)) / cutoff) ** 2)
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * kernel))
    return (out - out.mean()) / out.std()


def normal_map(height: np.ndarray, strength: float) -> np.ndarray:
    gy, gx = np.gradient(height)
    nx = -gx * strength
    ny = -gy * strength
    nz = np.ones_like(height)
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack([nx / length, ny / length, nz / length], axis=-1)
    return np.clip((rgb * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)


def albedo_map(color: tuple[float, float, float], detail: np.ndarray, amount: float) -> np.ndarray:
    base = np.array(color, dtype=np.float64)[None, None, :]
    shade = 1.0 + amount * detail[..., None]
    return np.clip(base * shade * 255.0, 0, 255).astype(np.uint8)


def save(name: str, albedo: np.ndarray, normal: np.ndarray) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(albedo, "RGB").save(OUT / f"{name}_albedo.png", optimize=True)
    Image.fromarray(normal, "RGB").save(OUT / f"{name}_normal.png", optimize=True)
    print("wrote", name)


def concrete() -> None:
    height = 0.55 * periodic_noise(1, 0.05) + 0.3 * periodic_noise(2, 0.15) + 0.2 * periodic_noise(3, 0.4)
    pits = periodic_noise(4, 0.5) > 2.1
    height = height - 1.5 * pits
    detail = 0.07 * height
    albedo = albedo_map((0.42, 0.43, 0.46), detail, 1.0)
    albedo[pits] = (albedo[pits] * 0.55).astype(np.uint8)
    save("concrete", albedo, normal_map(height, 0.9))


def plaster() -> None:
    height = 0.5 * periodic_noise(5, 0.03) + 0.25 * periodic_noise(6, 0.2)
    seams = np.zeros((N, N), dtype=bool)
    seams[::256, :] = True
    seams[:, ::256] = True
    height = height - 1.2 * seams
    detail = 0.04 * height
    albedo = albedo_map((0.78, 0.83, 0.90), detail, 1.0)
    albedo[seams] = (albedo[seams] * 0.72).astype(np.uint8)
    save("plaster", albedo, normal_map(height, 0.5))


def steel() -> None:
    # Stretched along x so the brushed streaks run horizontally.
    streaks = periodic_noise(7, 0.25, stretch=(0.08, 1.0))
    grain = 0.3 * periodic_noise(8, 0.3)
    height = 0.6 * streaks + grain
    albedo = albedo_map((0.24, 0.26, 0.30), 0.5 * streaks + 0.2 * grain, 0.6)
    save("steel", albedo, normal_map(height, 0.35))


if __name__ == "__main__":
    concrete()
    plaster()
    steel()
