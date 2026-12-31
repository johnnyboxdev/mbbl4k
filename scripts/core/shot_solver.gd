class_name ShotSolver
extends RefCounted
## Pure ballistic shot solver & timing-based outcome evaluator.
## Supports Regular Jumpers, Tim Duncan Bank Shots (glass aim), Fadeaways, Stepbacks, Layups, and Dunks.

enum Outcome {
	SWISH,
	RIM_MAKE,
	MISS_SHORT,
	MISS_LONG,
	MISS_LEFT,
	MISS_RIGHT,
}

enum ShotKind {
	REGULAR,
	BANK_SHOT,
	FADEAWAY,
	STEPBACK,
	LAYUP,
	DUNK,
}


class ShotPlan extends RefCounted:
	var outcome: Outcome = Outcome.SWISH
	var shot_kind: ShotKind = ShotKind.REGULAR
	var is_make: bool = true
	var is_green: bool = false
	var is_three: bool = false
	var is_bank_shot: bool = false
	var is_layup: bool = false
	var is_dunk: bool = false
	var timing_error_ms: float = 0.0
	var grade_label: String = "GREEN!"
	var grade_color: Color = Color(0.18, 0.95, 0.42)
	var target_pos: Vector3 = Vector3.ZERO
	var bank_target_pos: Vector3 = Vector3.ZERO
	var launch_velocity: Vector3 = Vector3.ZERO
	var flight_time: float = 1.0
	var backspin_rad_sec: float = 15.0


