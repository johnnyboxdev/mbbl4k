class_name CharacterLibrary
extends RefCounted
## Discovers bundled & modded 3D character models (.glb/.gltf/.tscn) and external
## animations (.tres/.res), and retargets stickman-app world-space animations onto
## any Godot humanoid Skeleton3D cleanly at runtime.

const PROCEDURAL_MODEL_ID: String = "__procedural__"
const STICKMAN_SOURCE_SPACE: String = "stickman_world_x_mirrored"


class ModelEntry extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var path: String = ""
	var is_procedural: bool = false
	var is_external_file: bool = false


class AnimEntry extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var source_kind: String = "external" ## "model" or "external"
	var anim_name: String = ""
	var file_path: String = ""


static func discover_models() -> Array[ModelEntry]:
	var results: Array[ModelEntry] = []
	var seen_ids: Dictionary = {}

	# 1. Check bundled default models first so exported builds keep a clean default order.
	for bundled_path: String in [
		"res://assets/characters/adam.glb",
		"res://assets/characters/mbbl4k_player14.glb",
	]:
		if ResourceLoader.exists(bundled_path):
			_add_model_entry(results, seen_ids, bundled_path, bundled_path.get_file().get_basename(), bundled_path, false, false)

	# 2. Scan res://assets/characters for any additional models.
	_scan_res_models_dir("res://assets/characters", results, seen_ids)

	# 3. Scan mod character directories (project, exported exe dir, and user://).
	var mod_dirs: Array[String] = _get_character_mod_dirs()
	for mod_dir: String in mod_dirs:
		_scan_external_models_dir(mod_dir, results, seen_ids)

	# 4. Always offer the built-in procedural athletic rig.
	var proc := ModelEntry.new()
	proc.id = PROCEDURAL_MODEL_ID
	proc.display_name = "Procedural Athletic Rig (Built-in)"
	proc.path = ""
	proc.is_procedural = true
	proc.is_external_file = false
	results.append(proc)
	return results


static func instantiate_model(entry: ModelEntry) -> Node3D:
	if entry == null or entry.is_procedural or entry.path.is_empty():
		return null

	if not entry.is_external_file and entry.path.begins_with("res://") and ResourceLoader.exists(entry.path):
		var packed := load(entry.path) as PackedScene
		if packed != null:
			var inst := packed.instantiate() as Node3D
			if inst != null:
				return inst

	# Fallback / external .glb or .gltf runtime loading via GLTFDocument (matches CourtModLoader).
	var abs_path: String = ProjectSettings.globalize_path(entry.path)
	if not FileAccess.file_exists(abs_path):
		push_warning("CharacterLibrary: Model file not found: %s" % abs_path)
		return null

	var gltf_doc := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var err: Error = gltf_doc.append_from_file(abs_path, gltf_state)
	if err != OK:
		push_warning("CharacterLibrary: Failed to load GLTF '%s' (err %d)" % [abs_path, err])
		return null

	var scene_root: Node = gltf_doc.generate_scene(gltf_state)
	if scene_root is Node3D:
		return scene_root as Node3D

	var wrapper := Node3D.new()
	if scene_root != null:
		wrapper.add_child(scene_root)
	return wrapper


static func discover_external_animations() -> Array[AnimEntry]:
	var results: Array[AnimEntry] = []
	var seen_ids: Dictionary = {}

	# 1. Check bundled stickman Kobe shooting form first.
	var bundled_anim: String = "res://assets/animations/jumpshot_stickman.tres"
	if ResourceLoader.exists(bundled_anim) or FileAccess.file_exists(bundled_anim):
		_add_anim_entry(results, seen_ids, bundled_anim)

	# 2. Scan res://assets/animations and mod animation directories.
	_scan_anims_dir("res://assets/animations", results, seen_ids, true)
	for mod_dir: String in _get_animation_mod_dirs():
		_scan_anims_dir(mod_dir, results, seen_ids, false)

	return results


