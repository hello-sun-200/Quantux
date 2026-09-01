# Quantux

Quantux is a custom Codex Terminal Pet based on the tuxedo cat from the cover of David J. Griffiths and Darrell F. Schroeter's *Introduction to Quantum Mechanics*, Third Edition. This repository contains only this final Griffiths-cover-cat edition: the installable package, its animation preview, and the source assets used to build it.

![Quantux Griffiths-cover-cat animation preview](motion-preview.gif)

## Package

- `pet.json`: Codex pet manifest and animation timing
- `spritesheet.png`: installable transparent 8 × 9 sprite sheet
- `motion-preview.gif`: animation preview on a dark terminal-style background
- `source/motion-a.png`: transparent idle, running, and jumping keyframes
- `source/motion-b.png`: transparent waving, waiting, failed, and review keyframes
- `source/motion-c.png`: transparent face-grooming and ear-scratching keyframes
- `source/build_natural_pet.py`: Pillow-based sprite-sheet builder

The finished sprite sheet is 1536 × 1872 pixels. Each of its 72 frames is 192 × 208 pixels.

## Install

Copy the runtime package into the local Codex pets directory:

```bash
mkdir -p "${CODEX_HOME:-$HOME/.codex}/pets/quantum-tux-natural"
cp pet.json spritesheet.png \
  "${CODEX_HOME:-$HOME/.codex}/pets/quantum-tux-natural/"
```

Then select `Quantux · Griffiths Cat` from `/pets`, or add this setting to the Codex configuration:

```toml
[tui]
pet = "custom:quantum-tux-natural"
```

Terminal rendering requires a compatible image protocol, such as Kitty graphics or Sixel.

## Artwork note

The character design intentionally follows the cat depicted on the third-edition book cover. The book cover and its depicted artwork are not offered under this repository's MIT license; rights in them remain with their respective holder(s). The MIT license applies to the accompanying code and documentation only.

## Rebuild

The builder requires Python and Pillow:

```bash
python3 -m venv .venv
.venv/bin/pip install Pillow
.venv/bin/python source/build_natural_pet.py
```

It writes the rebuilt package and preview to `source/build/`. Add `--install` to copy the finished runtime package into the local Codex pets directory.

The idle loop continuously uses subtle breathing and blinking. It inserts the face-grooming and hind-leg ear-scratching sequences roughly every 8–10 seconds, so the pet remains lively without making large movements continuously.
