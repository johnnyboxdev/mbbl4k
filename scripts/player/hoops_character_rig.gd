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

signal dribble_bounce_hit()
signal anim_marker_reached(marker_name: String)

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


const DEFAULT_MODEL_PATH: String = "res://assets/characters/adam.glb"
const FALLBACK_JUMPSHOT_EXT: String = "ext:res://assets/animations/jumpshot_stickman.tres"
const CUSTOM_ANIM_LIB_NAME: StringName = &"custom"
const FINISH_SLOT_KEYS: Array[String] = [
	"layup_running",
	"layup_standing",
	"layup_floater",
	"layup_reverse",
	"dunk_running",
	"dunk_standing",
]

var active_model_id: String = ""
var _model: Node3D
var _model_skel: Skeleton3D
var _model_anim: AnimationPlayer
var _custom_lib: AnimationLibrary
var _native_anim_names: Array[String] = []
var _slot_resolved: Dictionary = {}
var _slot_resolved_mirror: Dictionary = {}
var _slot_has_hip_jump: Dictionary = {}
var _shot_anim_speed: float = 1.0
var _dribble_anim_speed: float = 1.0
var _target_anim_fps: float = 60.0
var _preview_timer: float = 0.0
var _model_prev_state: int = -1
var _last_anim_has_ball: bool = true

var _active_model_path: String = ""
var _model_markers_by_clip: Dictionary = {}
var _model_clip_fps: Dictionary = {}
var _ball_anchor: Node3D
var _native_ball_bone_idx: int = -1
var _slot_meta: Dictionary = {}
var _slot_meta_mirror: Dictionary = {}
var _slot_source_fps: Dictionary = {}
var _slot_fps_scale: Dictionary = {}
var _shot_profiles: Dictionary = {}
var _finish_profiles: Dictionary = {}
var _active_slot_key: String = ""
var _active_slot_mirrored: bool = false
var _active_shot_slot_key: String = "jumpshot"
var _prev_anim_name: String = ""
var _prev_anim_pos: float = -1.0
var _prev_ball_y: float = 1.0
var _prev_ball_vy: float = 0.0
var _bounce_sfx_cooldown: float = 0.0


func _ready() -> void:
	_build_athletic_rig()
	# Load default model for standalone scene runs; main.gd can swap via set_character_model().
	if ResourceLoader.exists(DEFAULT_MODEL_PATH):
		var default_entry := CharacterLibrary.ModelEntry.new()
		default_entry.id = DEFAULT_MODEL_PATH
		default_entry.display_name = DEFAULT_MODEL_PATH.get_file().get_basename()
		default_entry.path = DEFAULT_MODEL_PATH
		if set_character_model(default_entry):
			apply_animation_config(GameSettings.get_defaults())


func set_character_model(entry: CharacterLibrary.ModelEntry) -> bool:
	if _model != null:
		remove_child(_model)
		_model.queue_free()
		_model = null
	_model_skel = null
	_model_anim = null
	_custom_lib = null
	_ball_anchor = null
	_native_ball_bone_idx = -1
	_active_model_path = ""
	_model_markers_by_clip.clear()
	_model_clip_fps.clear()
	_native_anim_names.clear()
	_slot_resolved.clear()
	_slot_resolved_mirror.clear()
	_slot_has_hip_jump.clear()
	_slot_meta.clear()
	_slot_meta_mirror.clear()
	_slot_source_fps.clear()
	_slot_fps_scale.clear()
	_shot_profiles.clear()
	_finish_profiles.clear()
	_active_slot_key = ""
	_active_slot_mirrored = false
	_active_shot_slot_key = "jumpshot"
	_prev_anim_name = ""
	_prev_anim_pos = -1.0
	_prev_ball_y = 1.0
	_prev_ball_vy = 0.0
	_bounce_sfx_cooldown = 0.0
	_model_prev_state = -1
	_preview_timer = 0.0

	if entry == null or entry.is_procedural:
		active_model_id = CharacterLibrary.PROCEDURAL_MODEL_ID
		if pelvis != null:
			pelvis.visible = true
		return true

	var inst: Node3D = CharacterLibrary.instantiate_model(entry)
	if inst == null:
		push_warning("Rig: Could not load model '%s', falling back to procedural rig." % entry.id)
		active_model_id = CharacterLibrary.PROCEDURAL_MODEL_ID
		if pelvis != null:
			pelvis.visible = true
		return false

	var skel := _find_node_of_type(inst, "Skeleton3D") as Skeleton3D
	if skel == null:
		push_warning("Rig: '%s' lacks Skeleton3D, falling back to procedural rig." % entry.id)
		inst.queue_free()
		active_model_id = CharacterLibrary.PROCEDURAL_MODEL_ID
		if pelvis != null:
			pelvis.visible = true
		return false

	# glTF characters face +Z; the game faces -Z.
	inst.rotation.y = PI
	add_child(inst)
	_model = inst
	_model_skel = skel
	_ball_anchor = Node3D.new()
	_ball_anchor.name = CharacterLibrary.BALL_ANCHOR_NAME
	_model_skel.add_child(_ball_anchor)
	_native_ball_bone_idx = CharacterLibrary.find_ball_bone(_model_skel)
	_active_model_path = entry.path
	_model_markers_by_clip = CharacterLibrary.peek_glb_markers(entry.path)
	_model_clip_fps = CharacterLibrary.peek_glb_clip_fps(entry.path)
	_model_anim = _find_node_of_type(inst, "AnimationPlayer") as AnimationPlayer
	if _model_anim == null:
		_model_anim = AnimationPlayer.new()
		_model_anim.name = "AnimationPlayer"
		inst.add_child(_model_anim)
		_model_anim.root_node = NodePath("..")

	_native_anim_names.clear()
	for anim_name_v: Variant in _model_anim.get_animation_list():
		var anim_name: String = str(anim_name_v)
		if anim_name == "RESET" or anim_name.begins_with("custom/"):
			continue
		_native_anim_names.append(anim_name)

	if _model_anim.has_animation_library(CUSTOM_ANIM_LIB_NAME):
		_model_anim.remove_animation_library(CUSTOM_ANIM_LIB_NAME)
	_custom_lib = AnimationLibrary.new()
	_model_anim.add_animation_library(CUSTOM_ANIM_LIB_NAME, _custom_lib)

	if pelvis != null:
		pelvis.visible = false
	active_model_id = entry.id
	print("Rig: loaded model '%s' (%d bones, %d embedded clips: %s, ball_bone=%d)" % [
		entry.display_name,
		_model_skel.get_bone_count(),
		_native_anim_names.size(),
		str(_native_anim_names),
		_native_ball_bone_idx,
	])
	return true


func get_native_animation_names() -> Array[String]:
	return _native_anim_names.duplicate()


func get_model_summary() -> String:
	if _model == null or _model_skel == null:
		return "Procedural 18-joint rig"
	return "%d bones • %d embedded clips" % [_model_skel.get_bone_count(), _native_anim_names.size()]


func is_using_imported_model() -> bool:
	return _model != null


func apply_animation_config(config: Dictionary) -> void:
	_shot_anim_speed = clampf(float(config.get("shot_anim_speed", 1.0)), 0.5, 2.0)
	_dribble_anim_speed = clampf(float(config.get("dribble_anim_speed", 1.0)), 0.5, 2.0)
	var raw_fps: float = float(config.get("anim_target_fps", 60.0))
	_target_anim_fps = raw_fps if (raw_fps == 0.0 or raw_fps >= 12.0) else 60.0
	if _model == null or _model_anim == null or _model_skel == null:
		return

	_slot_resolved.clear()
	_slot_resolved_mirror.clear()
	_slot_has_hip_jump.clear()
	_slot_meta.clear()
	_slot_meta_mirror.clear()
	_slot_source_fps.clear()
	_slot_fps_scale.clear()
	_shot_profiles.clear()
	_finish_profiles.clear()
	_active_slot_key = ""
	_active_slot_mirrored = false
	_active_shot_slot_key = "jumpshot"
	_prev_anim_name = ""
	_prev_anim_pos = -1.0
	_prev_ball_y = 1.0
	_prev_ball_vy = 0.0
	_bounce_sfx_cooldown = 0.0
	_model_prev_state = -1
	_preview_timer = 0.0
	_model_anim.speed_scale = 1.0

	if _model_anim.has_animation_library(CUSTOM_ANIM_LIB_NAME):
		_model_anim.remove_animation_library(CUSTOM_ANIM_LIB_NAME)
	_custom_lib = AnimationLibrary.new()
	_model_anim.add_animation_library(CUSTOM_ANIM_LIB_NAME, _custom_lib)

	var anim_root: Node = _model_anim.get_node_or_null(_model_anim.root_node)
	if anim_root == null:
		anim_root = _model

	# 1. Idle (With Ball)
	var idle_ball_id: String = str(config.get("anim_idle_ball", ""))
	if not _resolve_slot("idle_ball", idle_ball_id, true, anim_root):
		if _native_anim_names.has("Idle_Ready"):
			_resolve_slot("idle_ball", "model:Idle_Ready", true, anim_root)
		elif not _native_anim_names.is_empty():
			_resolve_slot("idle_ball", "model:%s" % _native_anim_names[0], true, anim_root)

	# 2. Idle (Off-Ball)
	var idle_off_id: String = str(config.get("anim_idle_offball", ""))
	if not _resolve_slot("idle_offball", idle_off_id, true, anim_root):
		if _native_anim_names.has("Idle_Offball"):
			_resolve_slot("idle_offball", "model:Idle_Offball", true, anim_root)
		else:
			var fallback_idle: String = str(_slot_resolved.get("idle_ball", ""))
			if not fallback_idle.is_empty():
				_slot_resolved["idle_offball"] = fallback_idle
				_slot_has_hip_jump["idle_offball"] = bool(_slot_has_hip_jump.get("idle_ball", false))
				_slot_meta["idle_offball"] = (_slot_meta.get("idle_ball", {}) as Dictionary).duplicate(true)
				_slot_source_fps["idle_offball"] = float(_slot_source_fps.get("idle_ball", 0.0))
				_slot_fps_scale["idle_offball"] = float(_slot_fps_scale.get("idle_ball", 1.0))

	# 3. Jump Shot Form
	var shot_id: String = str(config.get("anim_jumpshot", ""))
	if not _resolve_slot("jumpshot", shot_id, false, anim_root):
		var resolved_fallback: bool = false
		for candidate: String in ["Jumper_Longbomb", "Jumper_Sample"]:
			if _native_anim_names.has(candidate):
				resolved_fallback = _resolve_slot("jumpshot", "model:%s" % candidate, false, anim_root)
				if resolved_fallback:
					break
		if not resolved_fallback:
			for native_name: String in _native_anim_names:
				if native_name.to_lower().find("jump") >= 0:
					resolved_fallback = _resolve_slot("jumpshot", "model:%s" % native_name, false, anim_root)
					if resolved_fallback:
						break
		if not resolved_fallback:
			_resolve_slot("jumpshot", FALLBACK_JUMPSHOT_EXT, false, anim_root)

	# 4. Move / Dribble (Optional)
	var move_id: String = str(config.get("anim_move", ""))
	if not move_id.is_empty():
		_resolve_slot("move", move_id, true, anim_root)

	# 5. Layup & Dunk Finish Slots (Optional, Auto-Mirrored)
	var legacy_finish_id: String = str(config.get("anim_finish", ""))
	for fkey: String in FINISH_SLOT_KEYS:
		var setting_key: String = "anim_%s" % fkey
		var fid: String = str(config.get(setting_key, ""))
		if fid.is_empty() and fkey == "layup_running" and not legacy_finish_id.is_empty():
			fid = legacy_finish_id
		if not fid.is_empty():
			_resolve_slot(fkey, fid, false, anim_root)

	# Switch immediately to the active idle animation so changes are visible right away.
	var initial_key: String = "idle_ball" if _last_anim_has_ball else "idle_offball"
	var initial_idle: String = str(_slot_resolved.get(initial_key, ""))
	if initial_idle.is_empty():
		initial_key = "idle_ball"
		initial_idle = str(_slot_resolved.get("idle_ball", ""))
	_model.position.y = 0.0
	if not initial_idle.is_empty():
		_active_slot_key = initial_key
		_play_model(initial_idle, 0.12, 1.0, true)


