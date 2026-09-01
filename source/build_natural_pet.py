from __future__ import annotations

import argparse
import json
import shutil
from collections import deque
from pathlib import Path

from PIL import Image, ImageOps


ROOT = Path(__file__).resolve().parent
SOURCE_A = ROOT / "motion-a.png"
SOURCE_B = ROOT / "motion-b.png"
SOURCE_C = ROOT / "motion-c.png"
BUILD = ROOT / "build"
FRAME_W = 192
FRAME_H = 208
COLS = 8
ROWS = 9
BASELINE = 194


def cell_bounds(image: Image.Image, index: int) -> tuple[int, int, int, int]:
    col = index % 4
    row = index // 4
    return (
        round(col * image.width / 4),
        round(row * image.height / 4),
        round((col + 1) * image.width / 4),
        round((row + 1) * image.height / 4),
    )


def largest_component_pose(
    image: Image.Image, index: int, *, keep_detached_limbs: bool = False
) -> Image.Image:
    cell = image.crop(cell_bounds(image, index))
    alpha = cell.getchannel("A")
    width, height = cell.size
    values = list(alpha.getdata())
    visible = bytearray(1 if value >= 24 else 0 for value in values)
    visited = bytearray(width * height)
    components: list[list[int]] = []

    for start in range(width * height):
        if not visible[start] or visited[start]:
            continue
        visited[start] = 1
        queue = deque([start])
        component: list[int] = []
        while queue:
            current = queue.popleft()
            component.append(current)
            x = current % width
            y = current // width
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if 0 <= nx < width and 0 <= ny < height:
                    neighbor = ny * width + nx
                    if visible[neighbor] and not visited[neighbor]:
                        visited[neighbor] = 1
                        queue.append(neighbor)
        components.append(component)

    substantial = [component for component in components if len(component) >= 64]
    if not substantial:
        raise ValueError(f"source pose {index} contains no sprite")
    if keep_detached_limbs:
        # A lifted paw or hind foot can be separated by a one-pixel gap.
        keep = {pixel for component in substantial for pixel in component}
    else:
        keep = set(max(substantial, key=len))
    pixels = cell.load()
    for pixel_index, alpha_value in enumerate(values):
        if pixel_index not in keep or alpha_value < 24:
            pixels[pixel_index % width, pixel_index // width] = (0, 0, 0, 0)

    bbox = cell.getchannel("A").getbbox()
    if bbox is None:
        raise ValueError(f"source pose {index} became empty")
    left, top, right, bottom = bbox
    padding = 2
    return cell.crop(
        (
            max(0, left - padding),
            max(0, top - padding),
            min(width, right + padding),
            min(height, bottom + padding),
        )
    )


def normalize_group(
    poses: list[Image.Image], max_width: int, max_height: int
) -> list[Image.Image]:
    # A shared scale per action preserves volume between adjacent frames.
    scale = min(
        max_width / max(pose.width for pose in poses),
        max_height / max(pose.height for pose in poses),
    )
    return [
        pose.resize(
            (max(1, round(pose.width * scale)), max(1, round(pose.height * scale))),
            Image.Resampling.NEAREST,
        )
        for pose in poses
    ]


def render(
    pose: Image.Image,
    *,
    dx: int = 0,
    dy: int = 0,
    mirror: bool = False,
) -> Image.Image:
    sprite = ImageOps.mirror(pose) if mirror else pose
    frame = Image.new("RGBA", (FRAME_W, FRAME_H), (0, 0, 0, 0))
    x = (FRAME_W - sprite.width) // 2 + dx
    y = BASELINE - sprite.height + dy
    frame.alpha_composite(sprite, (x, y))
    return frame


def build_rows(
    source_a: Image.Image, source_b: Image.Image, source_c: Image.Image
) -> list[list[Image.Image]]:
    a = [largest_component_pose(source_a, index) for index in range(16)]
    b = [largest_component_pose(source_b, index) for index in range(16)]
    c = [
        largest_component_pose(source_c, index, keep_detached_limbs=True)
        for index in range(16)
    ]

    idle = normalize_group(a[0:4], 170, 170)
    run = normalize_group(a[4:12], 184, 150)
    jump = normalize_group(a[12:16], 172, 166)
    wave = normalize_group(b[0:4], 174, 172)
    waiting = normalize_group(b[4:8], 174, 172)
    sad = normalize_group(b[8:12], 176, 160)
    review = normalize_group(b[12:16], 176, 172)
    grooming = normalize_group([c[index] for index in (0, 2, 4, 6)], 174, 172)
    scratching = normalize_group([c[index] for index in (8, 9, 11, 12)], 176, 172)

    row_idle = [
        render(idle[0]), render(idle[1]), render(idle[2]), render(idle[3]),
        render(idle[2]), render(idle[1]), render(idle[0]), render(idle[0]),
    ]
    row_run_right = [render(pose) for pose in run]
    row_run_left = [render(pose, mirror=True) for pose in run]
    row_wave = [
        render(wave[0]), render(wave[1]), render(wave[2]), render(wave[3]),
        render(wave[2]), render(wave[1]), render(wave[0]), render(wave[0]),
    ]
    row_jump = [
        render(jump[0], dy=2), render(jump[0]), render(jump[1], dy=-2),
        render(jump[2], dy=-16), render(jump[2], dy=-20),
        render(jump[3], dy=2), render(jump[3], dy=1), render(idle[0]),
    ]
    row_failed = [
        render(sad[0]), render(sad[1]), render(sad[2]), render(sad[3]),
        render(sad[3]), render(sad[3], dy=1), render(sad[3]), render(sad[3]),
    ]
    row_waiting = [
        render(waiting[0]), render(waiting[1]), render(waiting[2]), render(waiting[3]),
        render(waiting[2]), render(waiting[1]), render(waiting[0]), render(waiting[0]),
    ]
    row_grooming = [render(pose) for pose in grooming] + [
        render(pose) for pose in scratching
    ]
    row_review = [
        render(review[0]), render(review[1]), render(review[2]), render(review[3]),
        render(review[2]), render(review[3]), render(review[3]), render(review[3]),
    ]
    return [
        row_idle,
        row_run_right,
        row_run_left,
        row_wave,
        row_jump,
        row_failed,
        row_waiting,
        row_grooming,
        row_review,
    ]


def animation(frames: list[int], fps: float, loop: bool = False) -> dict[str, object]:
    return {"frames": frames, "fps": fps, "loop": loop, "fallback": "idle"}


def repeated_cycle(start: int, repeats: int = 3) -> list[int]:
    cycle = list(range(start, start + 8))
    return cycle * repeats


def manifest() -> dict[str, object]:
    gentle_idle = [0, 0, 1, 2, 3, 4, 5, 6, 7, 7, 7, 7]
    grooming = [56, 57, 58, 59, 58, 57, 56]
    scratching = [60, 61, 62, 63, 62, 61, 60]
    idle = gentle_idle * 4 + grooming + gentle_idle * 5 + scratching + gentle_idle * 4
    return {
        "id": "quantum-tux-natural",
        "displayName": "Quantux · Griffiths Cat",
        "description": "The golden-eyed tuxedo cat from the third-edition Griffiths quantum mechanics cover",
        "spritesheetPath": "spritesheet.png",
        "frame": {"width": FRAME_W, "height": FRAME_H, "columns": COLS, "rows": ROWS},
        "animations": {
            "idle": animation(idle, 6.0, True),
            "running-right": animation(repeated_cycle(8), 6.0, True),
            "move_right": animation(repeated_cycle(8), 6.0, True),
            "running-left": animation(repeated_cycle(16), 6.0, True),
            "move_left": animation(repeated_cycle(16), 6.0, True),
            "waving": animation(list(range(24, 32)), 6.0),
            "wave": animation(list(range(24, 32)), 6.0),
            "jumping": animation([32, 32, 33, 34, 35, 36, 37, 38, 39], 8.0),
            "bounce": animation([32, 32, 33, 34, 35, 36, 37, 38, 39], 8.0),
            "failed": animation([40, 41, 42, 43, 44, 45, 46, 47, 47, 47], 5.0),
            "sad": animation([40, 41, 42, 43, 44, 45, 46, 47, 47, 47], 5.0),
            "waiting": animation(
                [48, 48, 49, 50, 51, 52, 53, 54, 55, 55], 3.0, True
            ),
            "running": animation(repeated_cycle(8), 6.0, True),
            "grooming": animation(grooming, 4.0),
            "scratching": animation(scratching, 5.0),
            "review": animation([64, 65, 66, 67, 68, 69, 70, 71, 71, 71], 5.0),
        },
    }


def opaque_preview(frame: Image.Image, scale: int = 2) -> Image.Image:
    background = Image.new("RGBA", frame.size, (15, 18, 24, 255))
    background.alpha_composite(frame)
    return background.convert("RGB").resize(
        (FRAME_W * scale, FRAME_H * scale), Image.Resampling.NEAREST
    )


def save_motion_preview(rows: list[list[Image.Image]], path: Path) -> None:
    sequence: list[Image.Image] = []
    durations: list[int] = []

    def add(frames: list[Image.Image], duration: int, repeats: int = 1) -> None:
        for _ in range(repeats):
            for frame in frames:
                sequence.append(opaque_preview(frame))
                durations.append(duration)

    add([rows[0][0]] * 8 + rows[0][0:7], 125)
    add(rows[1], 125, repeats=2)
    add(rows[0][0:1] * 4, 125)
    add(rows[3], 165)
    add(rows[4], 125)
    add(rows[6], 250)
    add(
        [rows[7][0], rows[7][1], rows[7][2], rows[7][3], rows[7][2], rows[7][1], rows[7][0]],
        250,
    )
    add(
        [rows[7][4], rows[7][5], rows[7][6], rows[7][7], rows[7][6], rows[7][5], rows[7][4]],
        200,
    )
    add(rows[5], 200)
    add(rows[8], 200)
    add([rows[0][0]] * 8, 125)
    sequence[0].save(
        path,
        save_all=True,
        append_images=sequence[1:],
        duration=durations,
        loop=0,
        optimize=False,
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Build the Quantux Codex pet")
    parser.add_argument(
        "--install", action="store_true", help="copy the built package into CODEX_HOME"
    )
    args = parser.parse_args()

    BUILD.mkdir(parents=True, exist_ok=True)
    source_a = Image.open(SOURCE_A).convert("RGBA")
    source_b = Image.open(SOURCE_B).convert("RGBA")
    source_c = Image.open(SOURCE_C).convert("RGBA")
    rows = build_rows(source_a, source_b, source_c)

    sheet = Image.new("RGBA", (FRAME_W * COLS, FRAME_H * ROWS), (0, 0, 0, 0))
    for row_index, row in enumerate(rows):
        for col_index, frame in enumerate(row):
            sheet.alpha_composite(frame, (col_index * FRAME_W, row_index * FRAME_H))

    spritesheet_path = BUILD / "spritesheet.png"
    sheet.save(spritesheet_path, optimize=True)
    manifest_path = BUILD / "pet.json"
    manifest_path.write_text(
        json.dumps(manifest(), ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    preview_path = BUILD / "motion-preview.gif"
    save_motion_preview(rows, preview_path)

    print(f"spritesheet={spritesheet_path}")
    print(f"preview={preview_path}")
    print(f"manifest={manifest_path}")
    if args.install:
        install_root = Path.home() / ".codex"
        install_dir = install_root / "pets" / "quantum-tux-natural"
        install_dir.mkdir(parents=True, exist_ok=True)
        shutil.copy2(spritesheet_path, install_dir / "spritesheet.png")
        shutil.copy2(manifest_path, install_dir / "pet.json")
        print(f"installed={install_dir}")


if __name__ == "__main__":
    main()