static func load_and_retarget_animation(
	file_path: String,
	target_skel: Skeleton3D,
	anim_root: Node,
	is_looping_slot: bool
) -> Animation:
	if target_skel == null or anim_root == null or file_path.is_empty():
		return null

	var loaded: Dictionary = _load_raw_animation(file_path)
	var raw_anim: Animation = loaded.get("anim", null) as Animation
	var parsed_as_raw_stickman: bool = bool(loaded.get("raw_stickman", false))
	if raw_anim == null or raw_anim.get_track_count() == 0:
		push_warning("CharacterLibrary: Could not load usable Animation from '%s'" % file_path)
		return null

	var is_stickman_world: bool = parsed_as_raw_stickman \
		or String(raw_anim.get_meta("mbbl4k_source_space", "")) == STICKMAN_SOURCE_SPACE \
		or _detect_stickman_world_space(raw_anim)

	var skel_rel_path: String = String(anim_root.get_path_to(target_skel))
	if not is_stickman_world:
		return _remap_native_animation(raw_anim, target_skel, skel_rel_path, is_looping_slot)

	return _retarget_stickman_animation(raw_anim, target_skel, skel_rel_path, is_looping_slot)


static func animation_has_vertical_hip_motion(anim: Animation, skel: Skeleton3D) -> bool:
	if anim == null or skel == null:
		return false
	var motion_scale: float = maxf(skel.motion_scale, 0.001)
	for i: int in range(anim.get_track_count()):
		if anim.track_get_type(i) != Animation.TYPE_POSITION_3D:
			continue
		var bone_name: String = _extract_bone_name(anim.track_get_path(i))
		if bone_name != "Hips":
			continue
		var key_count: int = anim.track_get_key_count(i)
		if key_count < 2:
			continue
		var min_y: float = INF
		var max_y: float = -INF
		for k: int in range(key_count):
			var v: Variant = anim.track_get_key_value(i, k)
			if v is Vector3:
				var pos: Vector3 = v as Vector3
				min_y = minf(min_y, pos.y)
				max_y = maxf(max_y, pos.y)
		if (max_y - min_y) * motion_scale > 0.12:
			return true
	return false


static func _load_raw_animation(file_path: String) -> Dictionary:
	var result: Dictionary = {"anim": null, "raw_stickman": false}
	if file_path.begins_with("res://") or ResourceLoader.exists(file_path):
		var res: Resource = ResourceLoader.load(file_path)
		if res is Animation:
			var anim_res: Animation = res as Animation
			if _animation_has_keys(anim_res):
				result["anim"] = anim_res
				return result

	# Fallback text parser handles both raw stickman-app exports (separate keys/transitions/values)
	# and standard Godot 4 interleaved rotation_3d .tres files dropped outside res://.
	if file_path.to_lower().ends_with(".tres"):
		return _parse_stickman_tres_text(file_path)
	return result


static func _animation_has_keys(anim: Animation) -> bool:
	for i: int in range(anim.get_track_count()):
		if anim.track_get_key_count(i) > 0:
			return true
	return false


static func _detect_stickman_world_space(anim: Animation) -> bool:
	var left_shin_idx: int = -1
	var right_shin_idx: int = -1
	for i: int in range(anim.get_track_count()):
		if anim.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var bname: String = _extract_bone_name(anim.track_get_path(i))
		if bname == "LeftLowerLeg":
			left_shin_idx = i
		elif bname == "RightLowerLeg":
			right_shin_idx = i
	if left_shin_idx < 0 or right_shin_idx < 0:
		return false
	if anim.track_get_key_count(left_shin_idx) == 0 or anim.track_get_key_count(right_shin_idx) == 0:
		return false
	var ql_v: Variant = anim.track_get_key_value(left_shin_idx, 0)
	var qr_v: Variant = anim.track_get_key_value(right_shin_idx, 0)
	if not (ql_v is Quaternion and qr_v is Quaternion):
		return false
	var ql: Quaternion = (ql_v as Quaternion).normalized()
	var qr: Quaternion = (qr_v as Quaternion).normalized()
	# Angle > ~110° from identity means world-space downward shin vectors, not local knee bends.
	return absf(ql.w) < 0.57 and absf(qr.w) < 0.57