func preview_slot(slot_key: String) -> void:
	if _model == null or _model_anim == null:
		return
	var effective_slot: String = slot_key
	var resolved: String = str(_slot_resolved.get(slot_key, ""))
	if resolved.is_empty():
		if slot_key == "finish" or FINISH_SLOT_KEYS.has(slot_key):
			effective_slot = _resolve_finish_slot_key("layup_running" if slot_key == "finish" else slot_key)
			resolved = str(_slot_resolved.get(effective_slot, ""))
		elif slot_key == "move":
			effective_slot = "idle_ball"
			resolved = str(_slot_resolved.get("idle_ball", ""))
	if resolved.is_empty() or not _model_anim.has_animation(resolved):
		return

	var anim_obj: Animation = _model_anim.get_animation(resolved)
	var base_fps_scale: float = float(_slot_fps_scale.get(effective_slot, 1.0))
	var user_mult: float = _shot_anim_speed if effective_slot == "jumpshot" else (_dribble_anim_speed if (effective_slot == "move" or effective_slot == "idle_ball") else 1.0)
	var speed: float = base_fps_scale * user_mult
	_model.position.y = 0.0
	_active_slot_key = effective_slot
	_active_slot_mirrored = false
	_prev_anim_name = ""
	_prev_anim_pos = -1.0
	_model_anim.speed_scale = speed
	if _model_anim.current_animation == resolved:
		_model_anim.seek(0.0, true)
		_model_anim.play(resolved, 0.0, 1.0)
	else:
		_model_anim.play(resolved, 0.06, 1.0)
	var anim_len: float = anim_obj.length if anim_obj != null else 0.75
	_preview_timer = clampf(anim_len / maxf(speed, 0.25) + 0.12, 0.45, 2.5)


func _lookup_model_clip_fps(clip_name: String) -> float:
	if _model_clip_fps.is_empty() or clip_name.is_empty():
		return 0.0
	if _model_clip_fps.has(clip_name):
		return maxf(float(_model_clip_fps[clip_name]), 0.0)
	var low: String = clip_name.to_lower()
	for k_v: Variant in _model_clip_fps.keys():
		if str(k_v).to_lower() == low:
			return maxf(float(_model_clip_fps[k_v]), 0.0)
	return 0.0


func _compute_fps_scale(source_fps: float) -> float:
	if _target_anim_fps <= 0.0 or source_fps <= 0.0:
		return 1.0
	return clampf(_target_anim_fps / source_fps, 0.25, 4.0)


func _record_slot_fps(slot_key: String, source_fps: float) -> void:
	_slot_source_fps[slot_key] = source_fps
	_slot_fps_scale[slot_key] = _compute_fps_scale(source_fps)


func _resolve_slot(slot_key: String, anim_id: String, is_looping: bool, anim_root: Node) -> bool:
	if anim_id.is_empty() or _model_anim == null or _model_skel == null:
		return false

	if anim_id.begins_with("model:"):
		var native_name: String = anim_id.substr(6)
		if _model_anim.has_animation(native_name):
			var anim_obj: Animation = _model_anim.get_animation(native_name)
			if anim_obj != null:
				anim_obj.loop_mode = Animation.LOOP_LINEAR if is_looping else Animation.LOOP_NONE
				if CharacterLibrary.native_animation_has_ball_bone_motion(anim_obj, _model_skel):
					anim_obj.set_meta("mbbl4k_has_ball_track", true)
					anim_obj.set_meta("mbbl4k_ball_source", "native_bone")
				else:
					anim_obj.set_meta("mbbl4k_has_ball_track", false)
					anim_obj.set_meta("mbbl4k_ball_source", "")
				var native_markers: Dictionary = _lookup_model_markers(native_name)
				if not native_markers.is_empty():
					anim_obj.set_meta("mbbl4k_markers", native_markers)
				var src_fps: float = _lookup_model_clip_fps(native_name)
				_record_slot_fps(slot_key, src_fps)
				_slot_resolved[slot_key] = native_name
				_slot_has_hip_jump[slot_key] = CharacterLibrary.animation_has_vertical_hip_motion(anim_obj, _model_skel)
				_slot_meta[slot_key] = CharacterLibrary.analyze_dribble_clip(anim_obj, _model_skel, native_name)
				if FINISH_SLOT_KEYS.has(slot_key):
					_store_finish_profile(slot_key, anim_obj, native_name, _active_model_path, src_fps)
				_build_mirrored_slot(slot_key, anim_obj, anim_root)
				if slot_key == "jumpshot" or slot_key.begins_with("jumpshot_"):
					_store_jumpshot_profile(slot_key, anim_id, anim_obj, native_name, _active_model_path, anim_root, src_fps)
				return true
		return false

	if anim_id.begins_with("ext:"):
		var file_path: String = anim_id.substr(4)
		var retargeted: Animation = CharacterLibrary.load_and_retarget_animation(file_path, _model_skel, anim_root, is_looping)
		if retargeted != null and _custom_lib != null:
			var err: Error = _custom_lib.add_animation(StringName(slot_key), retargeted)
			if err == OK:
				var lib_name: String = "%s/%s" % [String(CUSTOM_ANIM_LIB_NAME), slot_key]
				var base_clip: String = file_path.get_file().get_basename()
				var src_fps_ext: float = float(retargeted.get_meta("mbbl4k_source_fps", 0.0))
				_record_slot_fps(slot_key, src_fps_ext)
				_slot_resolved[slot_key] = lib_name
				_slot_has_hip_jump[slot_key] = CharacterLibrary.animation_has_vertical_hip_motion(retargeted, _model_skel)
				_slot_meta[slot_key] = CharacterLibrary.analyze_dribble_clip(retargeted, _model_skel, base_clip)
				if FINISH_SLOT_KEYS.has(slot_key):
					_store_finish_profile(slot_key, retargeted, base_clip, file_path, src_fps_ext)
				_build_mirrored_slot(slot_key, retargeted, anim_root)
				if slot_key == "jumpshot" or slot_key.begins_with("jumpshot_"):
					_store_jumpshot_profile(slot_key, anim_id, retargeted, base_clip, file_path, anim_root, src_fps_ext)
				return true
		return false

	if anim_id.begins_with("extglb:"):
		var payload: String = anim_id.substr(7)
		var sep_idx: int = payload.rfind("::")
		if sep_idx < 0:
			return false
		var glb_path: String = payload.substr(0, sep_idx)
		var clip_name: String = payload.substr(sep_idx + 2)
		var retargeted_glb: Animation = CharacterLibrary.load_and_retarget_glb_clip(glb_path, clip_name, _model_skel, anim_root, is_looping)
		if retargeted_glb != null and _custom_lib != null:
			var err_glb: Error = _custom_lib.add_animation(StringName(slot_key), retargeted_glb)
			if err_glb == OK:
				var lib_name_glb: String = "%s/%s" % [String(CUSTOM_ANIM_LIB_NAME), slot_key]
				var src_fps_glb: float = float(retargeted_glb.get_meta("mbbl4k_source_fps", 0.0))
				_record_slot_fps(slot_key, src_fps_glb)
				_slot_resolved[slot_key] = lib_name_glb
				_slot_has_hip_jump[slot_key] = CharacterLibrary.animation_has_vertical_hip_motion(retargeted_glb, _model_skel)
				_slot_meta[slot_key] = CharacterLibrary.analyze_dribble_clip(retargeted_glb, _model_skel, clip_name)
				if FINISH_SLOT_KEYS.has(slot_key):
					_store_finish_profile(slot_key, retargeted_glb, clip_name, glb_path, src_fps_glb)
				_build_mirrored_slot(slot_key, retargeted_glb, anim_root)
				if slot_key == "jumpshot" or slot_key.begins_with("jumpshot_"):
					_store_jumpshot_profile(slot_key, anim_id, retargeted_glb, clip_name, glb_path, anim_root, src_fps_glb)
				return true
		return false

	return false


func _store_finish_profile(
	slot_key: String,
	anim_obj: Animation,
	clip_name: String,
	source_path: String,
	source_fps: float
) -> void:
	var is_dunk: bool = slot_key.begins_with("dunk_")
	var fprof: Dictionary = CharacterLibrary.analyze_finish_clip(anim_obj, _model_skel, clip_name, source_path, source_fps, is_dunk)
	var override_fps: float = float(fprof.get("source_fps", 0.0))
	if override_fps > 0.0:
		_record_slot_fps(slot_key, override_fps)
	_finish_profiles[slot_key] = fprof
	if _slot_meta.has(slot_key) and _slot_meta[slot_key] is Dictionary:
		(_slot_meta[slot_key] as Dictionary)["hand"] = float(fprof.get("authored_hand", 1.0))


func _resolve_finish_slot_key(requested_slot: String) -> String:
	if _slot_resolved.has(requested_slot) and not str(_slot_resolved[requested_slot]).is_empty():
		return requested_slot
	if requested_slot == "dunk_standing" and _slot_resolved.has("dunk_running") and not str(_slot_resolved["dunk_running"]).is_empty():
		return "dunk_running"
	if requested_slot != "layup_running" and _slot_resolved.has("layup_running") and not str(_slot_resolved["layup_running"]).is_empty():
		return "layup_running"
	return "jumpshot"


func has_finish_profile(requested_slot: String = "layup_running") -> bool:
	if _model == null:
		return false
	var rk: String = _resolve_finish_slot_key(requested_slot)
	return _finish_profiles.has(rk) and bool((_finish_profiles[rk] as Dictionary).get("valid", false))


func get_finish_profile(requested_slot: String = "layup_running") -> Dictionary:
	var rk: String = _resolve_finish_slot_key(requested_slot)
	if not _finish_profiles.has(rk):
		return {"valid": false, "resolved_slot": rk}
	var src: Dictionary = _finish_profiles[rk] as Dictionary
	var out: Dictionary = src.duplicate(true)
	var base_fps_scale: float = float(_slot_fps_scale.get(rk, 1.0))
	var spd: float = maxf(base_fps_scale, 0.25)
	out["resolved_slot"] = rk
	out["fps_scale"] = base_fps_scale
	out["raw_release_time"] = float(src.get("release_time", 0.45))
	out["gather_time"] = float(src.get("gather_time", 0.20)) / spd
	out["release_time"] = float(src.get("release_time", 0.45)) / spd
	out["land_time"] = float(src.get("land_time", 0.65)) / spd
	out["length"] = float(src.get("length", 0.80)) / spd
	return out


