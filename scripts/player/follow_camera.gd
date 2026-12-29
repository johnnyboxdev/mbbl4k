class_name FollowCamera
extends Camera3D
## Dynamic NBA 2K / Broadcast camera that frames both the player and the Barangay hoop cleanly.
## Toggle between 2K Behind-Player and Broadcast Sideline with C (or Gamepad Back/Select).

signal camera_mode_changed(mode_name: String)

enum CameraMode {
	CAM_2K,
	CAM_BROADCAST,
}

var mode: CameraMode = CameraMode.CAM_2K
var input_blocked: bool = false
var player_ref: HoopsPlayer
var court_ref: BarangayCourt
var ball_ref: Basketball

var _shake_trauma: float = 0.0
var _initialized: bool = false
var _current_look: Vector3 = Vector3.ZERO


func setup(player: HoopsPlayer, court: BarangayCourt, ball: Basketball) -> void:
	player_ref = player
	court_ref = court
	ball_ref = ball
	fov = 52.0
	current = true
	camera_mode_changed.emit("2K CAM" if mode == CameraMode.CAM_2K else "BROADCAST CAM")


func set_camera_mode(new_mode: CameraMode) -> void:
	mode = new_mode
	camera_mode_changed.emit("2K CAM" if mode == CameraMode.CAM_2K else "BROADCAST CAM")


func add_shake(amount: float) -> void:
	_shake_trauma = clampf(_shake_trauma + amount, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if input_blocked:
		return
	if event.is_action_pressed("toggle_camera"):
		if mode == CameraMode.CAM_2K:
			set_camera_mode(CameraMode.CAM_BROADCAST)
		else:
			set_camera_mode(CameraMode.CAM_2K)


func _process(delta: float) -> void:
	if player_ref == null or court_ref == null:
		return

	var rim: Vector3 = court_ref.get_rim_position()
	var p_pos: Vector3 = player_ref.global_position
	var desired_pos: Vector3
	var desired_look: Vector3

	if mode == CameraMode.CAM_2K:
		# Classic 2K behind-the-arc view looking steadily at the player & rim (no post-bucket snap!).
		var desired_x: float = clampf(p_pos.x * 0.58, -4.6, 4.6)
		var desired_z: float = maxf(p_pos.z + 5.9, 1.6)
		var desired_y: float = 4.25 + clampf((desired_z - 3.0) * 0.14, 0.0, 1.15)
		desired_pos = Vector3(desired_x, desired_y, desired_z)
		desired_look = p_pos.lerp(Vector3(rim.x, 2.25, rim.z), 0.52)
	else:
		# Classic TV Broadcast angle from the right sideline looking across the half-court.
		var track_z: float = clampf(p_pos.z * 0.45 - 0.8, -3.5, 2.5)
		desired_pos = Vector3(13.2, 6.2, track_z)
		desired_look = Vector3(p_pos.x * 0.55, 1.45, lerpf(p_pos.z, rim.z, 0.42))

	if not _initialized:
		global_position = desired_pos
		_current_look = desired_look
		_initialized = true
	else:
		global_position = global_position.lerp(desired_pos, minf(delta * 5.8, 1.0))
		_current_look = _current_look.lerp(desired_look, minf(delta * 6.5, 1.0))

	if _shake_trauma > 0.001:
		var mag: float = _shake_trauma * _shake_trauma * 0.24
		global_position += Vector3(
			randf_range(-mag, mag),
			randf_range(-mag, mag),
			0.0
		)
		_shake_trauma = maxf(_shake_trauma - delta * 2.8, 0.0)

	look_at(_current_look, Vector3.UP)
