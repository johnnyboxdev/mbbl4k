# MBBL4K — Input Mapping & Control Scheme Specification (NBA 2K14 Pro-Stick)

> Canonical control reference for **MBBL4K** across **Xbox (XInput)**, **PlayStation**, **PC Keyboard**, and future **Mobile Touch**.
> Includes both **active Phase 1 Shootaround controls** and **reserved Phase 2–5 controls** (Off-Ball, Defense, Icon Pass, Playcalling, Open-World Hub) so every future feature plugs into a conflict-free scheme.

**Status Legend:**
- `✅ Active` — Implemented and playable now (Phase 1)
- `🟡 Bound` — Already registered in `scripts/core/input_setup.gd`, gameplay wired in Phase 2+
- `⬜ Planned` — Reserved for Phase 2–5

---

## 1. Offense (With the Ball)

| Action | Xbox | PlayStation | PC Keyboard | Godot Action (`InputMap`) | Status |
|---|---|---|---|---|---|
| **Move Player** | Left Stick | Left Stick | Arrow Keys | `move_left/right/forward/back` | ✅ Active |
| **Pro-Stick** *(Flick = Dribble/Jab, Hold = Shoot/Finish)* | Right Stick | Right Stick | `J` / `L` / `I` / `K` | `rs_left/right/up/down` | ✅ Active |
| **Shoot (Hold) / Pump Fake (Quick Tap)** | `X` | `Square` | `D` / Left Click | `shoot` | ✅ Active |
| **Pass** *(calls ball back in solo practice)* | `A` | `Cross` | `Spacebar` | `pass_ball` | ✅ Active *(Pass AI in Phase 2)* |
| **Bounce Pass** *(Hold = Fake Pass; `LT` + Tap = Flashy Pass)* | `B` | `Circle` | `C` | `bounce_pass` (+ `modifier_lt`) | 🟡 Bound |
| **Post Up** *(Hold to back down)* | `Y` (Hold) | `Triangle` (Hold) | `E` (Hold) | `post_up` | ✅ Active *(Post moves expand in Phase 2)* |
| **Alley-Oop Pass / Putback** | `LT` + `X` *(or `Y` on fast break)* | `L2` + `Square` | `Ctrl` + `D` | `modifier_lt` + `shoot` | ⬜ Planned (Phase 2) |
| **Sprint / Turbo** *(Dunk & Stepback modifier)* | `RT` | `R2` | `Shift` | `sprint` | ✅ Active |
| **Isomotion / Protect Ball / Modifier** | `LT` | `L2` | `Ctrl` | `modifier_lt` | ✅ Active |
| **Call for Screen (Pick & Roll)** | `LB` | `L1` | *(TBD)* | `call_screen` | 🟡 Bound (Phase 2/3) |
| **Icon Pass** *(Hold/Tap → tap teammate icon `A/B/X/Y/LB`)* | `RB` | `R1` | `Q` | `icon_pass` | 🟡 Bound (Phase 2/3) |
| **Call Play / Freelance** *(Phase 1: Swap Jumpshot Pack)* | `D-Pad ← / →` | `D-Pad ← / →` | `Tab` | `swap_jumpshot` *(Play menu in Phase 3)* | ✅ Active (Phase 1) / ⬜ Playcalling (Phase 3) |

---

## 2. Pro-Stick (Right Stick) Complete Matrix

Right Stick uses a fast **Flick-vs-Hold** detector (`< 0.135s` = Flick; `≥ 0.135s` = Hold on perimeter; `≥ 0.085s` = Hold when driving close to the rim).

