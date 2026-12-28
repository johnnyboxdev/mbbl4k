class_name JumpShotData
extends Resource
## Modular signature jump-shot package (.tres).
## Designed so future Blender/mocap shooting forms plug straight in with custom timing & release height.

@export var display_name: String = "Classic Pinoy J"
@export var description: String = "Balanced high-arc jumper with smooth gather."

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