func get_finish_ball_world_pos(requested_slot: String, gather_progress: float, finish_hand: int) -> Vector3:
	if _model == null:
		var two_p: Vector3 = get_two_hand_ball_world_pos()
		var hand_p: Vector3 = get_left_hand_world_pos() if finish_hand < 0 else (get_right_hand_world_pos() if finish_hand > 0 else two_p)
		return two_p.lerp(hand_p + Vector3(0.0, 0.05, 0.0), ease(clampf(gather_progress, 0.0, 1.0), 0.7))

	var two_hand: Vector3 = get_two_hand_ball_world_pos()
	var g_prog: float = clampf(gather_progress, 0.0, 1.0)
	var single_pos: Vector3
	if finish_hand < 0:
		single_pos = _hand_world("Left") + global_transform.basis * Vector3(0.0, 0.06, -0.02)
	elif finish_hand > 0:
		single_pos = _hand_world("Right") + global_transform.basis * Vector3(0.0, 0.06, -0.02)
	else:
		var rk: String = _resolve_finish_slot_key(requested_slot)
		var fprof: Dictionary = _finish_profiles.get(rk, {}) as Dictionary
		var l_hand: Vector3 = _hand_world("Left")
		var r_hand: Vector3 = _hand_world("Right")
		if l_hand.distance_to(r_hand) < 0.34:
			single_pos = two_hand + Vector3(0.0, 0.05, 0.0)
		else:
			var auth_hand_pos: Vector3 = l_hand if float(fprof.get("authored_hand", 1.0)) < 0.0 else r_hand
			single_pos = auth_hand_pos + global_transform.basis * Vector3(0.0, 0.06, -0.02)
	if g_prog < 0.42:
		var w: float = g_prog / 0.42
		var sw: float = w * w * (3.0 - 2.0 * w)
		return two_hand.lerp(single_pos, sw)
	return single_pos


func _get_active_slot_meta() -> Dictionary:
	if _active_slot_mirrored and _slot_meta_mirror.has(_active_slot_key):
		return _slot_meta_mirror[_active_slot_key] as Dictionary
	return _slot_meta.get(_active_slot_key, {}) as Dictionary


func _build_mirrored_slot(slot_key: String, src_anim: Animation, anim_root: Node) -> void:
	var can_mirror: bool = (slot_key == "idle_ball" or slot_key == "move" or slot_key == "jumpshot" or FINISH_SLOT_KEYS.has(slot_key))
	if not can_mirror:
		return
	if _custom_lib == null or _model_skel == null or src_anim == null:
		return
	var mirrored: Animation = CharacterLibrary.create_mirrored_animation(src_anim, _model_skel, anim_root)
	if mirrored == null:
		return
	var mirror_key: String = "%s_mirror" % slot_key
	var err: Error = _custom_lib.add_animation(StringName(mirror_key), mirrored)
	if err != OK:
		return
	_slot_resolved_mirror[slot_key] = "%s/%s" % [String(CUSTOM_ANIM_LIB_NAME), mirror_key]
	var base_meta: Dictionary = _slot_meta.get(slot_key, {}) as Dictionary
	var mirror_meta: Dictionary = base_meta.duplicate(true)
	mirror_meta["hand"] = -float(base_meta.get("hand", 1.0))
	_slot_meta_mirror[slot_key] = mirror_meta


func _store_jumpshot_profile(
	slot_key: String,
	anim_id: String,
	anim_obj: Animation,
	clip_name: String,
	source_path: String,
	anim_root: Node,
	source_fps: float = 0.0
) -> void:
	var prof: Dictionary = CharacterLibrary.analyze_jumpshot_clip(anim_obj, _model_skel, clip_name, source_path, source_fps)
	var override_fps: float = float(prof.get("source_fps", 0.0))
	if override_fps > 0.0:
		_record_slot_fps(slot_key, override_fps)
	_shot_profiles[slot_key] = prof
	if slot_key == "jumpshot":
		# Store fallback finish profile derived from the jumpshot clip so Auto finishes stay synced.
		var anim_len: float = float(prof.get("length", 0.85))
		var rel_t: float = float(prof.get("release_time", anim_len * 0.58))
		var gath_t: float = float(prof.get("gather_time", rel_t * 0.45))
		_finish_profiles["jumpshot"] = {
			"valid": bool(prof.get("valid", false)),
			"clip_name": clip_name,
			"timing_source": str(prof.get("timing_source", "auto")),
			"authored_hand": float(prof.get("shooting_hand", 1.0)),
			"gather_time": gath_t,
			"release_time": rel_t,
			"land_time": clampf(maxf(rel_t + 0.14, anim_len * 0.84), rel_t + 0.05, anim_len),
			"length": anim_len,
			"source_fps": override_fps,
			"has_ball_track": bool(prof.get("has_ball_track", false)),
		}
		print("Rig: jumpshot '%s' release=%.3fs (%s) hand=%s src_fps=%.1f scale=%.2fx ball_track=%s" % [
			clip_name,
			float(prof.get("release_time", 0.5)),
			str(prof.get("timing_source", "auto")),
			"L" if float(prof.get("shooting_hand", 1.0)) < 0.0 else "R",
			override_fps,
			float(_slot_fps_scale.get(slot_key, 1.0)),
			str(prof.get("has_ball_track", false)),
		])
		var fade_clip: String = str(prof.get("fadeaway_clip", ""))
		if not fade_clip.is_empty():
			var fade_id: String = CharacterLibrary._resolve_variant_anim_id(anim_id, fade_clip)
			if not fade_id.is_empty():
				_resolve_slot("jumpshot_fade", fade_id, false, anim_root)
		var step_clip: String = str(prof.get("stepback_clip", ""))
		if not step_clip.is_empty():
			var step_id: String = CharacterLibrary._resolve_variant_anim_id(anim_id, step_clip)
			if not step_id.is_empty():
				_resolve_slot("jumpshot_stepback", step_id, false, anim_root)


func _lookup_model_markers(clip_name: String) -> Dictionary:
	if _model_markers_by_clip.is_empty() or clip_name.is_empty():
		return {}
	if _model_markers_by_clip.has(clip_name) and _model_markers_by_clip[clip_name] is Dictionary:
		return (_model_markers_by_clip[clip_name] as Dictionary).duplicate(true)
	var low: String = clip_name.to_lower()
	for k_v: Variant in _model_markers_by_clip.keys():
		if str(k_v).to_lower() == low and _model_markers_by_clip[k_v] is Dictionary:
			return (_model_markers_by_clip[k_v] as Dictionary).duplicate(true)
	return {}


func _find_node_of_type(root: Node, type_name: String) -> Node:
	if root.is_class(type_name):
		return root
	for c: Node in root.get_children():
		var r: Node = _find_node_of_type(c, type_name)
		if r != null:
			return r
	return null


func _play_model(anim_name: String, blend: float = 0.12, speed: float = 1.0, force_restart: bool = false) -> void:
	if _model_anim == null or anim_name.is_empty() or not _model_anim.has_animation(anim_name):
		return
	if not force_restart and _model_anim.current_animation == anim_name and _model_anim.is_playing():
		return
	_model_anim.play(anim_name, blend, speed)


func _update_model(delta: float, anim: Dictionary) -> void:
	if _model_anim == null or _model == null:
		return
	_last_anim_has_ball = bool(anim.get("has_ball", true))
	if _preview_timer > 0.0:
		_preview_timer = maxf(_preview_timer - delta, 0.0)
		_tick_active_anim_sync(delta)
		return

	var state: int = int(anim.get("state", 0))
	var jump_y: float = float(anim.get("jump_y", 0.0))
	var in_shot: bool = state == HoopsPlayer.PlayerState.JUMP_SHOT_GATHER \
		or state == HoopsPlayer.PlayerState.JUMP_SHOT_FOLLOWTHROUGH
	var in_finish: bool = state == HoopsPlayer.PlayerState.LAYUP_DRIVE \
		or state == HoopsPlayer.PlayerState.DUNK_DRIVE

	if in_shot:
		var shot_kind: int = int(anim.get("shot_kind", 0))
		var shot_slot: String = _pick_shot_slot_key(shot_kind)
		var shot_anim: String = str(_slot_resolved.get(shot_slot, ""))
		_active_slot_key = shot_slot
		_active_slot_mirrored = false
		_active_shot_slot_key = shot_slot
		if _model_prev_state != HoopsPlayer.PlayerState.JUMP_SHOT_GATHER \
				and _model_prev_state != HoopsPlayer.PlayerState.JUMP_SHOT_FOLLOWTHROUGH:
			if not shot_anim.is_empty() and _model_anim.has_animation(shot_anim):
				if _model_anim.current_animation == shot_anim:
					_model_anim.seek(0.0, true)
					_model_anim.play(shot_anim, 0.0, 1.0)
				else:
					# Let Godot blend smoothly out of idle/dribble into frame 0 of the shot.
					_model_anim.play(shot_anim, 0.09, 1.0)
		var speed_mult: float = float(anim.get("shot_speed_mult", 1.0))
		var shot_fps_scale: float = float(_slot_fps_scale.get(shot_slot, 1.0))
		_model_anim.speed_scale = shot_fps_scale * _shot_anim_speed * clampf(speed_mult, 0.05, 2.5)
		if bool(anim.get("shot_clamp_at_release", false)):
			var rel_t: float = float((_shot_profiles.get(shot_slot, {}) as Dictionary).get("release_time", 0.5))
			if _model_anim.current_animation == shot_anim and _model_anim.current_animation_position > rel_t + 0.03:
				_model_anim.seek(rel_t + 0.03, true)
		_model.position.y = 0.0 if bool(_slot_has_hip_jump.get(shot_slot, false)) else jump_y
	elif in_finish:
		var req_finish_slot: String = str(anim.get("finish_slot", "layup_running"))
		var finish_slot_key: String = _resolve_finish_slot_key(req_finish_slot)
		var finish_hand: int = int(anim.get("finish_hand", 0))
		var authored_finish_hand: float = float((_slot_meta.get(finish_slot_key, {}) as Dictionary).get("hand", 1.0))
		var want_mirror_finish: bool = (finish_hand != 0) and (float(finish_hand) * authored_finish_hand < 0.0) and _slot_resolved_mirror.has(finish_slot_key)
		var finish_anim: String = str(_slot_resolved_mirror[finish_slot_key]) if want_mirror_finish else str(_slot_resolved.get(finish_slot_key, ""))
		var finish_fps_scale: float = float(_slot_fps_scale.get(finish_slot_key, 1.0))
		_model_anim.speed_scale = finish_fps_scale
		_active_slot_key = finish_slot_key
		_active_slot_mirrored = want_mirror_finish
		if _model_prev_state != HoopsPlayer.PlayerState.LAYUP_DRIVE \
				and _model_prev_state != HoopsPlayer.PlayerState.DUNK_DRIVE:
			if not finish_anim.is_empty():
				if _model_anim.current_animation == finish_anim:
					_model_anim.seek(0.0, true)
					_model_anim.play(finish_anim, 0.0, 1.0)
				else:
					_model_anim.play(finish_anim, 0.08, 1.0)
		_model.position.y = 0.0 if bool(_slot_has_hip_jump.get(finish_slot_key, false)) else jump_y
	else:
		_model.position.y = 0.0
		var horiz_speed: float = float(anim.get("horiz_speed", 0.0))
		var move_anim: String = str(_slot_resolved.get("move", ""))
		var active_key: String = ""
		var base_anim: String = ""
		if horiz_speed > 0.35 and not move_anim.is_empty():
			active_key = "move"
			base_anim = move_anim
		else:
			var want_key: String = "idle_ball" if _last_anim_has_ball else "idle_offball"
			var want_anim: String = str(_slot_resolved.get(want_key, ""))
			if want_anim.is_empty():
				want_key = "idle_ball"
				want_anim = str(_slot_resolved.get("idle_ball", ""))
			active_key = want_key
			base_anim = want_anim
		var dribble_hand: float = float(anim.get("dribble_hand", 1.0))
		var authored_hand: float = float((_slot_meta.get(active_key, {}) as Dictionary).get("hand", 1.0))
		var want_mirror_dribble: bool = _last_anim_has_ball and active_key != "idle_offball" and (dribble_hand * authored_hand < 0.0) and _slot_resolved_mirror.has(active_key)
		var play_anim: String = str(_slot_resolved_mirror[active_key]) if want_mirror_dribble else base_anim
		_active_slot_key = active_key
		_active_slot_mirrored = want_mirror_dribble
		_play_model(play_anim, 0.12, 1.0)
		var base_fps_scale: float = float(_slot_fps_scale.get(active_key, 1.0))
		var is_dribble_or_move: bool = active_key == "move" \
			or bool((_slot_meta.get(active_key, {}) as Dictionary).get("is_dribble", false)) \
			or (active_key == "idle_ball" and _last_anim_has_ball)
		_model_anim.speed_scale = base_fps_scale * (_dribble_anim_speed if is_dribble_or_move else 1.0)
	_model_prev_state = state
	_tick_active_anim_sync(delta)