static func solve_ballistic_velocity(
	start_pos: Vector3,
	target_pos: Vector3,
	apex_y: float,
	gravity: float = 9.8
) -> Dictionary:
	var safe_apex: float = maxf(apex_y, maxf(start_pos.y, target_pos.y) + 0.30)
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
	gravity: float = 9.8,
	shot_kind: ShotKind = ShotKind.REGULAR,
	shot_rating: float = 82.0
) -> ShotPlan:
	var plan := ShotPlan.new()
	plan.shot_kind = shot_kind
	plan.is_bank_shot = shot_kind == ShotKind.BANK_SHOT
	var rim: Vector3 = court.rim_position
	plan.is_three = court.is_three_pointer(player_ground_pos)
	plan.backspin_rad_sec = jumpshot.backspin_rad_sec

	var dist_2d: float = Vector2(player_ground_pos.x - rim.x, player_ground_pos.z - rim.z).length()
	var error_sec: float = hold_time - jumpshot.peak_release_time
	var error_ms: float = error_sec * 1000.0
	var abs_ms: float = absf(error_ms)
	plan.timing_error_ms = error_ms

	# Degree-of-difficulty tuning: Fadeaways & Stepbacks are slightly tighter; Midrange Bank Shots are forgiving!
	var difficulty_scale: float = 1.0
	match shot_kind:
		ShotKind.BANK_SHOT:
			difficulty_scale = 1.08 if dist_2d <= 6.2 else 0.85
		ShotKind.FADEAWAY:
			difficulty_scale = 0.88
		ShotKind.STEPBACK:
			difficulty_scale = 0.90

	var attr_norm: float = clampf((shot_rating - 25.0) / 74.0, 0.0, 1.0)
	var attr_window_scale: float = lerpf(0.68, 1.18, attr_norm)
	var range_factor: float = clampf(1.0 - maxf(dist_2d - 5.0, 0.0) * 0.045, 0.68, 1.08)
	var move_penalty: float = clampf(1.0 - move_speed_at_gather * 0.038, 0.76, 1.0)
	var effective_green_ms: float = jumpshot.green_window_ms * range_factor * move_penalty * difficulty_scale * attr_window_scale
	var effective_good_ms: float = jumpshot.good_window_ms * range_factor * move_penalty * difficulty_scale * attr_window_scale

	var to_rim_flat: Vector3 = Vector3(rim.x - start_pos.x, 0.0, rim.z - start_pos.z)
	var forward_dir: Vector3 = to_rim_flat.normalized() if to_rim_flat.length() > 0.05 else Vector3(0.0, 0.0, -1.0)
	var right_dir: Vector3 = Vector3(-forward_dir.z, 0.0, forward_dir.x)

	var prefix: String = ""
	match shot_kind:
		ShotKind.BANK_SHOT:
			prefix = "BANK • "
		ShotKind.FADEAWAY:
			prefix = "FADEAWAY • "
		ShotKind.STEPBACK:
			prefix = "STEPBACK • "

	if abs_ms <= effective_green_ms:
		plan.outcome = Outcome.SWISH
		plan.is_make = true
		plan.is_green = true
		plan.grade_label = "%sGREEN!" % prefix
		plan.grade_color = Color(0.18, 0.96, 0.44)
		plan.target_pos = rim + Vector3(0.0, 0.02, 0.0)
	elif abs_ms <= effective_good_ms:
		var normalized_err: float = (abs_ms - effective_green_ms) / maxf(effective_good_ms - effective_green_ms, 1.0)
		var make_chance: float = lerpf(0.86, 0.34, normalized_err) + lerpf(-0.22, 0.14, attr_norm)
		if dist_2d > 8.5:
			make_chance *= 0.65
		make_chance = clampf(make_chance, 0.08, 0.94)

		if randf() <= make_chance:
			plan.outcome = Outcome.RIM_MAKE
			plan.is_make = true
			var timing_lbl: String = "SLIGHTLY EARLY" if error_ms < 0.0 else "SLIGHTLY LATE"
			plan.grade_label = "%s%s" % [prefix, timing_lbl]
			plan.grade_color = Color(0.98, 0.84, 0.24)
			var lip_dir: Vector3 = -forward_dir if error_ms < 0.0 else forward_dir
			var side_jitter: float = randf_range(-0.045, 0.045)
			plan.target_pos = rim + lip_dir * 0.065 + right_dir * side_jitter + Vector3(0.0, 0.03, 0.0)
		else:
			_assign_miss(plan, error_ms, rim, forward_dir, right_dir, true, prefix)
	else:
		_assign_miss(plan, error_ms, rim, forward_dir, right_dir, false, prefix)

	# Compute exact flight aim point: Tim Duncan Bank Shot aims at the glass shooter's square!
	var flight_target: Vector3 = plan.target_pos
	var distance_arc_bonus: float = clampf(dist_2d * 0.14, 0.25, 1.45)
	var apex_y: float = rim.y + jumpshot.arc_clearance_above_rim + distance_arc_bonus

	if plan.is_bank_shot:
		# Backboard face sits at rim.z - 0.375; ball center contacts at rim.z - 0.375 + 0.121.
		var glass_z: float = rim.z - 0.254
		var glass_x: float = clampf(start_pos.x * 0.14, -0.24, 0.24)
		var glass_y: float = rim.y + 0.44
		if not plan.is_make:
			# Missed bank shots hit too high/low or wide on the glass.
			glass_y += -0.18 if error_ms < 0.0 else 0.24
			glass_x += randf_range(-0.18, 0.18)
		plan.bank_target_pos = Vector3(glass_x, glass_y, glass_z)
		flight_target = plan.bank_target_pos
		apex_y = maxf(glass_y + 0.65 + dist_2d * 0.10, start_pos.y + 1.05)
	else:
		if plan.outcome == Outcome.MISS_SHORT:
			apex_y -= 0.22
		elif plan.outcome == Outcome.MISS_LONG:
			apex_y += 0.12

	var solved: Dictionary = solve_ballistic_velocity(start_pos, flight_target, apex_y, gravity)
	plan.launch_velocity = solved["velocity"]
	plan.flight_time = solved["flight_time"]
	return plan


static func build_layup_plan(
	start_pos: Vector3,
	court: CourtData,
	make_chance: float,
	hand_label: String = "LAYUP",
	gravity: float = 9.8,
	is_floater: bool = false
) -> ShotPlan:
	var plan := ShotPlan.new()
	plan.shot_kind = ShotKind.LAYUP
	plan.is_layup = true
	plan.is_three = false
	plan.backspin_rad_sec = 12.0 if is_floater else 10.0

	var rim: Vector3 = court.rim_position
	var chance: float = clampf(make_chance, 0.05, 0.995)
	var make_it: bool = randf() <= chance
	if make_it:
		plan.outcome = Outcome.SWISH
		plan.is_make = true
		plan.is_green = chance >= 0.85
		plan.grade_label = "%s!" % hand_label
		plan.grade_color = Color(0.22, 0.94, 0.48) if plan.is_green else Color(0.98, 0.84, 0.24)
		plan.target_pos = rim + Vector3(0.0, 0.03, 0.0)
	else:
		plan.outcome = Outcome.MISS_SHORT
		plan.is_make = false
		plan.is_green = false
		plan.grade_label = "MISSED %s" % hand_label
		plan.grade_color = Color(0.96, 0.36, 0.30)
		var to_rim_flat: Vector3 = Vector3(rim.x - start_pos.x, 0.0, rim.z - start_pos.z)
		var to_rim: Vector3 = to_rim_flat.normalized() if to_rim_flat.length() > 0.05 else Vector3(0.0, 0.0, -1.0)
		plan.target_pos = rim - to_rim * 0.23 + Vector3(0.0, 0.04, 0.0)

	var apex_y: float = maxf(start_pos.y + 0.95, rim.y + 1.15) if is_floater else maxf(start_pos.y + 0.35, rim.y + 0.45)
	var solved: Dictionary = solve_ballistic_velocity(start_pos, plan.target_pos, apex_y, gravity)
	plan.launch_velocity = solved["velocity"]
	plan.flight_time = solved["flight_time"]
	return plan