### A. Live Dribble — Flicks (`< 0.135s`)
| Right Stick Direction | Modifier | Move | Status |
|---|---|---|---|
| **Flick Left / Right** *(ball on SAME hand)* | None | **Hesitation** *(high hang dribble)* | ✅ Active |
| **Flick Left / Right** *(ball on OPPOSITE hand)* | None | **Crossover** *(snaps ball across to that hand)* | ✅ Active |
| **Flick Up** | None | **In-and-Out** *(whips inward & back outside, same hand)* | ✅ Active |
| **Flick Down** | None | **Behind-the-Back** *(wraps behind hips to opposite hand)* | ✅ Active |
| **Flick Down** | Hold `RT` (Turbo) | **Stepback Dribble** *(hop-back escape, keeps dribble alive)* | ✅ Active |
| **Quarter/Half-Circle Spin** | None | **Spin Move** | ⬜ Planned (Phase 2/3) |

### B. Triple-Threat (Standing Before Dribbling) — Flicks
| Right Stick Direction | Move | Status |
|---|---|---|
| **Flick Left / Right** | **Jab Step** *(left / right lunge without burning dribble)* | ✅ Active |
| **Flick Up / Down** | **Pump Fake** *(also available anytime via quick tap of `X`)* | ✅ Active |

### C. Perimeter — Holds (`≥ 0.135s`)
| Right Stick Direction | Context / Modifier | Shot Type | Status |
|---|---|---|---|
| **Hold Up** | Perimeter / Midrange | **Bank Shot** *(Tim Duncan off the glass!)* | ✅ Active |
| **Hold Down** | Standing, no `RT` | **Regular Jump Shot** | ✅ Active |
| **Hold Down** | Moving or holding `RT` | **Stepback Jumper** *(hops backward into jumper)* | ✅ Active |
| **Hold Left / Right** | Perimeter / Post | **Left / Right Fadeaway Jumper** | ✅ Active |
| **Hold Down** *(while driving near paint)* | No `RT` | **Floater / Runner** | ⬜ Planned (Phase 2) |

### D. Driving Near Rim — Holds (`≥ 0.085s`, moving toward hoop)
| Right Stick Direction | No `RT` (Layups) | Holding `RT` Turbo (Dunks) | Status |
|---|---|---|---|
| **Hold Up** | **Standard Layup** | **Two-Hand Dunk** | ✅ Active |
| **Hold Up + Left** | **Left-Hand Layup** | **Left-Hand Dunk** | ✅ Active |
| **Hold Up + Right** | **Right-Hand Layup** | **Right-Hand Dunk** | ✅ Active |
| **Hold Down** *(mid-air / gather)* | **Reverse / Euro-Step Layup** | **Flashy / 360 Dunk** | ⬜ Planned (Phase 2/3) |

### E. Post Up (`Hold Y` / `E`) — Holds & Flicks
| Input | Move | Status |
|---|---|---|
| **Left Stick** | Back down defender slowly | ✅ Active |
| **Hold RS Left / Right** | **Post Fadeaway** | ✅ Active |
| **Hold RS Up** | **Post Bank / Hook Shot** | ✅ Active *(Hook animation in Phase 2)* |
| **Tap `X`** | **Post Pump Fake / Up-and-Under setup** | ✅ Active |
| **RS Spin / Flick toward baseline** | **Post Spin / Dropstep** | ⬜ Planned (Phase 2) |

---

## 3. Offense (Off-Ball — Phase 2 & 3)

| Action | Xbox | PlayStation | PC Keyboard | Status |
|---|---|---|---|---|
| **Move / Cut** | Left Stick | Left Stick | Arrow Keys | ⬜ Planned (Phase 2) |
| **Sprint** | `RT` | `R2` | `Shift` | ⬜ Planned (Phase 2) |
| **Call for Pass** | `A` | `Cross` | `Spacebar` | ⬜ Planned (Phase 2) |
| **Call for Alley-Oop** | `Y` (double-tap) | `Triangle` (double-tap) | `E` (double-tap) | ⬜ Planned (Phase 3) |
| **Set Off-Ball Screen** | `B` (Hold) | `Circle` (Hold) | `C` (Hold) | ⬜ Planned (Phase 2) |
| **Post Up Off-Ball** | `LT` (Hold) | `L2` (Hold) | `Ctrl` (Hold) | ⬜ Planned (Phase 3) |

