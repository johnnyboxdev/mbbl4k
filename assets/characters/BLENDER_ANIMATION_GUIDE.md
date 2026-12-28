# MBBL4K Player #14 — Blender Animation & Godot 4.8 Guide

Everything you need to start animating our Pinoy `#14` (**Bario Pogi**) streetball player right away — already rigged to **Godot 4.8's exact `SkeletonProfileHumanoid` bone hierarchy** so there are zero import conflicts!

---

## 1. Files in This Folder

| File | What it is |
| :--- | :--- |
| `mbbl4k_player14.glb` | **Ready-to-use rigged 3D character** (`1.85m`, 34 Godot humanoid deform bones, yellow `#14 BARIO POGI` jersey, royal blue shorts, black right shooting sleeve, Pinoy white/blue rubber *tsinelas*, and 2 starter animations: `Idle_Ready` & `Jumper_Sample`). Works directly in **both Blender and Godot 4.8**. |
| `open_in_blender.bat` | **Windows 1-click launcher** — auto-detects Blender, imports `mbbl4k_player14.glb`, builds Foot IK + Knee Poles + Reference Basketball, and saves `mbbl4k_player14.blend` ready in Pose Mode. |
| `open_in_blender.command` | **macOS / Linux 1-click launcher** (same as above). |
| `setup_blender_rig.py` | The Blender 4.x Python setup script used by the launchers (can also be run manually inside Blender's **Scripting** tab). |

---

## 2. Quick Start in Blender (2 Ways)

### Option A — 1-Click Full Animator Rig (Recommended!)
1. Double-click **`open_in_blender.bat`** (Windows) or **`open_in_blender.command`** (macOS).
   - *(Or open Blender → **Scripting** tab → **Open** → select `setup_blender_rig.py` → click **Run Script** ▶.)*
2. Blender automatically imports `#14`, builds **Foot IK** + **Knee Pole** controls + a regulation **Reference Basketball**, switches to **Pose Mode**, and saves **`mbbl4k_player14.blend`** in this folder.
3. Press **`Spacebar`** to preview `Idle_Ready` immediately!

### Option B — Direct `.glb` Import (Zero Scripts)
1. Open Blender → **File → Import → glTF 2.0 (.glb/.gltf)** → choose `mbbl4k_player14.glb`.
2. Select `MBBL4K_Rig`, switch to **Pose Mode** (`Ctrl + Tab`), and start posing!

---

## 3. Animator Controls (Pose Mode)

When using the full rig (`setup_blender_rig.py` / `mbbl4k_player14.blend`):

- **Bone Collections** *(Properties → Object Data 🦴 → Bone Collections)*:
  - **`Controls`** — Non-deform animator helpers (`Root_CTRL`, `IK_Foot_L`, `IK_Foot_R`, `Pole_Knee_L`, `Pole_Knee_R`). Because `use_deform = False`, they are **automatically stripped** when exporting for Godot!
  - **`Deform (Godot)`** — All 34 Godot `SkeletonProfileHumanoid` bones (`Hips`, `Spine`, `Chest`, `UpperChest`, `Neck`, `Head`, arms, hands, fingers, legs, feet, toes).
- **Toggle Foot IK On / Off (`IK_Foot_Enable`)**:
  - Select `MBBL4K_Rig`, press **`N`** to open the right sidebar → **Item → Properties → `IK_Foot_Enable`**:
    - **`0.0` (FK Mode):** Plays the imported `Idle_Ready` and `Jumper_Sample` clips cleanly.
    - **`1.0` (Foot IK ON):** Locks both *tsinelas* flat to `IK_Foot_L` and `IK_Foot_R`! Move **`Hips`** down (`G` then `Z`) and the knees bend naturally while the slippers stay glued to the court! Aim the knees using **`Pole_Knee_L`** / **`Pole_Knee_R`**.
- **Reference Basketball (`Basketball_Ref`)**:
  - Select `Basketball_Ref` → **Constraints** tab → **`Hold_RightHand` (`Child Of`)**:
    - Set **Influence = `1.0`** to hold the ball in the right hand while posing jumpers, dunks, or gathers.
    - Set **Influence = `0.0`** to animate the ball freely (e.g., bouncing to the floor during a crossover).
    - *(Note: Don't export `Basketball_Ref` to Godot — MBBL4K spawns its own physics `Basketball` attached to the player's hand!)*

---

## 4. Creating Your Own NBA 2K-Style Animations

1. Switch the bottom timeline editor to **Dope Sheet → Action Editor**.
2. Click **New** (`+` button) and name your animation cleanly — e.g.:
   - `Crossover_R_to_L`
   - `BehindBack_L_to_R`
   - `Jumper_KobeFade`
   - `Layup_FingerRoll_R`
   - `Dunk_Windmill`
3. Press **`A`** (select all bones) → **`Alt + R`** & **`Alt + G`** to reset to clean A-Pose on Frame `1`.
4. Turn on **Auto Keying** (the small record dot `●` on the timeline) and set keyframes at `30 fps`!
5. When done with an animation, click **Push Down** (or **Stash**) in the Action Editor so it gets saved as an **NLA Track** — that way **every animation you make exports together inside one `.glb`!**

---

## 5. Exporting Back to Godot 4.8 (Zero Conflicts!)

1. In Object Mode, select **`MBBL4K_Rig`** and **`Player14_Mesh`** *(do NOT select `Basketball_Ref` or `Court_Floor_Ref`)*.
2. Go to **File → Export → glTF 2.0 (.glb/.gltf)** and use these exact settings:
   - **Format:** `glTF Binary (.glb)`
   - **Include:** ✅ `Selected Objects`
   - **Transform:** ✅ `+Y Up`
   - **Data → Armature:**
     - ✅ **`Export Deformation Bones Only`** *(CRITICAL — keeps IK controls out of Godot!)*
   - **Animation:**
     - ✅ `Animation`
     - **Animation Mode:** `Actions` *(or `NLA Tracks`)*
     - ✅ `Bake All Object Animations` / `Always Sample Animations` *(CRITICAL so Foot IK motion gets baked into the deform leg bones for Godot!)*
     - **Sampling Rate:** `1` (full 30fps smoothness)
3. Drop the exported `.glb` into `assets/characters/` in Godot 4.8!

### Verifying in Godot 4.8
1. Double-click `mbbl4k_player14.glb` in Godot's FileSystem dock to open the **Advanced Import Settings**.
2. Click `Skeleton3D` → **Retarget → Bone Map** → **New BoneMap** → set **Profile** to **`SkeletonProfileHumanoid`**.
3. Every single bone (`Hips`, `Spine`, `Chest`, `UpperChest`, `Neck`, `Head`, `Left/RightShoulder`, `UpperArm`, `LowerArm`, `Hand`, fingers, `UpperLeg`, `LowerLeg`, `Foot`, `Toes`) will light up **green automatically**!
4. Click **Reimport** — your character and every custom Blender animation are now 100% live in MBBL4K!
