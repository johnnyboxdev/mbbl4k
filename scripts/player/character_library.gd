class_name CharacterLibrary
extends RefCounted
## Discovers bundled & modded 3D character models (.glb/.gltf/.tscn) and external
## animations (.tres/.res/.glb/.gltf), and retargets both stickman-app world-space
## animations and arbitrary humanoid .glb clips onto any Godot Skeleton3D cleanly.

const PROCEDURAL_MODEL_ID: String = "__procedural__"
const STICKMAN_SOURCE_SPACE: String = "stickman_world_x_mirrored"
const GLB_MAGIC: int = 0x46546C67 # "glTF"
const GLB_CHUNK_JSON: int = 0x4E4F534A # "JSON"
const GLB_CHUNK_BIN: int = 0x004E4942 # "BIN\0"
const DEFAULT_BAKE_FPS: float = 60.0
const STANDARD_DCC_FPS: Array[float] = [24.0, 25.0, 29.97, 30.0, 48.0, 50.0, 59.94, 60.0]
const BALL_ANCHOR_NAME: String = "MBBL4K_BallAnchor"
const BALL_BONE_CANDIDATES: Array[String] = ["Ball_Bone", "MBBL4K_Ball_Bone", "Ball", "Basketball"]
const BALL_NODE_CANDIDATES: Array[String] = ["MBBL4K_Basketball", "MBBL4K_Ball_Socket"]
const DRIBBLE_NAME_TOKENS: Array[String] = ["dribble", "crossover", "hesi", "behind", "btb", "inandout"]

const LIMB_ALIGN_BONES: Array[String] = [
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"RightUpperLeg",
	"RightLowerLeg",
]


class ModelEntry extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var path: String = ""
	var is_procedural: bool = false
	var is_external_file: bool = false


class AnimEntry extends RefCounted:
	var id: String = ""
	var display_name: String = ""
	var source_kind: String = "external" ## "model", "external", or "glb"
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
			var info: Dictionary = _peek_glb_info(bundled_path)
			if bool(info.get("valid", false)) and not bool(info.get("has_meshes", true)):
				continue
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

	var scene_root: Node = gltf_doc.generate_scene(gltf_state, DEFAULT_BAKE_FPS)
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

	# 2. Scan animation folders for .tres/.res/.glb/.gltf clips.
	_scan_anims_dir("res://assets/animations", results, seen_ids, true, false)
	for mod_dir: String in _get_animation_mod_dirs():
		_scan_anims_dir(mod_dir, results, seen_ids, false, false)

	# 3. Scan character folders for .glb/.gltf animation clips (so stickman.glb & other rigs work directly!).
	_scan_anims_dir("res://assets/characters", results, seen_ids, true, true)
	for char_dir: String in _get_character_mod_dirs():
		_scan_anims_dir(char_dir, results, seen_ids, false, true)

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
		or String(raw_anim.get_meta("mbbl4k_source_space", "")) == STICKMAN_SOURCE_SPACE

	var skel_rel_path: String = String(anim_root.get_path_to(target_skel))
	if not is_stickman_world:
		return _remap_native_animation(raw_anim, target_skel, skel_rel_path, is_looping_slot, file_path)

	return _retarget_stickman_animation(raw_anim, target_skel, skel_rel_path, is_looping_slot, file_path)


static func load_and_retarget_glb_clip(
	glb_path: String,
	clip_name: String,
	target_skel: Skeleton3D,
	anim_root: Node,
	is_looping_slot: bool
) -> Animation:
	if target_skel == null or anim_root == null or glb_path.is_empty() or clip_name.is_empty():
		return null

	var gltf_doc := GLTFDocument.new()
	var gltf_state := GLTFState.new()
	var err: Error = ERR_FILE_NOT_FOUND

	if glb_path.to_lower().ends_with(".gltf"):
		var abs_path: String = ProjectSettings.globalize_path(glb_path)
		if not FileAccess.file_exists(abs_path):
			push_warning("CharacterLibrary: GLTF clip file not found: %s" % abs_path)
			return null
		err = gltf_doc.append_from_file(abs_path, gltf_state)
	else:
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(glb_path)
		if bytes.is_empty():
			var abs_path: String = ProjectSettings.globalize_path(glb_path)
			bytes = FileAccess.get_file_as_bytes(abs_path)
		if bytes.is_empty():
			push_warning("CharacterLibrary: GLB clip file not found or empty: %s" % glb_path)
			return null
		err = gltf_doc.append_from_buffer(bytes, "", gltf_state)

	if err != OK:
		push_warning("CharacterLibrary: Failed to parse GLB/GLTF '%s' (err %d)" % [glb_path, err])
		return null

	var src_inst: Node = gltf_doc.generate_scene(gltf_state, DEFAULT_BAKE_FPS)
	if src_inst == null:
		push_warning("CharacterLibrary: GLTFDocument returned null scene for '%s'" % glb_path)
		return null

	var src_skel := _find_node_of_type(src_inst, "Skeleton3D") as Skeleton3D
	var src_anim_player := _find_node_of_type(src_inst, "AnimationPlayer") as AnimationPlayer
	if src_skel == null or src_anim_player == null:
		push_warning("CharacterLibrary: '%s' lacks Skeleton3D or AnimationPlayer" % glb_path)
		src_inst.free()
		return null

	var src_anim: Animation = null
	if src_anim_player.has_animation(clip_name):
		src_anim = src_anim_player.get_animation(clip_name)
	else:
		var suffix: String = "/" + clip_name
		for nm_v: Variant in src_anim_player.get_animation_list():
			var nm: String = str(nm_v)
			if nm == clip_name or nm.ends_with(suffix):
				src_anim = src_anim_player.get_animation(nm)
				break

	if src_anim == null:
		push_warning("CharacterLibrary: Clip '%s' not found in '%s'" % [clip_name, glb_path])
		src_inst.free()
		return null

	var skel_rel_path: String = String(anim_root.get_path_to(target_skel))
	var out_anim: Animation = _retarget_skeleton_animation(
		src_anim,
		src_skel,
		target_skel,
		skel_rel_path,
		is_looping_slot,
		"%s::%s" % [glb_path.get_file(), clip_name]
	)
	if out_anim != null:
		var glb_info: Dictionary = _peek_glb_info(glb_path)
		var markers_by_clip: Dictionary = glb_info.get("markers_by_clip", {}) as Dictionary
		var clip_markers: Dictionary = _lookup_clip_markers(markers_by_clip, clip_name)
		if not clip_markers.is_empty():
			out_anim.set_meta("mbbl4k_markers", clip_markers)
		var clip_fps: float = _lookup_clip_fps(glb_info, clip_name)
		if clip_fps > 0.0:
			out_anim.set_meta("mbbl4k_source_fps", clip_fps)
	src_inst.free()
	return out_anim


static func peek_glb_markers(path: String) -> Dictionary:
	if path.is_empty():
		return {}
	var lower: String = path.to_lower()
	if not lower.ends_with(".glb") and not lower.ends_with(".gltf"):
		return {}
	var info: Dictionary = _peek_glb_info(path)
	return (info.get("markers_by_clip", {}) as Dictionary).duplicate(true)


static func peek_glb_clip_fps(path: String) -> Dictionary:
	if path.is_empty():
		return {}
	var lower: String = path.to_lower()
	if not lower.ends_with(".glb") and not lower.ends_with(".gltf"):
		return {}
	var info: Dictionary = _peek_glb_info(path)
	return (info.get("clip_fps_by_name", {}) as Dictionary).duplicate(true)


static func _lookup_clip_fps(glb_info: Dictionary, clip_name: String) -> float:
	var fps_map: Dictionary = glb_info.get("clip_fps_by_name", {}) as Dictionary
	if not clip_name.is_empty():
		if fps_map.has(clip_name):
			return maxf(float(fps_map[clip_name]), 0.0)
		var low: String = clip_name.to_lower()
		for k_v: Variant in fps_map.keys():
			if str(k_v).to_lower() == low:
				return maxf(float(fps_map[k_v]), 0.0)
	return maxf(float(glb_info.get("export_fps", 0.0)), 0.0)


static func find_ball_bone(skel: Skeleton3D) -> int:
	if skel == null:
		return -1
	for cand: String in BALL_BONE_CANDIDATES:
		var idx: int = _find_bone_flexible(skel, cand)
		if idx >= 0:
			return idx
	return -1


static func _track_position_range(anim: Animation, track_idx: int) -> float:
	if anim == null or track_idx < 0 or track_idx >= anim.get_track_count():
		return 0.0
	if anim.track_get_type(track_idx) != Animation.TYPE_POSITION_3D:
		return 0.0
	var key_count: int = anim.track_get_key_count(track_idx)
	if key_count < 2:
		return 0.0
	var min_v := Vector3(INF, INF, INF)
	var max_v := Vector3(-INF, -INF, -INF)
	var saw_vec: bool = false
	for k: int in range(key_count):
		var v: Variant = anim.track_get_key_value(track_idx, k)
		if v is Vector3:
			var p: Vector3 = v as Vector3
			min_v.x = minf(min_v.x, p.x)
			min_v.y = minf(min_v.y, p.y)
			min_v.z = minf(min_v.z, p.z)
			max_v.x = maxf(max_v.x, p.x)
			max_v.y = maxf(max_v.y, p.y)
			max_v.z = maxf(max_v.z, p.z)
			saw_vec = true
	if not saw_vec:
		return 0.0
	return (max_v - min_v).length()


static func native_animation_has_ball_bone_motion(anim: Animation, skel: Skeleton3D) -> bool:
	if anim == null or skel == null:
		return false
	var ball_idx: int = find_ball_bone(skel)
	if ball_idx < 0:
		return false
	var ball_name: String = skel.get_bone_name(ball_idx)
	var motion_scale: float = maxf(skel.motion_scale, 0.001)
	for i: int in range(anim.get_track_count()):
		if anim.track_get_type(i) != Animation.TYPE_POSITION_3D:
			continue
		var track_bone: String = _extract_bone_name(anim.track_get_path(i))
		if track_bone == ball_name or _find_bone_flexible(skel, track_bone) == ball_idx:
			if _track_position_range(anim, i) * motion_scale > 0.015:
				return true
	return false


