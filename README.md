# MBBL4K

**Original-IP Pinoy Streetball & Basketball Game** built with **Godot 4.8 (Typed GDScript + Jolt Physics)** — PC-first (Windows Steam & macOS), with Mobile planned down the line.

## Quick Start (Phase 1 — Barangay Half-Court Shootaround)
1. Download **Godot 4.8 (Standard)** from [godotengine.org/download](https://godotengine.org/download/) (~120 MB zip — no installer needed).
2. Unzip Godot to `E:\Godot\` (or anywhere you prefer) and launch it.
3. Click **Import**, select `project.godot` in this folder, and press **F5** to play!

## Controls (Keyboard/Mouse & Gamepad)
| Action | Keyboard / Mouse | Gamepad |
|---|---|---|
| **Move** | `W A S D` / Arrow Keys | Left Stick |
| **Sprint** | `Shift` | `RT` / `R2` |
| **Shoot (Hold & Release)** / **Layup & Dunk (near rim)** | `Space` / Left Click | `X` (Xbox) / `Square` (PS) / `A` |
| **Crossover / Switch Hand** | `E` / Right Click | `B` (Xbox) / `Circle` (PS) / `RB` |
| **Call / Reset Ball to Hand** | `R` | `Y` (Xbox) / `Triangle` (PS) |
| **Swap Signature Jumpshot Pack** | `Tab` | `LB` / `L1` |
| **Toggle Camera (2K / Broadcast)** | `C` | Back / Select |

## Project Structure
- `data/resources/` & `data/packs/` — Modular `.tres` packs (`JumpShotData`, `DribblePackageData`, `CourtData`)
- `scripts/core/` — Ballistic shot solver, procedural SFX synth, shootaround stats
- `scripts/court/` — Pinoy Barangay covered half-court & Jolt Physics hoop + rim sensors
- `scripts/player/` — Player movement, dribbling, crossover, jump shot, layup/dunk, dynamic camera
- `scripts/ball/` — Hybrid animation-driven dribble + deterministic shot arc + Jolt Physics rebounds
- `scripts/ui/` — Dynamic screen-space Shot Meter, Taglish hype callouts, shootaround HUD
- `shaders/` — Net swish ripple shader

See [DESIGN_BRIEF.md](DESIGN_BRIEF.md) for the full architecture and 5-phase roadmap.
