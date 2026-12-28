# MBBL4K Court Studio

Standalone custom court modding app for **MBBL4K (Godot 4.8)** — zero `npm install`, zero Godot Editor required.

## Quick Start (Windows)

1. Double-click **`launch_court_studio.bat`** inside `tools/court-studio/`.
2. Your browser opens **MBBL4K Court Studio** (`http://localhost:8765`) with a live interactive 3D half-court preview.
3. Customize your court:
   - **Setup:** Court ID, Name, Author, Lighting Preset (`Golden Hour`, `Noon Sun`, `Night Streetball`, `Indoor Arena`), Banner Text, and Procedural Architecture toggles.
   - **Colors:** Recolor floor, key/paint, court lines, apron, walls, roof, steel trusses, and banner.
   - **Textures:** Drag & drop custom `.png`, `.jpg`, or `.webp` images onto Floor, Key, Top Banner, Backboard Logo, or Apron.
   - **3D Assets:** Upload a full custom Blender `.glb`/`.gltf` court **and/or** place multiple `.glb` 3D props (bleachers, jeepneys, sari-sari store, scoreboard, floodlights, crowd cutouts) with live X/Y/Z Position, Rotation, and Scale controls.
4. Install into MBBL4K in one click:
   - **Option A (Chrome / Edge 1-click):** Click **Install to `mods/courts/`** and pick your `MBBL4K/mods/courts/` folder. Court Studio writes `court_manifest.json` + all textures & `.glb` models directly into `mods/courts/<court_id>/`.
   - **Option B (Any Browser / Shareable Mod):** Click **Export `.ZIP` Mod Pack** and drop `<court_id>.zip` directly into `MBBL4K/mods/courts/` (no need to unzip — Godot's `CourtModLoader` loads `.zip` and `.mbblcourt` packs directly!).
5. In-game, press **`F1`** to open the **Custom Court Switcher**, click **Rescan Mods**, and select your court to hot-swap immediately!

---

## Blender 3D Asset Guidelines (`.glb`)

Keep these exact regulation coordinates when exporting custom courts or props from Blender (**File → Export → glTF 2.0 (`.glb`)**, `+Y Up`, Apply Modifiers):

| Reference Point | Coordinate (Meters) | Notes |
| --- | --- | --- |
| Scale | `1 Blender Unit = 1 Meter` | Standard metric scale |
| Court Floor Plane | `Y = 0.0` | Regulation Jolt Physics floor sits flush at `Y = 0` |
| Playing Court Bounds | `X: -7.5 .. +7.5`, `Z: -7.0 .. +7.0` | `15m` wide × `14m` half-court length |
| Baseline | `Z = -7.0` | Hoop end |
| Half-Court Line | `Z = +7.0` | Camera / player start side |
| Rim Center | `(0.0, 3.05, -5.425)` | Regulation 10ft (`3.05m`) hoop is kept aligned automatically |
| Backboard Glass Face | `Z = -5.80` | `1.80m × 1.05m` centered at `Y = 3.40` |
| Top Banner Slot | `(0.0, 4.65, -8.54)` | `7.6m × 1.15m` |

> **Tip:** When uploading a **Full Custom 3D Court `.glb`**, click **Hide Procedural Env** on the **3D Assets** tab so the default Barangay roof/walls/benches don't clip with your custom stadium. Keep the regulation hoop unobstructed around `(0, 3.05, -5.425)` so bank shots, rim physics, and dunks stay 100% accurate.

---

## Mod Folder / `.zip` Structure

```text
mods/courts/
  my_custom_court/               # (or my_custom_court.zip / .mbblcourt)
    court_manifest.json          # Metadata, lighting, colors, asset paths, prop transforms
    textures/
      floor.png                  # Optional custom textures (.png / .jpg / .webp)
      key.png
      banner.png
      backboard.png
      apron.png
    models/
      my_arena.glb               # Optional full custom court mesh
    props/
      bleachers.glb              # Optional positioned 3D props
      jeepney.glb
```

MBBL4K automatically scans:
1. `<project>/mods/courts/` (when running inside Godot)
2. `<game_exe_folder>/mods/courts/` (exported Windows/Steam builds)
3. `%APPDATA%/Godot/app_userdata/MBBL4K/mods/courts/` (`user://mods/courts/`)