func _pick_shot_slot_key(shot_kind: int) -> String:
	if shot_kind == ShotSolver.ShotKind.FADEAWAY and _slot_resolved.has("jumpshot_fade"):
		return "jumpshot_fade"
	if shot_kind == ShotSolver.ShotKind.STEPBACK and _slot_resolved.has("jumpshot_stepback"):
		return "jumpshot_stepback"
	return "jumpshot"


func has_shot_profile() -> bool:
	return _model != null \
		and _shot_profiles.has("jumpshot") \
		and bool((_shot_profiles["jumpshot"] as Dictionary).get("valid", false))


func get_shot_profile_for_kind(shot_kind: int = 0) -> Dictionary:
	var slot_key: String = _pick_shot_slot_key(shot_kind)
	if not _shot_profiles.has(slot_key):
		slot_key = "jumpshot"
	if not _shot_profiles.has(slot_key):
		return {"valid": false}
	var src: Dictionary = _shot_profiles[slot_key] as Dictionary
	var out: Dictionary = src.duplicate(true)
	var base_fps_scale: float = float(_slot_fps_scale.get(slot_key, 1.0))
	var spd: float = maxf(base_fps_scale * _shot_anim_speed, 0.25)
	out["fps_scale"] = base_fps_scale
	out["raw_release_time"] = float(src.get("release_time", 0.5))
	out["gather_time"] = float(src.get("gather_time", 0.16)) / spd
	out["set_point_time"] = float(src.get("set_point_time", 0.38)) / spd
	out["release_time"] = float(src.get("release_time", 0.50)) / spd
	out["follow_through_time"] = float(src.get("follow_through_time", 0.72)) / spd
	out["length"] = float(src.get("length", 0.85)) / spd
	return out


func get_active_anim_position() -> float:
	if _model_anim == null or not _model_anim.is_playing():
		return 0.0
	return _model_anim.current_animation_position


func get_shot_timing_summary() -> String:
	if not has_shot_profile():
		return "Procedural timing pack active"
	var prof: Dictionary = get_shot_profile_for_kind(0)
	var hand_lbl: String = "Left" if float(prof.get("shooting_hand", 1.0)) < 0.0 else "Right"
	var src_fps: float = float(prof.get("source_fps", 0.0))
	var fps_tag: String = ""
	if src_fps > 0.0:
		if _target_anim_fps > 0.0 and absf(src_fps - _target_anim_fps) > 0.5:
			fps_tag = " • %d→%d FPS" % [int(roundf(src_fps)), int(roundf(_target_anim_fps))]
		else:
			fps_tag = " • %d FPS" % int(roundf(src_fps))
	elif _target_anim_fps > 0.0:
		fps_tag = " • %d FPS" % int(roundf(_target_anim_fps))
	return "Release: %.2fs / %.2fs (%s) • %s%s" % [
		float(prof.get("release_time", 0.5)),
		float(prof.get("length", 1.0)),
		str(prof.get("timing_source", "auto")),
		hand_lbl,
		fps_tag,
	]


func get_shot_ball_world_pos(gather_progress: float, shot_kind: int = 0) -> Vector3:
	if _model == null:
		var two_p: Vector3 = get_two_hand_ball_world_pos()
		var shoot_p: Vector3 = get_shooting_hand_world_pos()
		return two_p.lerp(shoot_p, ease(clampf(gather_progress, 0.0, 1.0), 0.7))

	var slot_key: String = _pick_shot_slot_key(shot_kind)
	var prof: Dictionary = _shot_profiles.get(slot_key, _shot_profiles.get("jumpshot", {})) as Dictionary
	var hand_sign: float = float(prof.get("shooting_hand", 1.0))
	var ball_offset: Vector3 = prof.get("ball_offset", Vector3(0.0, 0.075, -0.02))
	var shoot_side: String = "Right" if hand_sign >= 0.0 else "Left"
	var guide_side: String = "Left" if hand_sign >= 0.0 else "Right"

	var shoot_pos: Vector3 = _hand_world(shoot_side) + global_transform.basis * ball_offset
	var guide_pos: Vector3 = _hand_world(guide_side)
	var hand_dist: float = shoot_pos.distance_to(guide_pos)
	var g_prog: float = clampf(gather_progress, 0.0, 1.0)
	if g_prog < 0.48 and hand_dist < 0.34:
		var phase_w: float = 1.0 - (g_prog / 0.48)
		var close_w: float = 1.0 - clampf((hand_dist - 0.16) / 0.18, 0.0, 1.0)
		return shoot_pos.lerp((shoot_pos + guide_pos) * 0.5, phase_w * close_w * 0.65)
	return shoot_pos


func _tick_active_anim_sync(delta: float) -> void:
	_bounce_sfx_cooldown = maxf(_bounce_sfx_cooldown - delta, 0.0)
	if _model_anim == null or not _model_anim.is_playing():
		return
	var cur_anim_name: String = _model_anim.current_animation
	if cur_anim_name.is_empty() or not _model_anim.has_animation(cur_anim_name):
		return
	var anim_obj: Animation = _model_anim.get_animation(cur_anim_name)
	var anim_len: float = maxf(anim_obj.length if anim_obj != null else 0.05, 0.05)
	var cur_pos: float = _model_anim.current_animation_position
	var meta: Dictionary = _get_active_slot_meta()
	var has_ball_track: bool = bool(meta.get("has_ball_track", false))

	if _prev_anim_name != cur_anim_name or _prev_anim_pos < 0.0:
		_prev_anim_name = cur_anim_name
		_prev_anim_pos = cur_pos
		_prev_ball_vy = 0.0
		_prev_ball_y = get_animated_ball_world_pos().y if has_ball_track else 1.0
		return

	var markers: Dictionary = meta.get("markers", {}) as Dictionary
	var has_explicit_bounce_marker: bool = markers.has("bounce_low") and markers["bounce_low"] is Array and not (markers["bounce_low"] as Array).is_empty()
	var emitted_bounce_from_marker: bool = false

	for mk_v: Variant in markers.keys():
		var marker_name: String = str(mk_v)
		var times_v: Variant = markers[mk_v]
		if not (times_v is Array):
			continue
		for mt_v: Variant in (times_v as Array):
			if (mt_v is float or mt_v is int) and _did_cross_time(_prev_anim_pos, cur_pos, float(mt_v), anim_len):
				anim_marker_reached.emit(marker_name)
				if marker_name == "bounce_low":
					emitted_bounce_from_marker = true
					if _bounce_sfx_cooldown <= 0.0:
						dribble_bounce_hit.emit()
						_bounce_sfx_cooldown = 0.10

	if has_ball_track:
		var cur_y: float = get_animated_ball_world_pos().y
		var vy: float = (cur_y - _prev_ball_y) / maxf(delta, 0.001)
		if not has_explicit_bounce_marker and not emitted_bounce_from_marker and _bounce_sfx_cooldown <= 0.0:
			if _prev_ball_vy < -0.25 and vy >= -0.05 and minf(cur_y, _prev_ball_y) <= Basketball.BALL_RADIUS + 0.085:
				dribble_bounce_hit.emit()
				_bounce_sfx_cooldown = 0.14
		_prev_ball_y = cur_y
		_prev_ball_vy = vy
	elif bool(meta.get("is_dribble", false)) and not has_explicit_bounce_marker:
		var bounce_times: Array = meta.get("bounce_times", []) as Array
		for bt_v: Variant in bounce_times:
			if (bt_v is float or bt_v is int) and _did_cross_time(_prev_anim_pos, cur_pos, float(bt_v), anim_len):
				if _bounce_sfx_cooldown <= 0.0:
					dribble_bounce_hit.emit()
					_bounce_sfx_cooldown = 0.10
				break

	_prev_anim_pos = cur_pos


func _did_cross_time(prev_t: float, cur_t: float, target_t: float, anim_len: float) -> bool:
	if cur_t >= prev_t:
		return target_t > prev_t and target_t <= cur_t
	return (target_t > prev_t and target_t <= anim_len) or (target_t >= 0.0 and target_t <= cur_t)


func has_animated_ball_for_state(state: int) -> bool:
	if _model == null:
		return false
	var meta: Dictionary = _get_active_slot_meta()
	if not bool(meta.get("has_ball_track", false)):
		return false
	if _preview_timer > 0.0:
		return true
	return state == HoopsPlayer.PlayerState.FREE_MOVE \
		or state == HoopsPlayer.PlayerState.JUMP_SHOT_GATHER \
		or state == HoopsPlayer.PlayerState.LAYUP_DRIVE \
		or state == HoopsPlayer.PlayerState.DUNK_DRIVE


func get_animated_ball_world_pos() -> Vector3:
	var meta: Dictionary = _get_active_slot_meta()
	var ball_source: String = str(meta.get("ball_source", ""))
	var pos: Vector3 = global_position + Vector3(0.0, 1.0, -0.3)
	if ball_source == "native_bone" and _model_skel != null and _native_ball_bone_idx >= 0:
		pos = _model_skel.global_transform * _model_skel.get_bone_global_pose(_native_ball_bone_idx).origin
	elif _ball_anchor != null and _ball_anchor.is_inside_tree():
		pos = _ball_anchor.global_position
	pos.y = maxf(pos.y, Basketball.BALL_RADIUS)
	return pos


func get_animated_ball_world_basis() -> Basis:
	var meta: Dictionary = _get_active_slot_meta()
	var ball_source: String = str(meta.get("ball_source", ""))
	var b: Basis = Basis.IDENTITY
	if ball_source == "native_bone" and _model_skel != null and _native_ball_bone_idx >= 0:
		b = (_model_skel.global_transform.basis * _model_skel.get_bone_global_pose(_native_ball_bone_idx).basis)
	elif _ball_anchor != null and _ball_anchor.is_inside_tree():
		b = _ball_anchor.global_transform.basis
	if b.determinant() == 0.0:
		return Basis.IDENTITY
	return b.orthonormalized()


