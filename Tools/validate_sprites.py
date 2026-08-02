#!/usr/bin/env python3
"""Validate Quantux sprite atlas dimensions and non-empty frame cells."""

from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
CELL = (192, 208)
ATLASES = {
    ROOT / "Resources/quantux.png": (8, 9),
    ROOT / "Resources/Generated/happy-pet-atlas.png": (8, 1),
    ROOT / "Resources/Generated/held-atlas.png": (4, 1),
    ROOT / "Resources/Generated/eat-treat-atlas.png": (8, 1),
    ROOT / "Resources/Generated/chat-reactions-atlas.png": (4, 4),
    ROOT / "Resources/Generated/startle-land-atlas.png": (8, 1),
}


def validate(path: Path, grid: tuple[int, int]) -> None:
    image = Image.open(path).convert("RGBA")
    expected = (CELL[0] * grid[0], CELL[1] * grid[1])
    assert image.size == expected, f"{path.name}: expected {expected}, got {image.size}"
    alpha = image.getchannel("A")
    for row in range(grid[1]):
        for column in range(grid[0]):
            box = (
                column * CELL[0],
                row * CELL[1],
                (column + 1) * CELL[0],
                (row + 1) * CELL[1],
            )
            assert alpha.crop(box).getbbox(), f"{path.name}: empty cell ({column}, {row})"


for atlas, dimensions in ATLASES.items():
    validate(atlas, dimensions)

print(f"Validated {len(ATLASES)} sprite atlases.")