static func _remap_native_animation(
	raw_anim: Animation,
	target_skel: Skeleton3D,
	skel_rel_path: String,
	is_looping_slot: bool
) -> Animation:
	var out_anim: Animation = raw_anim.duplicate(true) as Animation
	for i: int in range(out_anim.get_track_count()):
		var bname: String = _extract_bone_name(out_anim.track_get_path(i))
		if not bname.is_empty() and target_skel.find_bone(bname) >= 0:
			out_anim.track_set_path(i, NodePath("%s:%s" % [skel_rel_path, bname]))
	out_anim.loop_mode = Animation.LOOP_LINEAR if is_looping_slot else Animation.LOOP_NONE
	return out_anim


static func _retarget_stickman_animation(
	raw_anim: Animation,
	target_skel: Skeleton3D,
	skel_rel_path: String,
	is_looping_slot: bool
) -> Animation:
	var bone_tracks: Dictionary = {}
	var times: Array[float] = []

	for i: int in range(raw_anim.get_track_count()):
		if raw_anim.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var bname: String = _extract_bone_name(raw_anim.track_get_path(i))
		if bname.is_empty():
			continue
		bone_tracks[bname] = i
		for k: int in range(raw_anim.track_get_key_count(i)):
			var kt: float = raw_anim.track_get_key_time(i, k)
			var exists: bool = false
			for existing_t: float in times:
				if absf(existing_t - kt) < 0.0005:
					exists = true
					break
			if not exists:
				times.append(kt)

	if times.is_empty():
		return null
	times.sort()

	var bone_count: int = target_skel.get_bone_count()
	var topo_bones: Array[int] = _get_topological_bone_order(target_skel)

	var primary_children: Dictionary = {
		"Hips": "Spine",
		"Spine": "Chest",
		"Chest": "UpperChest",
		"UpperChest": "Neck",
		"Neck": "Head",
		"LeftShoulder": "LeftUpperArm",
		"LeftUpperArm": "LeftLowerArm",
		"LeftLowerArm": "LeftHand",
		"LeftHand": "LeftMiddleProximal",
		"RightShoulder": "RightUpperArm",
		"RightUpperArm": "RightLowerArm",
		"RightLowerArm": "RightHand",
		"RightHand": "RightMiddleProximal",
		"LeftUpperLeg": "LeftLowerLeg",
		"LeftLowerLeg": "LeftFoot",
		"LeftFoot": "LeftToes",
		"RightUpperLeg": "RightLowerLeg",
		"RightLowerLeg": "RightFoot",
		"RightFoot": "RightToes",
	}

	var global_rest: Array[Transform3D] = []
	var global_rest_q: Array[Quaternion] = []
	var rest_origin_local: Array[Vector3] = []
	var rest_dir: Array[Vector3] = []
	global_rest.resize(bone_count)
	global_rest_q.resize(bone_count)
	rest_origin_local.resize(bone_count)
	rest_dir.resize(bone_count)

	for idx: int in range(bone_count):
		var gr: Transform3D = target_skel.get_bone_global_rest(idx)
		global_rest[idx] = gr
		global_rest_q[idx] = gr.basis.get_rotation_quaternion().normalized()
		rest_origin_local[idx] = target_skel.get_bone_rest(idx).origin

	for idx: int in range(bone_count):
		var bname: String = target_skel.get_bone_name(idx)
		var dir: Vector3 = (global_rest[idx].basis * Vector3.UP).normalized()
		if bname == "Head":
			dir = Vector3.UP
		elif primary_children.has(bname):
			var child_name: String = str(primary_children[bname])
			var c_idx: int = target_skel.find_bone(child_name)
			if c_idx < 0 and bname == "Chest":
				c_idx = target_skel.find_bone("Neck")
			if c_idx >= 0:
				var diff: Vector3 = global_rest[c_idx].origin - global_rest[idx].origin
				if diff.length_squared() > 0.000001:
					dir = diff.normalized()
			elif bname == "LeftHand" or bname == "RightHand":
				var arm_name: String = "LeftLowerArm" if bname == "LeftHand" else "RightLowerArm"
				var a_idx: int = target_skel.find_bone(arm_name)
				if a_idx >= 0:
					var arm_diff: Vector3 = global_rest[idx].origin - global_rest[a_idx].origin
					if arm_diff.length_squared() > 0.000001:
						dir = arm_diff.normalized()
			elif bname == "LeftFoot" or bname == "RightFoot":
				dir = Vector3(0.0, 0.0, 1.0)
		rest_dir[idx] = dir

	var foot_bone_indices: Array[int] = []
	for fname: String in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
		var f_idx: int = target_skel.find_bone(fname)
		if f_idx >= 0:
			foot_bone_indices.append(f_idx)

	var min_rest_foot_y: float = 0.025
	if not foot_bone_indices.is_empty():
		min_rest_foot_y = INF
		for f_idx: int in foot_bone_indices:
			min_rest_foot_y = minf(min_rest_foot_y, global_rest[f_idx].origin.y)

	var out_anim := Animation.new()
	out_anim.length = raw_anim.length
	out_anim.resource_name = raw_anim.resource_name
	out_anim.loop_mode = Animation.LOOP_LINEAR if is_looping_slot else Animation.LOOP_NONE

	var rot_track_for_bone: Dictionary = {}
	for idx: int in topo_bones:
		var bname: String = target_skel.get_bone_name(idx)
		var t_idx: int = out_anim.add_track(Animation.TYPE_ROTATION_3D)
		out_anim.track_set_path(t_idx, NodePath("%s:%s" % [skel_rel_path, bname]))
		out_anim.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_LINEAR)
		rot_track_for_bone[idx] = t_idx

	var hips_idx: int = target_skel.find_bone("Hips")
	var hips_pos_track: int = -1
	if hips_idx >= 0:
		hips_pos_track = out_anim.add_track(Animation.TYPE_POSITION_3D)
		out_anim.track_set_path(hips_pos_track, NodePath("%s:Hips" % skel_rel_path))
		out_anim.track_set_interpolation_type(hips_pos_track, Animation.INTERPOLATION_LINEAR)

	var motion_scale: float = maxf(target_skel.motion_scale, 0.001)

	for fi: int in range(times.size()):
		var t: float = times[fi]
		var q_delta: Array[Quaternion] = []
		var g_pose_rot: Array[Quaternion] = []
		var g_pose_pos: Array[Vector3] = []
		q_delta.resize(bone_count)
		g_pose_rot.resize(bone_count)
		g_pose_pos.resize(bone_count)

		for idx: int in topo_bones:
			var bname: String = target_skel.get_bone_name(idx)
			var p_idx: int = target_skel.get_bone_parent(idx)
			var p_delta: Quaternion = q_delta[p_idx] if p_idx >= 0 else Quaternion.IDENTITY

			if bone_tracks.has(bname):
				var q_app: Quaternion = raw_anim.rotation_track_interpolate(int(bone_tracks[bname]), t).normalized()
				var d_app: Vector3 = (Basis(q_app) * Vector3.UP).normalized()
				# Convert stickman space (+X right, +Z forward) to glTF/Godot (+X left, +Z forward).
				var d_char: Vector3 = Vector3(-d_app.x, d_app.y, d_app.z).normalized()
				var carried: Vector3 = (Basis(p_delta) * rest_dir[idx]).normalized()
				q_delta[idx] = (_quat_from_to(carried, d_char) * p_delta).normalized()
			else:
				q_delta[idx] = p_delta

			var g_target: Quaternion = (q_delta[idx] * global_rest_q[idx]).normalized()
			var q_local: Quaternion
			if p_idx < 0:
				q_local = g_target
				g_pose_rot[idx] = g_target
				g_pose_pos[idx] = global_rest[idx].origin
			else:
				var g_parent_pose: Quaternion = (q_delta[p_idx] * global_rest_q[p_idx]).normalized()
				q_local = (g_parent_pose.inverse() * g_target).normalized()
				g_pose_rot[idx] = (g_pose_rot[p_idx] * q_local).normalized()
				g_pose_pos[idx] = g_pose_pos[p_idx] + (Basis(g_pose_rot[p_idx]) * rest_origin_local[idx])

			out_anim.rotation_track_insert_key(int(rot_track_for_bone[idx]), t, q_local)

		if hips_pos_track >= 0:
			var min_posed_foot_y: float = min_rest_foot_y
			if not foot_bone_indices.is_empty():
				min_posed_foot_y = INF
				for f_idx: int in foot_bone_indices:
					min_posed_foot_y = minf(min_posed_foot_y, g_pose_pos[f_idx].y)
			var ground_shift_y: float = min_rest_foot_y - min_posed_foot_y
			var jump_lift: float = 0.0
			if not is_looping_slot and fi > 0 and fi < times.size() - 1 and ground_shift_y > -0.10:
				jump_lift = 0.36
			var hips_rest_origin: Vector3 = rest_origin_local[hips_idx]
			var hips_pos_meters := Vector3(
				hips_rest_origin.x,
				hips_rest_origin.y + ground_shift_y + jump_lift,
				hips_rest_origin.z
			)
			out_anim.position_track_insert_key(hips_pos_track, t, hips_pos_meters / motion_scale)

	return out_anim