static func build_dunk_plan(
	start_pos: Vector3,
	court: CourtData,
	make_chance: float,
	dunk_label: String = "DUNK!",
	gravity: float = 9.8
) -> ShotPlan:
	var plan := ShotPlan.new()
	plan.shot_kind = ShotKind.DUNK
	plan.is_dunk = true
	plan.is_three = false
	plan.backspin_rad_sec = 4.0

	var rim: Vector3 = court.rim_position
	var chance: float = clampf(make_chance, 0.05, 0.998)
	var make_it: bool = randf() <= chance
	var to_rim_flat: Vector3 = Vector3(rim.x - start_pos.x, 0.0, rim.z - start_pos.z)
	var flat_dist: float = to_rim_flat.length()
	var to_rim: Vector3 = to_rim_flat.normalized() if flat_dist > 0.05 else Vector3(0.0, 0.0, -1.0)

	if make_it:
		plan.outcome = Outcome.SWISH
		plan.is_make = true
		plan.is_green = true
		plan.grade_label = dunk_label
		plan.grade_color = Color(1.0, 0.78, 0.18)
		plan.target_pos = rim
		if flat_dist <= 0.38 and start_pos.y >= rim.y - 0.05:
			plan.launch_velocity = Vector3((rim.x - start_pos.x) * 8.0, -5.8, (rim.z - start_pos.z) * 8.0)
			plan.flight_time = 0.18
		else:
			var apex_y: float = maxf(start_pos.y + 0.06, rim.y + 0.16)
			var solved: Dictionary = solve_ballistic_velocity(start_pos, rim, apex_y, gravity)
			plan.launch_velocity = solved["velocity"]
			plan.flight_time = solved["flight_time"]
	else:
		plan.outcome = Outcome.MISS_LONG
		plan.is_make = false
		plan.is_green = false
		plan.grade_label = "RIMMED OUT!"
		plan.grade_color = Color(0.96, 0.36, 0.30)
		plan.target_pos = rim + to_rim * 0.22 + Vector3(0.0, 0.04, 0.0)
		var miss_apex: float = maxf(start_pos.y + 0.08, rim.y + 0.20)
		var solved_miss: Dictionary = solve_ballistic_velocity(start_pos, plan.target_pos, miss_apex, gravity)
		plan.launch_velocity = solved_miss["velocity"]
		plan.flight_time = solved_miss["flight_time"]
	return plan


static func _assign_miss(
	plan: ShotPlan,
	error_ms: float,
	rim: Vector3,
	forward_dir: Vector3,
	right_dir: Vector3,
	slightly: bool,
	prefix: String
) -> void:
	plan.is_make = false
	var rim_edge_dist: float = 0.225
	var lateral_miss: float = randf_range(-0.12, 0.12)

	if error_ms < 0.0:
		plan.outcome = Outcome.MISS_SHORT
		var timing_lbl: String = "SLIGHTLY EARLY" if slightly else "EARLY"
		plan.grade_label = "%s%s" % [prefix, timing_lbl]
		plan.grade_color = Color(0.98, 0.62, 0.22) if slightly else Color(0.96, 0.30, 0.28)
		plan.target_pos = rim - forward_dir * rim_edge_dist + right_dir * lateral_miss + Vector3(0.0, 0.05, 0.0)
	else:
		plan.outcome = Outcome.MISS_LONG
		var timing_lbl: String = "SLIGHTLY LATE" if slightly else "LATE"
		plan.grade_label = "%s%s" % [prefix, timing_lbl]
		plan.grade_color = Color(0.98, 0.62, 0.22) if slightly else Color(0.96, 0.30, 0.28)
		plan.target_pos = rim + forward_dir * rim_edge_dist + right_dir * lateral_miss + Vector3(0.0, 0.06, 0.0)
