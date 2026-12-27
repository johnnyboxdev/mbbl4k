# MBBL4K — Architecture & Design Brief (Unreal Engine 5 C++)

> Hand-off brief agreed during initial architecture planning so development starts cleanly from Day 1.

## 1. Vision & Scope
- **Original IP Basketball Game (Zero NBA teams/logos/ripped assets):** Built 100% cleanly for full ownership and future PC + Mobile publishing.
- **Visual Target:** **Semi-realistic (NBA 2K14-tier fidelity)** — crisp PBR skin/jersey textures, baked sunlight + lightweight dynamic shadows, forward/mobile-compatible shaders. **NOT** heavy ray-traced Lumen/Nanite — designed to run at **120+ FPS on PC** and **60 FPS on mid-range Mobile (Android/iOS)** with a lean download size (~400 MB – 1.5 GB).
- **Culture & World:** Custom **Pinoy streetball & basketball universe** — Barangay covered courts, street half-courts, pro arenas, custom voice commentator (Taglish / English), reusable Sequencer cutscenes, and an expandable walkable open-world hub ("GTA-lite" / Yakuza-density neighborhood).

## 2. Developer Machine & Environment
- **GPU:** NVIDIA RTX 4070 (great for UE5 Editor + local AI video-to-mocap for custom shooting forms & dribble moves).
- **Storage Note:** Install **Unreal Engine 5.4 or 5.5** and the `MBBL4K` UE5 project on **`E:` drive** (keep `C:` drive free).
- **Input:** Use **UE5 Enhanced Input** from Day 1 so the exact same C++ actions (`Move`, `Sprint`, `Shoot`, `Pass`, `Crossover`, `Defend`) work across **PC Gamepad, Keyboard/Mouse, and Mobile Touch Controls**.

## 3. Core Technical Pillars
1. **C++ Core + Thin Blueprints (Zero perf/file-size bloat):**
   - **C++ (`Source/MBBL4K/`):** Movement & dribble state machine, ballistic shot solver + rim-outcome math + Chaos rebound handoff, 5v5 AI brains & spacing, ratings/tendencies/stats, save serialization, and commentary priority queue.
   - **Thin Blueprints:** `ABP_HoopsChar` calling C++ `NativeThreadSafeUpdateAnimation()`, lightweight `UDataAsset` packs (`UJumpShotData`, `UDribblePackageData`, `UCourtData`), UMG HUD/menus, and Level Sequencer cutscenes.
   - **Small File Size Discipline:** Disable unused UE5 plugins, cap character textures at `512x512`–`1024x1024`, compress audio with Opus/Vorbis, and share Master Materials across characters.
2. **Hybrid Ball Physics (Why Gameplay Feels Crisp):**
   - **Dribbling:** Animation-driven (`AnimNotify` floor bounce synced to procedural curve + hand sockets) — never chaotic rigid-body dribbling.
   - **Shooting:** Compute shot outcome first (Shot Meter timing + defender contest % + rating) → solve exact ballistic arc to rim/backboard target → hand off to Chaos Physics **after** rim contact for realistic rebounds.
3. **Modular Animation Architecture (Built for Custom Shooting Forms!):**
   - **Single Unified Skeleton (`UE5 Manny/Quinn`):** Every player (male, female, tall, stocky, slim) shares one skeleton with **Morph Targets + Bone Scaling** for unlimited body variety.
   - **Upper/Lower Split:** Lower-body locomotion (UE5.4+ free **Epic Game Animation Sample / Motion Matching** or 8-way Stride-Warped BlendSpace) blended with plug-and-play upper-body DataAssets (`GatherTime`, `PeakReleaseTime`, `GreenWindowMs`, `BallReleaseOffset`).
   - **Legal & Custom Animation Sources:** Start with **Epic Game Animation Sample** + **Mixamo / CMU Mocap**, then expand with **user-recorded smartphone video → local RTX 4070 AI Video-to-Mocap (GVHMR → Blender → UE5 FBX)** so real-life shooting forms & crossovers drop straight into `UJumpShotData`.
4. **Custom Art Pipeline Compatibility:**
   - Support importing the developer's **own original** custom sculpted character heads/textures and original jersey designs into the in-game Character & Team Creator.

## 4. Strict Vertical-Slice Roadmap
- **Phase 1 — Addictive Shootaround Sandbox:** 1 Pinoy Barangay Half-Court, 1 player, 1 ball — crisp movement, dribbling/crossover, jump shot timing meter, ballistic hoop/swish/net shader, layup & dunk. *(Do not move to Phase 2 until shooting & dribbling feels great!)*
- **Phase 2 — 1v1 & 3v3 Half-Court Gameplay + AI:** Defense (contest, steal, block), passing, rebounds, AI defender & teammates, scoreboard & shot clock.
- **Phase 3 — Full 5v5 + Modular Character & Animation Creator:** Full court, pick-and-roll & spacing AI, fouls/OOB, morph-based character creator (male/female/custom builds), plug-and-play signature jumpshot/dribble packages (including phone-video mocap).
- **Phase 4 — Custom Voice Commentator & Sequencer Cutscenes:** Event-driven `UCommentarySubsystem` (Taglish/English play-by-play + dynamic player-name stitching) + reusable dynamic-actor Level Sequencer cutscenes.
- **Phase 5 — Pinoy Open-World Hub:** Dense walkable Barangay / City district (covered court, street court, shops, gym, NPCs) with seamless "Got Next" walk-up court entry.
