class_name ShotSolver
extends RefCounted
## Pure ballistic shot solver & timing-based outcome evaluator.
## Implements Pillar 2: evaluate outcome from shot meter + distance/movement, then solve exact arc.

enum Outcome {
	SWISH,
	RIM_MAKE,
	MISS_SHORT,
	MISS_LONG,
	MISS_LEFT,
	MISS_RIGHT,
}


class ShotPlan extends RefCounted:
	var outcome: Outcome = Outcome.SWISH
	var is_make: bool = true
	var is_green: bool = false
	var is_three: bool = false
	var is_layup: bool = false
	var is_dunk: bool = false
	var timing_error_ms: float = 0.0
	var grade_label: String = "GREEN!"
	var grade_color: Color = Color(0.18, 0.95, 0.42)
	var target_pos: Vector3 = Vector3.ZERO
	var launch_velocity: Vector3 = Vector3.ZERO
	var flight_time: float = 1.0
	var backspin_rad_sec: float = 15.0


static func solve_ballistic_velocity(
	start_pos: Vector3,
	target_pos: Vector3,
	apex_y: float,
	gravity: float = 9.81
) -> Dictionary:
	var safe_apex: float = maxf(apex_y, maxf(start_pos.y, target_pos.y) + 0.35)
	var rise_h: float = safe_apex - start_pos.y
	var fall_h: float = safe_apex - target_pos.y

	var vy: float = sqrt(2.0 * gravity * rise_h)
	var t_up: float = vy / gravity
	var t_down: float = sqrt(2.0 * fall_h / gravity)
	var total_t: float = maxf(t_up + t_down, 0.15)

	var horiz: Vector3 = Vector3(target_pos.x - start_pos.x, 0.0, target_pos.z - start_pos.z)
	var v_horiz: Vector3 = horiz / total_t

	return {
		"velocity": Vector3(v_horiz.x, vy, v_horiz.z),
		"flight_time": total_t,
	}


static func evaluate_jump_shot(
	start_pos: Vector3,
	player_ground_pos: Vector3,
	court: CourtData,
	jumpshot: JumpShotData,
	hold_time: float,
	move_speed_at_gather: float,
	gravity: float = 9.81
) -> ShotPlan:
	var plan := ShotPlan.new()
	var rim: Vector3 = court.rim_position
	plan.is_three = court.is_three_pointer(player_ground_pos)
	plan.backspin_rad_sec = jumpshot.backspin_rad_sec

	var dist_2d: float = Vector2(player_ground_pos.x - rim.x, player_ground_pos.z - rim.z).length()
	var error_sec: float = hold_time - jumpshot.peak_release_time
	var error_ms: float = error_sec * 1000.0
	var abs_ms: float = absf(error_ms)
	plan.timing_error_ms = error_ms

	# Moving pull-up & deep range tighten the pure green window slightly (rewards set shooting!).
	var range_factor: float = clampf(1.0 - maxf(dist_2d - 5.0, 0.0) * 0.045, 0.68, 1.08)
	var move_penalty: float = clampf(1.0 - move_speed_at_gather * 0.045, 0.72, 1.0)
	var effective_green_ms: float = jumpshot.green_window_ms * range_factor * move_penalty
	var effective_good_ms: float = jumpshot.good_window_ms * range_factor * move_penalty

	var to_rim_flat: Vector3 = Vector3(rim.x - start_pos.x, 0.0, rim.z - start_pos.z)
	var forward_dir: Vector3 = to_rim_flat.normalized() if to_rim_flat.length() > 0.05 else Vector3(0.0, 0.0, -1.0)
	var right_dir: Vector3 = Vector3(-forward_dir.z, 0.0, forward_dir.x)

	if abs_ms <= effective_green_ms:
		plan.outcome = Outcome.SWISH
		plan.is_make = true
		plan.is_green = true
		plan.grade_label = "GREEN! SWISH"
		plan.grade_color = Color(0.18, 0.96, 0.44)
		plan.target_pos = rim + Vector3(0.0, 0.02, 0.0)
	elif abs_ms <= effective_good_ms:
		# Inside good window: high probability of friendly rim-in make!
		var normalized_err: float = (abs_ms - effective_green_ms) / maxf(effective_good_ms - effective_green_ms, 1.0)
		var make_chance: float = lerpf(0.86, 0.32, normalized_err)
		if dist_2d > 8.5:
			make_chance *= 0.65

		if randf() <= make_chance:
			plan.outcome = Outcome.RIM_MAKE
			plan.is_make = true
			plan.grade_label = "SLIGHTLY EARLY" if error_ms < 0.0 else "SLIGHTLY LATE"
			plan.grade_color = Color(0.98, 0.84, 0.24)
			# Aim just inside the rim lip so it gently drops through or rattles in.
			var lip_dir: Vector3 = -forward_dir if error_ms < 0.0 else forward_dir
			var side_jitter: float = randf_range(-0.045, 0.045)
			plan.target_pos = rim + lip_dir * 0.065 + right_dir * side_jitter + Vector3(0.0, 0.03, 0.0)
		else:
			_assign_miss(plan, error_ms, rim, forward_dir, right_dir, true)
	else:
		_assign_miss(plan, error_ms, rim, forward_dir, right_dir, false)

	# Arc height scales naturally with distance so 3-pointers have a gorgeous rainbow arc.
	var distance_arc_bonus: float = clampf(dist_2d * 0.14, 0.25, 1.45)
	var apex_y: float = rim.y + jumpshot.arc_clearance_above_rim + distance_arc_bonus
	if plan.outcome == Outcome.MISS_SHORT:
		apex_y -= 0.22
	elif plan.outcome == Outcome.MISS_LONG:
		apex_y += 0.12

	var solved: Dictionary = solve_ballistic_velocity(start_pos, plan.target_pos, apex_y, gravity)
	plan.launch_velocity = solved["velocity"]
	plan.flight_time = solved["flight_time"]
	return plan