static func analyze_dribble_clip(anim: Animation, skel: Skeleton3D, clip_name: String) -> Dictionary:
	var empty_bounce: Array[float] = []
	var empty_peak: Array[float] = []
	if anim == null:
		return {
			"is_dribble": false,
			"has_ball_track": false,
			"ball_source": "",
			"hand": 1.0,
			"bounce_times": empty_bounce,
			"peak_times": empty_peak,
			"markers": {},
			"length": 0.05,
		}

	var anim_len: float = maxf(anim.length, 0.05)
	var has_ball_track: bool = bool(anim.get_meta("mbbl4k_has_ball_track", false))
	var ball_source: String = str(anim.get_meta("mbbl4k_ball_source", ""))
	var raw_markers: Variant = anim.get_meta("mbbl4k_markers", {})
	var markers: Dictionary = (raw_markers as Dictionary).duplicate(true) if raw_markers is Dictionary else {}

	var lower_name: String = clip_name.to_lower()
	var has_bounce_marker: bool = markers.has("bounce_low") and markers["bounce_low"] is Array and not (markers["bounce_low"] as Array).is_empty()
	var is_dribble: bool = has_bounce_marker
	if not is_dribble:
		for token: String in DRIBBLE_NAME_TOKENS:
			if lower_name.contains(token):
				is_dribble = true
				break

	var bounce_times: Array[float] = _normalize_marker_times(markers.get("bounce_low", []), anim_len)
	var peak_times: Array[float] = _normalize_marker_times(markers.get("hand_peak", []), anim_len)

	var hand: float = 1.0
	var has_explicit_hand: bool = false
	var mentions_left: bool = lower_name.contains("_left") or lower_name.contains("left") or lower_name.ends_with("_l") or lower_name.contains("_l_")
	var mentions_right: bool = lower_name.contains("_right") or lower_name.contains("right") or lower_name.ends_with("_r") or lower_name.contains("_r_")
	if mentions_left and not mentions_right:
		hand = -1.0
		has_explicit_hand = true
	elif mentions_right and not mentions_left:
		hand = 1.0
		has_explicit_hand = true

	if not has_explicit_hand:
		var ball_hand: float = _detect_ball_track_hand(anim, skel)
		if ball_hand != 0.0:
			hand = ball_hand
			has_explicit_hand = true

	if is_dribble and skel != null and (bounce_times.is_empty() or peak_times.is_empty() or not has_explicit_hand):
		var sample_count: int = 24
		var bone_count: int = skel.get_bone_count()
		var r_hand_idx: int = _find_bone_flexible(skel, "RightHand")
		var l_hand_idx: int = _find_bone_flexible(skel, "LeftHand")
		if r_hand_idx >= 0 or l_hand_idx >= 0:
			var topo: Array[int] = _get_topological_bone_order(skel)
			var rest_local_q: Array[Quaternion] = []
			var rest_local_pos: Array[Vector3] = []
			rest_local_q.resize(bone_count)
			rest_local_pos.resize(bone_count)
			for i: int in range(bone_count):
				var lr: Transform3D = skel.get_bone_rest(i)
				rest_local_q[i] = lr.basis.get_rotation_quaternion().normalized()
				rest_local_pos[i] = lr.origin

			var rot_tracks: Dictionary = {}
			var pos_tracks: Dictionary = {}
			for i: int in range(anim.get_track_count()):
				var ttype: Animation.TrackType = anim.track_get_type(i)
				if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
					continue
				var bname: String = _extract_bone_name(anim.track_get_path(i))
				if bname.is_empty():
					continue
				var b_idx: int = _find_bone_flexible(skel, bname)
				if b_idx < 0:
					continue
				if ttype == Animation.TYPE_ROTATION_3D and not rot_tracks.has(b_idx):
					rot_tracks[b_idx] = i
				elif ttype == Animation.TYPE_POSITION_3D and not pos_tracks.has(b_idx):
					pos_tracks[b_idx] = i

			var motion_scale: float = maxf(skel.motion_scale, 0.001)
			var r_ys: Array[float] = []
			var l_ys: Array[float] = []
			r_ys.resize(sample_count)
			l_ys.resize(sample_count)

			for s: int in range(sample_count):
				var st: float = (float(s) / float(sample_count)) * anim_len
				var g_rot: Array[Quaternion] = []
				var g_pos: Array[Vector3] = []
				g_rot.resize(bone_count)
				g_pos.resize(bone_count)
				for idx: int in topo:
					var q_l: Quaternion = rest_local_q[idx]
					if rot_tracks.has(idx):
						q_l = anim.rotation_track_interpolate(int(rot_tracks[idx]), st).normalized()
					var p_l: Vector3 = rest_local_pos[idx]
					if pos_tracks.has(idx):
						p_l = anim.position_track_interpolate(int(pos_tracks[idx]), st) * motion_scale
					var parent_idx: int = skel.get_bone_parent(idx)
					if parent_idx < 0:
						g_rot[idx] = q_l
						g_pos[idx] = p_l
					else:
						g_rot[idx] = (g_rot[parent_idx] * q_l).normalized()
						g_pos[idx] = g_pos[parent_idx] + (Basis(g_rot[parent_idx]) * p_l)
				r_ys[s] = g_pos[r_hand_idx].y if r_hand_idx >= 0 else 0.0
				l_ys[s] = g_pos[l_hand_idx].y if l_hand_idx >= 0 else 0.0

			var r_range: float = _array_range(r_ys) if r_hand_idx >= 0 else -1.0
			var l_range: float = _array_range(l_ys) if l_hand_idx >= 0 else -1.0
			if not has_explicit_hand:
				hand = 1.0 if r_range >= l_range else -1.0

			var use_ys: Array[float] = r_ys if (hand > 0.0 and r_hand_idx >= 0) else l_ys
			if hand < 0.0 and l_hand_idx < 0:
				use_ys = r_ys
			var max_i: int = 0
			var min_i: int = 0
			var max_y: float = -INF
			var min_y: float = INF
			for s: int in range(sample_count):
				if use_ys[s] > max_y:
					max_y = use_ys[s]
					max_i = s
				if use_ys[s] < min_y:
					min_y = use_ys[s]
					min_i = s
			var best_range: float = max_y - min_y

			if peak_times.is_empty():
				peak_times.append((float(max_i) / float(sample_count)) * anim_len if best_range >= 0.03 else 0.0)
			if bounce_times.is_empty():
				var low_t: float = (float(min_i) / float(sample_count)) * anim_len if best_range >= 0.03 else fposmod(peak_times[0] + anim_len * 0.5, anim_len)
				var gap: float = minf(fposmod(low_t - peak_times[0], anim_len), fposmod(peak_times[0] - low_t, anim_len))
				if gap < anim_len * 0.15:
					low_t = fposmod(peak_times[0] + anim_len * 0.5, anim_len)
				bounce_times.append(low_t)
	elif is_dribble:
		if peak_times.is_empty():
			peak_times.append(0.0)
		if bounce_times.is_empty():
			bounce_times.append(fposmod(peak_times[0] + anim_len * 0.5, anim_len))

	bounce_times.sort()
	peak_times.sort()
	return {
		"is_dribble": is_dribble,
		"has_ball_track": has_ball_track,
		"ball_source": ball_source,
		"hand": hand,
		"bounce_times": bounce_times,
		"peak_times": peak_times,
		"markers": markers,
		"length": anim_len,
	}


static func analyze_jumpshot_clip(
	anim: Animation,
	skel: Skeleton3D,
	clip_name: String,
	source_file_path: String = "",
	source_fps: float = 0.0
) -> Dictionary:
	if anim == null:
		return {"valid": false}

	var anim_len: float = maxf(anim.length, 0.25)
	var has_ball_track: bool = bool(anim.get_meta("mbbl4k_has_ball_track", false))
	var ball_source: String = str(anim.get_meta("mbbl4k_ball_source", ""))
	var raw_markers: Variant = anim.get_meta("mbbl4k_markers", {})
	var markers: Dictionary = (raw_markers as Dictionary).duplicate(true) if raw_markers is Dictionary else {}

	# Step A: Optional sidecar JSON override (runs once on slot load).
	var sidecar: Dictionary = _load_jumpshot_sidecar(source_file_path, clip_name)
	var effective_source_fps: float = source_fps
	if sidecar.has("source_fps") and float(sidecar["source_fps"]) > 0.0:
		effective_source_fps = float(sidecar["source_fps"])
	var frame_fps: float = effective_source_fps if effective_source_fps > 0.0 else maxf(float(sidecar.get("fps", DEFAULT_BAKE_FPS)), 1.0)
	var start_frame: float = float(sidecar.get("start_frame", 1.0))

	var gather_t: float = _extract_sidecar_time(sidecar, "gather", frame_fps, start_frame, anim_len)
	var set_point_t: float = _extract_sidecar_time(sidecar, "set_point", frame_fps, start_frame, anim_len)
	var release_t: float = _extract_sidecar_time(sidecar, "release", frame_fps, start_frame, anim_len)
	var follow_t: float = _extract_sidecar_time(sidecar, "follow_through", frame_fps, start_frame, anim_len)
	var has_sidecar_release: bool = release_t >= 0.0

	# Step B: Timeline markers exported from Blender .glb extras.
	var has_marker_release: bool = false
	if gather_t < 0.0:
		gather_t = _first_marker_time(markers, "gather", anim_len)
	if set_point_t < 0.0:
		set_point_t = _first_marker_time(markers, "set_point", anim_len)
	if release_t < 0.0:
		var m_rel: float = _first_marker_time(markers, "release", anim_len)
		if m_rel >= 0.0:
			release_t = m_rel
			has_marker_release = true
	if follow_t < 0.0:
		follow_t = _first_marker_time(markers, "follow_through", anim_len)

	# Handedness priority: sidecar -> clip name -> skeleton FK peak height.
	var hand_sign: float = 0.0
	var sc_hand: String = str(sidecar.get("shooting_hand", "")).strip_edges().to_lower()
	if sc_hand == "left" or sc_hand == "l":
		hand_sign = -1.0
	elif sc_hand == "right" or sc_hand == "r":
		hand_sign = 1.0
	else:
		var low_name: String = clip_name.to_lower()
		var mentions_left: bool = low_name.contains("lefty") or low_name.contains("_left") or low_name.contains("left") or low_name.ends_with("_l") or low_name.contains("_l_")
		var mentions_right: bool = low_name.contains("_right") or low_name.contains("right") or low_name.ends_with("_r") or low_name.contains("_r_")
		if mentions_left and not mentions_right:
			hand_sign = -1.0
		elif mentions_right and not mentions_left:
			hand_sign = 1.0

	# Step C: Zero-setup 24-sample FK auto-detection (only if needed).
	if (release_t < 0.0 or gather_t < 0.0 or hand_sign == 0.0) and skel != null:
		var sample_count: int = 24
		var bone_count: int = skel.get_bone_count()
		var r_hand_idx: int = _find_bone_flexible(skel, "RightHand")
		var l_hand_idx: int = _find_bone_flexible(skel, "LeftHand")
		var hips_idx: int = _find_bone_flexible(skel, "Hips")
		if r_hand_idx >= 0 or l_hand_idx >= 0:
			var topo: Array[int] = _get_topological_bone_order(skel)
			var rest_local_q: Array[Quaternion] = []
			var rest_local_pos: Array[Vector3] = []
			rest_local_q.resize(bone_count)
			rest_local_pos.resize(bone_count)
			for i: int in range(bone_count):
				var lr: Transform3D = skel.get_bone_rest(i)
				rest_local_q[i] = lr.basis.get_rotation_quaternion().normalized()
				rest_local_pos[i] = lr.origin

			var rot_tracks: Dictionary = {}
			var pos_tracks: Dictionary = {}
			for i: int in range(anim.get_track_count()):
				var ttype: Animation.TrackType = anim.track_get_type(i)
				if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
					continue
				var bname: String = _extract_bone_name(anim.track_get_path(i))
				if bname.is_empty():
					continue
				var b_idx: int = _find_bone_flexible(skel, bname)
				if b_idx < 0:
					continue
				if ttype == Animation.TYPE_ROTATION_3D and not rot_tracks.has(b_idx):
					rot_tracks[b_idx] = i
				elif ttype == Animation.TYPE_POSITION_3D and not pos_tracks.has(b_idx):
					pos_tracks[b_idx] = i

			var motion_scale: float = maxf(skel.motion_scale, 0.001)
			var r_ys: Array[float] = []
			var l_ys: Array[float] = []
			var h_ys: Array[float] = []
			r_ys.resize(sample_count)
			l_ys.resize(sample_count)
			h_ys.resize(sample_count)
			var max_r: float = -INF
			var max_l: float = -INF

			for s: int in range(sample_count):
				var st: float = (float(s) / float(sample_count - 1)) * anim_len
				var g_rot: Array[Quaternion] = []
				var g_pos: Array[Vector3] = []
				g_rot.resize(bone_count)
				g_pos.resize(bone_count)
				for idx: int in topo:
					var q_l: Quaternion = rest_local_q[idx]
					if rot_tracks.has(idx):
						q_l = anim.rotation_track_interpolate(int(rot_tracks[idx]), st).normalized()
					var p_l: Vector3 = rest_local_pos[idx]
					if pos_tracks.has(idx):
						p_l = anim.position_track_interpolate(int(pos_tracks[idx]), st) * motion_scale
					var parent_idx: int = skel.get_bone_parent(idx)
					if parent_idx < 0:
						g_rot[idx] = q_l
						g_pos[idx] = p_l
					else:
						g_rot[idx] = (g_rot[parent_idx] * q_l).normalized()
						g_pos[idx] = g_pos[parent_idx] + (Basis(g_rot[parent_idx]) * p_l)
				r_ys[s] = g_pos[r_hand_idx].y if r_hand_idx >= 0 else -INF
				l_ys[s] = g_pos[l_hand_idx].y if l_hand_idx >= 0 else -INF
				h_ys[s] = g_pos[hips_idx].y if hips_idx >= 0 else 0.0
				max_r = maxf(max_r, r_ys[s])
				max_l = maxf(max_l, l_ys[s])

			if hand_sign == 0.0:
				hand_sign = 1.0 if max_r >= max_l else -1.0

			var shoot_ys: Array[float] = r_ys if (hand_sign > 0.0 and r_hand_idx >= 0) else l_ys
			if hand_sign < 0.0 and l_hand_idx < 0:
				shoot_ys = r_ys

			if release_t < 0.0:
				var best_s: int = -1
				var best_y: float = -INF
				for s: int in range(sample_count):
					var st: float = (float(s) / float(sample_count - 1)) * anim_len
					if st < anim_len * 0.22 or st > anim_len * 0.90:
						continue
					if shoot_ys[s] > best_y:
						best_y = shoot_ys[s]
						best_s = s
				if best_s >= 0:
					release_t = clampf((float(best_s) / float(sample_count - 1)) * anim_len, minf(0.20, anim_len * 0.5), anim_len * 0.90)

			if gather_t < 0.0 and release_t > 0.0:
				var use_hips: bool = hips_idx >= 0 and _array_range(h_ys) >= 0.015
				var search_ys: Array[float] = h_ys if use_hips else shoot_ys
				var low_s: int = -1
				var low_y: float = INF
				for s: int in range(sample_count):
					var st: float = (float(s) / float(sample_count - 1)) * anim_len
					if st >= release_t:
						break
					if search_ys[s] < low_y:
						low_y = search_ys[s]
						low_s = s
				if low_s >= 0:
					var raw_g: float = (float(low_s) / float(sample_count - 1)) * anim_len
					gather_t = clampf(raw_g, 0.06, maxf(release_t * 0.48, 0.08))

	if hand_sign == 0.0:
		hand_sign = 1.0
	if release_t < 0.0:
		release_t = anim_len * 0.58
	if gather_t < 0.0:
		gather_t = clampf(release_t * 0.28, 0.06, maxf(release_t * 0.48, 0.08))
	if set_point_t < 0.0:
		set_point_t = lerpf(gather_t, release_t, 0.68)
	if follow_t < 0.0:
		follow_t = minf(anim_len, release_t + maxf((anim_len - release_t) * 0.55, 0.18))

	var timing_source: String = "sidecar" if has_sidecar_release else ("markers" if has_marker_release else "auto")
	var display_name: String = str(sidecar.get("display_name", clip_name)).strip_edges()
	if display_name.is_empty():
		display_name = clip_name

	var ball_offset := Vector3(0.0, 0.075, -0.02)
	var bo_v: Variant = sidecar.get("ball_offset", null)
	if bo_v is Array and (bo_v as Array).size() >= 3:
		var boa: Array = bo_v as Array
		ball_offset = Vector3(float(boa[0]), float(boa[1]), float(boa[2]))

	return {
		"valid": true,
		"clip_name": clip_name,
		"display_name": display_name,
		"timing_source": timing_source,
		"shooting_hand": hand_sign,
		"gather_time": gather_t,
		"set_point_time": set_point_t,
		"release_time": release_t,
		"follow_through_time": follow_t,
		"length": anim_len,
		"source_fps": effective_source_fps,
		"has_ball_track": has_ball_track,
		"ball_source": ball_source,
		"ball_offset": ball_offset,
		"green_window_ms": float(sidecar.get("green_window_ms", -1.0)),
		"good_window_ms": float(sidecar.get("good_window_ms", -1.0)),
		"arc_clearance": float(sidecar.get("arc_clearance", -1.0)),
		"backspin": float(sidecar.get("backspin", -1.0)),
		"jump_height": float(sidecar.get("jump_height", -1.0)),
		"fadeaway_clip": str(sidecar.get("fadeaway_clip", "")).strip_edges(),
		"stepback_clip": str(sidecar.get("stepback_clip", "")).strip_edges(),
	}


