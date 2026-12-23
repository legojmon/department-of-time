"""Writes the random texels that panel_concrete.gdshader reads its value noise from."""

from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "game/assets/materials/lattice/lattice.png"

if __name__ == "__main__":
    OUT.parent.mkdir(parents=True, exist_ok=True)
    texels = np.random.default_rng(1974).integers(0, 256, (256, 256), dtype=np.uint8)
    Image.fromarray(texels, "L").save(OUT)
