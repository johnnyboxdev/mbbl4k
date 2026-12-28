class_name ShootaroundStats
extends RefCounted
## Tracks shootaround stats and picks custom Pinoy streetball commentary lines.

const MAKE_LINES: Array[String] = [
	"Bang!",
	"Pusa!",
	"I lista muna!",
]

const BRICK_LINES: Array[String] = [
	"Patay ka jan",
	"Putragis",
	"Sakit sa Mata",
]

var attempts: int = 0
var makes: int = 0
var three_attempts: int = 0
var three_makes: int = 0
var dunks: int = 0
var current_streak: int = 0
var best_streak: int = 0

var _last_make_idx: int = -1
var _last_brick_idx: int = -1


func record_attempt(is_three: bool) -> void:
	attempts += 1
	if is_three:
		three_attempts += 1


func record_make(is_three: bool, _is_green: bool, is_dunk: bool) -> String:
	makes += 1
	if is_three:
		three_makes += 1
	if is_dunk:
		dunks += 1
	current_streak += 1
	best_streak = maxi(best_streak, current_streak)

	var idx: int = _pick_non_repeating_index(MAKE_LINES.size(), _last_make_idx)
	_last_make_idx = idx
	return MAKE_LINES[idx]


func record_miss(_outcome: ShotSolver.Outcome) -> String:
	current_streak = 0
	var idx: int = _pick_non_repeating_index(BRICK_LINES.size(), _last_brick_idx)
	_last_brick_idx = idx
	return BRICK_LINES[idx]


func get_fg_percent() -> float:
	if attempts == 0:
		return 0.0
	return (float(makes) / float(attempts)) * 100.0


func _pick_non_repeating_index(count: int, last_idx: int) -> int:
	if count <= 1:
		return 0
	var idx: int = randi() % count
	if idx == last_idx:
		idx = (idx + 1 + (randi() % (count - 1))) % count
	return idx