static func analyze_finish_clip(
	anim: Animation,
	skel: Skeleton3D,
	clip_name: String,
	source_file_path: String = "",
	source_fps: float = 0.0,
	is_dunk: bool = false
) -> Dictionary:
	if anim == null:
		return {"valid": false}

	var anim_len: float = maxf(anim.length, 0.30)
	var has_ball_track: bool = bool(anim.get_meta("mbbl4k_has_ball_track", false))
	var raw_markers: Variant = anim.get_meta("mbbl4k_markers", {})
	var markers: Dictionary = (raw_markers as Dictionary).duplicate(true) if raw_markers is Dictionary else {}

	# Step A: Optional .finish.json sidecar first, falling back to .jumpshot.json sidecar.
	var sidecar: Dictionary = _load_finish_sidecar(source_file_path, clip_name)
	if sidecar.is_empty():
		sidecar = _load_jumpshot_sidecar(source_file_path, clip_name)
	var effective_source_fps: float = source_fps
	if sidecar.has("source_fps") and float(sidecar["source_fps"]) > 0.0:
		effective_source_fps = float(sidecar["source_fps"])
	var frame_fps: float = effective_source_fps if effective_source_fps > 0.0 else maxf(float(sidecar.get("fps", DEFAULT_BAKE_FPS)), 1.0)
	var start_frame: float = float(sidecar.get("start_frame", 1.0))

	var gather_t: float = _extract_sidecar_time(sidecar, "gather", frame_fps, start_frame, anim_len)
	if gather_t < 0.0:
		gather_t = _extract_sidecar_time(sidecar, "takeoff", frame_fps, start_frame, anim_len)
	var release_t: float = _extract_sidecar_time(sidecar, "release", frame_fps, start_frame, anim_len)
	if release_t < 0.0:
		release_t = _extract_sidecar_time(sidecar, "slam", frame_fps, start_frame, anim_len)
	if release_t < 0.0:
		release_t = _extract_sidecar_time(sidecar, "rim_contact", frame_fps, start_frame, anim_len)
	var land_t: float = _extract_sidecar_time(sidecar, "land", frame_fps, start_frame, anim_len)
	if land_t < 0.0:
		land_t = _extract_sidecar_time(sidecar, "follow_through", frame_fps, start_frame, anim_len)
	var has_sidecar_release: bool = release_t >= 0.0

	# Step B: Timeline markers exported from Blender .glb extras.
	var has_marker_release: bool = false
	if gather_t < 0.0:
		gather_t = _first_marker_time(markers, "gather", anim_len)
	if gather_t < 0.0:
		gather_t = _first_marker_time(markers, "takeoff", anim_len)
	if release_t < 0.0:
		for m_key: String in ["release", "rim_contact", "slam"]:
			var mr: float = _first_marker_time(markers, m_key, anim_len)
			if mr >= 0.0:
				release_t = mr
				has_marker_release = true
				break
	if land_t < 0.0:
		land_t = _first_marker_time(markers, "land", anim_len)
	if land_t < 0.0:
		land_t = _first_marker_time(markers, "follow_through", anim_len)

	var authored_hand: float = detect_clip_authored_hand(anim, skel, clip_name, true)
	var sc_hand: String = str(sidecar.get("shooting_hand", "")).strip_edges().to_lower()
	if sc_hand == "left" or sc_hand == "l":
		authored_hand = -1.0
	elif sc_hand == "right" or sc_hand == "r":
		authored_hand = 1.0

	# Step C: Zero-setup 24-sample FK auto-detection (uses Ball_Bone/anchor apex if present, else peak hand).
	if (release_t < 0.0 or gather_t < 0.0) and skel != null:
		var sample_count: int = 24
		var bone_count: int = skel.get_bone_count()
		var r_hand_idx: int = _find_bone_flexible(skel, "RightHand")
		var l_hand_idx: int = _find_bone_flexible(skel, "LeftHand")
		var hips_idx: int = _find_bone_flexible(skel, "Hips")
		var ball_bone_idx: int = find_ball_bone(skel) if has_ball_track else -1

		var topo: Array[int] = _get_topological_bone_order(skel)
		var rest_local_q: Array[Quaternion] = []
		var rest_local_pos: Array[Vector3] = []
		rest_local_q.resize(bone_count)
		rest_local_pos.resize(bone_count)
		for i: int in range(bone_count):
			var lr: Transform3D = skel.get_bone_rest(i)
			rest_local_q[i] = lr.basis.get_rotation_quaternion().normalized()
			rest_local_pos[i] = lr.origin

		var rot_tracks: Dictionary = {}
		var pos_tracks: Dictionary = {}
		var anchor_pos_track: int = -1
		for i: int in range(anim.get_track_count()):
			var ttype: Animation.TrackType = anim.track_get_type(i)
			if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
				continue
			var raw_path: NodePath = anim.track_get_path(i)
			var bname: String = _extract_bone_name(raw_path)
			if bname.is_empty():
				if has_ball_track and ttype == Animation.TYPE_POSITION_3D and _extract_node_leaf_name(raw_path) == BALL_ANCHOR_NAME:
					anchor_pos_track = i
				continue
			var b_idx: int = _find_bone_flexible(skel, bname)
			if b_idx < 0:
				continue
			if ttype == Animation.TYPE_ROTATION_3D and not rot_tracks.has(b_idx):
				rot_tracks[b_idx] = i
			elif ttype == Animation.TYPE_POSITION_3D and not pos_tracks.has(b_idx):
				pos_tracks[b_idx] = i

		var motion_scale: float = maxf(skel.motion_scale, 0.001)
		var peak_ys: Array[float] = []
		var hip_ys: Array[float] = []
		peak_ys.resize(sample_count)
		hip_ys.resize(sample_count)

		for s: int in range(sample_count):
			var st: float = (float(s) / float(sample_count - 1)) * anim_len
			var g_rot: Array[Quaternion] = []
			var g_pos: Array[Vector3] = []
			g_rot.resize(bone_count)
			g_pos.resize(bone_count)
			for idx: int in topo:
				var q_l: Quaternion = rest_local_q[idx]
				if rot_tracks.has(idx):
					q_l = anim.rotation_track_interpolate(int(rot_tracks[idx]), st).normalized()
				var p_l: Vector3 = rest_local_pos[idx]
				if pos_tracks.has(idx):
					p_l = anim.position_track_interpolate(int(pos_tracks[idx]), st) * motion_scale
				var parent_idx: int = skel.get_bone_parent(idx)
				if parent_idx < 0:
					g_rot[idx] = q_l
					g_pos[idx] = p_l
				else:
					g_rot[idx] = (g_rot[parent_idx] * q_l).normalized()
					g_pos[idx] = g_pos[parent_idx] + (Basis(g_rot[parent_idx]) * p_l)

			if anchor_pos_track >= 0:
				peak_ys[s] = anim.position_track_interpolate(anchor_pos_track, st).y
			elif ball_bone_idx >= 0:
				peak_ys[s] = g_pos[ball_bone_idx].y
			else:
				var ry: float = g_pos[r_hand_idx].y if r_hand_idx >= 0 else -INF
				var ly: float = g_pos[l_hand_idx].y if l_hand_idx >= 0 else -INF
				peak_ys[s] = ry if (authored_hand >= 0.0 and r_hand_idx >= 0) else (ly if l_hand_idx >= 0 else maxf(ry, ly))
			hip_ys[s] = g_pos[hips_idx].y if hips_idx >= 0 else 0.0

		if release_t < 0.0:
			var best_s: int = -1
			var best_y: float = -INF
			for s: int in range(sample_count):
				var st: float = (float(s) / float(sample_count - 1)) * anim_len
				if st < anim_len * 0.22 or st > anim_len * 0.88:
					continue
				if peak_ys[s] > best_y:
					best_y = peak_ys[s]
					best_s = s
			if best_s >= 0:
				release_t = clampf((float(best_s) / float(sample_count - 1)) * anim_len, anim_len * 0.22, anim_len * 0.88)

		if gather_t < 0.0 and release_t > 0.0:
			var use_hips: bool = hips_idx >= 0 and _array_range(hip_ys) >= 0.015
			var search_ys: Array[float] = hip_ys if use_hips else peak_ys
			var low_s: int = -1
			var low_y: float = INF
			for s: int in range(sample_count):
				var st: float = (float(s) / float(sample_count - 1)) * anim_len
				if st >= release_t:
					break
				if search_ys[s] < low_y:
					low_y = search_ys[s]
					low_s = s
			if low_s >= 0:
				var raw_g: float = (float(low_s) / float(sample_count - 1)) * anim_len
				gather_t = clampf(raw_g, 0.08, maxf(release_t * 0.65, 0.10))

	if release_t < 0.0:
		release_t = anim_len * (0.62 if is_dunk else 0.58)
	if gather_t < 0.0:
		gather_t = clampf(release_t * 0.45, 0.08, maxf(release_t * 0.65, 0.10))
	if land_t < 0.0:
		land_t = clampf(maxf(release_t + 0.12, anim_len * 0.82), release_t + 0.05, anim_len)

	var timing_source: String = "sidecar" if has_sidecar_release else ("markers" if has_marker_release else "auto")
	return {
		"valid": true,
		"clip_name": clip_name,
		"timing_source": timing_source,
		"authored_hand": authored_hand,
		"gather_time": gather_t,
		"release_time": release_t,
		"land_time": land_t,
		"length": anim_len,
		"source_fps": effective_source_fps,
		"has_ball_track": has_ball_track,
	}


static func _load_finish_sidecar(source_file_path: String, clip_name: String) -> Dictionary:
	if source_file_path.is_empty():
		return {}
	var base_dir: String = source_file_path.get_base_dir()
	var file_stem: String = source_file_path.get_file().get_basename()
	var candidates: Array[String] = []
	if not clip_name.is_empty():
		candidates.append(base_dir.path_join(clip_name + ".finish.json"))
	if not file_stem.is_empty():
		var stem_cand: String = base_dir.path_join(file_stem + ".finish.json")
		if not candidates.has(stem_cand):
			candidates.append(stem_cand)

	for cand: String in candidates:
		var parsed: Dictionary = _parse_sidecar_file(cand)
		if parsed.is_empty():
			continue
		var merged: Dictionary = parsed.duplicate(true)
		if parsed.has("clips") and parsed["clips"] is Dictionary:
			var clips_dict: Dictionary = parsed["clips"] as Dictionary
			var low_clip: String = clip_name.to_lower()
			var matched_clip: Dictionary = {}
			if clips_dict.has(clip_name) and clips_dict[clip_name] is Dictionary:
				matched_clip = clips_dict[clip_name] as Dictionary
			else:
				for k_v: Variant in clips_dict.keys():
					if str(k_v).to_lower() == low_clip and clips_dict[k_v] is Dictionary:
						matched_clip = clips_dict[k_v] as Dictionary
						break
			for ck_v: Variant in matched_clip.keys():
				merged[ck_v] = matched_clip[ck_v]
		return merged
	return {}


