#!/usr/bin/env python3
"""Generate seamless 1024x1024 HD painterly PBR ground textures for Kanto.

Uses pure NumPy + stdlib zlib/struct (zero external dependencies beyond NumPy).
Replaces the original 16x16 pixel-art ground_grass.png and ground_path.png
with crisp, seamless, Switch-grade meadow grass and compacted gravel/earth path
textures so oblique camera views stay razor-sharp with zero pixelation or blur.
"""
from pathlib import Path
import math
import struct
import zlib
import numpy as np


SIZE = 1024
OUT_DIR = Path(__file__).resolve().parents[1] / "project/assets/textures"


def save_png_rgb(path: Path, rgb_u8: np.ndarray) -> None:
    """Write an (H, W, 3) uint8 RGB array to a standard PNG file."""
    h, w, _ = rgb_u8.shape
    raw = b"".join(b"\x00" + rgb_u8[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def seamless_fbm(size: int, octaves: list[tuple[int, float]], seed: int) -> np.ndarray:
    """Periodic (toroidally tileable) multi-octave bicubic-like smooth value noise in [0, 1]."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    total_w = 0.0
    coords = np.arange(size, dtype=np.float32) / float(size)
    for freq, weight in octaves:
        grid = rng.random((freq, freq), dtype=np.float32)
        u = coords * freq
        i0 = np.floor(u).astype(np.int32) % freq
        i1 = (i0 + 1) % freq
        f = u - np.floor(u)
        # Quintic smoothstep for C2 smooth organic interpolation
        s = f * f * f * (f * (f * 6.0 - 15.0) + 10.0)
        sy = s[:, None]
        sx = s[None, :]
        v00 = grid[i0[:, None], i0[None, :]]
        v10 = grid[i0[:, None], i1[None, :]]
        v01 = grid[i1[:, None], i0[None, :]]
        v11 = grid[i1[:, None], i1[None, :]]
        top = v00 + (v10 - v00) * sx
        bot = v01 + (v11 - v01) * sx
        acc += (top + (bot - top) * sy) * weight
        total_w += weight
    return np.clip(acc / max(total_w, 1e-6), 0.0, 1.0)


def stamp_blades(canvas: np.ndarray, count: int, len_range: tuple[float, float], wid_range: tuple[float, float],
                 palette: np.ndarray, alpha: float, rng: np.random.Generator) -> None:
    """Vectorized toroidal anti-aliased grass blade stamper."""
    xs = rng.uniform(0.0, SIZE, count)
    ys = rng.uniform(0.0, SIZE, count)
    lens = rng.uniform(len_range[0], len_range[1], count)
    wids = rng.uniform(wid_range[0], wid_range[1], count)
    angles = rng.normal(-math.pi * 0.42, 0.58, count)
    bends = rng.uniform(-0.32, 0.32, count)
    c_idx = rng.integers(0, len(palette), count)

    # Sample 10 segments along each tapered curved blade
    ts = np.linspace(0.0, 1.0, 10, dtype=np.float32)
    for i in range(count):
        x0, y0 = xs[i], ys[i]
        L, W = lens[i], wids[i]
        a, b = angles[i], bends[i]
        dx, dy = math.cos(a), math.sin(a)
        px, py = -dy, dx
        col = palette[c_idx[i]]
        # Slightly brighten toward the blade tip for sunlit crispness
        for t in ts:
            bx = x0 + dx * (L * t) + px * (L * b * t * t)
            by = y0 + dy * (L * t) + py * (L * b * t * t)
            rad = max(0.65, W * (1.0 - 0.78 * t) * 0.55)
            r_int = int(math.ceil(rad + 0.5))
            ix = int(round(bx))
            iy = int(round(by))
            tip_boost = 1.0 + 0.14 * t
            c_tip = col * tip_boost
            for oy in range(-r_int, r_int + 1):
                py_i = (iy + oy) % SIZE
                dy_s = (iy + oy) - by
                for ox in range(-r_int, r_int + 1):
                    dx_s = (ix + ox) - bx
                    d = math.hypot(dx_s, dy_s)
                    if d < rad + 0.6:
                        cov = max(0.0, min(1.0, (rad + 0.6 - d) / 0.85)) * alpha
                        px_i = (ix + ox) % SIZE
                        canvas[py_i, px_i] = canvas[py_i, px_i] * (1.0 - cov) + c_tip * cov


def stamp_pebbles(canvas: np.ndarray, count: int, rx_range: tuple[float, float], ry_range: tuple[float, float],
                  palette: np.ndarray, with_relief: bool, rng: np.random.Generator) -> None:
    """Toroidal anti-aliased pebble & gravel stamper with micro contact shadow & highlight."""
    xs = rng.uniform(0.0, SIZE, count)
    ys = rng.uniform(0.0, SIZE, count)
    rxs = rng.uniform(rx_range[0], rx_range[1], count)
    rys = rng.uniform(ry_range[0], ry_range[1], count)
    angles = rng.uniform(0.0, math.pi, count)
    c_idx = rng.integers(0, len(palette), count)
    shadow_col = np.array([72.0, 50.0, 32.0], dtype=np.float32)
    hi_col = np.array([242.0, 228.0, 200.0], dtype=np.float32)

    for i in range(count):
        cx, cy = xs[i], ys[i]
        rx, ry = rxs[i], rys[i]
        ca, sa = math.cos(angles[i]), math.sin(angles[i])
        col = palette[c_idx[i]]
        rmax = int(math.ceil(max(rx, ry) + (2.5 if with_relief else 1.2)))
        ix, iy = int(round(cx)), int(round(cy))
        for oy in range(-rmax, rmax + 1):
            py_i = (iy + oy) % SIZE
            dy = (iy + oy) - cy
            for ox in range(-rmax, rmax + 1):
                dx = (ix + ox) - cx
                px_i = (ix + ox) % SIZE
                # Contact shadow offset (+1.3, +1.5)
                if with_relief:
                    sdx = dx - 1.3
                    sdy = dy - 1.5
                    sux = (sdx * ca + sdy * sa) / (rx + 0.4)
                    suy = (-sdx * sa + sdy * ca) / (ry + 0.4)
                    sd = math.hypot(sux, suy)
                    if sd < 1.15:
                        scov = max(0.0, min(1.0, (1.15 - sd) / 0.35)) * 0.42
                        canvas[py_i, px_i] = canvas[py_i, px_i] * (1.0 - scov) + shadow_col * scov
                ux = (dx * ca + dy * sa) / rx
                uy = (-dx * sa + dy * ca) / ry
                d = math.hypot(ux, uy)
                if d < 1.15:
                    cov = max(0.0, min(1.0, (1.15 - d) / 0.28)) * (0.90 if with_relief else 0.72)
                    shade = col
                    if with_relief:
                        # Top-left directional lighting across pebble dome
                        lit = max(0.0, min(1.0, 0.5 - (dx * 0.65 + dy * 0.75) / max(rx + ry, 1.0)))
                        shade = col * (0.86 + 0.24 * lit)
                        if lit > 0.72:
                            h_amt = (lit - 0.72) / 0.28 * 0.45
                            shade = shade * (1.0 - h_amt) + hi_col * h_amt
                    canvas[py_i, px_i] = canvas[py_i, px_i] * (1.0 - cov) + shade * cov


def sharpen_periodic(img: np.ndarray, amount: float = 0.45) -> np.ndarray:
    """Periodic 3x3 unsharp mask so tile boundaries stay 100% seamless."""
    blur = (
        np.roll(img, 1, 0) + np.roll(img, -1, 0) +
        np.roll(img, 1, 1) + np.roll(img, -1, 1) +
        img * 4.0
    ) / 8.0
    return np.clip(img + (img - blur) * amount, 0.0, 255.0)


def generate_grass() -> np.ndarray:
    n_macro = seamless_fbm(SIZE, [(4, 0.55), (8, 0.30), (16, 0.15)], seed=101)
    n_med = seamless_fbm(SIZE, [(16, 0.50), (32, 0.32), (64, 0.18)], seed=202)
    n_fine = seamless_fbm(SIZE, [(64, 0.55), (128, 0.45)], seed=303)

    dark = np.array([48.0, 96.0, 38.0], dtype=np.float32)
    mid = np.array([78.0, 138.0, 52.0], dtype=np.float32)
    bright = np.array([108.0, 162.0, 64.0], dtype=np.float32)

    t = np.clip(n_macro * 0.52 + n_med * 0.36 + n_fine * 0.12, 0.0, 1.0)[..., None]
    canvas = np.where(t < 0.5, dark + (mid - dark) * (t * 2.0), mid + (bright - mid) * ((t - 0.5) * 2.0))
    canvas *= (0.93 + 0.14 * n_fine[..., None])

    rng = np.random.default_rng(404)
    # 3 crisp layers of painterly meadow grass blades
    stamp_blades(canvas, 6500, (12.0, 22.0), (2.2, 3.6),
                 np.array([[38, 84, 32], [48, 98, 38], [56, 108, 42]], dtype=np.float32), 0.65, rng)
    stamp_blades(canvas, 9000, (10.0, 20.0), (1.8, 3.0),
                 np.array([[68, 132, 48], [82, 146, 54], [94, 156, 58]], dtype=np.float32), 0.78, rng)
    stamp_blades(canvas, 4800, (8.0, 16.0), (1.4, 2.4),
                 np.array([[112, 170, 64], [126, 182, 72], [140, 192, 82]], dtype=np.float32), 0.76, rng)

    # Crisp subtle clover dots
    stamp_pebbles(canvas, 650, (1.6, 2.8), (1.6, 2.8),
                  np.array([[96, 160, 66], [136, 188, 84]], dtype=np.float32), False, rng)

    return sharpen_periodic(canvas, 0.45).astype(np.uint8)


def generate_path() -> np.ndarray:
    n_macro = seamless_fbm(SIZE, [(4, 0.50), (8, 0.30), (16, 0.20)], seed=505)
    n_med = seamless_fbm(SIZE, [(16, 0.45), (32, 0.35), (64, 0.20)], seed=606)
    n_fine = seamless_fbm(SIZE, [(64, 0.45), (128, 0.35), (256, 0.20)], seed=707)

    rng = np.random.default_rng(808)
    sand_grain = rng.normal(0.0, 1.0, (SIZE, SIZE)).astype(np.float32)

    # Bright neutral-warm sandy earth so multiplying with dirt_color / path_tint stays rich and crisp
    dark_soil = np.array([156.0, 126.0, 92.0], dtype=np.float32)
    mid_soil = np.array([196.0, 168.0, 128.0], dtype=np.float32)
    light_sand = np.array([228.0, 202.0, 160.0], dtype=np.float32)

    t = np.clip(n_macro * 0.42 + n_med * 0.36 + n_fine * 0.22, 0.0, 1.0)[..., None]
    canvas = np.where(t < 0.5, dark_soil + (mid_soil - dark_soil) * (t * 2.0), mid_soil + (light_sand - mid_soil) * ((t - 0.5) * 2.0))
    canvas += sand_grain[..., None] * 12.0
    canvas = np.clip(canvas, 0.0, 255.0)

    # Fine gravel grit flecks
    stamp_pebbles(canvas, 4500, (1.2, 3.0), (1.0, 2.5),
                  np.array([[132, 102, 72], [176, 146, 108], [218, 194, 156], [158, 134, 104]], dtype=np.float32),
                  False, rng)
    # Distinct smooth river pebbles with 3D contact shadow & specular rim
    stamp_pebbles(canvas, 950, (3.2, 6.8), (2.4, 5.2),
                  np.array([[182, 162, 134], [208, 190, 162], [164, 144, 118], [196, 160, 124], [178, 168, 152]], dtype=np.float32),
                  True, rng)

    return sharpen_periodic(canvas, 0.55).astype(np.uint8)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    grass = generate_grass()
    save_png_rgb(OUT_DIR / "ground_grass.png", grass)
    path = generate_path()
    save_png_rgb(OUT_DIR / "ground_path.png", path)
    print(f"Generated seamless {SIZE}x{SIZE} HD ground_grass.png and ground_path.png")


if __name__ == "__main__":
    main()
