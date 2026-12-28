# MBBL4K

**Original-IP Pinoy Streetball & Basketball Game** built with **Godot 4.8 (Typed GDScript + Jolt Physics)** — PC-first (Windows Steam & macOS), with Mobile planned down the line.

## Quick Start (Phase 1 — Barangay Half-Court Shootaround)
1. Download **Godot 4.8 (Standard)** from [godotengine.org/download](https://godotengine.org/download/) (~120 MB zip — no installer needed).
2. Unzip Godot to `E:\Godot\` (or anywhere you prefer) and launch it.
3. Click **Import**, select `project.godot` in this folder, and press **F5** to play!

## Controls (Official NBA 2K14 Xbox / PlayStation & PC Keyboard)
| Action | Xbox / PlayStation | PC Keyboard |
|---|---|---|
| **Move Player** | Left Stick | Arrow Keys |
| **Sprint / Turbo** | `RT` / `R2` | `Shift` |
| **Protect Ball / Modifier** *(Def: Intense-D)* | `LT` / `L2` | `Ctrl` |
| **Shoot (Hold) / Pump Fake (Tap)** | `X` / `Square` | `D` / Left Click |
| **Pass** *(calls ball back in solo practice)* | `A` / `Cross` | `Spacebar` |
| **Bounce / Flashy Pass** *(+ `LT`)* | `B` / `Circle` | `C` |
| **Post Up (Hold)** *(Def: Block / Rebound)* | `Y` / `Triangle` | `E` |
| **Pro-Stick Flick (Live Dribble)** | **RS ←/→** (Same=Hesi, Opp=Cross) • **RS ↑** (In & Out) • **RS ↓** (Behind-Back) • **`RT`+RS ↓** (Stepback Escape) | `J` / `L` / `I` / `K` |
| **Pro-Stick Flick (Triple-Threat)** | **RS ←/→** (Jab Step) • **RS ↑/↓** (Pump Fake) | `J` / `L` / `I` / `K` |
| **Pro-Stick Hold (Perimeter)** | **RS ↑** (Bank Shot) • **RS ↓** (Jumper / Stepback if moving or `RT`) • **RS ←/→** (Fadeaway) | Hold `I` / `K` / `J` / `L` |
| **Pro-Stick Hold (Driving Near Rim)** | **RS ↑ / ↖ / ↗** (Straight / Left / Right Layup; + `RT` = Dunk!) | Hold `I` (+ `J`/`L`) |
| **Swap Jumpshot Pack / Cam / Reset Ball** | **D-Pad ←/→** / **D-Pad ↑** / **D-Pad ↓** | `Tab` / `V` / `R` |
| **Toggle Fullscreen** | — | `F11` / `Alt + Enter` |
| **Custom Court Switcher (Mod Loader)** | — | `F1` |

## Custom Court Modding & MBBL4K Court Studio
Modders can build and hot-swap custom courts with **custom textures (`.png`/`.jpg`/`.webp`)** and **custom Blender 3D assets (`.glb`/`.gltf`)** — without opening the Godot Editor!

1. **Launch MBBL4K Court Studio:** Double-click `tools/court-studio/launch_court_studio.bat` (or `launch_court_studio.sh` on macOS/Linux).
2. **Design & Preview in Live 3D:** Customize lighting presets (`Golden Hour`, `Noon Sun`, `Night Streetball`, `Indoor Arena`), paint colors, banner text, custom floor/key/banner/backboard/apron textures, full custom `.glb` courts, and positioned 3D `.glb` props.
3. **1-Click Install or `.ZIP` Export:** Click **Install to `mods/courts/`** (Chrome/Edge) or **Export `.ZIP` Mod Pack** and drop `<court_id>.zip` into `mods/courts/`.
4. **Hot-Swap In-Game:** Press **`F1`** in MBBL4K → click **Rescan Mods** → click any custom court (try the included **Manila Night Streetball** sample mod!).

See [tools/court-studio/README.md](tools/court-studio/README.md) for Blender `.glb` export specs and folder structure.

## Project Structure
- `mods/courts/` — Drop unpacked custom court folders (`<id>/court_manifest.json`) or `.zip` / `.mbblcourt` packs here
- `tools/court-studio/` — Standalone **MBBL4K Court Studio** modding app (live 3D preview + texture/GLB uploader + `.zip`/folder installer)
- `data/resources/` & `data/packs/` — Modular `.tres` packs (`JumpShotData`, `DribblePackageData`, `CourtData`)
- `scripts/core/` — Ballistic shot solver, procedural SFX synth, shootaround stats
- `scripts/court/` — Runtime `CourtModLoader`, mod-driven `BarangayCourt` & Jolt Physics `BasketballHoop`
- `scripts/player/` — 18-joint articulated character rig, Pro-Stick dribble/shot controller, dynamic camera
- `scripts/ball/` — Hybrid animation-driven dribble + deterministic shot arc + Jolt Physics rebounds
- `scripts/ui/` — Dynamic screen-space Shot Meter, Pinoy hype callouts, `F1` Custom Court Switcher HUD
- `shaders/` — Net swish ripple shader

See [CONTROLS.md](CONTROLS.md) for the complete Offense, Pro-Stick, Defense, and planned Phase 2–5 input mapping reference, and [DESIGN_BRIEF.md](DESIGN_BRIEF.md) for the full architecture and roadmap.