static func _load_jumpshot_sidecar(source_file_path: String, clip_name: String) -> Dictionary:
	if source_file_path.is_empty():
		return {}
	var base_dir: String = source_file_path.get_base_dir()
	var file_stem: String = source_file_path.get_file().get_basename()
	var candidates: Array[String] = []
	if not clip_name.is_empty():
		candidates.append(base_dir.path_join(clip_name + ".jumpshot.json"))
	if not file_stem.is_empty():
		var stem_cand: String = base_dir.path_join(file_stem + ".jumpshot.json")
		if not candidates.has(stem_cand):
			candidates.append(stem_cand)

	for cand: String in candidates:
		var parsed: Dictionary = _parse_sidecar_file(cand)
		if parsed.is_empty():
			continue
		var merged: Dictionary = parsed.duplicate(true)
		if parsed.has("clips") and parsed["clips"] is Dictionary:
			var clips_dict: Dictionary = parsed["clips"] as Dictionary
			var low_clip: String = clip_name.to_lower()
			var matched_clip: Dictionary = {}
			if clips_dict.has(clip_name) and clips_dict[clip_name] is Dictionary:
				matched_clip = clips_dict[clip_name] as Dictionary
			else:
				for k_v: Variant in clips_dict.keys():
					if str(k_v).to_lower() == low_clip and clips_dict[k_v] is Dictionary:
						matched_clip = clips_dict[k_v] as Dictionary
						break
			for ck_v: Variant in matched_clip.keys():
				merged[ck_v] = matched_clip[ck_v]
		return merged
	return {}


static func _parse_sidecar_file(path: String) -> Dictionary:
	var read_path: String = ""
	if FileAccess.file_exists(path):
		read_path = path
	else:
		var abs_path: String = ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			read_path = abs_path
	if read_path.is_empty():
		return {}
	var text: String = FileAccess.get_file_as_string(read_path)
	if text.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	push_warning("CharacterLibrary: Invalid JSON in jumpshot sidecar '%s'" % read_path)
	return {}


static func _extract_sidecar_time(sidecar: Dictionary, key_base: String, fps: float, start_frame: float, anim_len: float) -> float:
	var time_key: String = key_base + "_time"
	if sidecar.has(time_key) and (sidecar[time_key] is float or sidecar[time_key] is int):
		return clampf(float(sidecar[time_key]), 0.0, anim_len)
	var frame_key: String = key_base + "_frame"
	if sidecar.has(frame_key) and (sidecar[frame_key] is float or sidecar[frame_key] is int):
		var sec: float = (float(sidecar[frame_key]) - start_frame) / maxf(fps, 1.0)
		return clampf(maxf(sec, 0.0), 0.0, anim_len)
	return -1.0


static func _first_marker_time(markers: Dictionary, marker_name: String, anim_len: float) -> float:
	if not markers.has(marker_name):
		return -1.0
	var arr: Array[float] = _normalize_marker_times(markers[marker_name], anim_len)
	return arr[0] if not arr.is_empty() else -1.0


static func _resolve_variant_anim_id(base_anim_id: String, variant_clip: String) -> String:
	var vc: String = variant_clip.strip_edges()
	if vc.is_empty():
		return ""
	if vc.begins_with("model:") or vc.begins_with("ext:") or vc.begins_with("extglb:"):
		return vc
	if base_anim_id.begins_with("model:"):
		return "model:" + vc
	if base_anim_id.begins_with("extglb:"):
		var payload: String = base_anim_id.substr(7)
		var sep_idx: int = payload.rfind("::")
		if sep_idx >= 0:
			var glb_path: String = payload.substr(0, sep_idx)
			if vc.to_lower().ends_with(".tres") or vc.to_lower().ends_with(".res"):
				return "ext:" + glb_path.get_base_dir().path_join(vc)
			return "extglb:%s::%s" % [glb_path, vc]
	if base_anim_id.begins_with("ext:") and (vc.to_lower().ends_with(".tres") or vc.to_lower().ends_with(".res")):
		var base_file: String = base_anim_id.substr(4)
		return "ext:" + base_file.get_base_dir().path_join(vc)
	return ""


static func _lookup_clip_markers(markers_by_clip: Dictionary, clip_name: String) -> Dictionary:
	if markers_by_clip.is_empty() or clip_name.is_empty():
		return {}
	if markers_by_clip.has(clip_name) and markers_by_clip[clip_name] is Dictionary:
		return (markers_by_clip[clip_name] as Dictionary).duplicate(true)
	var low: String = clip_name.to_lower()
	for k_v: Variant in markers_by_clip.keys():
		var k: String = str(k_v)
		if k.to_lower() == low and markers_by_clip[k_v] is Dictionary:
			return (markers_by_clip[k_v] as Dictionary).duplicate(true)
	return {}


static func _normalize_marker_times(raw_times: Variant, anim_len: float) -> Array[float]:
	var out: Array[float] = []
	if not (raw_times is Array):
		return out
	var max_t: float = maxf(anim_len - 0.0005, 0.0)
	for tv: Variant in (raw_times as Array):
		if tv is float or tv is int:
			var t: float = clampf(float(tv), 0.0, max_t)
			var dup: bool = false
			for existing: float in out:
				if absf(existing - t) < 0.001:
					dup = true
					break
			if not dup:
				out.append(t)
	out.sort()
	return out


static func _array_range(vals: Array[float]) -> float:
	if vals.is_empty():
		return 0.0
	var lo: float = INF
	var hi: float = -INF
	for v: float in vals:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	return hi - lo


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


static func _remap_native_animation(
	raw_anim: Animation,
	target_skel: Skeleton3D,
	skel_rel_path: String,
	is_looping_slot: bool,
	source_label: String = ""
) -> Animation:
	var out_anim := Animation.new()
	out_anim.length = raw_anim.length
	out_anim.resource_name = raw_anim.resource_name
	out_anim.loop_mode = Animation.LOOP_LINEAR if is_looping_slot else Animation.LOOP_NONE

	var matched_rot_bones: Dictionary = {}
	var copied_pos_hips: bool = false

	for i: int in range(raw_anim.get_track_count()):
		var ttype: Animation.TrackType = raw_anim.track_get_type(i)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var bname: String = _extract_bone_name(raw_anim.track_get_path(i))
		var bone_idx: int = _find_bone_flexible(target_skel, bname)
		if bone_idx < 0:
			continue
		var canonical_bname: String = target_skel.get_bone_name(bone_idx)
		var key_count: int = raw_anim.track_get_key_count(i)
		if key_count <= 0:
			continue

		if ttype == Animation.TYPE_ROTATION_3D:
			if matched_rot_bones.has(bone_idx):
				continue
			var dst_t: int = out_anim.add_track(Animation.TYPE_ROTATION_3D)
			out_anim.track_set_path(dst_t, NodePath("%s:%s" % [skel_rel_path, canonical_bname]))
			out_anim.track_set_interpolation_type(dst_t, raw_anim.track_get_interpolation_type(i))
			for k: int in range(key_count):
				var v: Variant = raw_anim.track_get_key_value(i, k)
				if v is Quaternion:
					var q: Quaternion = (v as Quaternion).normalized()
					var kt: float = raw_anim.track_get_key_time(i, k)
					var k_idx: int = out_anim.rotation_track_insert_key(dst_t, kt, q)
					out_anim.track_set_key_transition(dst_t, k_idx, raw_anim.track_get_key_transition(i, k))
			matched_rot_bones[bone_idx] = true
		elif ttype == Animation.TYPE_POSITION_3D and canonical_bname == "Hips" and not copied_pos_hips:
			var dst_p: int = out_anim.add_track(Animation.TYPE_POSITION_3D)
			out_anim.track_set_path(dst_p, NodePath("%s:Hips" % skel_rel_path))
			out_anim.track_set_interpolation_type(dst_p, raw_anim.track_get_interpolation_type(i))
			for k: int in range(key_count):
				var pv: Variant = raw_anim.track_get_key_value(i, k)
				if pv is Vector3:
					var kt: float = raw_anim.track_get_key_time(i, k)
					var k_idx: int = out_anim.position_track_insert_key(dst_p, kt, pv as Vector3)
					out_anim.track_set_key_transition(dst_p, k_idx, raw_anim.track_get_key_transition(i, k))
			copied_pos_hips = true

	# Reset any untracked target skeleton bones to rest rotation so previous animations never leak.
	for idx: int in range(target_skel.get_bone_count()):
		if matched_rot_bones.has(idx):
			continue
		var rest_q: Quaternion = target_skel.get_bone_rest(idx).basis.get_rotation_quaternion().normalized()
		var rest_t: int = out_anim.add_track(Animation.TYPE_ROTATION_3D)
		out_anim.track_set_path(rest_t, NodePath("%s:%s" % [skel_rel_path, target_skel.get_bone_name(idx)]))
		out_anim.track_set_interpolation_type(rest_t, Animation.INTERPOLATION_LINEAR)
		out_anim.rotation_track_insert_key(rest_t, 0.0, rest_q)

	print("CharacterLibrary: native_remap '%s' (%d/%d bones matched, hips_pos=%s)" % [
		source_label if not source_label.is_empty() else raw_anim.resource_name,
		matched_rot_bones.size(),
		target_skel.get_bone_count(),
		str(copied_pos_hips),
	])
	return out_anim