static func _get_topological_bone_order(skel: Skeleton3D) -> Array[int]:
	var count: int = skel.get_bone_count()
	var order: Array[int] = []
	var queue: Array[int] = []
	var children_map: Array = []
	children_map.resize(count)
	for i: int in range(count):
		children_map[i] = []

	for i: int in range(count):
		var p: int = skel.get_bone_parent(i)
		if p < 0:
			queue.append(i)
		else:
			(children_map[p] as Array).append(i)

	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		order.append(cur)
		for child_v: Variant in (children_map[cur] as Array):
			queue.append(int(child_v))
	return order


static func _quat_from_to(from_v: Vector3, to_v: Vector3) -> Quaternion:
	var u: Vector3 = from_v.normalized()
	var v: Vector3 = to_v.normalized()
	var d: float = clampf(u.dot(v), -1.0, 1.0)
	if d > 0.99999:
		return Quaternion.IDENTITY
	if d < -0.99999:
		var axis: Vector3 = Vector3.RIGHT.cross(u)
		if axis.length_squared() < 0.000001:
			axis = Vector3.BACK.cross(u)
		axis = axis.normalized()
		return Quaternion(axis.x, axis.y, axis.z, 0.0).normalized()
	var c: Vector3 = u.cross(v)
	return Quaternion(c.x, c.y, c.z, 1.0 + d).normalized()


