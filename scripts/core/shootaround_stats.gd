class_name ShootaroundStats
extends RefCounted
## Tracks shootaround stats and picks authentic Pinoy streetball Taglish hype callouts.

var attempts: int = 0
var makes: int = 0
var three_attempts: int = 0
var three_makes: int = 0
var dunks: int = 0
var current_streak: int = 0
var best_streak: int = 0


func record_attempt(is_three: bool) -> void:
	attempts += 1
	if is_three:
		three_attempts += 1


func record_make(is_three: bool, is_green: bool, is_dunk: bool) -> String:
	makes += 1
	if is_three:
		three_makes += 1
	if is_dunk:
		dunks += 1
	current_streak += 1
	best_streak = maxi(best_streak, current_streak)

	if current_streak >= 5:
		return "ON FIRE! %d STRAIGHT! MAINIT!" % current_streak
	if is_dunk:
		return str(["DAKDAK! BOOM!", "POSTER SLAM!", "WASAK ANG RING!"].pick_random())
	if is_three and is_green:
		return str(["TRES! PASOK!", "BANG! MALAYO!", "SWISH! PANG-PBA!"].pick_random())
	if is_three:
		return str(["TRES! COUNT IT!", "GOOD FROM DEEP!"].pick_random())
	if is_green:
		return str(["SWISH! PASOK!", "GREEN BEAN!", "BUTTER!"].pick_random())
	return str(["PASOK!", "BUCKET!", "GOOD!"].pick_random())


func record_miss(outcome: ShotSolver.Outcome) -> String:
	current_streak = 0
	match outcome:
		ShotSolver.Outcome.MISS_SHORT:
			return "SHORT! DAGDAG PA!"
		ShotSolver.Outcome.MISS_LONG:
			return "MALAKAS! TOO STRONG!"
		_:
			return "BRICK! REBOUND!"


func get_fg_percent() -> float:
	if attempts == 0:
		return 0.0
	return (float(makes) / float(attempts)) * 100.0