static func _retarget_skeleton_animation(
	src_anim: Animation,
	src_skel: Skeleton3D,
	dst_skel: Skeleton3D,
	skel_rel_path: String,
	is_looping_slot: bool,
	source_label: String = ""
) -> Animation:
	var src_count: int = src_skel.get_bone_count()
	var dst_count: int = dst_skel.get_bone_count()
	var src_topo: Array[int] = _get_topological_bone_order(src_skel)
	var dst_topo: Array[int] = _get_topological_bone_order(dst_skel)

	var src_global_rest: Array[Transform3D] = []
	var src_global_rest_q: Array[Quaternion] = []
	var src_rest_local_q: Array[Quaternion] = []
	var src_rest_local_pos: Array[Vector3] = []
	src_global_rest.resize(src_count)
	src_global_rest_q.resize(src_count)
	src_rest_local_q.resize(src_count)
	src_rest_local_pos.resize(src_count)
	for i: int in range(src_count):
		var gr: Transform3D = src_skel.get_bone_global_rest(i)
		var lr: Transform3D = src_skel.get_bone_rest(i)
		src_global_rest[i] = gr
		src_global_rest_q[i] = gr.basis.get_rotation_quaternion().normalized()
		src_rest_local_q[i] = lr.basis.get_rotation_quaternion().normalized()
		src_rest_local_pos[i] = lr.origin

	var dst_global_rest: Array[Transform3D] = []
	var dst_global_rest_q: Array[Quaternion] = []
	var dst_rest_local_q: Array[Quaternion] = []
	var dst_rest_local_pos: Array[Vector3] = []
	dst_global_rest.resize(dst_count)
	dst_global_rest_q.resize(dst_count)
	dst_rest_local_q.resize(dst_count)
	dst_rest_local_pos.resize(dst_count)
	for i: int in range(dst_count):
		var gr: Transform3D = dst_skel.get_bone_global_rest(i)
		var lr: Transform3D = dst_skel.get_bone_rest(i)
		dst_global_rest[i] = gr
		dst_global_rest_q[i] = gr.basis.get_rotation_quaternion().normalized()
		dst_rest_local_q[i] = lr.basis.get_rotation_quaternion().normalized()
		dst_rest_local_pos[i] = lr.origin

	var src_rest_dir: Array[Vector3] = _compute_bone_rest_dirs(src_skel, src_global_rest)
	var dst_rest_dir: Array[Vector3] = _compute_bone_rest_dirs(dst_skel, dst_global_rest)

	var src_ball_bone_idx: int = find_ball_bone(src_skel)

	# Map target bones to source bones flexibly (exact, case-insensitive, or mixamorig: suffix).
	var dst_to_src: Dictionary = {}
	for d_idx: int in range(dst_count):
		var s_idx: int = _find_bone_flexible(src_skel, dst_skel.get_bone_name(d_idx))
		if s_idx >= 0 and s_idx != src_ball_bone_idx:
			dst_to_src[d_idx] = s_idx

	# Only flip 180° around +Y if both skeletons have unambiguous opposite foot-forward directions.
	var facing_rot: Quaternion = Quaternion.IDENTITY
	var src_fwd_z: float = _measure_foot_forward_z(src_skel, src_global_rest)
	var dst_fwd_z: float = _measure_foot_forward_z(dst_skel, dst_global_rest)
	if absf(src_fwd_z) > 0.25 and absf(dst_fwd_z) > 0.25 and src_fwd_z * dst_fwd_z < 0.0:
		facing_rot = Quaternion(Vector3.UP, PI).normalized()

	var facing_basis := Basis(facing_rot)
	var facing_inv: Quaternion = facing_rot.inverse()
	var align_threshold: float = deg_to_rad(2.0)

	var align_rest: Array[Quaternion] = []
	align_rest.resize(dst_count)
	for d_idx: int in range(dst_count):
		align_rest[d_idx] = Quaternion.IDENTITY
		if not dst_to_src.has(d_idx):
			continue
		var d_name: String = dst_skel.get_bone_name(d_idx)
		if not LIMB_ALIGN_BONES.has(d_name):
			continue
		var s_idx: int = int(dst_to_src[d_idx])
		var src_d: Vector3 = (facing_basis * src_rest_dir[s_idx]).normalized()
		var dst_d: Vector3 = dst_rest_dir[d_idx]
		if src_d.angle_to(dst_d) > align_threshold:
			align_rest[d_idx] = _quat_from_to(dst_d, src_d)

	# Index source animation tracks by source bone index, and check legacy ball node tracks.
	var src_rot_tracks: Dictionary = {}
	var src_pos_tracks: Dictionary = {}
	var src_ball_node_pos_track: int = -1
	var src_ball_node_rot_track: int = -1
	var src_ball_node_path: String = ""
	var times: Array[float] = []
	for i: int in range(src_anim.get_track_count()):
		var ttype: Animation.TrackType = src_anim.track_get_type(i)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var raw_path: NodePath = src_anim.track_get_path(i)
		var bone_part: String = _extract_bone_name(raw_path)
		if bone_part.is_empty():
			var leaf_low: String = _extract_node_leaf_name(raw_path).to_lower()
			var is_ball_node: bool = false
			for cand: String in BALL_NODE_CANDIDATES:
				if leaf_low == cand.to_lower():
					is_ball_node = true
					break
			if is_ball_node:
				if ttype == Animation.TYPE_POSITION_3D and src_ball_node_pos_track < 0 and _track_position_range(src_anim, i) > 0.015:
					src_ball_node_pos_track = i
					src_ball_node_path = String(raw_path)
					for k: int in range(src_anim.track_get_key_count(i)):
						_append_unique_time(times, src_anim.track_get_key_time(i, k))
				elif ttype == Animation.TYPE_ROTATION_3D and src_ball_node_rot_track < 0:
					if src_ball_node_path.is_empty() or String(raw_path) == src_ball_node_path:
						src_ball_node_rot_track = i
						src_ball_node_path = String(raw_path)
			continue

		var s_idx: int = _find_bone_flexible(src_skel, bone_part)
		if s_idx < 0:
			continue
		if ttype == Animation.TYPE_ROTATION_3D and not src_rot_tracks.has(s_idx):
			src_rot_tracks[s_idx] = i
		elif ttype == Animation.TYPE_POSITION_3D and not src_pos_tracks.has(s_idx):
			src_pos_tracks[s_idx] = i
		else:
			continue
		for k: int in range(src_anim.track_get_key_count(i)):
			_append_unique_time(times, src_anim.track_get_key_time(i, k))

	if times.is_empty():
		return null
	times.sort()

	var anim_len: float = src_anim.length if src_anim.length > 0.0 else times[times.size() - 1]
	if times.size() > 600 and anim_len > 0.0:
		var uniform_times: Array[float] = []
		var step: float = 1.0 / DEFAULT_BAKE_FPS
		var t_cur: float = 0.0
		while t_cur < anim_len - 0.0005:
			uniform_times.append(t_cur)
			t_cur += step
		uniform_times.append(anim_len)
		times = uniform_times

	var out_anim := Animation.new()
	out_anim.length = anim_len
	out_anim.resource_name = src_anim.resource_name
	out_anim.loop_mode = Animation.LOOP_LINEAR if is_looping_slot else Animation.LOOP_NONE

	var rot_track_for_dst: Dictionary = {}
	for d_idx: int in dst_topo:
		var t_idx: int = out_anim.add_track(Animation.TYPE_ROTATION_3D)
		out_anim.track_set_path(t_idx, NodePath("%s:%s" % [skel_rel_path, dst_skel.get_bone_name(d_idx)]))
		out_anim.track_set_interpolation_type(t_idx, Animation.INTERPOLATION_LINEAR)
		rot_track_for_dst[d_idx] = t_idx

	var src_hips_idx: int = _find_bone_flexible(src_skel, "Hips")
	var dst_hips_idx: int = _find_bone_flexible(dst_skel, "Hips")
	var dst_hips_pos_track: int = -1
	var height_ratio: float = 1.0
	if dst_hips_idx >= 0 and src_hips_idx >= 0:
		dst_hips_pos_track = out_anim.add_track(Animation.TYPE_POSITION_3D)
		out_anim.track_set_path(dst_hips_pos_track, NodePath("%s:%s" % [skel_rel_path, dst_skel.get_bone_name(dst_hips_idx)]))
		out_anim.track_set_interpolation_type(dst_hips_pos_track, Animation.INTERPOLATION_LINEAR)
		height_ratio = maxf(dst_global_rest[dst_hips_idx].origin.y, 0.1) / maxf(src_global_rest[src_hips_idx].origin.y, 0.1)

	var src_motion_scale: float = maxf(src_skel.motion_scale, 0.001)
	var dst_motion_scale: float = maxf(dst_skel.motion_scale, 0.001)

	var ball_source_mode: String = ""
	if src_ball_bone_idx >= 0 and src_pos_tracks.has(src_ball_bone_idx):
		if _track_position_range(src_anim, int(src_pos_tracks[src_ball_bone_idx])) * src_motion_scale > 0.015:
			ball_source_mode = "bone"
	if ball_source_mode.is_empty() and src_ball_node_pos_track >= 0:
		ball_source_mode = "node"

	var ball_pos_track: int = -1
	var ball_rot_track: int = -1
	var dst_unit_scale: float = maxf(dst_skel.global_transform.basis.get_scale().y, 0.0001) if dst_skel.is_inside_tree() else 1.0
	var local_ball_r: float = Basketball.BALL_RADIUS / dst_unit_scale
	if not ball_source_mode.is_empty():
		var anchor_path: String = BALL_ANCHOR_NAME if (skel_rel_path.is_empty() or skel_rel_path == ".") else ("%s/%s" % [skel_rel_path, BALL_ANCHOR_NAME])
		ball_pos_track = out_anim.add_track(Animation.TYPE_POSITION_3D)
		out_anim.track_set_path(ball_pos_track, NodePath(anchor_path))
		out_anim.track_set_interpolation_type(ball_pos_track, Animation.INTERPOLATION_LINEAR)
		ball_rot_track = out_anim.add_track(Animation.TYPE_ROTATION_3D)
		out_anim.track_set_path(ball_rot_track, NodePath(anchor_path))
		out_anim.track_set_interpolation_type(ball_rot_track, Animation.INTERPOLATION_LINEAR)

	for t: float in times:
		var g_src_pose: Array[Quaternion] = []
		var g_src_pos: Array[Vector3] = []
		var delta_world: Array[Quaternion] = []
		g_src_pose.resize(src_count)
		g_src_pos.resize(src_count)
		delta_world.resize(src_count)

		for s_idx: int in src_topo:
			var q_s_local: Quaternion = src_rest_local_q[s_idx]
			if src_rot_tracks.has(s_idx):
				q_s_local = src_anim.rotation_track_interpolate(int(src_rot_tracks[s_idx]), t).normalized()
			var p_s_local: Vector3 = src_rest_local_pos[s_idx]
			if src_pos_tracks.has(s_idx):
				p_s_local = src_anim.position_track_interpolate(int(src_pos_tracks[s_idx]), t) * src_motion_scale

			var sp: int = src_skel.get_bone_parent(s_idx)
			if sp < 0:
				g_src_pose[s_idx] = q_s_local
				g_src_pos[s_idx] = p_s_local
			else:
				g_src_pose[s_idx] = (g_src_pose[sp] * q_s_local).normalized()
				g_src_pos[s_idx] = g_src_pos[sp] + (Basis(g_src_pose[sp]) * p_s_local)

			delta_world[s_idx] = (facing_rot * g_src_pose[s_idx] * src_global_rest_q[s_idx].inverse() * facing_inv).normalized()

		var g_dst_target: Array[Quaternion] = []
		g_dst_target.resize(dst_count)
		for d_idx: int in dst_topo:
			var dp: int = dst_skel.get_bone_parent(d_idx)
			if dst_to_src.has(d_idx):
				var s_idx: int = int(dst_to_src[d_idx])
				g_dst_target[d_idx] = (delta_world[s_idx] * align_rest[d_idx] * dst_global_rest_q[d_idx]).normalized()
			elif dp >= 0:
				g_dst_target[d_idx] = (g_dst_target[dp] * dst_rest_local_q[d_idx]).normalized()
			else:
				g_dst_target[d_idx] = dst_global_rest_q[d_idx]

			var q_dst_local: Quaternion = g_dst_target[d_idx]
			if dp >= 0:
				q_dst_local = (g_dst_target[dp].inverse() * g_dst_target[d_idx]).normalized()
			out_anim.rotation_track_insert_key(int(rot_track_for_dst[d_idx]), t, q_dst_local)

		if dst_hips_pos_track >= 0:
			var delta_m: Vector3 = (facing_basis * (g_src_pos[src_hips_idx] - src_global_rest[src_hips_idx].origin)) * height_ratio
			var dst_hips_meters: Vector3 = dst_rest_local_pos[dst_hips_idx] + delta_m
			out_anim.position_track_insert_key(dst_hips_pos_track, t, dst_hips_meters / dst_motion_scale)

		if not ball_source_mode.is_empty():
			var ball_pos_src := Vector3.ZERO
			var ball_rot_src := Quaternion.IDENTITY
			if ball_source_mode == "bone":
				ball_pos_src = g_src_pos[src_ball_bone_idx]
				ball_rot_src = g_src_pose[src_ball_bone_idx]
			else:
				ball_pos_src = src_anim.position_track_interpolate(src_ball_node_pos_track, t)
				if src_ball_node_rot_track >= 0:
					ball_rot_src = src_anim.rotation_track_interpolate(src_ball_node_rot_track, t).normalized()

			var p_aligned: Vector3 = facing_basis * ball_pos_src
			var y_above: float = maxf(p_aligned.y - Basketball.BALL_RADIUS, 0.0)
			var ball_dst := Vector3(
				p_aligned.x * height_ratio,
				maxf(local_ball_r, local_ball_r + y_above * height_ratio),
				p_aligned.z * height_ratio
			)
			var rot_dst: Quaternion = (facing_rot * ball_rot_src * facing_inv).normalized()
			out_anim.position_track_insert_key(ball_pos_track, t, ball_dst)
			out_anim.rotation_track_insert_key(ball_rot_track, t, rot_dst)

	if not ball_source_mode.is_empty():
		out_anim.set_meta("mbbl4k_has_ball_track", true)
		out_anim.set_meta("mbbl4k_ball_source", "anchor")
	else:
		out_anim.set_meta("mbbl4k_has_ball_track", false)

	print("CharacterLibrary: glb_retarget '%s' (%d/%d bones matched, %d keys, facing_flip=%s, ball_track=%s)" % [
		source_label if not source_label.is_empty() else src_anim.resource_name,
		dst_to_src.size(),
		dst_count,
		times.size(),
		str(facing_rot != Quaternion.IDENTITY),
		ball_source_mode if not ball_source_mode.is_empty() else "none",
	])
	return out_anim