func is_clip_dribble_synced() -> bool:
	if _model == null or _model_anim == null or not _model_anim.is_playing():
		return false
	var meta: Dictionary = _get_active_slot_meta()
	return bool(meta.get("is_dribble", false)) and not bool(meta.get("has_ball_track", false))


func get_clip_synced_dribble_state() -> Dictionary:
	var meta: Dictionary = _get_active_slot_meta()
	var hand: float = float(meta.get("hand", 1.0))
	if _model_anim == null or not _model_anim.is_playing():
		return {"height_norm": 1.0, "hand": hand}
	var cur_anim_name: String = _model_anim.current_animation
	var anim_obj: Animation = _model_anim.get_animation(cur_anim_name) if _model_anim.has_animation(cur_anim_name) else null
	var anim_len: float = maxf(anim_obj.length if anim_obj != null else float(meta.get("length", 0.5)), 0.05)
	var cur_pos: float = fposmod(_model_anim.current_animation_position, anim_len)

	var events: Array[Dictionary] = []
	for pt_v: Variant in (meta.get("peak_times", []) as Array):
		if pt_v is float or pt_v is int:
			events.append({"t": fposmod(float(pt_v), anim_len), "peak": true})
	for bt_v: Variant in (meta.get("bounce_times", []) as Array):
		if bt_v is float or bt_v is int:
			events.append({"t": fposmod(float(bt_v), anim_len), "peak": false})

	if events.is_empty():
		events.append({"t": 0.0, "peak": true})
		events.append({"t": anim_len * 0.5, "peak": false})
	elif events.size() == 1:
		var only_t: float = float(events[0]["t"])
		var only_peak: bool = bool(events[0]["peak"])
		events.append({"t": fposmod(only_t + anim_len * 0.5, anim_len), "peak": not only_peak})

	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["t"]) < float(b["t"]))

	var seg_i: int = events.size() - 1
	for i: int in range(events.size() - 1):
		if cur_pos >= float(events[i]["t"]) and cur_pos < float(events[i + 1]["t"]):
			seg_i = i
			break

	var e0: Dictionary = events[seg_i]
	var e1: Dictionary = events[(seg_i + 1) % events.size()]
	var t0: float = float(e0["t"])
	var t1: float = float(e1["t"])
	var pos_eval: float = cur_pos
	if seg_i == events.size() - 1:
		t1 += anim_len
		if cur_pos < float(events[0]["t"]):
			pos_eval = cur_pos + anim_len

	var u: float = clampf((pos_eval - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
	var p0: bool = bool(e0["peak"])
	var p1: bool = bool(e1["peak"])
	var height_norm: float = 0.5
	if p0 and not p1:
		height_norm = sin((1.0 - u) * PI * 0.5)
	elif not p0 and p1:
		height_norm = sin(u * PI * 0.5)
	elif not p0 and not p1:
		height_norm = sin(u * PI)
	else:
		height_norm = 1.0 - sin(u * PI)

	return {
		"height_norm": clampf(height_norm, 0.0, 1.0),
		"hand": hand,
	}


func _find_bone_flexible(bone_name: String) -> int:
	if _model_skel == null:
		return -1
	var idx: int = _model_skel.find_bone(bone_name)
	if idx >= 0:
		return idx
	var target_low: String = bone_name.to_lower()
	for i: int in range(_model_skel.get_bone_count()):
		var cur_low: String = _model_skel.get_bone_name(i).to_lower()
		if cur_low == target_low or cur_low.ends_with(":" + target_low) or cur_low.ends_with(target_low):
			return i
	return -1


func _bone_world(bone_name: String) -> Vector3:
	var idx: int = _find_bone_flexible(bone_name)
	if idx < 0:
		return global_position + Vector3(0.0, 1.1, -0.25)
	return _model_skel.global_transform * _model_skel.get_bone_global_pose(idx).origin


func _hand_world(side: String) -> Vector3:
	var wrist_idx: int = _find_bone_flexible(side + "Hand")
	if wrist_idx < 0:
		return global_position + Vector3(0.25 if side == "Right" else -0.25, 1.1, -0.3)
	var wrist: Vector3 = _model_skel.global_transform * _model_skel.get_bone_global_pose(wrist_idx).origin
	var knuckle_idx: int = _find_bone_flexible(side + "MiddleProximal")
	if knuckle_idx < 0:
		return wrist
	var knuckle: Vector3 = _model_skel.global_transform * _model_skel.get_bone_global_pose(knuckle_idx).origin
	return wrist.lerp(knuckle, 0.6)


func get_right_hand_world_pos() -> Vector3:
	if _model != null:
		return _hand_world("Right")
	if r_hand_socket != null:
		return r_hand_socket.global_position
	return global_position + Vector3(0.25, 1.1, -0.3)


func get_left_hand_world_pos() -> Vector3:
	if _model != null:
		return _hand_world("Left")
	if l_hand_socket != null:
		return l_hand_socket.global_position
	return global_position + Vector3(-0.25, 1.1, -0.3)


func get_two_hand_ball_world_pos() -> Vector3:
	return (get_right_hand_world_pos() + get_left_hand_world_pos()) * 0.5


func get_shooting_hand_world_pos() -> Vector3:
	if _model != null:
		return _hand_world("Right") + Vector3(0.0, 0.08, 0.0)
	if r_hand_socket != null:
		# Ball sits cleanly on fingertips/palm above the cocked shooting wrist.
		return r_hand_socket.global_position + Vector3(0.0, 0.11, 0.0)
	return global_position + Vector3(0.14, 2.25, -0.22)


func update_pose(delta: float, anim: Dictionary) -> void:
	if _model != null:
		_update_model(delta, anim)
		return
	if pelvis == null:
		return

	_idle_breath += delta * 2.4

	var state: int = int(anim.get("state", 0))
	var has_ball: bool = bool(anim.get("has_ball", true))
	var horiz_speed: float = float(anim.get("horiz_speed", 0.0))
	var sprint_ratio: float = clampf(horiz_speed / 7.25, 0.0, 1.0)
	var local_vel: Vector2 = anim.get("local_vel", Vector2(0.0, horiz_speed))
	var bank_roll: float = float(anim.get("bank_roll", 0.0))
	var plant_t: float = float(anim.get("plant_t", 0.0))
	var plant_side: float = float(anim.get("plant_side", 1.0))
	var launch_t: float = float(anim.get("launch_t", 0.0))
	var landing_squash: float = float(anim.get("landing_squash", 0.0))
	var hoop_local_yaw: float = float(anim.get("hoop_local_yaw", 0.0))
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
	var js: JumpShotData = anim.get("jumpshot", null) as JumpShotData
	var last_shot_green: bool = bool(anim.get("last_shot_green", false))
	var drive_t: float = float(anim.get("drive_t", 0.0))
	var finish_hand: int = int(anim.get("finish_hand", 0))
	var finish_style: int = int(anim.get("finish_style", 0))
	var jump_y: float = float(anim.get("jump_y", 0.0))

	# Advance directional 8-way cycle smoothly when moving on the court (reverses on backpedal!).
	if horiz_speed > 0.22 and state == HoopsPlayer.PlayerState.FREE_MOVE:
		var cycle_speed: float = lerpf(6.8, 14.2, sprint_ratio)
		var dir_sign: float = -1.0 if (local_vel.y < -0.45 and absf(local_vel.y) >= absf(local_vel.x)) else 1.0
		_walk_cycle = fposmod(_walk_cycle + delta * cycle_speed * dir_sign, TAU)
	else:
		_walk_cycle = lerp_angle(_walk_cycle, 0.0, minf(delta * 9.0, 1.0))

	# Target joint transforms (default: athletic basketball ready stance)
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

	# Split Upper/Lower Body Blend Speeds (2K14 masked blending feel!)
	var lower_blend_speed: float = 17.5
	var upper_blend_speed: float = 15.5

	match state:
		HoopsPlayer.PlayerState.FREE_MOVE:
			if horiz_speed > 0.22:
				var abs_lat: float = absf(local_vel.x)
				var abs_fwd: float = absf(local_vel.y)
				var strafe_weight: float = clampf((abs_lat - abs_fwd * 0.65) / maxf(horiz_speed, 0.5), 0.0, 1.0)
				var is_backpedal: bool = local_vel.y < -0.45 and strafe_weight < 0.45

				var s_l: float = sin(_walk_cycle)
				var s_r: float = sin(_walk_cycle + PI)
				var lift_l: float = maxf(cos(_walk_cycle), 0.0)
				var lift_r: float = maxf(cos(_walk_cycle + PI), 0.0)

				if strafe_weight > 0.45:
					# 2K14 Lateral Side-Shuffle / Defensive Slide Footwork!
					var shuffle_amp: float = lerpf(0.16, 0.34, sprint_ratio)
					var open_w: float = absf(s_l) * shuffle_amp
					pelvis_y = PELVIS_STAND_Y - 0.12 - open_w * 0.08 + absf(cos(_walk_cycle)) * 0.025
					pelvis_rot = Vector3(0.0, 0.0, -signf(local_vel.x) * 0.08)
					spine_low_rot = Vector3(-0.20, 0.0, -signf(local_vel.x) * 0.06)
					spine_up_rot = Vector3(-0.14, hoop_local_yaw * 0.15, 0.0)
					head_rot = Vector3(0.24, hoop_local_yaw * 0.75, 0.0)

					l_hip_rot = Vector3(0.42, 0.0, -0.14 - open_w)
					l_knee_rot = Vector3(-0.82 - lift_l * 0.25, 0.0, 0.0)
					l_ankle_rot = Vector3(0.40, 0.0, 0.0)
					r_hip_rot = Vector3(0.42, 0.0, 0.14 + open_w)
					r_knee_rot = Vector3(-0.82 - lift_r * 0.25, 0.0, 0.0)
					r_ankle_rot = Vector3(0.40, 0.0, 0.0)
				else:
					# Forward Athletic Run / Sprint OR Backpedal Stride + Explosive First-Step Launch!
					var stride_amp: float = lerpf(0.32, 0.90, sprint_ratio) * (0.72 if is_backpedal else 1.0)
					var launch_lean: float = sin(launch_t * PI) * 0.22
					pelvis_y = PELVIS_STAND_Y - 0.06 - sprint_ratio * 0.05 - launch_lean * 0.25 + absf(sin(_walk_cycle)) * (0.035 + sprint_ratio * 0.032)
					pelvis_rot = Vector3(0.0, s_l * 0.13 * sprint_ratio, s_l * 0.04 + bank_roll * 0.65)
					var fwd_lean: float = (0.04 if is_backpedal else (-0.14 - sprint_ratio * 0.17 - launch_lean))
					spine_low_rot = Vector3(fwd_lean, -s_l * 0.11, bank_roll * 0.55)
					spine_up_rot = Vector3(fwd_lean * 0.68, -s_l * 0.13 + hoop_local_yaw * 0.18, bank_roll * 0.38)
					head_rot = Vector3(-fwd_lean * 0.95, hoop_local_yaw * 0.72, -bank_roll * 0.35)

					var base_crouch: float = 0.22 + sprint_ratio * 0.13 + launch_lean * 0.6
					l_hip_rot = Vector3(base_crouch + s_l * stride_amp, 0.0, -0.04)
					l_knee_rot = Vector3(-(0.36 + lift_l * (0.66 + sprint_ratio * 0.56) + maxf(-s_l, 0.0) * 0.36), 0.0, 0.0)
					l_ankle_rot = Vector3(clampf(-(l_hip_rot.x + l_knee_rot.x) * 0.65, -0.35, 0.45), 0.0, 0.0)

					r_hip_rot = Vector3(base_crouch + s_r * stride_amp, 0.0, 0.04)
					r_knee_rot = Vector3(-(0.36 + lift_r * (0.66 + sprint_ratio * 0.56) + maxf(-s_r, 0.0) * 0.36), 0.0, 0.0)
					r_ankle_rot = Vector3(clampf(-(r_hip_rot.x + r_knee_rot.x) * 0.65, -0.35, 0.45), 0.0, 0.0)

					# Athletic arm pump while running
					l_sh_rot = Vector3(0.32 + s_r * (0.45 + sprint_ratio * 0.35), 0.0, -0.16)
					l_el_rot = Vector3(0.95 + maxf(s_r, 0.0) * 0.55, 0.0, 0.0)
					r_sh_rot = Vector3(0.32 + s_l * (0.45 + sprint_ratio * 0.35), 0.0, 0.16)
					r_el_rot = Vector3(0.95 + maxf(s_l, 0.0) * 0.55, 0.0, 0.0)

				# Overlay 2K14 Hard Outside-Foot Plant Stop on sharp direction reversals!
				if plant_t > 0.01:
					var p_k: float = sin(plant_t * PI)
					pelvis_y -= 0.11 * p_k
					pelvis_rot.z += -plant_side * 0.14 * p_k
					spine_low_rot.x -= 0.16 * p_k
					spine_low_rot.z += -plant_side * 0.12 * p_k
					if plant_side > 0.0:
						r_hip_rot = r_hip_rot.lerp(Vector3(0.68, 0.0, 0.30), p_k)
						r_knee_rot = r_knee_rot.lerp(Vector3(-1.22, 0.0, 0.0), p_k)
						r_ankle_rot = r_ankle_rot.lerp(Vector3(0.52, 0.0, 0.0), p_k)
					else:
						l_hip_rot = l_hip_rot.lerp(Vector3(0.68, 0.0, -0.30), p_k)
						l_knee_rot = l_knee_rot.lerp(Vector3(-1.22, 0.0, 0.0), p_k)
						l_ankle_rot = l_ankle_rot.lerp(Vector3(0.52, 0.0, 0.0), p_k)
			else:
				# Living idle stance with subtle breathing + rim LookAt
				pelvis_y = PELVIS_STAND_Y - 0.05 + sin(_idle_breath) * 0.008
				head_rot = Vector3(0.08, hoop_local_yaw * 0.75, 0.0)

			# Layer upper-body ball handling poses cleanly over lower-body 8-way locomotion!
			if has_ball:
				if is_posting_up:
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
					if dribble_hand > 0.0:
						l_sh_rot = Vector3(-0.35, 0.0, -0.58)
						l_el_rot = Vector3(1.25, 0.0, 0.0)
					else:
						r_sh_rot = Vector3(-0.35, 0.0, 0.58)
						r_el_rot = Vector3(1.25, 0.0, 0.0)
				elif is_triple_threat:
					pelvis_y = PELVIS_STAND_Y - 0.09 + sin(_idle_breath) * 0.006
					spine_low_rot = Vector3(-0.18, dribble_hand * 0.08, 0.0)
					spine_up_rot = Vector3(-0.14, dribble_hand * 0.10, 0.0)
					head_rot = Vector3(0.24, clampf(hoop_local_yaw * 0.7 - dribble_hand * 0.10, -0.55, 0.55), 0.0)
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
					var sh_x: float = lerpf(0.32, 0.64, bounce_up)
					var el_x: float = lerpf(0.44, 1.40, bounce_up)
					var wr_x: float = lerpf(0.46, -0.36, bounce_up)

					if dribble_hand > 0.0:
						r_sh_rot = Vector3(sh_x, 0.0, 0.24 + push_down * 0.08)
						r_el_rot = Vector3(el_x, 0.0, 0.0)
						r_wr_rot = Vector3(wr_x, 0.0, 0.0)
						if not is_posting_up:
							l_sh_rot = Vector3(0.52 + (0.14 if is_protecting else 0.0), 0.25, -0.36 - (0.18 if is_protecting else 0.0))
							l_el_rot = Vector3(1.24, 0.0, 0.0)
					else:
						l_sh_rot = Vector3(sh_x, 0.0, -0.24 - push_down * 0.08)
						l_el_rot = Vector3(el_x, 0.0, 0.0)
						l_wr_rot = Vector3(wr_x, 0.0, 0.0)
						if not is_posting_up:
							r_sh_rot = Vector3(0.52 + (0.14 if is_protecting else 0.0), -0.25, 0.36 + (0.18 if is_protecting else 0.0))
							r_el_rot = Vector3(1.24, 0.0, 0.0)

		HoopsPlayer.PlayerState.CROSSOVER:
			lower_blend_speed = 23.0
			upper_blend_speed = 24.0
			var dip: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.17 * dip - 0.05
			pelvis_rot = Vector3(0.0, -dribble_hand * 0.14 * dip, -dribble_hand * 0.12 * dip)
			spine_low_rot = Vector3(-0.30, -dribble_hand * 0.24 * dip, -dribble_hand * 0.18 * dip)
			spine_up_rot = Vector3(-0.22, -dribble_hand * 0.28 * dip, -dribble_hand * 0.14 * dip)
			head_rot = Vector3(0.36, clampf(dribble_hand * 0.22 + hoop_local_yaw * 0.4, -0.55, 0.55), 0.0)

			l_hip_rot = Vector3(0.58, 0.0, -0.18)
			l_knee_rot = Vector3(-1.14, 0.0, 0.0)
			l_ankle_rot = Vector3(0.54, 0.0, 0.0)
			r_hip_rot = Vector3(0.58, 0.0, 0.18)
			r_knee_rot = Vector3(-1.14, 0.0, 0.0)
			r_ankle_rot = Vector3(0.54, 0.0, 0.0)

			r_sh_rot = Vector3(0.76, 0.26, 0.20)
			r_el_rot = Vector3(1.16, 0.0, 0.0)
			l_sh_rot = Vector3(0.76, -0.26, -0.20)
			l_el_rot = Vector3(1.16, 0.0, 0.0)

		HoopsPlayer.PlayerState.HESITATION:
			lower_blend_speed = 20.0
			upper_blend_speed = 21.0
			var rise: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.04 + rise * 0.045
			spine_low_rot = Vector3(-0.04, 0.0, -dribble_hand * 0.09 * rise)
			spine_up_rot = Vector3(0.03, 0.0, -dribble_hand * 0.07 * rise)
			head_rot = Vector3(-0.04 * rise, hoop_local_yaw * 0.8, 0.0)
			l_hip_rot = Vector3(0.18, 0.0, -0.08)
			l_knee_rot = Vector3(-0.34, 0.0, 0.0)
			l_ankle_rot = Vector3(0.16, 0.0, 0.0)
			r_hip_rot = Vector3(0.18, 0.0, 0.08)
			r_knee_rot = Vector3(-0.34, 0.0, 0.0)
			r_ankle_rot = Vector3(0.16, 0.0, 0.0)

			if dribble_hand > 0.0:
				r_sh_rot = Vector3(0.90, 0.0, 0.22)
				r_el_rot = Vector3(1.42, 0.0, 0.0)
				r_wr_rot = Vector3(-0.36, 0.0, 0.0)
				l_sh_rot = Vector3(0.74, 0.30, -0.22)
				l_el_rot = Vector3(1.32, 0.0, 0.0)
			else:
				l_sh_rot = Vector3(0.90, 0.0, -0.22)
				l_el_rot = Vector3(1.42, 0.0, 0.0)
				l_wr_rot = Vector3(-0.36, 0.0, 0.0)
				r_sh_rot = Vector3(0.74, -0.30, 0.22)
				r_el_rot = Vector3(1.32, 0.0, 0.0)

		HoopsPlayer.PlayerState.IN_AND_OUT:
			lower_blend_speed = 22.0
			upper_blend_speed = 23.0
			var fake: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.12
			spine_low_rot = Vector3(-0.22, dribble_hand * 0.30 * fake, dribble_hand * 0.18 * fake)
			spine_up_rot = Vector3(-0.18, dribble_hand * 0.34 * fake, dribble_hand * 0.14 * fake)
			head_rot = Vector3(0.28, -dribble_hand * 0.36 * fake, 0.0)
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
			lower_blend_speed = 22.0
			upper_blend_speed = 23.0
			var wrap: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.15
			spine_low_rot = Vector3(-0.24, dribble_hand * 0.36 * wrap, -dribble_hand * 0.15 * wrap)
			spine_up_rot = Vector3(-0.18, dribble_hand * 0.44 * wrap, -dribble_hand * 0.12 * wrap)
			head_rot = Vector3(0.30, -dribble_hand * 0.46 * wrap, 0.0)
			l_hip_rot = Vector3(0.55, 0.0, -0.16)
			l_knee_rot = Vector3(-1.05, 0.0, 0.0)
			l_ankle_rot = Vector3(0.48, 0.0, 0.0)
			r_hip_rot = Vector3(0.55, 0.0, 0.16)
			r_knee_rot = Vector3(-1.05, 0.0, 0.0)
			r_ankle_rot = Vector3(0.48, 0.0, 0.0)

			if dribble_hand > 0.0:
				l_sh_rot = Vector3(-0.64 * wrap, 0.0, -0.22)
				l_el_rot = Vector3(1.20, 0.0, 0.0)
				r_sh_rot = Vector3(0.58, 0.0, 0.28)
				r_el_rot = Vector3(1.12, 0.0, 0.0)
			else:
				r_sh_rot = Vector3(-0.64 * wrap, 0.0, 0.22)
				r_el_rot = Vector3(1.20, 0.0, 0.0)
				l_sh_rot = Vector3(0.58, 0.0, -0.28)
				l_el_rot = Vector3(1.12, 0.0, 0.0)

		HoopsPlayer.PlayerState.STEPBACK_DRIBBLE:
			lower_blend_speed = 21.0
			upper_blend_speed = 21.0
			var hop: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.12
			spine_low_rot = Vector3(0.12 * hop - 0.14, 0.0, 0.0)
			spine_up_rot = Vector3(0.09 * hop - 0.10, 0.0, 0.0)
			head_rot = Vector3(0.14, 0.0, 0.0)
			l_hip_rot = Vector3(0.54 + hop * 0.26, 0.0, -0.12)
			l_knee_rot = Vector3(-1.00 - hop * 0.25, 0.0, 0.0)
			l_ankle_rot = Vector3(0.40, 0.0, 0.0)
			r_hip_rot = Vector3(0.46 + hop * 0.18, 0.0, 0.12)
			r_knee_rot = Vector3(-0.90 - hop * 0.20, 0.0, 0.0)
			r_ankle_rot = Vector3(0.38, 0.0, 0.0)
			r_sh_rot = Vector3(0.62, 0.0, 0.26)
			r_el_rot = Vector3(1.28, 0.0, 0.0)
			l_sh_rot = Vector3(0.55, 0.0, -0.26)
			l_el_rot = Vector3(1.22, 0.0, 0.0)

		HoopsPlayer.PlayerState.JAB_STEP:
			lower_blend_speed = 25.0
			upper_blend_speed = 23.0
			var jab: float = sin(move_t * PI)
			pelvis_y = PELVIS_STAND_Y - 0.10 - jab * 0.09
			spine_low_rot = Vector3(-0.22 - jab * 0.12, -jab_side * 0.18 * jab, -jab_side * 0.16 * jab)
			spine_up_rot = Vector3(-0.18, -jab_side * 0.16 * jab, -jab_side * 0.12 * jab)
			head_rot = Vector3(0.28, jab_side * 0.16 * jab, 0.0)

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
			lower_blend_speed = 24.0
			upper_blend_speed = 25.0
			var lift: float = sin(pump_t * PI)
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

			var sp_x: float = js.set_point_shoulder_x if js != null else 1.56
			r_sh_rot = Vector3(lerpf(0.55, sp_x * 0.90, lift), 0.0, lerpf(0.18, 0.08, lift))
			r_el_rot = Vector3(lerpf(1.35, 1.48, lift), 0.0, 0.0)
			r_wr_rot = Vector3(lerpf(-0.15, -0.65, lift), 0.0, 0.0)
			l_sh_rot = Vector3(lerpf(0.55, sp_x * 0.86, lift), 0.22 * lift, lerpf(-0.18, -0.08, lift))
			l_el_rot = Vector3(lerpf(1.35, 1.42, lift), 0.0, 0.0)
			l_wr_rot = Vector3(-0.20, 0.0, 0.0)

		HoopsPlayer.PlayerState.JUMP_SHOT_GATHER:
			# NBA 2K14 Split LOWER-BODY BASE + UPPER-BODY RELEASE Mechanics!
			lower_blend_speed = 23.0
			upper_blend_speed = 21.0
			var dip_depth: float = js.gather_dip_depth if js != null else 0.16
			var sway_kick: float = js.sweep_sway_kick if js != null else 0.14
			var hop_gather: bool = js.hop_gather if js != null else true
			var set_sh_x: float = js.set_point_shoulder_x if js != null else 1.64
			var el_tuck: float = js.elbow_tuck if js != null else 1.48

			var dip_phase: float = clampf(shot_lift_t / 0.34, 0.0, 1.0)
			var rise_phase: float = clampf((shot_lift_t - 0.28) / 0.72, 0.0, 1.0)
			var squat: float = sin(dip_phase * PI * 0.5) * (1.0 - rise_phase)
			pelvis_y = PELVIS_STAND_Y - dip_depth * squat

			var is_stepback: bool = shot_kind == ShotSolver.ShotKind.STEPBACK
			var is_fade: bool = shot_kind == ShotSolver.ShotKind.FADEAWAY
			var lean_back: float = (0.26 if is_stepback else (0.19 if is_fade else (0.04 + sway_kick * 0.45))) * rise_phase
			var lean_side: float = -fade_lean * 0.26 * rise_phase

			pelvis_rot = Vector3(lean_back * 0.38, 0.0, lean_side * 0.52)
			spine_low_rot = Vector3(lerpf(-0.25 * squat, lean_back * 0.48, rise_phase), -0.10 * rise_phase, lean_side * 0.36)
			spine_up_rot = Vector3(lerpf(-0.18 * squat, lean_back * 0.36, rise_phase), -0.08 * rise_phase, lean_side * 0.26)
			head_rot = Vector3(lerpf(0.28 * squat, -0.14 * rise_phase, rise_phase), 0.14 * rise_phase, 0.0)

			# Lower-Body Base: hop gather (squared) vs 1-2 step (staggered) + authentic mid-air Sweep-and-Sway!
			var knee_g: float = lerpf(-1.08 * squat - 0.18, -0.12, rise_phase)
			var base_stagger: float = 0.0 if hop_gather else 0.16 * squat
			var air_sway_l: float = (sway_kick + (0.10 if is_stepback else 0.0)) * rise_phase
			var air_sway_r: float = (sway_kick * 1.25 + (0.18 if is_stepback else 0.0)) * rise_phase
			var hip_g: float = lerpf(0.56 * squat + 0.10, 0.06, rise_phase)
			var ankle_g: float = lerpf(0.50 * squat + 0.10, -0.26, rise_phase)

			l_hip_rot = Vector3(hip_g - base_stagger + air_sway_l, 0.0, -0.08 - maxf(-fade_lean, 0.0) * 0.24 * rise_phase)
			l_knee_rot = Vector3(knee_g, 0.0, 0.0)
			l_ankle_rot = Vector3(ankle_g, 0.0, 0.0)
			r_hip_rot = Vector3(hip_g + base_stagger + air_sway_r, 0.0, 0.08 + maxf(fade_lean, 0.0) * 0.24 * rise_phase)
			r_knee_rot = Vector3(knee_g, 0.0, 0.0)
			r_ankle_rot = Vector3(ankle_g, 0.0, 0.0)

			# Upper-Body Release: Signature Set-Point Height & Elbow Tuck!
			r_sh_rot = Vector3(lerpf(0.58, set_sh_x, rise_phase), -0.08 * rise_phase, lerpf(0.20, 0.05, rise_phase))
			r_el_rot = Vector3(lerpf(1.42, el_tuck, rise_phase), 0.0, 0.0)
			r_wr_rot = Vector3(lerpf(-0.20, -0.88, rise_phase), 0.0, 0.0)

			l_sh_rot = Vector3(lerpf(0.62, set_sh_x - 0.10, rise_phase), lerpf(0.18, 0.34, rise_phase), lerpf(-0.20, -0.04, rise_phase))
			l_el_rot = Vector3(lerpf(1.42, el_tuck - 0.04, rise_phase), 0.0, 0.0)
			l_wr_rot = Vector3(-0.25, 0.0, 0.0)

		HoopsPlayer.PlayerState.JUMP_SHOT_FOLLOWTHROUGH:
			lower_blend_speed = 20.0
			upper_blend_speed = 26.0
			var sway_kick: float = js.sweep_sway_kick if js != null else 0.14
			var set_sh_x: float = js.set_point_shoulder_x if js != null else 1.64
			var is_stepback: bool = shot_kind == ShotSolver.ShotKind.STEPBACK
			var is_fade: bool = shot_kind == ShotSolver.ShotKind.FADEAWAY
			var lean_back: float = 0.24 if is_stepback else (0.18 if is_fade else (0.04 + sway_kick * 0.35))
			var lean_side: float = -fade_lean * 0.22

			pelvis_y = PELVIS_STAND_Y - 0.02
			pelvis_rot = Vector3(lean_back * 0.3, 0.0, lean_side * 0.45)
			spine_low_rot = Vector3(lean_back * 0.4, -0.08, lean_side * 0.30)
			spine_up_rot = Vector3(lean_back * 0.3, -0.06, lean_side * 0.20)
			head_rot = Vector3(-0.15, 0.10, 0.0)

			var air_k: float = clampf(jump_y / 0.45, 0.0, 1.0)
			l_hip_rot = Vector3(lerpf(0.24, 0.12 + sway_kick, air_k), 0.0, -0.08)
			l_knee_rot = Vector3(lerpf(-0.48, -0.14, air_k), 0.0, 0.0)
			l_ankle_rot = Vector3(lerpf(0.24, -0.26, air_k), 0.0, 0.0)
			r_hip_rot = Vector3(lerpf(0.24, 0.18 + sway_kick * 1.2, air_k), 0.0, 0.08)
			r_knee_rot = Vector3(lerpf(-0.48, -0.14, air_k), 0.0, 0.0)
			r_ankle_rot = Vector3(lerpf(0.24, -0.26, air_k), 0.0, 0.0)

			# Iconic 2K14 Gooseneck Follow-Through (even higher & crisp on GREEN release!)
			var green_boost: float = 0.12 if last_shot_green else 0.0
			r_sh_rot = Vector3(clampf(set_sh_x + 0.78 + green_boost, 2.25, 2.66), -0.06, 0.05)
			r_el_rot = Vector3(0.10, 0.0, 0.0)
			r_wr_rot = Vector3(1.24 + green_boost * 0.5, 0.0, 0.0)

			l_sh_rot = Vector3(1.88, 0.22, -0.16)
			l_el_rot = Vector3(0.68, 0.0, 0.0)
			l_wr_rot = Vector3(0.10, 0.0, 0.0)

		HoopsPlayer.PlayerState.LAYUP_DRIVE:
			lower_blend_speed = 24.0
			upper_blend_speed = 24.0
			var use_left: bool = finish_hand < 0
			var is_scoop: bool = finish_style == HoopsPlayer.FinishStyle.SCOOP_LAYUP

			if drive_t < 0.32:
				# Phase 1: Authentic 1-2 Gather Footwork on the floor (ball tucked cleanly!)
				var g_t: float = drive_t / 0.32
				var step_wave: float = sin(g_t * PI * 2.0)
				pelvis_y = PELVIS_STAND_Y - 0.14 - sin(g_t * PI) * 0.05
				spine_low_rot = Vector3(-0.24, 0.0, 0.0)
				spine_up_rot = Vector3(-0.18, 0.0, 0.0)
				head_rot = Vector3(0.22, 0.0, 0.0)
				l_hip_rot = Vector3(0.45 + step_wave * 0.55, 0.0, -0.08)
				l_knee_rot = Vector3(-0.85 - maxf(step_wave, 0.0) * 0.40, 0.0, 0.0)
				l_ankle_rot = Vector3(0.40, 0.0, 0.0)
				r_hip_rot = Vector3(0.45 - step_wave * 0.55, 0.0, 0.08)
				r_knee_rot = Vector3(-0.85 - maxf(-step_wave, 0.0) * 0.40, 0.0, 0.0)
				r_ankle_rot = Vector3(0.40, 0.0, 0.0)
				r_sh_rot = Vector3(0.65, -0.15, 0.20)
				r_el_rot = Vector3(1.42, 0.0, 0.0)
				l_sh_rot = Vector3(0.65, 0.15, -0.20)
				l_el_rot = Vector3(1.42, 0.0, 0.0)
			elif drive_t < 0.80:
				# Phase 2: Rim-Warped Aerial Layup (Finger Roll OR Extended Side Scoop!)
				var air_t: float = (drive_t - 0.32) / 0.48
				var air_arc: float = sin(air_t * PI)
				var side_sign: float = -1.0 if use_left else 1.0
				pelvis_y = PELVIS_STAND_Y - 0.03
				spine_low_rot = Vector3(-0.08, -side_sign * 0.18, (side_sign * 0.18 if is_scoop else 0.0) * air_arc)
				spine_up_rot = Vector3(0.08 * air_arc, -side_sign * 0.22, (side_sign * 0.16 if is_scoop else 0.0) * air_arc)
				head_rot = Vector3(-0.26 * air_arc, 0.0, 0.0)

				var ext_t: float = clampf(air_t * 1.55, 0.0, 1.0)
				var sh_target: float = 2.48 if is_scoop else 2.78
				var sh_out: float = (0.34 if is_scoop else 0.12) * side_sign
				var wr_target: float = -0.35 if is_scoop else 0.88

				if use_left:
					l_hip_rot = Vector3(1.28 * air_arc + 0.22, 0.0, -0.08)
					l_knee_rot = Vector3(-1.48 * air_arc - 0.20, 0.0, 0.0)
					r_hip_rot = Vector3(-0.24 * air_arc, 0.0, 0.06)
					r_knee_rot = Vector3(-0.24, 0.0, 0.0)
					r_ankle_rot = Vector3(-0.36 * air_arc, 0.0, 0.0)
					l_sh_rot = Vector3(lerpf(1.05, sh_target, ext_t), 0.0, sh_out)
					l_el_rot = Vector3(lerpf(1.25, 0.14, ext_t), 0.0, 0.0)
					l_wr_rot = Vector3(lerpf(-0.55, wr_target, clampf((air_t - 0.28) * 2.8, 0.0, 1.0)), 0.0, 0.0)
					r_sh_rot = Vector3(0.55, 0.0, 0.42)
					r_el_rot = Vector3(1.35, 0.0, 0.0)
				else:
					r_hip_rot = Vector3(1.28 * air_arc + 0.22, 0.0, 0.08)
					r_knee_rot = Vector3(-1.48 * air_arc - 0.20, 0.0, 0.0)
					l_hip_rot = Vector3(-0.24 * air_arc, 0.0, -0.06)
					l_knee_rot = Vector3(-0.24, 0.0, 0.0)
					l_ankle_rot = Vector3(-0.36 * air_arc, 0.0, 0.0)
					r_sh_rot = Vector3(lerpf(1.05, sh_target, ext_t), 0.0, sh_out)
					r_el_rot = Vector3(lerpf(1.25, 0.14, ext_t), 0.0, 0.0)
					r_wr_rot = Vector3(lerpf(-0.55, wr_target, clampf((air_t - 0.28) * 2.8, 0.0, 1.0)), 0.0, 0.0)
					l_sh_rot = Vector3(0.55, 0.0, -0.42)
					l_el_rot = Vector3(1.35, 0.0, 0.0)
			else:
				# Phase 3: Soft Athletic Touchdown
				pelvis_y = PELVIS_STAND_Y - 0.14
				l_hip_rot = Vector3(0.52, 0.0, -0.10)
				l_knee_rot = Vector3(-0.98, 0.0, 0.0)
				l_ankle_rot = Vector3(0.46, 0.0, 0.0)
				r_hip_rot = Vector3(0.52, 0.0, 0.10)
				r_knee_rot = Vector3(-0.98, 0.0, 0.0)
				r_ankle_rot = Vector3(0.46, 0.0, 0.0)

		HoopsPlayer.PlayerState.DUNK_DRIVE:
			lower_blend_speed = 26.0
			upper_blend_speed = 28.0
			var is_windmill: bool = finish_style == HoopsPlayer.FinishStyle.WINDMILL_SLAM

			if drive_t < 0.32:
				# Phase 1: Explosive 2-Step Dunk Gather & Deep Launch Coil!
				var g_t: float = drive_t / 0.32
				var step_wave: float = sin(g_t * PI * 2.0)
				var coil: float = clampf((g_t - 0.45) / 0.55, 0.0, 1.0)
				pelvis_y = PELVIS_STAND_Y - 0.15 - coil * 0.09
				spine_low_rot = Vector3(-0.28 - coil * 0.10, 0.0, 0.0)
				spine_up_rot = Vector3(-0.20, 0.0, 0.0)
				head_rot = Vector3(0.20, 0.0, 0.0)
				l_hip_rot = Vector3(0.55 + step_wave * 0.50 + coil * 0.20, 0.0, -0.10)
				l_knee_rot = Vector3(-0.95 - coil * 0.38, 0.0, 0.0)
				l_ankle_rot = Vector3(0.45 + coil * 0.12, 0.0, 0.0)
				r_hip_rot = Vector3(0.55 - step_wave * 0.50 + coil * 0.20, 0.0, 0.10)
				r_knee_rot = Vector3(-0.95 - coil * 0.38, 0.0, 0.0)
				r_ankle_rot = Vector3(0.45 + coil * 0.12, 0.0, 0.0)
				r_sh_rot = Vector3(0.55, -0.12, 0.18)
				r_el_rot = Vector3(1.38, 0.0, 0.0)
				l_sh_rot = Vector3(0.55, 0.12, -0.18)
				l_el_rot = Vector3(1.38, 0.0, 0.0)
			elif drive_t < 0.80:
				# Phase 2: Rim-Warped Aerial Dunk Flight (Tomahawk OR Full 360° Windmill Slam!)
				var air_t: float = (drive_t - 0.32) / 0.48
				var air_arc: float = sin(air_t * PI)
				var slam_t: float = clampf((air_t - 0.46) / 0.26, 0.0, 1.0)
				pelvis_y = PELVIS_STAND_Y - 0.04
				spine_low_rot = Vector3(lerpf(0.28 * air_arc, -0.26, slam_t), (0.28 * air_arc if is_windmill else 0.0), 0.0)
				spine_up_rot = Vector3(lerpf(0.24 * air_arc, -0.22, slam_t), (0.34 * air_arc if is_windmill else 0.0), 0.0)
				head_rot = Vector3(lerpf(-0.24, 0.20, slam_t), 0.0, 0.0)

				# Athletic tucked dunk knees mid-air!
				l_hip_rot = Vector3(0.62 * air_arc, 0.0, -0.10)
				l_knee_rot = Vector3(-1.42 * air_arc - 0.22, 0.0, 0.0)
				l_ankle_rot = Vector3(-0.32 * air_arc, 0.0, 0.0)
				r_hip_rot = Vector3(0.82 * air_arc, 0.0, 0.10)
				r_knee_rot = Vector3(-1.52 * air_arc - 0.22, 0.0, 0.0)
				r_ankle_rot = Vector3(-0.32 * air_arc, 0.0, 0.0)

				if is_windmill:
					# Full sweeping 360° WINDMILL arm arc: drops low past waist -> sweeps behind -> slams over rim!
					var mill_phase: float = clampf(air_t / 0.72, 0.0, 1.0)
					var mill_sh_x: float = lerpf(-0.65, 2.25, ease(mill_phase, 0.85))
					if mill_phase < 0.35:
						mill_sh_x = lerpf(0.30, -0.95, mill_phase / 0.35)
					else:
						mill_sh_x = lerpf(-0.95, 2.20, (mill_phase - 0.35) / 0.65)
					r_sh_rot = Vector3(mill_sh_x, 0.0, 0.28 * (1.0 - slam_t))
					r_el_rot = Vector3(lerpf(0.35, 0.15, slam_t), 0.0, 0.0)
					r_wr_rot = Vector3(lerpf(-0.35, 1.15, slam_t), 0.0, 0.0)
					l_sh_rot = Vector3(0.35, 0.0, -0.68)
					l_el_rot = Vector3(1.10, 0.0, 0.0)
				else:
					var dunk_sh: float = lerpf(3.10, 2.12, slam_t)
					var dunk_el: float = lerpf(1.28, 0.10, slam_t)
					var dunk_wr: float = lerpf(-0.48, 1.12, slam_t)
					if finish_hand < 0:
						l_sh_rot = Vector3(dunk_sh, 0.0, -0.18)
						l_el_rot = Vector3(dunk_el, 0.0, 0.0)
						l_wr_rot = Vector3(dunk_wr, 0.0, 0.0)
						r_sh_rot = Vector3(0.25, 0.0, 0.58)
						r_el_rot = Vector3(1.15, 0.0, 0.0)
					elif finish_hand > 0:
						r_sh_rot = Vector3(dunk_sh, 0.0, 0.18)
						r_el_rot = Vector3(dunk_el, 0.0, 0.0)
						r_wr_rot = Vector3(dunk_wr, 0.0, 0.0)
						l_sh_rot = Vector3(0.25, 0.0, -0.58)
						l_el_rot = Vector3(1.15, 0.0, 0.0)
					else:
						r_sh_rot = Vector3(dunk_sh, -0.10, 0.10)
						r_el_rot = Vector3(dunk_el, 0.0, 0.0)
						r_wr_rot = Vector3(dunk_wr, 0.0, 0.0)
						l_sh_rot = Vector3(dunk_sh, 0.10, -0.10)
						l_el_rot = Vector3(dunk_el, 0.0, 0.0)
						l_wr_rot = Vector3(dunk_wr, 0.0, 0.0)
			else:
				# Phase 3: Heavy Dunk Touchdown Squash!
				pelvis_y = PELVIS_STAND_Y - 0.18
				spine_low_rot = Vector3(-0.22, 0.0, 0.0)
				l_hip_rot = Vector3(0.64, 0.0, -0.12)
				l_knee_rot = Vector3(-1.18, 0.0, 0.0)
				l_ankle_rot = Vector3(0.54, 0.0, 0.0)
				r_hip_rot = Vector3(0.64, 0.0, 0.12)
				r_knee_rot = Vector3(-1.18, 0.0, 0.0)
				r_ankle_rot = Vector3(0.54, 0.0, 0.0)

	# Additive Spring-Damped Landing Squash Absorption (fires whenever feet hit the court!)
	if landing_squash > 0.01 and jump_y <= 0.04:
		var sq: float = sin(clampf(landing_squash, 0.0, 1.0) * PI * 0.5)
		pelvis_y -= 0.10 * sq
		spine_low_rot.x -= 0.12 * sq
		l_hip_rot.x += 0.24 * sq
		l_knee_rot.x -= 0.44 * sq
		l_ankle_rot.x += 0.20 * sq
		r_hip_rot.x += 0.24 * sq
		r_knee_rot.x -= 0.44 * sq
		r_ankle_rot.x += 0.20 * sq

	# Smoothly apply all 18 joints with split Lower-Body / Upper-Body blend rates!
	var k_low: float = minf(delta * lower_blend_speed, 1.0)
	var k_up: float = minf(delta * upper_blend_speed, 1.0)
	pelvis.position.y = lerpf(pelvis.position.y, pelvis_y + jump_y, k_low)
	pelvis.rotation = pelvis.rotation.lerp(pelvis_rot, k_low)
	spine_lower.rotation = spine_lower.rotation.lerp(spine_low_rot, k_up)
	spine_upper.rotation = spine_upper.rotation.lerp(spine_up_rot, k_up)
	head.rotation = head.rotation.lerp(head_rot, k_up)

	l_hip.rotation = l_hip.rotation.lerp(l_hip_rot, k_low)
	l_knee.rotation = l_knee.rotation.lerp(l_knee_rot, k_low)
	l_ankle.rotation = l_ankle.rotation.lerp(l_ankle_rot, k_low)

	r_hip.rotation = r_hip.rotation.lerp(r_hip_rot, k_low)
	r_knee.rotation = r_knee.rotation.lerp(r_knee_rot, k_low)
	r_ankle.rotation = r_ankle.rotation.lerp(r_ankle_rot, k_low)

	l_shoulder.rotation = l_shoulder.rotation.lerp(l_sh_rot, k_up)
	l_elbow.rotation = l_elbow.rotation.lerp(l_el_rot, k_up)
	l_wrist.rotation = l_wrist.rotation.lerp(l_wr_rot, k_up)

	r_shoulder.rotation = r_shoulder.rotation.lerp(r_sh_rot, k_up)
	r_elbow.rotation = r_elbow.rotation.lerp(r_el_rot, k_up)
	r_wrist.rotation = r_wrist.rotation.lerp(r_wr_rot, k_up)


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