static func _parse_stickman_tres_text(file_path: String) -> Dictionary:
	var out: Dictionary = {"anim": null, "raw_stickman": false}
	var abs_path: String = ProjectSettings.globalize_path(file_path)
	if not FileAccess.file_exists(abs_path):
		return out
	var text: String = FileAccess.get_file_as_string(abs_path)
	if text.is_empty():
		return out

	var anim := Animation.new()
	var rx_name := RegEx.new()
	rx_name.compile('resource_name\\s*=\\s*"([^"]+)"')
	var m_name: RegExMatch = rx_name.search(text)
	if m_name != null:
		anim.resource_name = m_name.get_string(1)

	var rx_len := RegEx.new()
	rx_len.compile('length\\s*=\\s*([0-9.eE+-]+)')
	var m_len: RegExMatch = rx_len.search(text)
	if m_len != null:
		anim.length = float(m_len.get_string(1))

	var rx_meta := RegEx.new()
	rx_meta.compile('metadata/mbbl4k_source_space\\s*=\\s*"([^"]+)"')
	var m_meta: RegExMatch = rx_meta.search(text)
	if m_meta != null:
		anim.set_meta("mbbl4k_source_space", m_meta.get_string(1))

	# Split track definitions by index using regex matches.
	var track_type_rx := RegEx.new()
	track_type_rx.compile('(?m)^tracks/(\\d+)/type\\s*=\\s*"([^"]+)"')
	var type_matches: Array[RegExMatch] = track_type_rx.search_all(text)
	if type_matches.is_empty():
		return out

	var rx_path := RegEx.new()
	rx_path.compile('tracks/\\d+/path\\s*=\\s*NodePath\\("([^"]+)"\\)')
	var rx_keys := RegEx.new()
	rx_keys.compile('tracks/\\d+/keys\\s*=\\s*PackedFloat32Array\\(([^)]*)\\)')
	var rx_vals := RegEx.new()
	rx_vals.compile('tracks/\\d+/values\\s*=\\s*\\[(.*)\\]')
	var rx_quat := RegEx.new()
	rx_quat.compile('Quaternion\\(([^)]+)\\)')

	var saw_raw_values: bool = false
	for mi: int in range(type_matches.size()):
		var cur_match: RegExMatch = type_matches[mi]
		var ttype: String = cur_match.get_string(2)
		if ttype != "rotation_3d":
			continue
		var start_pos: int = cur_match.get_start()
		var end_pos: int = type_matches[mi + 1].get_start() if (mi + 1 < type_matches.size()) else text.length()
		var block: String = text.substr(start_pos, end_pos - start_pos)

		var mp: RegExMatch = rx_path.search(block)
		var mk: RegExMatch = rx_keys.search(block)
		if mp == null or mk == null:
			continue

		var key_floats: PackedFloat32Array = _parse_float_csv(mk.get_string(1))
		var mv: RegExMatch = rx_vals.search(block)
		var t_idx: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t_idx, NodePath(mp.get_string(1)))
		anim.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_LINEAR)

		if mv != null:
			saw_raw_values = true
			var qmatches: Array[RegExMatch] = rx_quat.search_all(mv.get_string(1))
			var key_count: int = mini(key_floats.size(), qmatches.size())
			for k: int in range(key_count):
				var qc: PackedFloat32Array = _parse_float_csv(qmatches[k].get_string(1))
				if qc.size() >= 4:
					var q := Quaternion(qc[0], qc[1], qc[2], qc[3]).normalized()
					anim.rotation_track_insert_key(t_idx, key_floats[k], q)
		elif key_floats.size() % 6 == 0:
			var kcount: int = key_floats.size() / 6
			for k: int in range(kcount):
				var off: int = k * 6
				var t: float = key_floats[off]
				var q := Quaternion(key_floats[off + 2], key_floats[off + 3], key_floats[off + 4], key_floats[off + 5]).normalized()
				anim.rotation_track_insert_key(t_idx, t, q)

	if not _animation_has_keys(anim):
		return out
	out["anim"] = anim
	out["raw_stickman"] = saw_raw_values
	return out


