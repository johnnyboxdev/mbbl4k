extends Node
## Official NBA 2K14 PC / Xbox (XInput) + PlayStation controller & keyboard bindings.
##
## Xbox Offense:
## - Left Stick: Move             | Right Stick: Pro-Stick (Flick = Dribble, Hold = Shoot/Finish)
## - X: Shoot (Tap=Fake, Hold=Shot)| A: Pass (or Call Ball in shootaround)
## - B: Bounce / Flashy Pass      | Y (Hold): Post Up
## - RT: Sprint / Turbo           | LT: Isomotion / Protect Ball (Defense: Intense-D)
## - LB: Call Screen              | RB: Icon Pass
## - D-Pad Left/Right: Swap Shot Pack (Call Play slot)
## - D-Pad Up / Back: Toggle Camera | D-Pad Down: Quick Reset Ball
##
## Keyboard Defaults (classic NBA 2K14 PC):
## - Arrow Keys: Move  | Space: Pass  | D: Shoot  | Shift: Sprint  | E: Post Up
## - Ctrl: LT Modifier | Q: Icon Pass | Tab: Swap Shot Pack | R: Reset Ball | V: Camera
## - J / L / I / K: Right Stick Pro-Stick fallback

func _ready() -> void:
	_setup_default_actions()


func _setup_default_actions() -> void:
	# Movement (Left Stick + Arrow Keys so keyboard D stays free for Shoot per NBA 2K14 PC!)
	_ensure_action("move_left", [
		_key(KEY_LEFT),
		_joy_axis(JOY_AXIS_LEFT_X, -1.0),
	], 0.18)

	_ensure_action("move_right", [
		_key(KEY_RIGHT),
		_joy_axis(JOY_AXIS_LEFT_X, 1.0),
	], 0.18)

	_ensure_action("move_forward", [
		_key(KEY_UP),
		_joy_axis(JOY_AXIS_LEFT_Y, -1.0),
	], 0.18)

	_ensure_action("move_back", [
		_key(KEY_DOWN),
		_joy_axis(JOY_AXIS_LEFT_Y, 1.0),
	], 0.18)

	# Pro-Stick (Xbox/PS Right Stick + J/L/I/K keyboard fallback)
	_ensure_action("rs_left", [
		_joy_axis(JOY_AXIS_RIGHT_X, -1.0),
		_key(KEY_J),
	], 0.14)

	_ensure_action("rs_right", [
		_joy_axis(JOY_AXIS_RIGHT_X, 1.0),
		_key(KEY_L),
	], 0.14)

	_ensure_action("rs_up", [
		_joy_axis(JOY_AXIS_RIGHT_Y, -1.0),
		_key(KEY_I),
	], 0.14)

	_ensure_action("rs_down", [
		_joy_axis(JOY_AXIS_RIGHT_Y, 1.0),
		_key(KEY_K),
	], 0.14)

	# Sprint / Turbo (Xbox RT / PS R2 / Keyboard Shift)
	_ensure_action("sprint", [
		_key(KEY_SHIFT),
		_joy_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0),
	], 0.25)

	# Isomotion / Protect Ball / Intense-D Modifier (Xbox LT / PS L2 / Keyboard Ctrl)
	_ensure_action("modifier_lt", [
		_key(KEY_CTRL),
		_joy_axis(JOY_AXIS_TRIGGER_LEFT, 1.0),
	], 0.25)

	# Shoot / Pump Fake (Xbox X / PS Square / Keyboard D / Left Mouse)
	_ensure_action("shoot", [
		_key(KEY_D),
		_mouse(MOUSE_BUTTON_LEFT),
		_joy_btn(JOY_BUTTON_X),
	])

	# Pass (Xbox A / PS Cross / Keyboard Spacebar)
	_ensure_action("pass_ball", [
		_key(KEY_SPACE),
		_joy_btn(JOY_BUTTON_A),
	])

	# Bounce / Flashy Pass / Take Charge (Xbox B / PS Circle / Keyboard C)
	_ensure_action("bounce_pass", [
		_key(KEY_C),
		_joy_btn(JOY_BUTTON_B),
	])

	# Post Up (Hold Xbox Y / PS Triangle / Keyboard E) — Defense: Block / Rebound
	_ensure_action("post_up", [
		_key(KEY_E),
		_joy_btn(JOY_BUTTON_Y),
	])

	# Call Screen / Double Team (Xbox LB / PS L1)
	_ensure_action("call_screen", [
		_joy_btn(JOY_BUTTON_LEFT_SHOULDER),
	])

	# Icon Pass / Icon Switch (Xbox RB / PS R1 / Keyboard Q)
	_ensure_action("icon_pass", [
		_key(KEY_Q),
		_joy_btn(JOY_BUTTON_RIGHT_SHOULDER),
	])

	# Phase 1 Shootaround helpers:
	# Swap Signature Jumpshot Pack (D-Pad Right/Left or Keyboard Tab)
	_ensure_action("swap_jumpshot", [
		_key(KEY_TAB),
		_joy_btn(JOY_BUTTON_DPAD_RIGHT),
		_joy_btn(JOY_BUTTON_DPAD_LEFT),
	])

	# Quick Reset / Call Ball (D-Pad Down or Keyboard R)
	_ensure_action("reset_ball", [
		_key(KEY_R),
		_joy_btn(JOY_BUTTON_DPAD_DOWN),
	])

	# Toggle Camera Angle: 2K / Broadcast (D-Pad Up / Back-Select / Keyboard V)
	_ensure_action("toggle_camera", [
		_key(KEY_V),
		_joy_btn(JOY_BUTTON_DPAD_UP),
		_joy_btn(JOY_BUTTON_BACK),
	])

	# Toggle Settings & Animation Lab (F2 / Escape / Gamepad Start)
	_ensure_action("toggle_settings", [
		_key(KEY_F2),
		_key(KEY_ESCAPE),
		_joy_btn(JOY_BUTTON_START),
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
