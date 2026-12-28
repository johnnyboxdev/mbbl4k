class_name HoopsCharacterRig
extends Node3D
## 18-joint articulated athletic basketball character rig (non-blocky stylized proportions).
## Uses anatomically verified joint rotations (bending knees, ankles, hips, spine, neck,
## shoulders, elbows, and wrists) so every basketball move reads cleanly before swapping
## in a Blender .glb Skeleton3D later.
##
## Coordinate convention (character faces -Z, right is +X, up is +Y):
## - Hanging limbs (0, -1, 0): +rot.x swings FORWARD (-Z), -rot.x swings BACKWARD (+Z).
##   -> Thigh forward = +X, Knee bend (backward) = -X, Ankle flat compensation = +X.
##   -> Shoulder raise forward/up = +X, Elbow bend (forward/up) = +X, Wrist flick = +X.
## - Upright spine (0, +1, 0): -rot.x leans FORWARD (-Z), +rot.x leans BACKWARD (+Z).

const PELVIS_STAND_Y: float = 0.96

# Skeleton joint hierarchy
var pelvis: Node3D
var spine_lower: Node3D
var spine_upper: Node3D
var neck: Node3D
var head: Node3D

var l_shoulder: Node3D
var l_elbow: Node3D
var l_wrist: Node3D
var l_hand_socket: Marker3D

var r_shoulder: Node3D
var r_elbow: Node3D
var r_wrist: Node3D
var r_hand_socket: Marker3D

var l_hip: Node3D
var l_knee: Node3D
var l_ankle: Node3D

var r_hip: Node3D
var r_knee: Node3D
var r_ankle: Node3D

var _walk_cycle: float = 0.0
var _idle_breath: float = 0.0


func _ready() -> void:
	_build_athletic_rig()


func get_right_hand_world_pos() -> Vector3:
	if r_hand_socket != null:
		return r_hand_socket.global_position
	return global_position + Vector3(0.25, 1.1, -0.3)


func get_left_hand_world_pos() -> Vector3:
	if l_hand_socket != null:
		return l_hand_socket.global_position
	return global_position + Vector3(-0.25, 1.1, -0.3)


func get_two_hand_ball_world_pos() -> Vector3:
	return (get_right_hand_world_pos() + get_left_hand_world_pos()) * 0.5


func get_shooting_hand_world_pos() -> Vector3:
	if r_hand_socket != null:
		# Ball sits cleanly on fingertips/palm above the cocked shooting wrist.
		return r_hand_socket.global_position + Vector3(0.0, 0.11, 0.0)
	return global_position + Vector3(0.14, 2.25, -0.22)