---

## 4. Defense (Phase 2 & 3)

| Action | Xbox | PlayStation | PC Keyboard | Godot Action (`InputMap`) | Status |
|---|---|---|---|---|---|
| **Move Defender** | Left Stick | Left Stick | Arrow Keys | `move_*` | ⬜ Planned (Phase 2) |
| **Hands Up / Contest / Mirror** | Right Stick | Right Stick | `J` / `L` / `I` / `K` | `rs_*` | ⬜ Planned (Phase 2) |
| **Block / Rebound** | `Y` | `Triangle` | `E` | `post_up` *(context-shared)* | ⬜ Planned (Phase 2) |
| **Steal / Reach-In** | `X` | `Square` | `D` | `shoot` *(context-shared)* | ⬜ Planned (Phase 2) |
| **Take Charge / Flop** | `B` (Hold) | `Circle` (Hold) | `C` (Hold) | `bounce_pass` *(context-shared)* | ⬜ Planned (Phase 2) |
| **Switch Player (Nearest to Ball)** | `A` | `Cross` | `Spacebar` | `pass_ball` *(context-shared)* | ⬜ Planned (Phase 2) |
| **Icon Switch** *(tap player icon)* | `RB` | `R1` | `Q` | `icon_pass` | 🟡 Bound (Phase 2/3) |
| **Intense-D (Lockdown Stance)** | `LT` (Hold) | `L2` (Hold) | `Ctrl` (Hold) | `modifier_lt` | ⬜ Planned (Phase 2) |
| **Sprint** | `RT` | `R2` | `Shift` | `sprint` | ⬜ Planned (Phase 2) |
| **Call Double Team** | `LB` (Hold) | `L1` (Hold) | *(TBD)* | `call_screen` | 🟡 Bound (Phase 3) |
| **Intentional Foul** | `Back` / `View` (Hold) | `Select` / `Touchpad` | *(TBD)* | *(Phase 3)* | ⬜ Planned (Phase 3) |

---

## 5. Sandbox, Camera, System & Future Open-World Hub

| Action | Xbox | PlayStation | PC Keyboard | Godot Action | Status |
|---|---|---|---|---|---|
| **Swap Signature Jumpshot Pack** *(Phase 1)* | `D-Pad ← / →` | `D-Pad ← / →` | `Tab` | `swap_jumpshot` | ✅ Active |
| **Toggle Camera (`2K CAM` / `BROADCAST`)** | `D-Pad ↑` or `Back` | `D-Pad ↑` or `Select` | `V` | `toggle_camera` | ✅ Active |
| **Quick Reset Ball to Hand** *(Phase 1)* | `D-Pad ↓` | `D-Pad ↓` | `R` | `reset_ball` | ✅ Active |
| **Toggle Fullscreen** | — | — | `F11` / `Alt + Enter` | *(Handled in `main.gd`)* | ✅ Active |
| **Custom Court Switcher / Mod Loader** | — | — | `F1` | *(Handled in `main.gd`)* | ✅ Active |
| **Pause Menu** | `Start` / `Menu` | `Options` | `Esc` | *(Phase 2)* | ⬜ Planned (Phase 2) |
| **Hub Interact / "Got Next" Walk-Up** | `A` | `Cross` | `Spacebar` / `E` | `pass_ball` | ⬜ Planned (Phase 5) |

---

## 6. Future Mobile Touch Mapping Notes (Android / iOS)
Because all gameplay reads unified Godot `InputMap` actions rather than raw hardware keys:
- **Left Virtual Joystick** (Godot 4.8 built-in) → drives `move_*` + outer ring triggers `sprint`.
- **Right Action Cluster** → Shoot/Hold button (`shoot`), Pass (`pass_ball`), Post/Block (`post_up`), plus a compact **Swipe/Flick Pro-Stick Pad** driving `rs_*` so crossovers, behind-the-back, and bank shots work on mobile too!
