#!/usr/bin/env python3
"""Build temporary public runtime atlases from the clean mascot concept.

These atlases deliberately repeat one neutral frame. They keep the public
project buildable while separately authored animation frames are developed.
"""

from __future__ import annotations

from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Resources/Concepts/quantux-mascot-v3.png"
CELL = (192, 208)
CONTENT = (168, 184)
OUTPUTS = {
    ROOT / "Resources/quantux.png": (8, 9),
    ROOT / "Resources/Generated/happy-pet-atlas.png": (8, 1),
    ROOT / "Resources/Generated/held-atlas.png": (4, 1),
    ROOT / "Resources/Generated/eat-treat-atlas.png": (8, 1),
    ROOT / "Resources/Generated/chat-reactions-atlas.png": (4, 4),
    ROOT / "Resources/Generated/startle-land-atlas.png": (8, 1),
}


def neutral_frame() -> Image.Image:
    source = Image.open(SOURCE).convert("RGBA")
    bounds = source.getchannel("A").getbbox()
    if bounds is None:
        raise ValueError(f"{SOURCE} has no visible pixels")

    subject = source.crop(bounds)
    subject.thumbnail(CONTENT, Image.Resampling.LANCZOS)
    frame = Image.new("RGBA", CELL)
    x = (CELL[0] - subject.width) // 2
    y = CELL[1] - subject.height - 12
    frame.alpha_composite(subject, (x, y))
    return frame


def build_atlas(frame: Image.Image, path: Path, columns: int, rows: int) -> None:
    atlas = Image.new("RGBA", (CELL[0] * columns, CELL[1] * rows))
    for row in range(rows):
        for column in range(columns):
            atlas.alpha_composite(frame, (column * CELL[0], row * CELL[1]))
    path.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(path, optimize=True)
    print(f"Wrote {path.relative_to(ROOT)} ({columns}x{rows} cells)")


def main() -> None:
    frame = neutral_frame()
    for path, (columns, rows) in OUTPUTS.items():
        build_atlas(frame, path, columns, rows)


if __name__ == "__main__":
    main()