static func _parse_float_csv(csv: String) -> PackedFloat32Array:
	var vals := PackedFloat32Array()
	for part: String in csv.split(","):
		var s: String = part.strip_edges()
		if not s.is_empty():
			vals.append(float(s))
	return vals


static func _extract_bone_name(track_path: NodePath) -> String:
	var s: String = String(track_path)
	var colon_idx: int = s.find(":")
	if colon_idx < 0:
		return ""
	return s.substr(colon_idx + 1)


static func _add_model_entry(
	results: Array[ModelEntry],
	seen_ids: Dictionary,
	id: String,
	display_name: String,
	path: String,
	is_procedural: bool,
	is_external_file: bool
) -> void:
	if seen_ids.has(id):
		return
	seen_ids[id] = true
	var entry := ModelEntry.new()
	entry.id = id
	entry.display_name = display_name
	entry.path = path
	entry.is_procedural = is_procedural
	entry.is_external_file = is_external_file
	results.append(entry)


static func _scan_res_models_dir(res_dir: String, results: Array[ModelEntry], seen_ids: Dictionary) -> void:
	var dir := DirAccess.open(res_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var item: String = dir.get_next()
	while not item.is_empty():
		if not dir.current_is_dir() and not item.begins_with("."):
			var clean_name: String = item
			if clean_name.ends_with(".remap"):
				clean_name = clean_name.trim_suffix(".remap")
			if not clean_name.ends_with(".import"):
				var lower: String = clean_name.to_lower()
				if lower.ends_with(".glb") or lower.ends_with(".gltf") or lower.ends_with(".tscn") or lower.ends_with(".scn"):
					var res_path: String = res_dir.path_join(clean_name)
					_add_model_entry(results, seen_ids, res_path, clean_name.get_basename(), res_path, false, false)
		item = dir.get_next()
	dir.list_dir_end()


static func _scan_external_models_dir(abs_dir: String, results: Array[ModelEntry], seen_ids: Dictionary) -> void:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var item: String = dir.get_next()
	while not item.is_empty():
		if not dir.current_is_dir() and not item.begins_with("."):
			var lower: String = item.to_lower()
			if lower.ends_with(".glb") or lower.ends_with(".gltf"):
				var full_path: String = abs_dir.path_join(item)
				_add_model_entry(results, seen_ids, full_path, "[Mod] %s" % item.get_basename(), full_path, false, true)
		item = dir.get_next()
	dir.list_dir_end()


static func _scan_anims_dir(dir_path: String, results: Array[AnimEntry], seen_ids: Dictionary, is_res_dir: bool) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var item: String = dir.get_next()
	while not item.is_empty():
		if not dir.current_is_dir() and not item.begins_with("."):
			var clean_name: String = item
			if is_res_dir and clean_name.ends_with(".remap"):
				clean_name = clean_name.trim_suffix(".remap")
			if not clean_name.ends_with(".import"):
				var lower: String = clean_name.to_lower()
				if lower.ends_with(".tres") or lower.ends_with(".res"):
					var full_path: String = dir_path.path_join(clean_name)
					_add_anim_entry(results, seen_ids, full_path)
		item = dir.get_next()
	dir.list_dir_end()


static func _add_anim_entry(results: Array[AnimEntry], seen_ids: Dictionary, path: String) -> void:
	var entry_id: String = "ext:%s" % path
	if seen_ids.has(entry_id):
		return
	seen_ids[entry_id] = true

	var base_name: String = path.get_file().get_basename()
	var anim_name: String = _peek_tres_resource_name(path)
	var disp: String = "[External] %s" % base_name
	if not anim_name.is_empty() and anim_name != base_name:
		disp = "[External] %s (%s)" % [base_name, anim_name]

	var entry := AnimEntry.new()
	entry.id = entry_id
	entry.display_name = disp
	entry.source_kind = "external"
	entry.anim_name = anim_name if not anim_name.is_empty() else base_name
	entry.file_path = path
	results.append(entry)


static func _peek_tres_resource_name(path: String) -> String:
	if not path.to_lower().ends_with(".tres"):
		return ""
	var abs_path: String = ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs_path):
		return ""
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return ""
	var rx := RegEx.new()
	rx.compile('resource_name\\s*=\\s*"([^"]+)"')
	for _i: int in range(16):
		if f.eof_reached():
			break
		var line: String = f.get_line()
		var m: RegExMatch = rx.search(line)
		if m != null:
			return m.get_string(1)
	return ""


static func _get_character_mod_dirs() -> Array[String]:
	var dirs: Array[String] = []
	var res_mods: String = ProjectSettings.globalize_path("res://mods/characters")
	dirs.append(res_mods)

	var exe_mods: String = OS.get_executable_path().get_base_dir().path_join("mods/characters")
	if not dirs.has(exe_mods):
		dirs.append(exe_mods)

	var user_mods: String = ProjectSettings.globalize_path("user://mods/characters")
	DirAccess.make_dir_recursive_absolute(user_mods)
	if not dirs.has(user_mods):
		dirs.append(user_mods)
	return dirs


static func _get_animation_mod_dirs() -> Array[String]:
	var dirs: Array[String] = []
	var res_mods: String = ProjectSettings.globalize_path("res://mods/animations")
	dirs.append(res_mods)

	var exe_mods: String = OS.get_executable_path().get_base_dir().path_join("mods/animations")
	if not dirs.has(exe_mods):
		dirs.append(exe_mods)

	var user_mods: String = ProjectSettings.globalize_path("user://mods/animations")
	DirAccess.make_dir_recursive_absolute(user_mods)
	if not dirs.has(user_mods):
		dirs.append(user_mods)
	return dirs
