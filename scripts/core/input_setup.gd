extends Node
## Bootstraps unified Keyboard/Mouse + Gamepad InputMap actions at startup.
## Keeps PC Gamepad, Keyboard/Mouse, and future Mobile Touch driving identical actions.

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

	# Sprint (Shift, Right Trigger)
	_ensure_action("sprint", [
		_key(KEY_SHIFT),
		_joy_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0),
	], 0.25)

	# Shoot / Layup / Dunk (Space, Left Click, Xbox X / PS Square, Xbox A / PS Cross)
	_ensure_action("shoot", [
		_key(KEY_SPACE),
		_mouse(MOUSE_BUTTON_LEFT),
		_joy_btn(JOY_BUTTON_X),
		_joy_btn(JOY_BUTTON_A),
	])

	# Crossover / Switch Dribble Hand (E, Right Click, Xbox B / PS Circle, RB)
	_ensure_action("crossover", [
		_key(KEY_E),
		_mouse(MOUSE_BUTTON_RIGHT),
		_joy_btn(JOY_BUTTON_B),
		_joy_btn(JOY_BUTTON_RIGHT_SHOULDER),
	])

	# Call / Reset Ball to Hand (R, Xbox Y / PS Triangle)
	_ensure_action("reset_ball", [
		_key(KEY_R),
		_joy_btn(JOY_BUTTON_Y),
	])

	# Swap Signature Jumpshot Pack (Tab, LB)
	_ensure_action("swap_jumpshot", [
		_key(KEY_TAB),
		_joy_btn(JOY_BUTTON_LEFT_SHOULDER),
	])

	# Toggle Camera Angle: 2K / Broadcast (C, Back/Select)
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