static func build_layup_plan(
	start_pos: Vector3,
	court: CourtData,
	timing_quality: float,
	gravity: float = 9.81
) -> ShotPlan:
	var plan := ShotPlan.new()
	plan.is_layup = true
	plan.is_three = false
	plan.backspin_rad_sec = 10.0

	var rim: Vector3 = court.rim_position
	var make_it: bool = timing_quality >= 0.35 or randf() < 0.85
	if make_it:
		plan.outcome = Outcome.SWISH
		plan.is_make = true
		plan.is_green = timing_quality >= 0.78
		plan.grade_label = "CLEAN LAYUP!" if plan.is_green else "GOOD LAYUP"
		plan.grade_color = Color(0.22, 0.94, 0.48) if plan.is_green else Color(0.98, 0.84, 0.24)
		plan.target_pos = rim + Vector3(0.0, 0.03, 0.0)
	else:
		plan.outcome = Outcome.MISS_SHORT
		plan.is_make = false
		plan.grade_label = "MISSED LAYUP"
		plan.grade_color = Color(0.96, 0.36, 0.30)
		var to_rim: Vector3 = Vector3(rim.x - start_pos.x, 0.0, rim.z - start_pos.z).normalized()
		plan.target_pos = rim - to_rim * 0.23 + Vector3(0.0, 0.04, 0.0)

	var apex_y: float = maxf(start_pos.y + 0.55, rim.y + 0.62)
	var solved: Dictionary = solve_ballistic_velocity(start_pos, plan.target_pos, apex_y, gravity)
	plan.launch_velocity = solved["velocity"]
	plan.flight_time = solved["flight_time"]
	return plan


static func _assign_miss(
	plan: ShotPlan,
	error_ms: float,
	rim: Vector3,
	forward_dir: Vector3,
	right_dir: Vector3,
	slightly: bool
) -> void:
	plan.is_make = false
	var rim_edge_dist: float = 0.225
	var lateral_miss: float = randf_range(-0.12, 0.12)

	if error_ms < 0.0:
		plan.outcome = Outcome.MISS_SHORT
		plan.grade_label = "SLIGHTLY EARLY" if slightly else "EARLY"
		plan.grade_color = Color(0.98, 0.62, 0.22) if slightly else Color(0.96, 0.30, 0.28)
		plan.target_pos = rim - forward_dir * rim_edge_dist + right_dir * lateral_miss + Vector3(0.0, 0.05, 0.0)
	else:
		plan.outcome = Outcome.MISS_LONG
		plan.grade_label = "SLIGHTLY LATE" if slightly else "LATE"
		plan.grade_color = Color(0.98, 0.62, 0.22) if slightly else Color(0.96, 0.30, 0.28)
		plan.target_pos = rim + forward_dir * rim_edge_dist + right_dir * lateral_miss + Vector3(0.0, 0.06, 0.0)