func update_pose(delta: float, anim: Dictionary) -> void:
	if pelvis == null:
		return

	_idle_breath += delta * 2.4

	var state: int = int(anim.get("state", 0))
	var has_ball: bool = bool(anim.get("has_ball", true))
	var horiz_speed: float = float(anim.get("horiz_speed", 0.0))
	var sprint_ratio: float = clampf(horiz_speed / 7.25, 0.0, 1.0)
	var dribble_hand: float = float(anim.get("dribble_hand", 1.0))
	var dribble_phase: float = float(anim.get("dribble_phase", 0.0))
	var is_triple_threat: bool = bool(anim.get("is_triple_threat", false))
	var is_posting_up: bool = bool(anim.get("is_posting_up", false))
	var is_protecting: bool = bool(anim.get("is_protecting", false))
	var move_t: float = float(anim.get("move_t", 0.0))
	var jab_side: float = float(anim.get("jab_side", 1.0))
	var pump_t: float = float(anim.get("pump_t", 0.0))
	var shot_lift_t: float = float(anim.get("shot_lift_t", 0.0))
	var shot_kind: int = int(anim.get("shot_kind", 0))
	var fade_lean: float = float(anim.get("fade_lean", 0.0))
	var drive_t: float = float(anim.get("drive_t", 0.0))
	var finish_hand: int = int(anim.get("finish_hand", 0))
	var jump_y: float = float(anim.get("jump_y", 0.0))

	# Advance athletic run cycle smoothly when moving on the court.
	if horiz_speed > 0.22 and state == HoopsPlayer.PlayerState.FREE_MOVE:
		var cycle_speed: float = lerpf(6.5, 13.8, sprint_ratio)
		_walk_cycle = fposmod(_walk_cycle + delta * cycle_speed, TAU)
	else:
		# Smoothly return cycle toward neutral stance.
		_walk_cycle = lerp_angle(_walk_cycle, 0.0, minf(delta * 9.0, 1.0))

	# Target joint transforms (default: athletic ready stance with slight knee bend!)
	var pelvis_y: float = PELVIS_STAND_Y - 0.04
	var pelvis_rot := Vector3.ZERO
	var spine_low_rot := Vector3(-0.08, 0.0, 0.0)
	var spine_up_rot := Vector3(-0.08, 0.0, 0.0)
	var head_rot := Vector3(0.08, 0.0, 0.0)

	var l_hip_rot := Vector3(0.20, 0.0, -0.05)
	var l_knee_rot := Vector3(-0.38, 0.0, 0.0)
	var l_ankle_rot := Vector3(0.18, 0.0, 0.0)

	var r_hip_rot := Vector3(0.20, 0.0, 0.05)
	var r_knee_rot := Vector3(-0.38, 0.0, 0.0)
	var r_ankle_rot := Vector3(0.18, 0.0, 0.0)

	var l_sh_rot := Vector3(0.28, 0.0, -0.14)
	var l_el_rot := Vector3(0.65, 0.0, 0.0)
	var l_wr_rot := Vector3(0.0, 0.0, 0.0)

	var r_sh_rot := Vector3(0.28, 0.0, 0.14)
	var r_el_rot := Vector3(0.65, 0.0, 0.0)
	var r_wr_rot := Vector3(0.0, 0.0, 0.0)

	var blend_speed: float = 16.0

	match state:
		HoopsPlayer.PlayerState.FREE_MOVE:
			if horiz_speed > 0.22:
				# Realistic athletic basketball run cycle with true knee flexion & hip bob!
				var stride_amp: float = lerpf(0.32, 0.88, sprint_ratio)
				var s_l: float = sin(_walk_cycle)
				var s_r: float = sin(_walk_cycle + PI)
				var lift_l: float = maxf(cos(_walk_cycle), 0.0)
				var lift_r: float = maxf(cos(_walk_cycle + PI), 0.0)

				pelvis_y = PELVIS_STAND_Y - 0.06 - sprint_ratio * 0.05 + absf(sin(_walk_cycle)) * (0.035 + sprint_ratio * 0.03)
				pelvis_rot = Vector3(0.0, s_l * 0.12 * sprint_ratio, s_l * 0.04)
				spine_low_rot = Vector3(-0.14 - sprint_ratio * 0.16, -s_l * 0.10, 0.0)
				spine_up_rot = Vector3(-0.10 - sprint_ratio * 0.10, -s_l * 0.12, 0.0)
				head_rot = Vector3(0.22 + sprint_ratio * 0.16, 0.0, 0.0)

				# Bending knees on backswing & drive-through!
				var base_crouch: float = 0.22 + sprint_ratio * 0.12
				l_hip_rot = Vector3(base_crouch + s_l * stride_amp, 0.0, -0.04)
				l_knee_rot = Vector3(-(0.36 + lift_l * (0.65 + sprint_ratio * 0.55) + maxf(-s_l, 0.0) * 0.35), 0.0, 0.0)
				l_ankle_rot = Vector3(clampf(-(l_hip_rot.x + l_knee_rot.x) * 0.65, -0.35, 0.45), 0.0, 0.0)

				r_hip_rot = Vector3(base_crouch + s_r * stride_amp, 0.0, 0.04)
				r_knee_rot = Vector3(-(0.36 + lift_r * (0.65 + sprint_ratio * 0.55) + maxf(-s_r, 0.0) * 0.35), 0.0, 0.0)
				r_ankle_rot = Vector3(clampf(-(r_hip_rot.x + r_knee_rot.x) * 0.65, -0.35, 0.45), 0.0, 0.0)

				# Athletic arm pump while running
				l_sh_rot = Vector3(0.32 + s_r * (0.45 + sprint_ratio * 0.35), 0.0, -0.16)
				l_el_rot = Vector3(0.95 + maxf(s_r, 0.0) * 0.55, 0.0, 0.0)
				r_sh_rot = Vector3(0.32 + s_l * (0.45 + sprint_ratio * 0.35), 0.0, 0.16)
				r_el_rot = Vector3(0.95 + maxf(s_l, 0.0) * 0.55, 0.0, 0.0)
			else:
				# Subtle living breathing bounce in idle stance
				pelvis_y = PELVIS_STAND_Y - 0.05 + sin(_idle_breath) * 0.008

			# Layer upper-body ball handling poses cleanly over lower-body locomotion!
			if has_ball:
				if is_posting_up:
					# Low wide back-to-the-basket post-up stance!
					pelvis_y -= 0.11
					spine_low_rot = Vector3(-0.24, 0.0, 0.0)
					spine_up_rot = Vector3(-0.20, -dribble_hand * 0.22, 0.0)
					head_rot = Vector3(0.28, dribble_hand * 0.35, 0.0)
					l_hip_rot = Vector3(0.45, 0.0, -0.16)
					l_knee_rot = Vector3(-0.85, 0.0, 0.0)
					l_ankle_rot = Vector3(0.40, 0.0, 0.0)
					r_hip_rot = Vector3(0.45, 0.0, 0.16)
					r_knee_rot = Vector3(-0.85, 0.0, 0.0)
					r_ankle_rot = Vector3(0.40, 0.0, 0.0)
					# Off-arm bent back as a classic low-post arm bar!
					if dribble_hand > 0.0:
						l_sh_rot = Vector3(-0.35, 0.0, -0.58)
						l_el_rot = Vector3(1.25, 0.0, 0.0)
					else:
						r_sh_rot = Vector3(-0.35, 0.0, 0.58)
						r_el_rot = Vector3(1.25, 0.0, 0.0)
				elif is_triple_threat:
					# Crisp NBA Triple-Threat: knees bent, elbows bent holding ball tightly at hip pocket!
					pelvis_y = PELVIS_STAND_Y - 0.09 + sin(_idle_breath) * 0.006
					spine_low_rot = Vector3(-0.18, dribble_hand * 0.08, 0.0)
					spine_up_rot = Vector3(-0.14, dribble_hand * 0.10, 0.0)
					head_rot = Vector3(0.26, -dribble_hand * 0.14, 0.0)
					l_hip_rot = Vector3(0.42, 0.0, -0.12)
					l_knee_rot = Vector3(-0.82, 0.0, 0.0)
					l_ankle_rot = Vector3(0.40, 0.0, 0.0)
					r_hip_rot = Vector3(0.36, 0.0, 0.12)
					r_knee_rot = Vector3(-0.74, 0.0, 0.0)
					r_ankle_rot = Vector3(0.38, 0.0, 0.0)

					var side_shift: float = dribble_hand * 0.30
					r_sh_rot = Vector3(0.58, -side_shift, 0.22 - side_shift * 0.3)
					r_el_rot = Vector3(1.38, 0.0, 0.0)
					r_wr_rot = Vector3(-0.15, 0.0, 0.0)
					l_sh_rot = Vector3(0.62, -side_shift, -0.22 - side_shift * 0.3)
					l_el_rot = Vector3(1.42, 0.0, 0.0)
					l_wr_rot = Vector3(-0.15, 0.0, 0.0)

				if not is_triple_threat:
					# Active bending dribble arm synced to ball bounce phase + guard off-arm!
					if is_protecting:
						pelvis_y -= 0.07
						spine_low_rot.x -= 0.14
						spine_up_rot.x -= 0.10
					var bounce_up: float = absf(cos(dribble_phase * PI))
					var push_down: float = 1.0 - bounce_up
					var sh_x: float = lerpf(0.32, 0.62, bounce_up)
					var el_x: float = lerpf(0.45, 1.38, bounce_up)
					var wr_x: float = lerpf(0.45, -0.35, bounce_up)

					if dribble_hand > 0.0:
						r_sh_rot = Vector3(sh_x, 0.0, 0.24 + push_down * 0.08)
						r_el_rot = Vector3(el_x, 0.0, 0.0)
						r_wr_rot = Vector3(wr_x, 0.0, 0.0)
						if not is_posting_up:
							l_sh_rot = Vector3(0.52, 0.25, -0.36)
							l_el_rot = Vector3(1.22, 0.0, 0.0)
					else:
						l_sh_rot = Vector3(sh_x, 0.0, -0.24 - push_down * 0.08)
						l_el_rot = Vector3(el_x, 0.0, 0.0)
						l_wr_rot = Vector3(wr_x, 0.0, 0.0)
						if not is_posting_up:
							r_sh_rot = Vector3(0.52, -0.25, 0.36)
							r_el_rot = Vector3(1.22, 0.0, 0.0)

		HoopsPlayer.PlayerState.CROSSOVER:
			blend_speed = 22.0
			var dip: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.16 * dip - 0.05
			spine_low_rot = Vector3(-0.30, -dribble_hand * 0.22 * dip, -dribble_hand * 0.18 * dip)
			spine_up_rot = Vector3(-0.22, -dribble_hand * 0.26 * dip, -dribble_hand * 0.14 * dip)
			head_rot = Vector3(0.36, dribble_hand * 0.20, 0.0)

			l_hip_rot = Vector3(0.58, 0.0, -0.18)
			l_knee_rot = Vector3(-1.12, 0.0, 0.0)
			l_ankle_rot = Vector3(0.52, 0.0, 0.0)
			r_hip_rot = Vector3(0.58, 0.0, 0.18)
			r_knee_rot = Vector3(-1.12, 0.0, 0.0)
			r_ankle_rot = Vector3(0.52, 0.0, 0.0)

			r_sh_rot = Vector3(0.75, 0.25, 0.20)
			r_el_rot = Vector3(1.15, 0.0, 0.0)
			l_sh_rot = Vector3(0.75, -0.25, -0.20)
			l_el_rot = Vector3(1.15, 0.0, 0.0)

		HoopsPlayer.PlayerState.HESITATION:
			blend_speed = 20.0
			var rise: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.04 + rise * 0.04
			spine_low_rot = Vector3(-0.04, 0.0, -dribble_hand * 0.08 * rise)
			spine_up_rot = Vector3(0.02, 0.0, -dribble_hand * 0.06 * rise)
			head_rot = Vector3(0.04, 0.0, 0.0)
			l_hip_rot = Vector3(0.18, 0.0, -0.08)
			l_knee_rot = Vector3(-0.34, 0.0, 0.0)
			l_ankle_rot = Vector3(0.16, 0.0, 0.0)
			r_hip_rot = Vector3(0.18, 0.0, 0.08)
			r_knee_rot = Vector3(-0.34, 0.0, 0.0)
			r_ankle_rot = Vector3(0.16, 0.0, 0.0)

			# High pocket hang dribble selling a pull-up jumper!
			if dribble_hand > 0.0:
				r_sh_rot = Vector3(0.88, 0.0, 0.22)
				r_el_rot = Vector3(1.42, 0.0, 0.0)
				r_wr_rot = Vector3(-0.35, 0.0, 0.0)
				l_sh_rot = Vector3(0.72, 0.30, -0.22)
				l_el_rot = Vector3(1.30, 0.0, 0.0)
			else:
				l_sh_rot = Vector3(0.88, 0.0, -0.22)
				l_el_rot = Vector3(1.42, 0.0, 0.0)
				l_wr_rot = Vector3(-0.35, 0.0, 0.0)
				r_sh_rot = Vector3(0.72, -0.30, 0.22)
				r_el_rot = Vector3(1.30, 0.0, 0.0)

		HoopsPlayer.PlayerState.IN_AND_OUT:
			blend_speed = 22.0
			var fake: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.12
			spine_low_rot = Vector3(-0.22, dribble_hand * 0.28 * fake, dribble_hand * 0.16 * fake)
			spine_up_rot = Vector3(-0.18, dribble_hand * 0.32 * fake, dribble_hand * 0.12 * fake)
			head_rot = Vector3(0.28, -dribble_hand * 0.35 * fake, 0.0)
			l_hip_rot = Vector3(0.48, 0.0, -0.14)
			l_knee_rot = Vector3(-0.92, 0.0, 0.0)
			l_ankle_rot = Vector3(0.44, 0.0, 0.0)
			r_hip_rot = Vector3(0.48, 0.0, 0.14)
			r_knee_rot = Vector3(-0.92, 0.0, 0.0)
			r_ankle_rot = Vector3(0.44, 0.0, 0.0)
			r_sh_rot = Vector3(0.68, 0.18 * fake, 0.24)
			r_el_rot = Vector3(1.25, 0.0, 0.0)
			l_sh_rot = Vector3(0.68, -0.18 * fake, -0.24)
			l_el_rot = Vector3(1.25, 0.0, 0.0)

		HoopsPlayer.PlayerState.BEHIND_THE_BACK:
			blend_speed = 22.0
			var wrap: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.15
			spine_low_rot = Vector3(-0.24, dribble_hand * 0.34 * wrap, -dribble_hand * 0.14 * wrap)
			spine_up_rot = Vector3(-0.18, dribble_hand * 0.42 * wrap, -dribble_hand * 0.12 * wrap)
			head_rot = Vector3(0.30, -dribble_hand * 0.45 * wrap, 0.0)
			l_hip_rot = Vector3(0.55, 0.0, -0.16)
			l_knee_rot = Vector3(-1.05, 0.0, 0.0)
			l_ankle_rot = Vector3(0.48, 0.0, 0.0)
			r_hip_rot = Vector3(0.55, 0.0, 0.16)
			r_knee_rot = Vector3(-1.05, 0.0, 0.0)
			r_ankle_rot = Vector3(0.48, 0.0, 0.0)

			# Old hand reaches BEHIND the hip (-X shoulder + bent elbow), receiving hand waits in front!
			if dribble_hand > 0.0:
				l_sh_rot = Vector3(-0.62 * wrap, 0.0, -0.22)
				l_el_rot = Vector3(1.18, 0.0, 0.0)
				r_sh_rot = Vector3(0.58, 0.0, 0.28)
				r_el_rot = Vector3(1.12, 0.0, 0.0)
			else:
				r_sh_rot = Vector3(-0.62 * wrap, 0.0, 0.22)
				r_el_rot = Vector3(1.18, 0.0, 0.0)
				l_sh_rot = Vector3(0.58, 0.0, -0.28)
				l_el_rot = Vector3(1.12, 0.0, 0.0)

		HoopsPlayer.PlayerState.STEPBACK_DRIBBLE:
			blend_speed = 20.0
			var hop: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.12
			spine_low_rot = Vector3(0.10 * hop - 0.14, 0.0, 0.0)
			spine_up_rot = Vector3(0.08 * hop - 0.10, 0.0, 0.0)
			head_rot = Vector3(0.14, 0.0, 0.0)
			l_hip_rot = Vector3(0.52 + hop * 0.25, 0.0, -0.12)
			l_knee_rot = Vector3(-0.98 - hop * 0.25, 0.0, 0.0)
			l_ankle_rot = Vector3(0.40, 0.0, 0.0)
			r_hip_rot = Vector3(0.45 + hop * 0.15, 0.0, 0.12)
			r_knee_rot = Vector3(-0.88 - hop * 0.20, 0.0, 0.0)
			r_ankle_rot = Vector3(0.38, 0.0, 0.0)
			r_sh_rot = Vector3(0.62, 0.0, 0.26)
			r_el_rot = Vector3(1.28, 0.0, 0.0)
			l_sh_rot = Vector3(0.55, 0.0, -0.26)
			l_el_rot = Vector3(1.22, 0.0, 0.0)

		HoopsPlayer.PlayerState.JAB_STEP:
			blend_speed = 24.0
			var jab: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.10 - jab * 0.09
			spine_low_rot = Vector3(-0.22 - jab * 0.12, -jab_side * 0.18 * jab, -jab_side * 0.16 * jab)
			spine_up_rot = Vector3(-0.18, -jab_side * 0.16 * jab, -jab_side * 0.12 * jab)
			head_rot = Vector3(0.28, jab_side * 0.16 * jab, 0.0)

			# Jabbing leg lunges aggressively outward with deep bent knee; pivot leg stays planted!
			if jab_side > 0.0:
				r_hip_rot = Vector3(0.75 * jab + 0.25, 0.0, 0.34 * jab + 0.08)
				r_knee_rot = Vector3(-1.25 * jab - 0.35, 0.0, 0.0)
				r_ankle_rot = Vector3(0.50 * jab + 0.15, 0.0, 0.0)
				l_hip_rot = Vector3(0.35, 0.0, -0.10)
				l_knee_rot = Vector3(-0.68, 0.0, 0.0)
				l_ankle_rot = Vector3(0.33, 0.0, 0.0)
			else:
				l_hip_rot = Vector3(0.75 * jab + 0.25, 0.0, -0.34 * jab - 0.08)
				l_knee_rot = Vector3(-1.25 * jab - 0.35, 0.0, 0.0)
				l_ankle_rot = Vector3(0.50 * jab + 0.15, 0.0, 0.0)
				r_hip_rot = Vector3(0.35, 0.0, 0.10)
				r_knee_rot = Vector3(-0.68, 0.0, 0.0)
				r_ankle_rot = Vector3(0.33, 0.0, 0.0)

			r_sh_rot = Vector3(0.85 * jab + 0.45, -jab_side * 0.28 * jab, 0.18)
			r_el_rot = Vector3(1.20, 0.0, 0.0)
			l_sh_rot = Vector3(0.85 * jab + 0.45, -jab_side * 0.28 * jab, -0.18)
			l_el_rot = Vector3(1.20, 0.0, 0.0)

		HoopsPlayer.PlayerState.PUMP_FAKE:
			blend_speed = 24.0
			var lift: float = sin(pump_t * PI)
			# Crisp knee dip then quick upward torso + forehead shot-pocket lift!
			pelvis_y = PELVIS_STAND_Y - 0.12 + lift * 0.09
			spine_low_rot = Vector3(lerpf(-0.22, 0.05, lift), 0.0, 0.0)
			spine_up_rot = Vector3(lerpf(-0.16, 0.06, lift), 0.0, 0.0)
			head_rot = Vector3(lerpf(0.24, -0.06, lift), 0.0, 0.0)

			var knee_bend: float = lerpf(-0.92, -0.34, lift)
			var hip_bend: float = -knee_bend * 0.50
			l_hip_rot = Vector3(hip_bend, 0.0, -0.08)
			l_knee_rot = Vector3(knee_bend, 0.0, 0.0)
			l_ankle_rot = Vector3(hip_bend, 0.0, 0.0)
			r_hip_rot = Vector3(hip_bend, 0.0, 0.08)
			r_knee_rot = Vector3(knee_bend, 0.0, 0.0)
			r_ankle_rot = Vector3(hip_bend, 0.0, 0.0)

			# Classic 90° L-shape shooting pocket lift!
			r_sh_rot = Vector3(lerpf(0.55, 1.48, lift), 0.0, lerpf(0.18, 0.08, lift))
			r_el_rot = Vector3(lerpf(1.35, 1.48, lift), 0.0, 0.0)
			r_wr_rot = Vector3(lerpf(-0.15, -0.65, lift), 0.0, 0.0)
			l_sh_rot = Vector3(lerpf(0.55, 1.42, lift), 0.22 * lift, lerpf(-0.18, -0.08, lift))
			l_el_rot = Vector3(lerpf(1.35, 1.42, lift), 0.0, 0.0)
			l_wr_rot = Vector3(-0.20, 0.0, 0.0)

		HoopsPlayer.PlayerState.JUMP_SHOT_GATHER:
			blend_speed = 22.0
			# Two-phase authentic NBA jump shot mechanics:
			# 0.0 -> 0.35: Deep athletic knee dip & pocket gather
			# 0.35 -> 1.0: Explosive leg extension + L-shape set point above forehead + cocked wrist!
			var dip_phase: float = clampf(shot_lift_t / 0.35, 0.0, 1.0)
			var rise_phase: float = clampf((shot_lift_t - 0.30) / 0.70, 0.0, 1.0)

			var squat: float = sin(dip_phase * PI * 0.5) * (1.0 - rise_phase)
			pelvis_y = PELVIS_STAND_Y - 0.16 * squat

			var is_stepback: bool = shot_kind == ShotSolver.ShotKind.STEPBACK
			var is_fade: bool = shot_kind == ShotSolver.ShotKind.FADEAWAY
			var lean_back: float = (0.24 if is_stepback else (0.16 if is_fade else 0.05)) * rise_phase
			var lean_side: float = -fade_lean * 0.24 * rise_phase

			pelvis_rot = Vector3(lean_back * 0.35, 0.0, lean_side * 0.5)
			spine_low_rot = Vector3(lerpf(-0.24 * squat, lean_back * 0.45, rise_phase), -0.10 * rise_phase, lean_side * 0.35)
			spine_up_rot = Vector3(lerpf(-0.18 * squat, lean_back * 0.35, rise_phase), -0.08 * rise_phase, lean_side * 0.25)
			head_rot = Vector3(lerpf(0.28 * squat, -0.12 * rise_phase, rise_phase), 0.14 * rise_phase, 0.0)

			# Deep knee bend on gather -> crisp athletic mid-air extension + subtle shooter's leg sway!
			var knee_g: float = lerpf(-1.05 * squat - 0.20, -0.16, rise_phase)
			var hip_g: float = lerpf(0.55 * squat + 0.10, 0.18 if is_stepback else 0.08, rise_phase)
			var ankle_g: float = lerpf(0.50 * squat + 0.10, -0.22, rise_phase)

			l_hip_rot = Vector3(hip_g, 0.0, -0.08 - maxf(-fade_lean, 0.0) * 0.22 * rise_phase)
			l_knee_rot = Vector3(knee_g, 0.0, 0.0)
			l_ankle_rot = Vector3(ankle_g, 0.0, 0.0)
			r_hip_rot = Vector3(hip_g + (0.14 if is_stepback else 0.06) * rise_phase, 0.0, 0.08 + maxf(fade_lean, 0.0) * 0.22 * rise_phase)
			r_knee_rot = Vector3(knee_g, 0.0, 0.0)
			r_ankle_rot = Vector3(ankle_g, 0.0, 0.0)

			# Shooting arm: climbs into textbook 90° L-shape set point with wrist cocked back!
			r_sh_rot = Vector3(lerpf(0.58, 1.62, rise_phase), -0.08 * rise_phase, lerpf(0.20, 0.06, rise_phase))
			r_el_rot = Vector3(lerpf(1.42, 1.48, rise_phase), 0.0, 0.0)
			r_wr_rot = Vector3(lerpf(-0.20, -0.85, rise_phase), 0.0, 0.0)

			# Guide hand (left arm) cups cleanly beside the basketball!
			l_sh_rot = Vector3(lerpf(0.62, 1.54, rise_phase), lerpf(0.18, 0.34, rise_phase), lerpf(-0.20, -0.04, rise_phase))
			l_el_rot = Vector3(lerpf(1.42, 1.44, rise_phase), 0.0, 0.0)
			l_wr_rot = Vector3(-0.25, 0.0, 0.0)

		HoopsPlayer.PlayerState.JUMP_SHOT_FOLLOWTHROUGH:
			blend_speed = 26.0
			var is_stepback: bool = shot_kind == ShotSolver.ShotKind.STEPBACK
			var is_fade: bool = shot_kind == ShotSolver.ShotKind.FADEAWAY
			var lean_back: float = 0.22 if is_stepback else (0.15 if is_fade else 0.04)
			var lean_side: float = -fade_lean * 0.22

			pelvis_y = PELVIS_STAND_Y - 0.02
			pelvis_rot = Vector3(lean_back * 0.3, 0.0, lean_side * 0.45)
			spine_low_rot = Vector3(lean_back * 0.4, -0.08, lean_side * 0.30)
			spine_up_rot = Vector3(lean_back * 0.3, -0.06, lean_side * 0.20)
			head_rot = Vector3(-0.14, 0.10, 0.0)

			var air_k: float = clampf(jump_y / 0.45, 0.0, 1.0)
			l_hip_rot = Vector3(lerpf(0.24, 0.14, air_k), 0.0, -0.08)
			l_knee_rot = Vector3(lerpf(-0.48, -0.14, air_k), 0.0, 0.0)
			l_ankle_rot = Vector3(lerpf(0.24, -0.25, air_k), 0.0, 0.0)
			r_hip_rot = Vector3(lerpf(0.24, 0.20, air_k), 0.0, 0.08)
			r_knee_rot = Vector3(lerpf(-0.48, -0.14, air_k), 0.0, 0.0)
			r_ankle_rot = Vector3(lerpf(0.24, -0.25, air_k), 0.0, 0.0)

			# Iconic NBA GOOSE-NECK follow-through: elbow fully extended high, wrist snapped forward!
			r_sh_rot = Vector3(2.42, -0.06, 0.05)
			r_el_rot = Vector3(0.14, 0.0, 0.0)
			r_wr_rot = Vector3(1.18, 0.0, 0.0)

			# Left guide hand stays softly poised beside head
			l_sh_rot = Vector3(1.88, 0.22, -0.16)
			l_el_rot = Vector3(0.68, 0.0, 0.0)
			l_wr_rot = Vector3(0.10, 0.0, 0.0)

		HoopsPlayer.PlayerState.LAYUP_DRIVE:
			blend_speed = 24.0
			var air_arc: float = sin(drive_t * PI)
			var use_left: bool = finish_hand < 0
			pelvis_y = PELVIS_STAND_Y - 0.04
			spine_low_rot = Vector3(-0.08, 0.16 * (1.0 if use_left else -1.0), 0.0)
			spine_up_rot = Vector3(0.06 * air_arc, 0.18 * (1.0 if use_left else -1.0), 0.0)
			head_rot = Vector3(-0.24 * air_arc, 0.0, 0.0)

			# Classic single-leg basketball layup knee drive (right knee drives UP on right-hand layup!).
			if use_left:
				l_hip_rot = Vector3(1.25 * air_arc + 0.2, 0.0, -0.08)
				l_knee_rot = Vector3(-1.45 * air_arc - 0.2, 0.0, 0.0)
				r_hip_rot = Vector3(-0.22 * air_arc, 0.0, 0.06)
				r_knee_rot = Vector3(-0.24, 0.0, 0.0)
				r_ankle_rot = Vector3(-0.35 * air_arc, 0.0, 0.0)
				# Left arm sky-high finger roll!
				l_sh_rot = Vector3(lerpf(1.1, 2.72, clampf(drive_t * 1.9, 0.0, 1.0)), 0.0, -0.12)
				l_el_rot = Vector3(lerpf(1.2, 0.15, clampf(drive_t * 1.9, 0.0, 1.0)), 0.0, 0.0)
				l_wr_rot = Vector3(lerpf(-0.5, 0.85, clampf((drive_t - 0.35) * 3.0, 0.0, 1.0)), 0.0, 0.0)
				r_sh_rot = Vector3(0.55, 0.0, 0.38)
				r_el_rot = Vector3(1.35, 0.0, 0.0)
			else:
				r_hip_rot = Vector3(1.25 * air_arc + 0.2, 0.0, 0.08)
				r_knee_rot = Vector3(-1.45 * air_arc - 0.2, 0.0, 0.0)
				l_hip_rot = Vector3(-0.22 * air_arc, 0.0, -0.06)
				l_knee_rot = Vector3(-0.24, 0.0, 0.0)
				l_ankle_rot = Vector3(-0.35 * air_arc, 0.0, 0.0)
				# Right arm sky-high finger roll!
				r_sh_rot = Vector3(lerpf(1.1, 2.72, clampf(drive_t * 1.9, 0.0, 1.0)), 0.0, 0.12)
				r_el_rot = Vector3(lerpf(1.2, 0.15, clampf(drive_t * 1.9, 0.0, 1.0)), 0.0, 0.0)
				r_wr_rot = Vector3(lerpf(-0.5, 0.85, clampf((drive_t - 0.35) * 3.0, 0.0, 1.0)), 0.0, 0.0)
				l_sh_rot = Vector3(0.55, 0.0, -0.38)
				l_el_rot = Vector3(1.35, 0.0, 0.0)

		HoopsPlayer.PlayerState.DUNK_DRIVE:
			blend_speed = 26.0
			var air_arc: float = sin(drive_t * PI)
			var slam_t: float = clampf((drive_t - 0.42) / 0.24, 0.0, 1.0)
			pelvis_y = PELVIS_STAND_Y - 0.04
			# Explosive mid-air arch on cock-back -> crunch forward on the rim slam!
			spine_low_rot = Vector3(lerpf(0.24 * air_arc, -0.22, slam_t), 0.0, 0.0)
			spine_up_rot = Vector3(lerpf(0.20 * air_arc, -0.18, slam_t), 0.0, 0.0)
			head_rot = Vector3(lerpf(-0.22, 0.18, slam_t), 0.0, 0.0)

			# Athletic tucked dunk knees mid-air!
			l_hip_rot = Vector3(0.55 * air_arc, 0.0, -0.10)
			l_knee_rot = Vector3(-1.35 * air_arc - 0.25, 0.0, 0.0)
			l_ankle_rot = Vector3(-0.30 * air_arc, 0.0, 0.0)
			r_hip_rot = Vector3(0.75 * air_arc, 0.0, 0.10)
			r_knee_rot = Vector3(-1.45 * air_arc - 0.25, 0.0, 0.0)
			r_ankle_rot = Vector3(-0.30 * air_arc, 0.0, 0.0)

			# Cock-back behind head -> violent slam extension!
			var dunk_sh: float = lerpf(3.05, 2.15, slam_t)
			var dunk_el: float = lerpf(1.25, 0.12, slam_t)
			var dunk_wr: float = lerpf(-0.45, 1.05, slam_t)
			if finish_hand < 0:
				l_sh_rot = Vector3(dunk_sh, 0.0, -0.18)
				l_el_rot = Vector3(dunk_el, 0.0, 0.0)
				l_wr_rot = Vector3(dunk_wr, 0.0, 0.0)
				r_sh_rot = Vector3(0.25, 0.0, 0.55)
				r_el_rot = Vector3(1.15, 0.0, 0.0)
			elif finish_hand > 0:
				r_sh_rot = Vector3(dunk_sh, 0.0, 0.18)
				r_el_rot = Vector3(dunk_el, 0.0, 0.0)
				r_wr_rot = Vector3(dunk_wr, 0.0, 0.0)
				l_sh_rot = Vector3(0.25, 0.0, -0.55)
				l_el_rot = Vector3(1.15, 0.0, 0.0)
			else:
				# Two-hand tomahawk slam!
				r_sh_rot = Vector3(dunk_sh, -0.10, 0.10)
				r_el_rot = Vector3(dunk_el, 0.0, 0.0)
				r_wr_rot = Vector3(dunk_wr, 0.0, 0.0)
				l_sh_rot = Vector3(dunk_sh, 0.10, -0.10)
				l_el_rot = Vector3(dunk_el, 0.0, 0.0)
				l_wr_rot = Vector3(dunk_wr, 0.0, 0.0)

	# Smoothly apply all 18 joint rotations!
	var k: float = minf(delta * blend_speed, 1.0)
	pelvis.position.y = lerpf(pelvis.position.y, pelvis_y + jump_y, k)
	pelvis.rotation = pelvis.rotation.lerp(pelvis_rot, k)
	spine_lower.rotation = spine_lower.rotation.lerp(spine_low_rot, k)
	spine_upper.rotation = spine_upper.rotation.lerp(spine_up_rot, k)
	head.rotation = head.rotation.lerp(head_rot, k)

	l_hip.rotation = l_hip.rotation.lerp(l_hip_rot, k)
	l_knee.rotation = l_knee.rotation.lerp(l_knee_rot, k)
	l_ankle.rotation = l_ankle.rotation.lerp(l_ankle_rot, k)

	r_hip.rotation = r_hip.rotation.lerp(r_hip_rot, k)
	r_knee.rotation = r_knee.rotation.lerp(r_knee_rot, k)
	r_ankle.rotation = r_ankle.rotation.lerp(r_ankle_rot, k)

	l_shoulder.rotation = l_shoulder.rotation.lerp(l_sh_rot, k)
	l_elbow.rotation = l_elbow.rotation.lerp(l_el_rot, k)
	l_wrist.rotation = l_wrist.rotation.lerp(l_wr_rot, k)

	r_shoulder.rotation = r_shoulder.rotation.lerp(r_sh_rot, k)
	r_elbow.rotation = r_elbow.rotation.lerp(r_el_rot, k)
	r_wrist.rotation = r_wrist.rotation.lerp(r_wr_rot, k)


