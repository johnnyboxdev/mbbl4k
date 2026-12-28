class_name CourtData
extends Resource
## Modular court specification (.tres) so Barangay, street, and pro courts share clean regulation math.

@export var court_name: String = "Barangay Covered Half-Court"
@export var rim_position: Vector3 = Vector3(0.0, 3.05, -5.425)
@export var rim_radius: float = 0.2286
@export var three_point_radius: float = 6.75
@export var corner_three_x: float = 6.60
@export var court_half_width: float = 7.5
@export var baseline_z: float = -7.0
@export var halfcourt_z: float = 7.0
@export var key_half_width: float = 2.45
@export var free_throw_z: float = -1.20


func is_three_pointer(world_pos: Vector3) -> bool:
	var dx: float = absf(world_pos.x - rim_position.x)
	var dz: float = world_pos.z - rim_position.z
	if dz < 0.85:
		return dx >= corner_three_x
	var dist_2d: float = Vector2(world_pos.x - rim_position.x, dz).length()
	return dist_2d >= three_point_radius
