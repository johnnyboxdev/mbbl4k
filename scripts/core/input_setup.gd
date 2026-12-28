extends Node
## Bootstraps NBA 2K14-style Xbox Gamepad + Keyboard/Mouse InputMap actions at startup.
## Xbox layout:
## - Left Stick: Move        | RT: Sprint
## - X: Shoot / Pump Fake    | A: Pass (or Call Ball in shootaround)
## - Right Stick (Pro-Stick): Crossovers, Behind-the-Back, Pump Fake (flick down), Shoot (hold down)
## - Y: Reset/Call Ball      | LB: Swap Shot Pack | Back: Toggle Camera

func _ready() -> void:
	_setup_default_actions()


func _setup_default_actions() -> void:
	# Movement (WASD, Arrow Keys, Left Stick)
	_ensure_action("move_left", [
		_key(KEY_A),
		_key(KEY_LEFT),
		_joy_axis(JOY_AXIS_LEFT_X, -1.0),
	], 0.18)

	_ensure_action("move_right", [
		_key(KEY_D),
		_key(KEY_RIGHT),
		_joy_axis(JOY_AXIS_LEFT_X, 1.0),
	], 0.18)

	_ensure_action("move_forward", [
		_key(KEY_W),
		_key(KEY_UP),
		_joy_axis(JOY_AXIS_LEFT_Y, -1.0),
	], 0.18)

	_ensure_action("move_back", [
		_key(KEY_S),
		_key(KEY_DOWN),
		_joy_axis(JOY_AXIS_LEFT_Y, 1.0),
	], 0.18)

	# Right Stick Pro-Stick (Xbox Right Stick + J/L/I/K keyboard fallback)
	_ensure_action("rs_left", [
		_joy_axis(JOY_AXIS_RIGHT_X, -1.0),
		_key(KEY_J),
	], 0.15)

	_ensure_action("rs_right", [
		_joy_axis(JOY_AXIS_RIGHT_X, 1.0),
		_key(KEY_L),
	], 0.15)

	_ensure_action("rs_up", [
		_joy_axis(JOY_AXIS_RIGHT_Y, -1.0),
		_key(KEY_I),
	], 0.15)

	_ensure_action("rs_down", [
		_joy_axis(JOY_AXIS_RIGHT_Y, 1.0),
		_key(KEY_K),
	], 0.15)

	# Sprint (Shift, Xbox RT)
	_ensure_action("sprint", [
		_key(KEY_SHIFT),
		_joy_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0),
	], 0.25)

	# NBA 2K14 Shoot / Pump Fake (Space, Left Click, Xbox X ONLY — not A!)
	_ensure_action("shoot", [
		_key(KEY_SPACE),
		_mouse(MOUSE_BUTTON_LEFT),
		_joy_btn(JOY_BUTTON_X),
	])

	# NBA 2K14 Pass (F, Xbox A) — calls ball back in Phase 1 shootaround when empty-handed
	_ensure_action("pass_ball", [
		_key(KEY_F),
		_joy_btn(JOY_BUTTON_A),
	])

	# Quick Crossover fallback (E, Right Click, RB)
	_ensure_action("crossover", [
		_key(KEY_E),
		_mouse(MOUSE_BUTTON_RIGHT),
		_joy_btn(JOY_BUTTON_RIGHT_SHOULDER),
	])

	# Call / Reset Ball to Hand (R, Xbox Y)
	_ensure_action("reset_ball", [
		_key(KEY_R),
		_joy_btn(JOY_BUTTON_Y),
	])

	# Swap Signature Jumpshot Pack (Tab, Xbox LB)
	_ensure_action("swap_jumpshot", [
		_key(KEY_TAB),
		_joy_btn(JOY_BUTTON_LEFT_SHOULDER),
	])

	# Toggle Camera Angle: 2K / Broadcast (C, Xbox Back/View)
	_ensure_action("toggle_camera", [
		_key(KEY_C),
		_joy_btn(JOY_BUTTON_BACK),
	])


func _ensure_action(action_name: StringName, events: Array[InputEvent], deadzone: float = 0.2) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name, deadzone)
	else:
		InputMap.action_set_deadzone(action_name, deadzone)

	if InputMap.action_get_events(action_name).is_empty():
		for ev: InputEvent in events:
			InputMap.action_add_event(action_name, ev)


func _key(keycode: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	return ev


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	return ev


func _joy_btn(button: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	return ev


func _joy_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	return ev