func _build_athletic_rig() -> void:
	# Iconic Pinoy Barangay streetball look: Yellow #14 jersey + royal blue trim + rubber tsinelas!
	var skin_mat := _mat(Color(0.74, 0.52, 0.37), 0.56, 0.0)
	var jersey_mat := _mat(Color(0.98, 0.78, 0.10), 0.50, 0.04)
	var jersey_accent := _mat(Color(0.08, 0.22, 0.56), 0.44, 0.06)
	var shorts_mat := _mat(Color(0.10, 0.20, 0.44), 0.58, 0.02)
	var sleeve_mat := _mat(Color(0.11, 0.12, 0.15), 0.65, 0.0) # Black athletic shooting sleeve!
	var slipper_top := _mat(Color(0.96, 0.96, 0.97), 0.68, 0.0) # Classic white rubber footbed
	var slipper_strap := _mat(Color(0.08, 0.34, 0.78), 0.58, 0.0) # Classic Pinoy tsinelas blue strap
	var slipper_sole := _mat(Color(0.08, 0.30, 0.70), 0.72, 0.0) # Classic blue rubber outsole
	var hair_mat := _mat(Color(0.08, 0.07, 0.07), 0.85, 0.0)

	# 1. Pelvis / Hips root
	pelvis = Node3D.new()
	pelvis.name = "Pelvis"
	pelvis.position = Vector3(0.0, PELVIS_STAND_Y, 0.0)
	add_child(pelvis)

	# Waistband + sculpted hips/shorts pelvis
	var hip_mesh := CylinderMesh.new()
	hip_mesh.top_radius = 0.165
	hip_mesh.bottom_radius = 0.185
	hip_mesh.height = 0.20
	hip_mesh.radial_segments = 16
	var hip_inst := _add_mesh(pelvis, hip_mesh, Vector3(0.0, 0.02, 0.0), shorts_mat)
	hip_inst.scale = Vector3(1.15, 1.0, 0.78)

	var waistband := CylinderMesh.new()
	waistband.top_radius = 0.170
	waistband.bottom_radius = 0.170
	waistband.height = 0.045
	waistband.radial_segments = 16
	var wb_inst := _add_mesh(pelvis, waistband, Vector3(0.0, 0.12, 0.0), jersey_mat)
	wb_inst.scale = Vector3(1.14, 1.0, 0.78)

	# 2. SpineLower (Abdomen / Core) -> SpineUpper (Athletic V-Taper Chest)
	spine_lower = Node3D.new()
	spine_lower.name = "SpineLower"
	spine_lower.position = Vector3(0.0, 0.13, 0.0)
	pelvis.add_child(spine_lower)

	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.175
	core_mesh.bottom_radius = 0.162
	core_mesh.height = 0.22
	core_mesh.radial_segments = 16
	var core_inst := _add_mesh(spine_lower, core_mesh, Vector3(0.0, 0.11, 0.0), jersey_mat)
	core_inst.scale = Vector3(1.12, 1.0, 0.76)

	spine_upper = Node3D.new()
	spine_upper.name = "SpineUpper"
	spine_upper.position = Vector3(0.0, 0.21, 0.0)
	spine_lower.add_child(spine_upper)

	var chest_mesh := CylinderMesh.new()
	chest_mesh.top_radius = 0.205
	chest_mesh.bottom_radius = 0.172
	chest_mesh.height = 0.30
	chest_mesh.radial_segments = 18
	var chest_inst := _add_mesh(spine_upper, chest_mesh, Vector3(0.0, 0.15, 0.0), jersey_mat)
	chest_inst.scale = Vector3(1.16, 1.0, 0.72)

	# Shoulder caps + athletic collar trim
	var collar := TorusMesh.new()
	collar.inner_radius = 0.075
	collar.outer_radius = 0.095
	collar.rings = 16
	collar.ring_segments = 8
	_add_mesh(spine_upper, collar, Vector3(0.0, 0.30, 0.0), jersey_accent)

	# Crisp jersey #14 on back & chest!
	var back_num := Label3D.new()
	back_num.text = "14"
	back_num.font_size = 86
	back_num.pixel_size = 0.0022
	back_num.modulate = Color(0.07, 0.18, 0.48)
	back_num.outline_size = 6
	back_num.outline_modulate = Color(0.98, 0.98, 1.0)
	back_num.position = Vector3(0.0, 0.16, 0.155)
	spine_upper.add_child(back_num)

	var front_num := Label3D.new()
	front_num.text = "14"
	front_num.font_size = 74
	front_num.pixel_size = 0.0019
	front_num.modulate = Color(0.07, 0.18, 0.48)
	front_num.outline_size = 5
	front_num.outline_modulate = Color(0.98, 0.98, 1.0)
	front_num.position = Vector3(0.0, 0.16, -0.155)
	front_num.rotation_degrees.y = 180.0
	spine_upper.add_child(front_num)

	# 3. Neck -> Head (athletic oval head, fade haircut, Pinoy gold headband, subtle nose/chin profile)
	neck = Node3D.new()
	neck.name = "Neck"
	neck.position = Vector3(0.0, 0.30, 0.0)
	spine_upper.add_child(neck)
	_add_mesh(neck, _cap(0.056, 0.11), Vector3(0.0, 0.05, 0.0), skin_mat)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0.0, 0.10, 0.0)
	neck.add_child(head)

	var skull := SphereMesh.new()
	skull.radius = 0.115
	skull.height = 0.265
	skull.radial_segments = 18
	skull.rings = 12
	var skull_inst := _add_mesh(head, skull, Vector3(0.0, 0.10, 0.0), skin_mat)
	skull_inst.scale = Vector3(0.92, 1.0, 1.02)

	# Subtle nose bridge so head direction reads cleanly in 3D!
	_add_mesh(head, _cap(0.016, 0.048), Vector3(0.0, 0.09, -0.115), skin_mat)

	# Gold athletic headband
	var headband := CylinderMesh.new()
	headband.top_radius = 0.112
	headband.bottom_radius = 0.112
	headband.height = 0.036
	headband.radial_segments = 18
	var hb_inst := _add_mesh(head, headband, Vector3(0.0, 0.145, 0.0), jersey_accent)
	hb_inst.scale = Vector3(0.95, 1.0, 1.04)

	# Fade haircut cap
	var hair_top := SphereMesh.new()
	hair_top.radius = 0.114
	hair_top.height = 0.13
	hair_top.radial_segments = 16
	hair_top.rings = 10
	var hair_inst := _add_mesh(head, hair_top, Vector3(0.0, 0.175, 0.012), hair_mat)
	hair_inst.scale = Vector3(0.95, 1.0, 1.04)

	# 4. Left & Right Articulated Arms (Shoulder -> Elbow -> Wrist -> Sculpted Hand + Socket!)
	# Give shooting arm (Right) a slick black shooter's compression sleeve!
	var l_arm_nodes: Dictionary = _build_arm("Left", Vector3(-0.26, 0.26, 0.0), skin_mat, skin_mat, skin_mat)
	l_shoulder = l_arm_nodes["shoulder"]
	l_elbow = l_arm_nodes["elbow"]
	l_wrist = l_arm_nodes["wrist"]
	l_hand_socket = l_arm_nodes["socket"]
	spine_upper.add_child(l_shoulder)

	var r_arm_nodes: Dictionary = _build_arm("Right", Vector3(0.26, 0.26, 0.0), skin_mat, sleeve_mat, skin_mat)
	r_shoulder = r_arm_nodes["shoulder"]
	r_elbow = r_arm_nodes["elbow"]
	r_wrist = r_arm_nodes["wrist"]
	r_hand_socket = r_arm_nodes["socket"]
	spine_upper.add_child(r_shoulder)

	# 5. Left & Right Articulated Legs (Hip -> Knee -> Ankle -> Bare Foot + Pinoy Rubber Slippers / Tsinelas!)
	var l_leg_nodes: Dictionary = _build_leg("Left", Vector3(-0.125, -0.02, 0.0), shorts_mat, jersey_mat, skin_mat, slipper_top, slipper_strap, slipper_sole)
	l_hip = l_leg_nodes["hip"]
	l_knee = l_leg_nodes["knee"]
	l_ankle = l_leg_nodes["ankle"]
	pelvis.add_child(l_hip)

	var r_leg_nodes: Dictionary = _build_leg("Right", Vector3(0.125, -0.02, 0.0), shorts_mat, jersey_mat, skin_mat, slipper_top, slipper_strap, slipper_sole)
	r_hip = r_leg_nodes["hip"]
	r_knee = r_leg_nodes["knee"]
	r_ankle = r_leg_nodes["ankle"]
	pelvis.add_child(r_hip)


