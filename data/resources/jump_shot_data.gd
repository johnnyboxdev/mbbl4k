class_name JumpShotData
extends Resource
## Modular NBA 2K14-style split Base + Release signature jump-shot package (.tres).
## Separates Lower-Body Base (footwork, dip depth, jump elevation, sweep-and-sway) from
## Upper-Body Release (set-point height, elbow tuck, release cue, gooseneck hold) so every
## signature jumper feels and looks unmistakably distinct.

@export var display_name: String = "Classic Pinoy J"
@export var description: String = "Balanced high-arc jumper with smooth gather."

@export_group("Timing & Arc")
## Time from pressing shoot until jump launch begins (seconds).
@export_range(0.08, 0.45, 0.01) var gather_time: float = 0.16

## Ideal green-release timestamp from button press (seconds).
@export_range(0.32, 0.95, 0.01) var peak_release_time: float = 0.56

## Auto-release safety ceiling if player holds too long (seconds).
@export_range(0.55, 1.35, 0.01) var max_hold_time: float = 0.88

## Half-width of the pure-GREEN swish window in milliseconds (±ms around peak).
@export_range(18.0, 85.0, 1.0) var green_window_ms: float = 42.0

## Half-width of the GOOD (makeable rim/bank) window in milliseconds (±ms around peak).
@export_range(50.0, 180.0, 1.0) var good_window_ms: float = 115.0

## Vertical jump height during the jump shot (meters).
@export_range(0.25, 0.95, 0.01) var jump_height: float = 0.52

## Extra arc clearance above the rim or release point (meters).
@export_range(0.85, 2.40, 0.05) var arc_clearance_above_rim: float = 1.45

## Local offset from player's root where the ball releases at peak (meters: X=right, Y=up, Z=-forward).
@export var ball_release_offset: Vector3 = Vector3(0.14, 2.28, -0.22)

## Backspin speed applied to the basketball on release (radians/sec).
@export_range(6.0, 24.0, 0.5) var backspin_rad_sec: float = 15.0

@export_group("2K14 Lower-Body Base")
@export var base_name: String = "Base 38 (Balanced)"
## How deeply the hips/knees dip during gather load (meters).
@export_range(0.08, 0.24, 0.01) var gather_dip_depth: float = 0.16
## Mid-air sweep-and-sway forward foot kick & upper torso counter-relax (radians).
@export_range(0.0, 0.35, 0.01) var sweep_sway_kick: float = 0.14
## True = crisp 2-foot hop gather; False = smooth 1-2 step rhythm gather.
@export var hop_gather: bool = true

@export_group("2K14 Upper-Body Release")
@export var release_name: String = "Release 27 (Classic)"
## Shoulder lift angle at set-point peak (radians: ~1.45 quick brow, ~1.65 textbook, ~1.92 Kobe high-point).
@export_range(1.30, 2.05, 0.02) var set_point_shoulder_x: float = 1.64
## Elbow flexion at set-point (radians: ~1.50 tight L, ~1.26 high overhead).
@export_range(1.10, 1.65, 0.02) var elbow_tuck: float = 1.48
## Follow-through gooseneck hold duration after release (seconds).
@export_range(0.22, 0.58, 0.02) var followthrough_hold: float = 0.36