static func _retarget_stickman_animation(
	raw_anim: Animation,
	target_skel: Skeleton3D,
	skel_rel_path: String,
	is_looping_slot: bool,
	source_label: String = ""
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

	var global_rest: Array[Transform3D] = []
	var global_rest_q: Array[Quaternion] = []
	var rest_origin_local: Array[Vector3] = []
	global_rest.resize(bone_count)
	global_rest_q.resize(bone_count)
	rest_origin_local.resize(bone_count)

	for idx: int in range(bone_count):
		var gr: Transform3D = target_skel.get_bone_global_rest(idx)
		global_rest[idx] = gr
		global_rest_q[idx] = gr.basis.get_rotation_quaternion().normalized()
		rest_origin_local[idx] = target_skel.get_bone_rest(idx).origin

	var rest_dir: Array[Vector3] = _compute_bone_rest_dirs(target_skel, global_rest)

	var foot_bone_indices: Array[int] = []
	for fname: String in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
		var f_idx: int = _find_bone_flexible(target_skel, fname)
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

	var hips_idx: int = _find_bone_flexible(target_skel, "Hips")
	var hips_pos_track: int = -1
	if hips_idx >= 0:
		hips_pos_track = out_anim.add_track(Animation.TYPE_POSITION_3D)
		out_anim.track_set_path(hips_pos_track, NodePath("%s:%s" % [skel_rel_path, target_skel.get_bone_name(hips_idx)]))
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

	print("CharacterLibrary: stickman_world '%s' (%d source tracks -> %d bones, %d keys)" % [
		source_label if not source_label.is_empty() else raw_anim.resource_name,
		bone_tracks.size(),
		bone_count,
		times.size(),
	])
	return out_anim


static func _compute_bone_rest_dirs(skel: Skeleton3D, global_rest: Array[Transform3D]) -> Array[Vector3]:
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

	var bone_count: int = skel.get_bone_count()
	var rest_dir: Array[Vector3] = []
	rest_dir.resize(bone_count)

	for idx: int in range(bone_count):
		var bname: String = skel.get_bone_name(idx)
		var dir: Vector3 = (global_rest[idx].basis * Vector3.UP).normalized()
		if bname == "Head":
			dir = Vector3.UP
		elif primary_children.has(bname):
			var child_name: String = str(primary_children[bname])
			var c_idx: int = _find_bone_flexible(skel, child_name)
			if c_idx < 0 and bname == "Chest":
				c_idx = _find_bone_flexible(skel, "Neck")
			if c_idx >= 0:
				var diff: Vector3 = global_rest[c_idx].origin - global_rest[idx].origin
				if diff.length_squared() > 0.000001:
					dir = diff.normalized()
			elif bname == "LeftHand" or bname == "RightHand":
				var arm_name: String = "LeftLowerArm" if bname == "LeftHand" else "RightLowerArm"
				var a_idx: int = _find_bone_flexible(skel, arm_name)
				if a_idx >= 0:
					var arm_diff: Vector3 = global_rest[idx].origin - global_rest[a_idx].origin
					if arm_diff.length_squared() > 0.000001:
						dir = arm_diff.normalized()
			elif bname == "LeftFoot" or bname == "RightFoot":
				dir = Vector3(0.0, 0.0, 1.0)
		rest_dir[idx] = dir
	return rest_dir


static func _measure_foot_forward_z(skel: Skeleton3D, global_rest: Array[Transform3D]) -> float:
	var sum_z: float = 0.0
	var count: int = 0
	for pair: Array in [["LeftFoot", "LeftToes"], ["RightFoot", "RightToes"]]:
		var f_idx: int = _find_bone_flexible(skel, str(pair[0]))
		var t_idx: int = _find_bone_flexible(skel, str(pair[1]))
		if f_idx >= 0 and t_idx >= 0:
			var diff: Vector3 = global_rest[t_idx].origin - global_rest[f_idx].origin
			diff.y = 0.0
			if diff.length_squared() > 0.0001:
				sum_z += diff.normalized().z
				count += 1
	return (sum_z / float(count)) if count > 0 else 0.0


static func _find_bone_flexible(skel: Skeleton3D, bone_name: String) -> int:
	if skel == null or bone_name.is_empty():
		return -1
	var idx: int = skel.find_bone(bone_name)
	if idx >= 0:
		return idx
	var target_low: String = bone_name.to_lower()
	for i: int in range(skel.get_bone_count()):
		var cur_low: String = skel.get_bone_name(i).to_lower()
		if cur_low == target_low or cur_low.ends_with(":" + target_low):
			return i
	return -1


static func _find_node_of_type(root: Node, type_name: String) -> Node:
	if root.is_class(type_name):
		return root
	for c: Node in root.get_children():
		var r: Node = _find_node_of_type(c, type_name)
		if r != null:
			return r
	return null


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


static func _mirror_quat_x(q: Quaternion) -> Quaternion:
	# Exact M * R(q) * M reflection across the YZ plane where M = diag(-1, 1, 1).
	return Quaternion(q.x, -q.y, -q.z, q.w).normalized()


static func _mirror_bone_name_candidates(bone_name: String) -> Array[String]:
	var cands: Array[String] = []
	if bone_name.contains("Left"):
		cands.append(bone_name.replace("Left", "Right"))
	elif bone_name.contains("Right"):
		cands.append(bone_name.replace("Right", "Left"))
	elif bone_name.contains("left"):
		cands.append(bone_name.replace("left", "right"))
	elif bone_name.contains("right"):
		cands.append(bone_name.replace("right", "left"))

	var suffix_pairs: Array[Array] = [
		[".L", ".R"],
		[".R", ".L"],
		[".l", ".r"],
		[".r", ".l"],
		["_L", "_R"],
		["_R", "_L"],
		["_l", "_r"],
		["_r", "_l"],
		["-L", "-R"],
		["-R", "-L"],
		["-l", "-r"],
		["-r", "-l"],
	]
	for pair: Array in suffix_pairs:
		var src_suf: String = str(pair[0])
		var dst_suf: String = str(pair[1])
		if bone_name.ends_with(src_suf):
			var swapped: String = bone_name.substr(0, bone_name.length() - src_suf.length()) + dst_suf
			if not cands.has(swapped):
				cands.append(swapped)
			break
	return cands


static func _find_mirror_bone_idx(skel: Skeleton3D, bone_idx: int) -> int:
	if skel == null or bone_idx < 0 or bone_idx >= skel.get_bone_count():
		return bone_idx
	var bone_name: String = skel.get_bone_name(bone_idx)
	for cand: String in _mirror_bone_name_candidates(bone_name):
		var partner_idx: int = _find_bone_flexible(skel, cand)
		if partner_idx >= 0:
			return partner_idx
	return bone_idx


static func _detect_ball_track_hand(anim: Animation, skel: Skeleton3D) -> float:
	if anim == null or not bool(anim.get_meta("mbbl4k_has_ball_track", false)):
		return 0.0
	var right_x_sign: float = -1.0
	if skel != null:
		var r_idx: int = _find_bone_flexible(skel, "RightHand")
		if r_idx >= 0:
			var r_rest_x: float = skel.get_bone_global_rest(r_idx).origin.x
			if absf(r_rest_x) > 0.01:
				right_x_sign = -1.0 if r_rest_x < 0.0 else 1.0

	var ball_bone_idx: int = find_ball_bone(skel) if skel != null else -1
	var motion_scale: float = maxf(skel.motion_scale, 0.001) if skel != null else 1.0
	var pos_track: int = -1
	var is_bone_track: bool = false
	for i: int in range(anim.get_track_count()):
		if anim.track_get_type(i) != Animation.TYPE_POSITION_3D:
			continue
		var raw_path: NodePath = anim.track_get_path(i)
		var bone_part: String = _extract_bone_name(raw_path)
		if bone_part.is_empty():
			if _extract_node_leaf_name(raw_path) == BALL_ANCHOR_NAME:
				pos_track = i
				is_bone_track = false
				break
		elif ball_bone_idx >= 0 and _find_bone_flexible(skel, bone_part) == ball_bone_idx:
			pos_track = i
			is_bone_track = true

	if pos_track < 0:
		return 0.0
	var key_count: int = anim.track_get_key_count(pos_track)
	if key_count <= 0:
		return 0.0

	var sum_x: float = 0.0
	var valid_count: int = 0
	for k: int in range(key_count):
		var v: Variant = anim.track_get_key_value(pos_track, k)
		if v is Vector3:
			var px: float = (v as Vector3).x * (motion_scale if is_bone_track else 1.0)
			sum_x += px
			valid_count += 1
	if valid_count <= 0:
		return 0.0
	var avg_ball_x: float = sum_x / float(valid_count)
	if avg_ball_x * right_x_sign > 0.05:
		return 1.0
	if avg_ball_x * right_x_sign < -0.05:
		return -1.0
	return 0.0


static func detect_clip_authored_hand(
	anim: Animation,
	skel: Skeleton3D,
	clip_name: String,
	prefer_peak_height: bool = false
) -> float:
	# 1. Explicit clip-name tokens (ignoring unrelated substrings like "lower"/"leg").
	var lower_name: String = clip_name.to_lower()
	var mentions_left: bool = lower_name.contains("_left") or lower_name.contains("left") or lower_name.ends_with("_l") or lower_name.contains("_l_")
	var mentions_right: bool = lower_name.contains("_right") or lower_name.contains("right") or lower_name.ends_with("_r") or lower_name.contains("_r_")
	if mentions_left and not mentions_right:
		return -1.0
	if mentions_right and not mentions_left:
		return 1.0

	# 2. Ball_Bone / MBBL4K_BallAnchor average lateral offset.
	if anim != null:
		var ball_hand: float = _detect_ball_track_hand(anim, skel)
		if ball_hand != 0.0:
			return ball_hand

	# 3. Peak hand height via 12-sample FK (useful for layups/dunks/jumpers without ball track).
	if prefer_peak_height and anim != null and skel != null:
		var r_hand_idx: int = _find_bone_flexible(skel, "RightHand")
		var l_hand_idx: int = _find_bone_flexible(skel, "LeftHand")
		if r_hand_idx >= 0 and l_hand_idx >= 0:
			var bone_count: int = skel.get_bone_count()
			var topo: Array[int] = _get_topological_bone_order(skel)
			var rest_local_q: Array[Quaternion] = []
			var rest_local_pos: Array[Vector3] = []
			rest_local_q.resize(bone_count)
			rest_local_pos.resize(bone_count)
			for i: int in range(bone_count):
				var lr: Transform3D = skel.get_bone_rest(i)
				rest_local_q[i] = lr.basis.get_rotation_quaternion().normalized()
				rest_local_pos[i] = lr.origin

			var rot_tracks: Dictionary = {}
			var pos_tracks: Dictionary = {}
			for i: int in range(anim.get_track_count()):
				var ttype: Animation.TrackType = anim.track_get_type(i)
				if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
					continue
				var bname: String = _extract_bone_name(anim.track_get_path(i))
				if bname.is_empty():
					continue
				var b_idx: int = _find_bone_flexible(skel, bname)
				if b_idx < 0:
					continue
				if ttype == Animation.TYPE_ROTATION_3D and not rot_tracks.has(b_idx):
					rot_tracks[b_idx] = i
				elif ttype == Animation.TYPE_POSITION_3D and not pos_tracks.has(b_idx):
					pos_tracks[b_idx] = i

			var motion_scale: float = maxf(skel.motion_scale, 0.001)
			var anim_len: float = maxf(anim.length, 0.05)
			var max_r: float = -INF
			var max_l: float = -INF
			var sample_count: int = 12
			for s: int in range(sample_count):
				var st: float = (float(s) / float(sample_count - 1)) * anim_len
				var g_rot: Array[Quaternion] = []
				var g_pos: Array[Vector3] = []
				g_rot.resize(bone_count)
				g_pos.resize(bone_count)
				for idx: int in topo:
					var q_l: Quaternion = rest_local_q[idx]
					if rot_tracks.has(idx):
						q_l = anim.rotation_track_interpolate(int(rot_tracks[idx]), st).normalized()
					var p_l: Vector3 = rest_local_pos[idx]
					if pos_tracks.has(idx):
						p_l = anim.position_track_interpolate(int(pos_tracks[idx]), st) * motion_scale
					var parent_idx: int = skel.get_bone_parent(idx)
					if parent_idx < 0:
						g_rot[idx] = q_l
						g_pos[idx] = p_l
					else:
						g_rot[idx] = (g_rot[parent_idx] * q_l).normalized()
						g_pos[idx] = g_pos[parent_idx] + (Basis(g_rot[parent_idx]) * p_l)
				max_r = maxf(max_r, g_pos[r_hand_idx].y)
				max_l = maxf(max_l, g_pos[l_hand_idx].y)
			if max_l > max_r + 0.06:
				return -1.0
	return 1.0


static func create_mirrored_animation(
	src_anim: Animation,
	skel: Skeleton3D,
	anim_root: Node
) -> Animation:
	if src_anim == null or skel == null or anim_root == null:
		return null

	var bone_count: int = skel.get_bone_count()
	if bone_count <= 0:
		return null

	var skel_rel_path: String = String(anim_root.get_path_to(skel))
	var topo: Array[int] = _get_topological_bone_order(skel)
	var ball_bone_idx: int = find_ball_bone(skel)
	var motion_scale: float = maxf(skel.motion_scale, 0.001)

	var global_rest: Array[Transform3D] = []
	var global_rest_q: Array[Quaternion] = []
	var rest_local_q: Array[Quaternion] = []
	var rest_local_pos: Array[Vector3] = []
	global_rest.resize(bone_count)
	global_rest_q.resize(bone_count)
	rest_local_q.resize(bone_count)
	rest_local_pos.resize(bone_count)
	for i: int in range(bone_count):
		var gr: Transform3D = skel.get_bone_global_rest(i)
		var lr: Transform3D = skel.get_bone_rest(i)
		global_rest[i] = gr
		global_rest_q[i] = gr.basis.get_rotation_quaternion().normalized()
		rest_local_q[i] = lr.basis.get_rotation_quaternion().normalized()
		rest_local_pos[i] = lr.origin

	var rest_dir: Array[Vector3] = _compute_bone_rest_dirs(skel, global_rest)
	var partner: Array[int] = []
	var align_rest: Array[Quaternion] = []
	partner.resize(bone_count)
	align_rest.resize(bone_count)
	var align_threshold: float = deg_to_rad(2.0)

	for d_idx: int in range(bone_count):
		var s_idx: int = _find_mirror_bone_idx(skel, d_idx)
		partner[d_idx] = s_idx
		align_rest[d_idx] = Quaternion.IDENTITY
		var d_name: String = skel.get_bone_name(d_idx)
		if LIMB_ALIGN_BONES.has(d_name):
			var ref_dir := Vector3(-rest_dir[s_idx].x, rest_dir[s_idx].y, rest_dir[s_idx].z)
			if ref_dir.length_squared() > 0.000001 and rest_dir[d_idx].length_squared() > 0.000001:
				var ref_n: Vector3 = ref_dir.normalized()
				var dst_n: Vector3 = rest_dir[d_idx].normalized()
				if ref_n.angle_to(dst_n) > align_threshold:
					align_rest[d_idx] = _quat_from_to(dst_n, ref_n)

	var src_rot_tracks: Dictionary = {}
	var src_pos_tracks: Dictionary = {}
	var anchor_pos_src: int = -1
	var anchor_rot_src: int = -1
	var times: Array[float] = []

	for i: int in range(src_anim.get_track_count()):
		var ttype: Animation.TrackType = src_anim.track_get_type(i)
		if ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_POSITION_3D:
			continue
		var raw_path: NodePath = src_anim.track_get_path(i)
		var bone_part: String = _extract_bone_name(raw_path)
		if bone_part.is_empty():
			if _extract_node_leaf_name(raw_path) == BALL_ANCHOR_NAME:
				if ttype == Animation.TYPE_POSITION_3D and anchor_pos_src < 0:
					anchor_pos_src = i
				elif ttype == Animation.TYPE_ROTATION_3D and anchor_rot_src < 0:
					anchor_rot_src = i
				for k: int in range(src_anim.track_get_key_count(i)):
					_append_unique_time(times, src_anim.track_get_key_time(i, k))
			continue

		var b_idx: int = _find_bone_flexible(skel, bone_part)
		if b_idx < 0:
			continue
		if ttype == Animation.TYPE_ROTATION_3D and not src_rot_tracks.has(b_idx):
			src_rot_tracks[b_idx] = i
		elif ttype == Animation.TYPE_POSITION_3D and not src_pos_tracks.has(b_idx):
			src_pos_tracks[b_idx] = i
		else:
			continue
		for k: int in range(src_anim.track_get_key_count(i)):
			_append_unique_time(times, src_anim.track_get_key_time(i, k))

	if times.is_empty():
		return null
	times.sort()

	var anim_len: float = src_anim.length if src_anim.length > 0.0 else times[times.size() - 1]
	if times.size() > 600 and anim_len > 0.0:
		var uniform_times: Array[float] = []
		var step: float = 1.0 / DEFAULT_BAKE_FPS
		var t_cur: float = 0.0
		while t_cur < anim_len - 0.0005:
			uniform_times.append(t_cur)
			t_cur += step
		uniform_times.append(anim_len)
		times = uniform_times

	var out_anim := Animation.new()
	out_anim.length = anim_len
	out_anim.loop_mode = src_anim.loop_mode
	out_anim.resource_name = (src_anim.resource_name + "_mirror") if not src_anim.resource_name.is_empty() else "mirrored"
	for meta_key: String in ["mbbl4k_has_ball_track", "mbbl4k_ball_source", "mbbl4k_markers", "mbbl4k_source_fps"]:
		if src_anim.has_meta(meta_key):
			out_anim.set_meta(meta_key, src_anim.get_meta(meta_key))

	var rot_track_for_dst: Dictionary = {}
	var pos_track_for_dst: Dictionary = {}
	for d_idx: int in topo:
		if d_idx == ball_bone_idx:
			continue
		var d_name: String = skel.get_bone_name(d_idx)
		var rt: int = out_anim.add_track(Animation.TYPE_ROTATION_3D)
		out_anim.track_set_path(rt, NodePath("%s:%s" % [skel_rel_path, d_name]))
		out_anim.track_set_interpolation_type(rt, Animation.INTERPOLATION_LINEAR)
		rot_track_for_dst[d_idx] = rt
		if src_pos_tracks.has(partner[d_idx]):
			var pt: int = out_anim.add_track(Animation.TYPE_POSITION_3D)
			out_anim.track_set_path(pt, NodePath("%s:%s" % [skel_rel_path, d_name]))
			out_anim.track_set_interpolation_type(pt, Animation.INTERPOLATION_LINEAR)
			pos_track_for_dst[d_idx] = pt

	var ball_pos_dst: int = -1
	var ball_rot_dst: int = -1
	if ball_bone_idx >= 0:
		var ball_name: String = skel.get_bone_name(ball_bone_idx)
		if src_pos_tracks.has(ball_bone_idx):
			ball_pos_dst = out_anim.add_track(Animation.TYPE_POSITION_3D)
			out_anim.track_set_path(ball_pos_dst, NodePath("%s:%s" % [skel_rel_path, ball_name]))
			out_anim.track_set_interpolation_type(ball_pos_dst, Animation.INTERPOLATION_LINEAR)
		if src_rot_tracks.has(ball_bone_idx):
			ball_rot_dst = out_anim.add_track(Animation.TYPE_ROTATION_3D)
			out_anim.track_set_path(ball_rot_dst, NodePath("%s:%s" % [skel_rel_path, ball_name]))
			out_anim.track_set_interpolation_type(ball_rot_dst, Animation.INTERPOLATION_LINEAR)

	var anchor_pos_dst: int = -1
	var anchor_rot_dst: int = -1
	if anchor_pos_src >= 0 or anchor_rot_src >= 0:
		var anchor_path: String = BALL_ANCHOR_NAME if (skel_rel_path.is_empty() or skel_rel_path == ".") else ("%s/%s" % [skel_rel_path, BALL_ANCHOR_NAME])
		if anchor_pos_src >= 0:
			anchor_pos_dst = out_anim.add_track(Animation.TYPE_POSITION_3D)
			out_anim.track_set_path(anchor_pos_dst, NodePath(anchor_path))
			out_anim.track_set_interpolation_type(anchor_pos_dst, Animation.INTERPOLATION_LINEAR)
		if anchor_rot_src >= 0:
			anchor_rot_dst = out_anim.add_track(Animation.TYPE_ROTATION_3D)
			out_anim.track_set_path(anchor_rot_dst, NodePath(anchor_path))
			out_anim.track_set_interpolation_type(anchor_rot_dst, Animation.INTERPOLATION_LINEAR)

	var prev_local_q: Array[Quaternion] = []
	var has_prev_q: Array[bool] = []
	prev_local_q.resize(bone_count)
	has_prev_q.resize(bone_count)
	for i: int in range(bone_count):
		prev_local_q[i] = Quaternion.IDENTITY
		has_prev_q[i] = false
	var prev_ball_q := Quaternion.IDENTITY
	var has_prev_ball_q: bool = false
	var prev_anchor_q := Quaternion.IDENTITY
	var has_prev_anchor_q: bool = false

	for t: float in times:
		# 1. Source FK pose and global rest delta
		var g_rot: Array[Quaternion] = []
		var g_pos: Array[Vector3] = []
		var delta: Array[Quaternion] = []
		g_rot.resize(bone_count)
		g_pos.resize(bone_count)
		delta.resize(bone_count)
		for s_idx: int in topo:
			var q_local: Quaternion = rest_local_q[s_idx]
			if src_rot_tracks.has(s_idx):
				q_local = src_anim.rotation_track_interpolate(int(src_rot_tracks[s_idx]), t).normalized()
			var p_local: Vector3 = rest_local_pos[s_idx]
			if src_pos_tracks.has(s_idx):
				p_local = src_anim.position_track_interpolate(int(src_pos_tracks[s_idx]), t) * motion_scale
			var sp: int = skel.get_bone_parent(s_idx)
			if sp < 0:
				g_rot[s_idx] = q_local
				g_pos[s_idx] = p_local
			else:
				g_rot[s_idx] = (g_rot[sp] * q_local).normalized()
				g_pos[s_idx] = g_pos[sp] + (Basis(g_rot[sp]) * p_local)
			delta[s_idx] = (g_rot[s_idx] * global_rest_q[s_idx].inverse()).normalized()

		# 2. Mirrored skeleton pose in topological order
		var m_g_rot: Array[Quaternion] = []
		var m_g_pos: Array[Vector3] = []
		m_g_rot.resize(bone_count)
		m_g_pos.resize(bone_count)
		for d_idx: int in topo:
			if d_idx == ball_bone_idx:
				continue
			var s_idx: int = partner[d_idx]
			var dp: int = skel.get_bone_parent(d_idx)
			var d_mir: Quaternion = _mirror_quat_x(delta[s_idx])
			m_g_rot[d_idx] = (d_mir * align_rest[d_idx] * global_rest_q[d_idx]).normalized()

			var out_q: Quaternion = m_g_rot[d_idx]
			if dp >= 0:
				out_q = (m_g_rot[dp].inverse() * m_g_rot[d_idx]).normalized()
			if has_prev_q[d_idx] and prev_local_q[d_idx].dot(out_q) < 0.0:
				out_q = -out_q
			prev_local_q[d_idx] = out_q
			has_prev_q[d_idx] = true
			out_anim.rotation_track_insert_key(int(rot_track_for_dst[d_idx]), t, out_q)

			if pos_track_for_dst.has(d_idx):
				var mir_local_m := Vector3.ZERO
				if dp < 0:
					var delta_m: Vector3 = g_pos[s_idx] - global_rest[s_idx].origin
					mir_local_m = rest_local_pos[d_idx] + Vector3(-delta_m.x, delta_m.y, delta_m.z)
					m_g_pos[d_idx] = mir_local_m
				else:
					var mir_g_pos := Vector3(-g_pos[s_idx].x, g_pos[s_idx].y, g_pos[s_idx].z)
					mir_local_m = Basis(m_g_rot[dp]).inverse() * (mir_g_pos - m_g_pos[dp])
					m_g_pos[d_idx] = mir_g_pos
				out_anim.position_track_insert_key(int(pos_track_for_dst[d_idx]), t, mir_local_m / motion_scale)
			elif dp < 0:
				m_g_pos[d_idx] = rest_local_pos[d_idx]
			else:
				m_g_pos[d_idx] = m_g_pos[dp] + (Basis(m_g_rot[dp]) * rest_local_pos[d_idx])

		# 3. Mirror native Ball_Bone
		if ball_bone_idx >= 0 and (ball_pos_dst >= 0 or ball_rot_dst >= 0):
			var mir_ball_pos := Vector3(-g_pos[ball_bone_idx].x, g_pos[ball_bone_idx].y, g_pos[ball_bone_idx].z)
			var mir_ball_rot: Quaternion = _mirror_quat_x(g_rot[ball_bone_idx])
			var ball_parent: int = skel.get_bone_parent(ball_bone_idx)
			var local_ball_p: Vector3 = mir_ball_pos
			var local_ball_q: Quaternion = mir_ball_rot
			if ball_parent >= 0 and ball_parent != ball_bone_idx:
				local_ball_p = Basis(m_g_rot[ball_parent]).inverse() * (mir_ball_pos - m_g_pos[ball_parent])
				local_ball_q = (m_g_rot[ball_parent].inverse() * mir_ball_rot).normalized()
			if ball_pos_dst >= 0:
				out_anim.position_track_insert_key(ball_pos_dst, t, local_ball_p / motion_scale)
			if ball_rot_dst >= 0:
				if has_prev_ball_q and prev_ball_q.dot(local_ball_q) < 0.0:
					local_ball_q = -local_ball_q
				prev_ball_q = local_ball_q
				has_prev_ball_q = true
				out_anim.rotation_track_insert_key(ball_rot_dst, t, local_ball_q)

		# 4. Mirror retargeted MBBL4K_BallAnchor
		if anchor_pos_dst >= 0:
			var ap: Vector3 = src_anim.position_track_interpolate(anchor_pos_src, t)
			out_anim.position_track_insert_key(anchor_pos_dst, t, Vector3(-ap.x, ap.y, ap.z))
		if anchor_rot_dst >= 0:
			var aq: Quaternion = _mirror_quat_x(src_anim.rotation_track_interpolate(anchor_rot_src, t).normalized())
			if has_prev_anchor_q and prev_anchor_q.dot(aq) < 0.0:
				aq = -aq
			prev_anchor_q = aq
			has_prev_anchor_q = true
			out_anim.rotation_track_insert_key(anchor_rot_dst, t, aq)

	return out_anim


static func _peek_glb_info(path: String) -> Dictionary:
	var empty_anims: Array[String] = []
	var fail: Dictionary = {
		"valid": false,
		"has_meshes": false,
		"animations": empty_anims,
		"markers_by_clip": {},
		"export_fps": 0.0,
		"clip_fps_by_name": {},
	}
	var lower: String = path.to_lower()
	var parsed: Variant = null
	var glb_bytes := PackedByteArray()
	var bin_start: int = -1
	var bin_end: int = -1

	if lower.ends_with(".gltf"):
		var raw_text: String = FileAccess.get_file_as_string(path)
		if raw_text.is_empty():
			raw_text = FileAccess.get_file_as_string(ProjectSettings.globalize_path(path))
		if raw_text.is_empty():
			return fail
		parsed = JSON.parse_string(raw_text)
	else:
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			bytes = FileAccess.get_file_as_bytes(ProjectSettings.globalize_path(path))
		if bytes.size() < 20:
			return fail
		if bytes.decode_u32(0) != GLB_MAGIC or bytes.decode_u32(16) != GLB_CHUNK_JSON:
			return fail
		var json_len: int = int(bytes.decode_u32(12))
		if json_len <= 0 or 20 + json_len > bytes.size():
			return fail
		var json_str: String = bytes.slice(20, 20 + json_len).get_string_from_utf8()
		parsed = JSON.parse_string(json_str)
		glb_bytes = bytes
		var bin_hdr_off: int = 20 + json_len
		if bin_hdr_off + 8 <= bytes.size() and bytes.decode_u32(bin_hdr_off + 4) == GLB_CHUNK_BIN:
			var bin_len: int = int(bytes.decode_u32(bin_hdr_off))
			bin_start = bin_hdr_off + 8
			bin_end = mini(bin_start + bin_len, bytes.size())

	if not (parsed is Dictionary):
		return fail
	var gltf_dict: Dictionary = parsed as Dictionary
	var has_meshes: bool = false
	if gltf_dict.has("meshes") and gltf_dict["meshes"] is Array:
		has_meshes = not (gltf_dict["meshes"] as Array).is_empty()

	var export_fps: float = _extract_export_fps_from_gltf_dict(gltf_dict)
	var anim_names: Array[String] = []
	var clip_fps_by_name: Dictionary = {}
	if gltf_dict.has("animations") and gltf_dict["animations"] is Array:
		for anim_v: Variant in (gltf_dict["animations"] as Array):
			if anim_v is Dictionary:
				var anim_dict: Dictionary = anim_v as Dictionary
				var nm: String = str(anim_dict.get("name", "")).strip_edges()
				if not nm.is_empty() and nm != "RESET":
					if not anim_names.has(nm):
						anim_names.append(nm)
					var det_fps: float = _detect_gltf_clip_fps(gltf_dict, anim_dict, glb_bytes, bin_start, bin_end, export_fps)
					if det_fps > 0.0:
						clip_fps_by_name[nm] = det_fps

	var markers_by_clip: Dictionary = _extract_markers_from_gltf_dict(gltf_dict)
	return {
		"valid": true,
		"has_meshes": has_meshes,
		"animations": anim_names,
		"markers_by_clip": markers_by_clip,
		"export_fps": export_fps,
		"clip_fps_by_name": clip_fps_by_name,
	}


static func _extract_export_fps_from_gltf_dict(gltf_dict: Dictionary) -> float:
	if gltf_dict.has("nodes") and gltf_dict["nodes"] is Array:
		for node_v: Variant in (gltf_dict["nodes"] as Array):
			if node_v is Dictionary:
				var extras_v: Variant = (node_v as Dictionary).get("extras", null)
				if extras_v is Dictionary and (extras_v as Dictionary).has("mbbl4k_export_fps"):
					var val: float = float((extras_v as Dictionary)["mbbl4k_export_fps"])
					if val > 0.0:
						return val
	if gltf_dict.has("scenes") and gltf_dict["scenes"] is Array:
		for scene_v: Variant in (gltf_dict["scenes"] as Array):
			if scene_v is Dictionary:
				var extras_v: Variant = (scene_v as Dictionary).get("extras", null)
				if extras_v is Dictionary and (extras_v as Dictionary).has("mbbl4k_export_fps"):
					var val: float = float((extras_v as Dictionary)["mbbl4k_export_fps"])
					if val > 0.0:
						return val
	if gltf_dict.has("extras") and gltf_dict["extras"] is Dictionary:
		var root_extras: Dictionary = gltf_dict["extras"] as Dictionary
		if root_extras.has("mbbl4k_export_fps"):
			var val: float = float(root_extras["mbbl4k_export_fps"])
			if val > 0.0:
				return val
	return 0.0


static func _snap_standard_fps(est_fps: float) -> float:
	if est_fps <= 0.0:
		return 0.0
	var best: float = 0.0
	var best_err: float = INF
	for std_fps: float in STANDARD_DCC_FPS:
		var err: float = absf(est_fps - std_fps)
		if err < best_err and err <= maxf(1.2, std_fps * 0.04):
			best = std_fps
			best_err = err
	return best


static func _detect_gltf_clip_fps(
	gltf_dict: Dictionary,
	anim_dict: Dictionary,
	glb_bytes: PackedByteArray,
	bin_start: int,
	bin_end: int,
	explicit_export_fps: float
) -> float:
	if explicit_export_fps > 0.0:
		return explicit_export_fps
	if not (gltf_dict.has("accessors") and gltf_dict["accessors"] is Array):
		return 0.0
	if not (anim_dict.has("samplers") and anim_dict["samplers"] is Array):
		return 0.0

	var accessors: Array = gltf_dict["accessors"] as Array
	var best_acc: Dictionary = {}
	var best_count: int = 0
	for samp_v: Variant in (anim_dict["samplers"] as Array):
		if not (samp_v is Dictionary):
			continue
		var samp: Dictionary = samp_v as Dictionary
		if not samp.has("input"):
			continue
		var acc_idx: int = int(samp["input"])
		if acc_idx < 0 or acc_idx >= accessors.size() or not (accessors[acc_idx] is Dictionary):
			continue
		var acc: Dictionary = accessors[acc_idx] as Dictionary
		if str(acc.get("type", "")) != "SCALAR" or int(acc.get("componentType", 0)) != 5126:
			continue
		var cnt: int = int(acc.get("count", 0))
		if cnt > best_count:
			best_count = cnt
			best_acc = acc

	if best_acc.is_empty() or best_count < 10:
		return 0.0

	# Prefer exact timestamp deltas read directly from the GLB BIN chunk.
	if bin_start > 0 and bin_end > bin_start and best_acc.has("bufferView") and gltf_dict.has("bufferViews") and gltf_dict["bufferViews"] is Array:
		var buffer_views: Array = gltf_dict["bufferViews"] as Array
		var bv_idx: int = int(best_acc["bufferView"])
		if bv_idx >= 0 and bv_idx < buffer_views.size() and buffer_views[bv_idx] is Dictionary:
			var bv: Dictionary = buffer_views[bv_idx] as Dictionary
			if int(bv.get("buffer", 0)) == 0:
				var stride: int = maxi(int(bv.get("byteStride", 4)), 4)
				var start_byte: int = bin_start + int(bv.get("byteOffset", 0)) + int(best_acc.get("byteOffset", 0))
				var last_end: int = start_byte + (best_count - 1) * stride + 4
				if start_byte >= bin_start and last_end <= bin_end and last_end <= glb_bytes.size():
					var dts: Array[float] = []
					var prev_t: float = glb_bytes.decode_float(start_byte)
					for i: int in range(1, best_count):
						var cur_t: float = glb_bytes.decode_float(start_byte + i * stride)
						var dt: float = cur_t - prev_t
						if dt > 0.004:
							dts.append(dt)
						prev_t = cur_t
					if not dts.is_empty():
						dts.sort()
						var dt_q25: float = dts[dts.size() >> 2]
						var snapped_dt: float = _snap_standard_fps(1.0 / dt_q25)
						if snapped_dt > 0.0:
							return snapped_dt

	# Fallback for .gltf files without an inline BIN chunk.
	var min_v: Variant = best_acc.get("min", null)
	var max_v: Variant = best_acc.get("max", null)
	if min_v is Array and max_v is Array and not (min_v as Array).is_empty() and not (max_v as Array).is_empty():
		var span: float = float((max_v as Array)[0]) - float((min_v as Array)[0])
		if span > 0.05:
			return _snap_standard_fps(float(best_count - 1) / span)
	return 0.0


static func _extract_markers_from_gltf_dict(gltf_dict: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if gltf_dict.has("nodes") and gltf_dict["nodes"] is Array:
		for node_v: Variant in (gltf_dict["nodes"] as Array):
			if node_v is Dictionary:
				var extras_v: Variant = (node_v as Dictionary).get("extras", null)
				if extras_v is Dictionary:
					_merge_markers_extra(out, extras_v as Dictionary)
	if gltf_dict.has("scenes") and gltf_dict["scenes"] is Array:
		for scene_v: Variant in (gltf_dict["scenes"] as Array):
			if scene_v is Dictionary:
				var extras_v: Variant = (scene_v as Dictionary).get("extras", null)
				if extras_v is Dictionary:
					_merge_markers_extra(out, extras_v as Dictionary)
	if gltf_dict.has("extras") and gltf_dict["extras"] is Dictionary:
		_merge_markers_extra(out, gltf_dict["extras"] as Dictionary)
	return out


static func _merge_markers_extra(target: Dictionary, extras: Dictionary) -> void:
	if not extras.has("mbbl4k_markers_json"):
		return
	var raw_val: Variant = extras["mbbl4k_markers_json"]
	var parsed: Variant = null
	if raw_val is String:
		if not (raw_val as String).strip_edges().is_empty():
			parsed = JSON.parse_string(raw_val as String)
	elif raw_val is Dictionary:
		parsed = raw_val
	if not (parsed is Dictionary):
		return

	var payload: Dictionary = parsed as Dictionary
	for clip_k_v: Variant in payload.keys():
		var clip_name: String = str(clip_k_v).strip_edges()
		if clip_name.is_empty() or not (payload[clip_k_v] is Dictionary):
			continue
		var src_clip: Dictionary = payload[clip_k_v] as Dictionary
		var dst_clip: Dictionary = target.get(clip_name, {}) as Dictionary
		for marker_k_v: Variant in src_clip.keys():
			var marker_name: String = str(marker_k_v).strip_edges()
			if marker_name.is_empty() or not (src_clip[marker_k_v] is Array):
				continue
			var merged: Array[float] = []
			if dst_clip.has(marker_name) and dst_clip[marker_name] is Array:
				for ev: Variant in (dst_clip[marker_name] as Array):
					if ev is float or ev is int:
						_append_unique_time(merged, maxf(float(ev), 0.0))
			for tv: Variant in (src_clip[marker_k_v] as Array):
				if tv is float or tv is int:
					_append_unique_time(merged, maxf(float(tv), 0.0))
			merged.sort()
			if not merged.is_empty():
				dst_clip[marker_name] = merged
		if not dst_clip.is_empty():
			target[clip_name] = dst_clip


static func _extract_node_leaf_name(track_path: NodePath) -> String:
	var s: String = String(track_path)
	var colon_idx: int = s.find(":")
	if colon_idx >= 0:
		s = s.substr(0, colon_idx)
	var slash_idx: int = s.rfind("/")
	if slash_idx >= 0:
		s = s.substr(slash_idx + 1)
	return s


static func _append_unique_time(times: Array[float], kt: float) -> void:
	for existing_t: float in times:
		if absf(existing_t - kt) < 0.0005:
			return
	times.append(kt)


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
					if lower.ends_with(".glb") or lower.ends_with(".gltf"):
						var info: Dictionary = _peek_glb_info(res_path)
						if bool(info.get("valid", false)) and not bool(info.get("has_meshes", true)):
							item = dir.get_next()
							continue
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
				var info: Dictionary = _peek_glb_info(full_path)
				if bool(info.get("valid", false)) and not bool(info.get("has_meshes", true)):
					item = dir.get_next()
					continue
				_add_model_entry(results, seen_ids, full_path, "[Mod] %s" % item.get_basename(), full_path, false, true)
		item = dir.get_next()
	dir.list_dir_end()


static func _scan_anims_dir(
	dir_path: String,
	results: Array[AnimEntry],
	seen_ids: Dictionary,
	is_res_dir: bool,
	only_glb: bool
) -> void:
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
				var full_path: String = dir_path.path_join(clean_name)
				if lower.ends_with(".glb") or lower.ends_with(".gltf"):
					_add_glb_anim_entries(results, seen_ids, full_path)
				elif not only_glb and (lower.ends_with(".tres") or lower.ends_with(".res")):
					_add_anim_entry(results, seen_ids, full_path)
		item = dir.get_next()
	dir.list_dir_end()


static func _add_glb_anim_entries(results: Array[AnimEntry], seen_ids: Dictionary, path: String) -> void:
	var info: Dictionary = _peek_glb_info(path)
	if not bool(info.get("valid", false)):
		return
	var base_name: String = path.get_file().get_basename()
	var anims: Array = info.get("animations", []) as Array
	for clip_v: Variant in anims:
		var clip_name: String = str(clip_v)
		var entry_id: String = "extglb:%s::%s" % [path, clip_name]
		if seen_ids.has(entry_id):
			continue
		seen_ids[entry_id] = true
		var entry := AnimEntry.new()
		entry.id = entry_id
		entry.display_name = "[GLB] %s: %s" % [base_name, clip_name]
		entry.source_kind = "glb"
		entry.anim_name = clip_name
		entry.file_path = path
		results.append(entry)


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