func _build_arm(
	prefix: String,
	shoulder_pos: Vector3,
	upper_mat: Material,
	forearm_mat: Material,
	hand_mat: Material
) -> Dictionary:
	var sh := Node3D.new()
	sh.name = "%sShoulder" % prefix
	sh.position = shoulder_pos

	# Rounded deltoid shoulder cap
	var delt := SphereMesh.new()
	delt.radius = 0.068
	delt.height = 0.136
	_add_mesh(sh, delt, Vector3.ZERO, upper_mat)

	# Upper arm (0.30m)
	_add_mesh(sh, _cap(0.052, 0.30), Vector3(0.0, -0.15, 0.0), upper_mat)

	# Bending Elbow joint
	var el := Node3D.new()
	el.name = "%sElbow" % prefix
	el.position = Vector3(0.0, -0.30, 0.0)
	sh.add_child(el)

	var elbow_cap := SphereMesh.new()
	elbow_cap.radius = 0.048
	elbow_cap.height = 0.096
	_add_mesh(el, elbow_cap, Vector3.ZERO, forearm_mat)

	# Forearm (0.27m tapered)
	var fa := CylinderMesh.new()
	fa.top_radius = 0.047
	fa.bottom_radius = 0.036
	fa.height = 0.27
	fa.radial_segments = 12
	_add_mesh(el, fa, Vector3(0.0, -0.135, 0.0), forearm_mat)

	# Bending Wrist joint -> Sculpted Hand + Socket
	var wr := Node3D.new()
	wr.name = "%sWrist" % prefix
	wr.position = Vector3(0.0, -0.27, 0.0)
	el.add_child(wr)

	var palm := BoxMesh.new()
	palm.size = Vector3(0.072, 0.095, 0.034)
	_add_mesh(wr, palm, Vector3(0.0, -0.05, 0.0), hand_mat)

	# Fingers pad so the goose-neck wrist flick reads super clearly!
	var fingers := BoxMesh.new()
	fingers.size = Vector3(0.068, 0.068, 0.024)
	_add_mesh(wr, fingers, Vector3(0.0, -0.125, -0.004), hand_mat)

	var sock := Marker3D.new()
	sock.name = "%sHandSocket" % prefix
	sock.position = Vector3(0.0, -0.12, -0.04)
	wr.add_child(sock)

	return {
		"shoulder": sh,
		"elbow": el,
		"wrist": wr,
		"socket": sock,
	}


