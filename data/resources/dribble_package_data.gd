class_name DribblePackageData
extends Resource
## Modular dribble package (.tres) controlling bounce rhythm, crossover burst, and ball handling feel.

@export var display_name: String = "Barangay Street Handle"

## Base dribble bounces per second while jogging.
@export_range(1.2, 3.5, 0.05) var dribble_hz_jog: float = 1.85

## Faster dribble cadence while sprinting.
@export_range(1.8, 4.2, 0.05) var dribble_hz_sprint: float = 2.45

## Hand bounce peak height above the floor (meters).
@export_range(0.75, 1.20, 0.01) var hand_height: float = 0.96

## Side offset from torso center for dribbling hand (meters).
@export_range(0.25, 0.55, 0.01) var hand_side_offset: float = 0.38

## Forward offset in front of torso for dribbling hand (meters).
@export_range(0.20, 0.55, 0.01) var hand_forward_offset: float = 0.34

## Duration of a crossover move (seconds).
@export_range(0.14, 0.40, 0.01) var crossover_duration: float = 0.24

## Lateral burst impulse speed during a crossover (m/s).
@export_range(1.5, 6.5, 0.1) var crossover_burst_speed: float = 4.4

## Movement speed multiplier while dribbling.
@export_range(0.8, 1.25, 0.01) var speed_multiplier: float = 1.0
