# MBBL4K Custom Jumpshot Import Guide

You can import unlimited unique jumpshots into MBBL4K — each with its own form, jump arc, shooting hand, and green release timing — with **zero per-frame performance overhead** (analysis and sidecar loading run once when a clip is selected).

---

## Option 1: Zero-Setup `.glb` Import (Fastest)

Use the upgraded Blender addon (`tools/blender/mbbl4k_anim_prep.py` v0.5.0):

1. Open your rigged character `.blend` file in Blender.
2. Click **Add / Rebuild Ball Bone** (creates deform `Ball_Bone` + bone-parented `MBBL4K_Basketball`).
3. Create your jumpshot Action (preset: **Jumpshot Form**, 30 FPS).
4. During gather → set-point → release, click **Follow R** (or **Follow L** for a lefty shot) and **Snap to Hand** so `Ball_Bone` stays glued to the shooting palm.
5. On the exact frame the ball leaves the fingertips, stamp the **`release`** marker (and optionally `gather`, `set_point`, and `follow_through`).
   - Switch `Ball_Bone` to **Free** after release if you animate ball launch/follow-through, or let Godot launch from the exact fingertips coordinate automatically!
6. Click **Export GLB for Godot**.
   - Single shot: `assets/animations/jumpshot_curry.glb`
   - Multi-shot pack: push multiple Actions to NLA and export `assets/animations/jumpshots_pack.glb`.
7. In Godot: press **`F2`** → **Rescan** → select your clip under **Jump Shot Form**.
   - Godot automatically reads `gather` / `release` markers (or auto-detects the peak wrist frame if no markers exist) and syncs the shot meter's GREEN line to that exact frame!

---

## Option 2: Optional `.jumpshot.json` Sidecar Override

Drop a `.jumpshot.json` file next to any `.glb`, `.gltf`, or `.tres` animation to override timing, handedness, arc height, green window, or link Fadeaway / Stepback variant clips.

**File lookup order (first match wins):**
1. `<same_folder>/<ActionName>.jumpshot.json` (single clip)
2. `<same_folder>/<file_stem>.jumpshot.json` (single clip OR multi-clip pack via `"clips": { ... }`)

See `example_jumpshot.jumpshot.json.example` in this folder for every supported field.

### Supported Fields
- `display_name` — Optional friendly name
- `shooting_hand` — `"right"` or `"left"` (auto-detected if omitted)
- `fps` / `start_frame` — Defaults: `30` / `1` (used to convert frame fields to seconds)
- `gather_frame`, `set_point_frame`, `release_frame`, `follow_through_frame` (or `*_time` in seconds)
- `green_window_ms`, `good_window_ms` — Timing difficulty overrides
- `arc_clearance`, `backspin`, `jump_height` — Ball flight & jump arc tuning
- `ball_offset` — `[x, y, z]` palm offset (meters) for clips without `Ball_Bone`
- `fadeaway_clip`, `stepback_clip` — Optional variant clip names in the same `.glb`/model (or `model:...` / `extglb:...` IDs)

---

## Authentic 2K Release Behavior

- **Smooth Dribble → Gather Blend:** Pressing Shoot smoothly crossfades the skeleton (`0.09s`) and blends the ball from its dribble spot into the hands (`0.11s`) — zero teleport snaps!
- **Released EARLY:** Grades Early on the meter, briskly finishes the last split-second (`1.4x`) up to the `release` frame so the ball always leaves the fingertips visually.
- **Released GREEN:** Launches right off the fingertips on the exact `release` marker.
- **Held LATE:** Slows into a subtle apex hang-time hitch (`0.22x`) right past release until you let go or hit the ceiling.
- **Shot Anim Speed Slider (`F2`):** Scales both the animation and the shot meter together so they never desync.