func _build_leg(
	prefix: String,
	hip_pos: Vector3,
	shorts_mat: Material,
	trim_mat: Material,
	skin_mat: Material,
	slipper_top: Material,
	slipper_strap: Material,
	slipper_sole: Material
) -> Dictionary:
	var hip := Node3D.new()
	hip.name = "%sHip" % prefix
	hip.position = hip_pos

	# Loose athletic basketball shorts leg draping over thigh
	var short_leg := CylinderMesh.new()
	short_leg.top_radius = 0.105
	short_leg.bottom_radius = 0.118
	short_leg.height = 0.34
	short_leg.radial_segments = 14
	_add_mesh(hip, short_leg, Vector3(0.0, -0.16, 0.0), shorts_mat)

	# Yellow hem trim on basketball shorts
	var hem := CylinderMesh.new()
	hem.top_radius = 0.120
	hem.bottom_radius = 0.120
	hem.height = 0.026
	hem.radial_segments = 14
	_add_mesh(hip, hem, Vector3(0.0, -0.325, 0.0), trim_mat)

	# Upper thigh underneath shorts (0.44m hip-to-knee)
	_add_mesh(hip, _cap(0.072, 0.44), Vector3(0.0, -0.22, 0.0), skin_mat)

	# Bending Knee joint
	var knee := Node3D.new()
	knee.name = "%sKnee" % prefix
	knee.position = Vector3(0.0, -0.44, 0.0)
	hip.add_child(knee)

	var kneecap := SphereMesh.new()
	kneecap.radius = 0.062
	kneecap.height = 0.124
	_add_mesh(knee, kneecap, Vector3.ZERO, skin_mat)

	# Full bare athletic calf & lower shin (no socks — true tsinelas hooper!)
	var calf := CylinderMesh.new()
	calf.top_radius = 0.064
	calf.bottom_radius = 0.038
	calf.height = 0.43
	calf.radial_segments = 12
	_add_mesh(knee, calf, Vector3(0.0, -0.215, 0.0), skin_mat)

	# Bending Ankle -> Bare Foot + Classic Pinoy Rubber Slippers (Tsinelas)!
	var ankle := Node3D.new()
	ankle.name = "%sAnkle" % prefix
	ankle.position = Vector3(0.0, -0.43, 0.0)
	knee.add_child(ankle)

	# Bare foot heel/instep + rounded bare toes
	var ankle_ball := SphereMesh.new()
	ankle_ball.radius = 0.042
	ankle_ball.height = 0.084
	_add_mesh(ankle, ankle_ball, Vector3(0.0, -0.015, 0.005), skin_mat)

	var foot_body := BoxMesh.new()
	foot_body.size = Vector3(0.092, 0.044, 0.155)
	_add_mesh(ankle, foot_body, Vector3(0.0, -0.036, -0.045), skin_mat)

	var bare_toes := SphereMesh.new()
	bare_toes.radius = 0.045
	bare_toes.height = 0.044
	var toes_inst := _add_mesh(ankle, bare_toes, Vector3(0.0, -0.040, -0.125), skin_mat)
	toes_inst.scale = Vector3(1.05, 0.85, 1.25)

	# Classic Pinoy two-tone rubber slipper (Tsinelas) flatbed: white footbed + blue outsole!
	var footbed := BoxMesh.new()
	footbed.size = Vector3(0.114, 0.012, 0.255)
	_add_mesh(ankle, footbed, Vector3(0.0, -0.064, -0.058), slipper_top)

	var toe_tip_top := CylinderMesh.new()
	toe_tip_top.top_radius = 0.057
	toe_tip_top.bottom_radius = 0.057
	toe_tip_top.height = 0.012
	toe_tip_top.radial_segments = 14
	_add_mesh(ankle, toe_tip_top, Vector3(0.0, -0.064, -0.175), slipper_top)
	_add_mesh(ankle, toe_tip_top, Vector3(0.0, -0.064, 0.060), slipper_top)

	var outsole := BoxMesh.new()
	outsole.size = Vector3(0.116, 0.014, 0.257)
	_add_mesh(ankle, outsole, Vector3(0.0, -0.076, -0.058), slipper_sole)

	var toe_tip_bot := CylinderMesh.new()
	toe_tip_bot.top_radius = 0.058
	toe_tip_bot.bottom_radius = 0.058
	toe_tip_bot.height = 0.014
	toe_tip_bot.radial_segments = 14
	_add_mesh(ankle, toe_tip_bot, Vector3(0.0, -0.076, -0.175), slipper_sole)
	_add_mesh(ankle, toe_tip_bot, Vector3(0.0, -0.076, 0.060), slipper_sole)

	# Classic rubber Y-strap meeting between the toes!
	var post := CylinderMesh.new()
	post.top_radius = 0.008
	post.bottom_radius = 0.008
	post.height = 0.042
	_add_mesh(ankle, post, Vector3(0.0, -0.042, -0.132), slipper_strap)

	for side: float in [-1.0, 1.0]:
		var strap := _add_mesh(ankle, _cap(0.010, 0.125), Vector3(side * 0.032, -0.030, -0.088), slipper_strap)
		strap.rotation_degrees = Vector3(68.0, side * 26.0, -side * 34.0)

	return {
		"hip": hip,
		"knee": knee,
		"ankle": ankle,
	}


func _cap(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 14
	m.rings = 6
	return m


func _mat(col: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	return m


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	parent.add_child(inst)
	return inst
