"""Bake a color lookup for each Kanto 3D model from matched 0.5.4 sprite frames."""
from pathlib import Path
import json

import numpy as np
from PIL import Image

PROJECT = Path(__file__).resolve().parents[1] / "project"
SPECIES = json.loads((PROJECT / "data/species.json").read_text())
atlas = np.zeros((151 * 16, 256, 3), dtype=np.uint8)
y, x = np.indices((16, 256))
grid = np.stack((x % 16, y, x // 16), axis=-1).reshape(-1, 3) * 17
for name, record in SPECIES.items():
    number = record.get("dex_no", 0) if isinstance(record, dict) else 0
    if not 1 <= number <= 151:
        continue
    slug = name.lower().replace(" ", "_").replace(".", "").replace("'", "")
    folder = PROJECT / "assets/pokemon" / slug
    original, shiny = (np.asarray(Image.open(folder / f).convert("RGBA")) for f in ("front.png", "front_shiny.png"))
    opaque = (original[:, :, 3] > 200) & (shiny[:, :, 3] > 200)
    pairs = np.column_stack((original[opaque, :3], shiny[opaque, :3]))
    colors, counts = np.unique(pairs, axis=0, return_counts=True)
    palette = {}
    for pair in colors[np.argsort(counts)[::-1]]:
        palette.setdefault(tuple(pair[:3]), pair[3:])
    source = np.array(list(palette), dtype=float)
    target = np.array(list(palette.values()), dtype=float)
    # Interpolate palette changes to preserve painted highlights between source swatches.
    distances = ((grid[:, None] - source) ** 2).sum(axis=2)
    weight = 1 / (distances + 48) ** 2
    mapped = grid + (weight @ (target - source)) / weight.sum(axis=1, keepdims=True)
    atlas[(number - 1)*16:number*16] = mapped.round().clip(0, 255).astype('uint8').reshape(16, 256, 3)
Image.fromarray(atlas).save(PROJECT / "assets/aipro_3d/shiny_palette.png", optimize=True)
