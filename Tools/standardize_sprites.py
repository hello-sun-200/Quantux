#!/usr/bin/env python3
"""Normalize generated sprite grids to Quantux's 192x208 runtime cells."""

from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image


CELL = (192, 208)
CONTENT = (168, 184)
MARGIN = ((CELL[0] - CONTENT[0]) // 2, (CELL[1] - CONTENT[1]) // 2)


def boundaries(length: int, count: int) -> list[int]:
    return [round(index * length / count) for index in range(count + 1)]


def normalize_row(source: Image.Image, columns: int, row: int, rows: int) -> list[Image.Image]:
    xs = boundaries(source.width, columns)
    ys = boundaries(source.height, rows)
    frames = [
        source.crop((xs[column], ys[row], xs[column + 1], ys[row + 1])).convert("RGBA")
        for column in range(columns)
    ]
    max_width = max(frame.width for frame in frames)
    max_height = max(frame.height for frame in frames)
    padded: list[Image.Image] = []
    union: tuple[int, int, int, int] | None = None

    for frame in frames:
        canvas = Image.new("RGBA", (max_width, max_height))
        canvas.alpha_composite(frame, ((max_width - frame.width) // 2, 0))
        padded.append(canvas)
        bbox = canvas.getchannel("A").getbbox()
        if bbox:
            if union is None:
                union = bbox
            else:
                union = (
                    min(union[0], bbox[0]),
                    min(union[1], bbox[1]),
                    max(union[2], bbox[2]),
                    max(union[3], bbox[3]),
                )

    if union is None:
        return [Image.new("RGBA", CELL) for _ in frames]

    union_width = union[2] - union[0]
    union_height = union[3] - union[1]
    scale = min(CONTENT[0] / union_width, CONTENT[1] / union_height)
    scaled_union_width = round(union_width * scale)
    scaled_union_height = round(union_height * scale)
    origin_x = (CELL[0] - scaled_union_width) // 2
    origin_y = CELL[1] - MARGIN[1] - scaled_union_height

    output: list[Image.Image] = []
    for frame in padded:
        resized = frame.resize(
            (round(max_width * scale), round(max_height * scale)),
            Image.Resampling.LANCZOS,
        )
        paste_x = origin_x - round(union[0] * scale)
        paste_y = origin_y - round(union[1] * scale)
        canvas = Image.new("RGBA", CELL)
        canvas.alpha_composite(resized, (paste_x, paste_y))
        output.append(canvas)
    return output


def standardize(input_path: Path, output_path: Path, columns: int, rows: int) -> None:
    source = Image.open(input_path).convert("RGBA")
    target = Image.new("RGBA", (CELL[0] * columns, CELL[1] * rows))
    for row in range(rows):
        for column, frame in enumerate(normalize_row(source, columns, row, rows)):
            target.alpha_composite(frame, (column * CELL[0], row * CELL[1]))
    output_path.parent.mkdir(parents=True, exist_ok=True)
    target.save(output_path, optimize=True)
    alpha = target.getchannel("A")
    nonzero = sum(1 for value in alpha.getdata() if value)
    print(f"{output_path}: {target.width}x{target.height}, nontransparent={nonzero}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--columns", type=int, required=True)
    parser.add_argument("--rows", type=int, default=1)
    args = parser.parse_args()
    standardize(args.input, args.output, args.columns, args.rows)


if __name__ == "__main__":
    main()
