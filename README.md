# MBBL4K

**Original-IP Pinoy Streetball & Basketball Game** built with **Godot 4.8 (Typed GDScript + Jolt Physics)** — PC-first (Windows Steam & macOS), with Mobile planned down the line.

## Quick Start (Phase 1 — Barangay Half-Court Shootaround)
1. Download **Godot 4.8 (Standard)** from [godotengine.org/download](https://godotengine.org/download/) (~120 MB zip — no installer needed).
2. Unzip Godot to `E:\Godot\` (or anywhere you prefer) and launch it.
3. Click **Import**, select `project.godot` in this folder, and press **F5** to play!

## Controls (NBA 2K14 Xbox Controller & Keyboard/Mouse)
| Action | Xbox Controller (2K14) | Keyboard / Mouse |
|---|---|---|
| **Move** | Left Stick | `W A S D` / Arrow Keys |
| **Sprint** | `RT` | `Shift` |
| **Shoot (Hold & Release) / Pump Fake (Tap/Flick)** | `X` or **Right Stick ↓** | `Space` / Left Click / `K` |
| **Driving Layup / Sprint Dunk (near rim)** | `X` or **Right Stick ↑ / ↓** | `Space` / Left Click |
| **Crossover (Directional) / In & Out** | **Right Stick ← / →** | `J` / `L` (or `E` / Right Click) |
| **Behind-the-Back Dribble** | **Right Stick ↙ / ↘ / ↑** | `I` |
| **Pass (or Call Ball in Shootaround)** | `A` | `F` |
| **Reset / Call Ball to Hand** | `Y` | `R` |
| **Swap Signature Jumpshot Pack** | `LB` | `Tab` |
| **Toggle Camera (2K / Broadcast)** | `Back` / `View` | `C` |
| **Toggle Fullscreen** | — | `F11` / `Alt + Enter` |

## Project Structure
- `data/resources/` & `data/packs/` — Modular `.tres` packs (`JumpShotData`, `DribblePackageData`, `CourtData`)
- `scripts/core/` — Ballistic shot solver, procedural SFX synth, shootaround stats
- `scripts/court/` — Pinoy Barangay covered half-court & Jolt Physics hoop + rim sensors
- `scripts/player/` — Player movement, dribbling, crossover, jump shot, layup/dunk, dynamic camera
- `scripts/ball/` — Hybrid animation-driven dribble + deterministic shot arc + Jolt Physics rebounds
- `scripts/ui/` — Dynamic screen-space Shot Meter, Taglish hype callouts, shootaround HUD
- `shaders/` — Net swish ripple shader

See [DESIGN_BRIEF.md](DESIGN_BRIEF.md) for the full architecture and 5-phase roadmap.
