# MBBL4K — Architecture & Design Brief (Godot 4.8 / Typed GDScript)

> Living architecture brief updated after choosing **Godot 4.8 (Standard, Typed GDScript, Jolt Physics)** for fast iteration, tiny install/build footprint, native Blender `.glb` pipeline, and clean PC-first (Windows Steam + future Mac mini) → Mobile later shipping.

## 1. Vision & Scope
- **Original IP Basketball Game (Zero NBA teams/logos/ripped assets):** Built 100% cleanly for full ownership (MIT-licensed engine, 0% royalties) and publishing on **Windows PC (Steam)** first, **macOS (Apple Silicon Mac mini)** next, and **Mobile (Android/iOS)** down the line.
- **Visual Target:** **Semi-realistic (NBA 2K14–2K20 tier fidelity)** — crisp PBR skin/jersey textures, baked sunlight (`LightmapGI`) + lightweight dynamic shadows, clearcoat hardwood / Pinoy concrete court materials, AgX filmic tonemapping, and rewritten Godot 4.8 SSR. Designed to run at **120+ FPS on PC**, smoothly on **Apple Silicon**, and **60 FPS on mid-range Mobile** with a lean download size (~150 MB – 1 GB).
- **Culture & World:** Custom **Pinoy streetball & basketball universe** — Barangay covered courts, street half-courts, pro arenas, custom voice commentator (Taglish / English), reusable AnimationPlayer cutscenes, and an expandable walkable open-world hub ("GTA-lite" / Yakuza-density neighborhood).

## 2. Developer Machine & Environment
- **Engine:** **Godot 4.8 (Standard, Typed GDScript)** with **Jolt Physics** (default 3D physics engine) and **Forward+** renderer (with Mobile renderer compatibility in mind).
- **Dev Hardware:** NVIDIA RTX 4070 Windows PC (great for Godot 4.8 + Blender + local AI video-to-mocap for custom shooting forms & dribble moves), with native macOS builds compiled on a future Mac mini.
- **Storage Note:** Unzip Godot 4.8 (~120 MB) to `E:\Godot\` and keep `MBBL4K` on `E:` drive.
- **Input:** Unified Godot `InputMap` actions following the official **NBA 2K14 Xbox / PlayStation Pro-Stick & PC Keyboard** scheme (plus future Mobile Touch) — see [CONTROLS.md](CONTROLS.md) for the full active & reserved mapping table.

## 3. Core Technical Pillars
1. **Clean Typed GDScript Core + Data-Driven `.tres` Packs (Optional C++ GDExtension if ever needed):**
   - **Core Gameplay (`scripts/`):** Movement & dribble state machine, ballistic shot solver + timing/contest evaluator + Jolt Physics rebound handoff, 5v5 AI brains & spacing, ratings/tendencies/stats, save serialization, and commentary priority queue.
   - **Modular Resource Packs (`data/resources/` & `data/packs/`):** Plug-and-play Godot `Resource` packs (`JumpShotData`, `DribblePackageData`, `CourtData`) edited as human-readable `.tres` files.
   - **Small File Size Discipline:** Cap character textures at `512x512`–`1024x1024`, use Ogg Vorbis/Opus audio, share base materials/shaders across characters, and keep scenes modular.
2. **Hybrid Ball Physics (Why Gameplay Feels Crisp):**
   - **Dribbling:** Animation/phase-driven bounce curve synced to hand sockets & court floor — never chaotic rigid-body dribbling.
   - **Shooting:** Compute shot outcome first (Shot Meter timing + defender contest % + rating) → solve exact ballistic arc to rim/backboard target → hand off to **Jolt Physics** (`RigidBody3D`) for realistic rim bounces & rebounds (with clean swish pass-through on green releases).
3. **Modular Animation Architecture (Built for Custom Shooting Forms!):**
   - **Single Unified Rig (Blender `.glb`):** Every player (male, female, tall, stocky, slim) shares one humanoid skeleton with **Blend Shapes (Morph Targets) + Bone Scaling** for unlimited body variety.
   - **Upper/Lower Split:** Godot `AnimationTree` (8-way locomotion BlendSpace2D + bone-filtered upper-body layer + Godot 4.8 native `IKModifier3D` for foot planting and ball/hand alignment) driven by plug-and-play `JumpShotData` (`gather_time`, `peak_release_time`, `green_window_ms`, `ball_release_offset`).
   - **Legal & Custom Animation Sources:** Start with procedural/Mixamo/CMU mocap, then expand with **user-recorded smartphone video → local RTX 4070 AI Video-to-Mocap (GVHMR → Blender → `.glb`)** so real-life shooting forms & crossovers drop straight into `JumpShotData`.
4. **Custom Art Pipeline Compatibility:**
   - Direct Blender `.glb` / `.blend` import for original sculpted character heads, jerseys, and Pinoy Barangay court props.

## 4. Strict Vertical-Slice Roadmap
- **Phase 1 — Addictive Shootaround Sandbox:** 1 Pinoy Barangay Half-Court, 1 player, 1 ball — crisp movement, dribbling/crossover, jump shot timing meter, ballistic hoop/swish/net shader, layup & dunk. *(Do not move to Phase 2 until shooting & dribbling feels great!)*
- **Phase 2 — 1v1 & 3v3 Half-Court Gameplay + AI:** Defense (contest, steal, block), passing, rebounds, AI defender & teammates, scoreboard & shot clock.
- **Phase 3 — Full 5v5 + Modular Character & Animation Creator:** Full court, pick-and-roll & spacing AI, fouls/OOB, morph-based character creator (male/female/custom builds), plug-and-play signature jumpshot/dribble packages (including phone-video mocap).
- **Phase 4 — Custom Voice Commentator & Cutscenes:** Event-driven commentary manager (Taglish/English play-by-play + dynamic player-name stitching) + reusable dynamic-actor `AnimationPlayer` camera cutscenes.
- **Phase 5 — Pinoy Open-World Hub:** Dense walkable Barangay / City district (covered court, street court, shops, gym, NPCs) with seamless "Got Next" walk-up court entry.
