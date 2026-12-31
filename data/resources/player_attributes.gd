class_name PlayerAttributes
extends Resource
## NBA 2K-style 37-attribute player rating profile.
## Controls layup/dunk unlocks and attribute-driven finish make rates, jump-shot timing windows,
## speed, agility, ball-handling burst, and vertical elevation.

const MIN_RATING: int = 25
const MAX_RATING: int = 99

const CATEGORIES: Array[String] = [
	"Outside Scoring",
	"Inside Scoring",
	"Playmaking",
	"Defense",
	"Athleticism",
	"Intangibles",
	"Potential",
]

# Outside Scoring (6)
@export_group("Outside Scoring")
@export_range(25, 99, 1) var close_shot: int = 82
@export_range(25, 99, 1) var mid_range_shot: int = 84
@export_range(25, 99, 1) var three_point_shot: int = 82
@export_range(25, 99, 1) var free_throw: int = 80
@export_range(25, 99, 1) var shot_iq: int = 80
@export_range(25, 99, 1) var offensive_consistency: int = 80

# Inside Scoring (8)
@export_group("Inside Scoring")
@export_range(25, 99, 1) var layup: int = 86
@export_range(25, 99, 1) var standing_dunk: int = 76
@export_range(25, 99, 1) var driving_dunk: int = 88
@export_range(25, 99, 1) var post_hook: int = 62
@export_range(25, 99, 1) var post_fade: int = 72
@export_range(25, 99, 1) var post_control: int = 70
@export_range(25, 99, 1) var draw_foul: int = 78
@export_range(25, 99, 1) var hands: int = 84

# Playmaking (5)
@export_group("Playmaking")
@export_range(25, 99, 1) var pass_accuracy: int = 78
@export_range(25, 99, 1) var ball_handle: int = 86
@export_range(25, 99, 1) var speed_with_ball: int = 85
@export_range(25, 99, 1) var pass_iq: int = 78
@export_range(25, 99, 1) var pass_vision: int = 76

# Defense (9)
@export_group("Defense")
@export_range(25, 99, 1) var interior_defense: int = 68
@export_range(25, 99, 1) var perimeter_defense: int = 78
@export_range(25, 99, 1) var steal: int = 76
@export_range(25, 99, 1) var block: int = 64
@export_range(25, 99, 1) var offensive_rebound: int = 58
@export_range(25, 99, 1) var defensive_rebound: int = 66
@export_range(25, 99, 1) var help_defense_iq: int = 74
@export_range(25, 99, 1) var pass_perception: int = 74
@export_range(25, 99, 1) var defensive_consistency: int = 76

# Athleticism (7)
@export_group("Athleticism")
@export_range(25, 99, 1) var speed: int = 86
@export_range(25, 99, 1) var agility: int = 85
@export_range(25, 99, 1) var strength: int = 70
@export_range(25, 99, 1) var vertical: int = 88
@export_range(25, 99, 1) var stamina: int = 88
@export_range(25, 99, 1) var hustle: int = 86
@export_range(25, 99, 1) var overall_durability: int = 85

# Intangibles (1)
@export_group("Intangibles")
@export_range(25, 99, 1) var intangibles: int = 82

# Potential (1)
@export_group("Potential")
@export_range(25, 99, 1) var potential: int = 92


static func get_attribute_defs() -> Array[Dictionary]:
	return [
		# Outside Scoring (6)
		{"key": "close_shot", "name": "Close Shot", "abbr": "CLOSE", "category": "Outside Scoring", "default": 82, "desc": "The Close Shot attribute determines a player's effectiveness in making shots near the basket but outside the immediate layup and dunking range."},
		{"key": "mid_range_shot", "name": "Mid-Range Shot", "abbr": "MID", "category": "Outside Scoring", "default": 84, "desc": "The Mid-Range Shot attribute determines a player's effectiveness in shooting from mid-range distances."},
		{"key": "three_point_shot", "name": "Three-Point Shot", "abbr": "3PT", "category": "Outside Scoring", "default": 82, "desc": "The Three-Point Shot attribute determines a player's ability to make three-point shots. It's important to note that the ability to time shots precisely can significantly impact a player's success rate when attempting outside shots."},
		{"key": "free_throw", "name": "Free Throw", "abbr": "FT", "category": "Outside Scoring", "default": 80, "desc": "The Free Throw attribute determines a player's ability to successfully convert free throw attempts. Generally, timing the shot is easier for players with a high Free Throw attribute."},
		{"key": "shot_iq", "name": "Shot IQ", "abbr": "SHOTIQ", "category": "Outside Scoring", "default": 80, "desc": "The Shot IQ attribute determines a player's understanding of shot selection and decision-making when taking shots. This attribute influences how well a player can read the game and make effective shooting choices based on the situation, such as recognizing when to shoot, pass, or drive."},
		{"key": "offensive_consistency", "name": "Offensive Consistency", "abbr": "OCNST", "category": "Outside Scoring", "default": 80, "desc": "The Offensive Consistency attribute determines a player's ability to maintain a high level of offensive performance throughout the game."},

		# Inside Scoring (8)
		{"key": "layup", "name": "Layup", "abbr": "LAYUP", "category": "Inside Scoring", "default": 86, "desc": "The Layup attribute determines a player's ability to successfully make layup shots, which are typically taken close to the basket."},
		{"key": "standing_dunk", "name": "Standing Dunk", "abbr": "STDUNK", "category": "Inside Scoring", "default": 76, "desc": "The Standing Dunk attribute determines a player's ability to successfully execute dunks while standing still, which is especially important for big men and players who primarily rely on their vertical leap in close proximity to the basket."},
		{"key": "driving_dunk", "name": "Driving Dunk", "abbr": "DUNK", "category": "Inside Scoring", "default": 88, "desc": "The Driving Dunk attribute determines a player's ability to execute dunks while driving towards the basket."},
		{"key": "post_hook", "name": "Post Hook", "abbr": "PHOOK", "category": "Inside Scoring", "default": 62, "desc": "The Post Hook attribute determines a player's ability to successfully execute hook shots while in the post position."},
		{"key": "post_fade", "name": "Post Fade", "abbr": "PFADE", "category": "Inside Scoring", "default": 72, "desc": "The Post Fade attribute determines a player's effectiveness in executing fadeaway shots while in the post."},
		{"key": "post_control", "name": "Post Control", "abbr": "POSTC", "category": "Inside Scoring", "default": 70, "desc": "The Post Control attribute determines a player's ability to perform moves while backing down an opponent, execute post shots, and successfully finish around the basket."},
		{"key": "draw_foul", "name": "Draw Foul", "abbr": "FOUL", "category": "Inside Scoring", "default": 78, "desc": "The Draw Foul attribute determines ability to attract fouls from defenders while shooting close to the basket or driving it."},
		{"key": "hands", "name": "Hands", "abbr": "HANDS", "category": "Inside Scoring", "default": 84, "desc": "The Hands attribute determines a player's ability to secure and control the basketball. This includes their effectiveness in catching passes and finishing plays."},

		# Playmaking (5)
		{"key": "pass_accuracy", "name": "Pass Accuracy", "abbr": "PASS", "category": "Playmaking", "default": 78, "desc": "The Pass Accuracy attribute determines a player's likelihood of successfully completing passes to teammates, especially in high-pressure situations or when defenders are nearby."},
		{"key": "ball_handle", "name": "Ball Handle", "abbr": "BALL", "category": "Playmaking", "default": 86, "desc": "The Ball Handle attribute determines a player's ability to handle and control the basketball while dribbling, particularly in tight spaces or when attempting advanced dribble moves like crossovers, spins, or behind-the-back dribbles."},
		{"key": "speed_with_ball", "name": "Speed with Ball", "abbr": "SPD/BALL", "category": "Playmaking", "default": 85, "desc": "The Speed with Ball attribute determines how fast a player can launch a dribble from a standstill and how quickly a player can move while dribbling."},
		{"key": "pass_iq", "name": "Pass IQ", "abbr": "PASSIQ", "category": "Playmaking", "default": 78, "desc": "The Pass IQ attribute determines a player's ability to make smart passing decisions during gameplay. It influences the effectiveness of a player's passing, particularly in identifying the best options and minimizing the risk of turnovers."},
		{"key": "pass_vision", "name": "Pass Vision", "abbr": "VISION", "category": "Playmaking", "default": 76, "desc": "The Pass Vision attribute determines a player's ability to quickly recognize and anticipate passing opportunities on the court."},

		# Defense (9)
		{"key": "interior_defense", "name": "Interior Defense", "abbr": "ID", "category": "Defense", "default": 68, "desc": "The Interior Defense attribute determines a player's ability to defend against opponents in the paint effectively."},
		{"key": "perimeter_defense", "name": "Perimeter Defense", "abbr": "PD", "category": "Defense", "default": 78, "desc": "The Perimeter Defense attribute determines a player's effectiveness in guarding opponents on the perimeter, particularly against outside shooters and drivers. It influences how well a player can stay in front of their assigned offensive player, contest shots, and prevent drives to the basket."},
		{"key": "steal", "name": "Steal", "abbr": "STEAL", "category": "Defense", "default": 76, "desc": "The Steal attribute determines a player's ability to intercept passes and take the ball away from opponents."},
		{"key": "block", "name": "Block", "abbr": "BLOCK", "category": "Defense", "default": 64, "desc": "The Block attribute determines a player's ability to contest or block shots from opponents, especially near the basket."},
		{"key": "offensive_rebound", "name": "Offensive Rebound", "abbr": "OREB", "category": "Defense", "default": 58, "desc": "The Offensive Rebound attribute determines a player's ability to grab rebounds after missed shots."},
		{"key": "defensive_rebound", "name": "Defensive Rebound", "abbr": "DREB", "category": "Defense", "default": 66, "desc": "The Defensive Rebound attribute determines a player's effectiveness in securing rebounds on the defensive end."},
		{"key": "help_defense_iq", "name": "Help Defense IQ", "abbr": "HELPDIQ", "category": "Defense", "default": 74, "desc": "The Help Defense IQ attribute determines a player's ability to provide effective help on defense, such as knowing when to execute double teams or assist teammates without compromising coverage on their primary assignment."},
		{"key": "pass_perception", "name": "Pass Perception", "abbr": "PSPER", "category": "Defense", "default": 74, "desc": "The Pass Perception attribute determines a player's ability to anticipate and react to passing lanes, leading to successful disruptions of the opponent's offensive plays."},
		{"key": "defensive_consistency", "name": "Defensive Consistency", "abbr": "DCNST", "category": "Defense", "default": 76, "desc": "The Defensive Consistency attribute determines a player's ability to maintain effective defensive performance throughout the game."},

		# Athleticism (7)
		{"key": "speed", "name": "Speed", "abbr": "SPEED", "category": "Athleticism", "default": 86, "desc": "The Speed attribute affects how quickly a player can move around the court without the ball. It is essential for both offensive and defensive play, enabling players to sprint down the court during fast breaks, quickly move into position, and effectively guard opponents."},
		{"key": "agility", "name": "Agility", "abbr": "AGILITY", "category": "Athleticism", "default": 85, "desc": "The Agility attribute determines a player's defensive lateral movement, off-ball launches, and off-ball cuts."},
		{"key": "strength", "name": "Strength", "abbr": "STR", "category": "Athleticism", "default": 70, "desc": "The Strength attribute determines a player's physical power, affecting their ability to establish position, finish through contact, and hold their ground defensively. Players with higher strength can better absorb hits from defenders and finish plays in the paint, making it a critical attribute for post players and any guard or forward who drives to the basket."},
		{"key": "vertical", "name": "Vertical", "abbr": "VERT", "category": "Athleticism", "default": 88, "desc": "The Vertical attribute determines a player's leaping ability and how high they can jump. This attribute is crucial for executing dunks, blocking shots, and rebounding effectively."},
		{"key": "stamina", "name": "Stamina", "abbr": "STAM", "category": "Athleticism", "default": 88, "desc": "The Stamina attribute determines a player's ability to maintain performance over the duration of a game. It is important for assessing how long a player can effectively exert themselves before becoming fatigued, which can impact both their offensive and defensive effectiveness, including speed, strength, and most other attributes."},
		{"key": "hustle", "name": "Hustle", "abbr": "HSTL", "category": "Athleticism", "default": 86, "desc": "The Hustle attribute determines a player's effort and tenacity in making plays, particularly on defense and when going after loose balls."},
		{"key": "overall_durability", "name": "Overall Durability", "abbr": "DUR", "category": "Athleticism", "default": 85, "desc": "The Overall Durability attribute determines a player's ability to withstand physical demands throughout a game. A higher rating means that a player is less likely to suffer fatigue or injuries, which can significantly impact their effectiveness on the court."},

		# Intangibles (1)
		{"key": "intangibles", "name": "Intangibles", "abbr": "INTNGBL", "category": "Intangibles", "default": 82, "desc": "The Intangibles attribute determines a player's overall impact on the game that isn't easily quantified by standard attributes. It measures elements like a player's toughness, ability to perform under pressure, and effectiveness in clutch situations or critical possessions."},

		# Potential (1)
		{"key": "potential", "name": "Potential", "abbr": "POT", "category": "Potential", "default": 92, "desc": "The Potential attribute determines a player's maximum rating potential within the game, contingent on how effectively the player is utilized in both offensive and defensive situations. A+: 95-99, A: 90-94, A-: 85-89, B+: 80-84, B: 75-79, B-: 70-74, C+: 65-69, C: 60-64, C-: 55-59."},
	]


static func get_potential_grade(pot_val: int) -> String:
	var v: int = clampi(pot_val, MIN_RATING, MAX_RATING)
	if v >= 95:
		return "A+"
	if v >= 90:
		return "A"
	if v >= 85:
		return "A-"
	if v >= 80:
		return "B+"
	if v >= 75:
		return "B"
	if v >= 70:
		return "B-"
	if v >= 65:
		return "C+"
	if v >= 60:
		return "C"
	if v >= 55:
		return "C-"
	if v >= 50:
		return "D+"
	if v >= 40:
		return "D"
	return "F"


static func get_default_dict() -> Dictionary:
	var out: Dictionary = {}
	for def: Dictionary in get_attribute_defs():
		out[str(def["key"])] = int(def["default"])
	return out


func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for def: Dictionary in get_attribute_defs():
		var k: String = str(def["key"])
		out[k] = clampi(int(get(k)), MIN_RATING, MAX_RATING)
	return out


func apply_from_dict(d: Dictionary) -> void:
	for def: Dictionary in get_attribute_defs():
		var k: String = str(def["key"])
		if d.has(k):
			set(k, clampi(int(d[k]), MIN_RATING, MAX_RATING))


func get_category_average(category: String) -> int:
	var sum: int = 0
	var count: int = 0
	for def: Dictionary in get_attribute_defs():
		if str(def["category"]) == category:
			var k: String = str(def["key"])
			sum += clampi(int(get(k)), MIN_RATING, MAX_RATING)
			count += 1
	if count <= 0:
		return 75
	return int(roundf(float(sum) / float(count)))


func get_overall() -> int:
	var out_avg: float = float(get_category_average("Outside Scoring"))
	var in_avg: float = float(get_category_average("Inside Scoring"))
	var play_avg: float = float(get_category_average("Playmaking"))
	var def_avg: float = float(get_category_average("Defense"))
	var ath_avg: float = float(get_category_average("Athleticism"))
	var int_val: float = float(clampi(intangibles, MIN_RATING, MAX_RATING))
	var buckets: Array[float] = [out_avg, in_avg, play_avg, def_avg, ath_avg]
	buckets.sort()
	# Weighted 2K-style blend emphasizing core strengths + athleticism + intangibles.
	var weighted: float = (
		buckets[4] * 0.27
		+ buckets[3] * 0.21
		+ buckets[2] * 0.16
		+ buckets[1] * 0.12
		+ buckets[0] * 0.09
		+ int_val * 0.09
		+ maxf(float(layup), maxf(float(driving_dunk), float(three_point_shot))) * 0.06
	)
	return clampi(int(roundf(weighted + 3.0)), MIN_RATING, MAX_RATING)


static func get_presets() -> Array[Dictionary]:
	return [
		{"id": "pinoy_slasher", "label": "Pinoy Slasher (Default)"},
		{"id": "barangay_sniper", "label": "Barangay Sniper (Shooter)"},
		{"id": "paint_beast", "label": "Paint Beast (Big Man)"},
		{"id": "all_around_99", "label": "Barangay GOAT (All 99)"},
		{"id": "rookie_65", "label": "Barangay Rookie (Low)"},
	]


static func make_preset(preset_id: String) -> Dictionary:
	var d: Dictionary = get_default_dict()
	match preset_id:
		"barangay_sniper":
			d["close_shot"] = 84
			d["mid_range_shot"] = 94
			d["three_point_shot"] = 96
			d["free_throw"] = 95
			d["shot_iq"] = 90
			d["offensive_consistency"] = 92
			d["layup"] = 84
			d["standing_dunk"] = 35
			d["driving_dunk"] = 40
			d["post_hook"] = 48
			d["post_fade"] = 80
			d["post_control"] = 64
			d["draw_foul"] = 74
			d["hands"] = 88
			d["pass_accuracy"] = 86
			d["ball_handle"] = 88
			d["speed_with_ball"] = 86
			d["pass_iq"] = 86
			d["pass_vision"] = 84
			d["interior_defense"] = 52
			d["perimeter_defense"] = 76
			d["steal"] = 78
			d["block"] = 42
			d["offensive_rebound"] = 42
			d["defensive_rebound"] = 60
			d["help_defense_iq"] = 74
			d["pass_perception"] = 74
			d["defensive_consistency"] = 76
			d["speed"] = 84
			d["agility"] = 86
			d["strength"] = 56
			d["vertical"] = 65
			d["stamina"] = 92
			d["hustle"] = 84
			d["overall_durability"] = 88
			d["intangibles"] = 86
			d["potential"] = 90
		"paint_beast":
			d["close_shot"] = 92
			d["mid_range_shot"] = 68
			d["three_point_shot"] = 52
			d["free_throw"] = 68
			d["shot_iq"] = 78
			d["offensive_consistency"] = 84
			d["layup"] = 88
			d["standing_dunk"] = 96
			d["driving_dunk"] = 92
			d["post_hook"] = 90
			d["post_fade"] = 80
			d["post_control"] = 92
			d["draw_foul"] = 88
			d["hands"] = 88
			d["pass_accuracy"] = 70
			d["ball_handle"] = 62
			d["speed_with_ball"] = 60
			d["pass_iq"] = 72
			d["pass_vision"] = 66
			d["interior_defense"] = 94
			d["perimeter_defense"] = 60
			d["steal"] = 54
			d["block"] = 94
			d["offensive_rebound"] = 94
			d["defensive_rebound"] = 95
			d["help_defense_iq"] = 86
			d["pass_perception"] = 68
			d["defensive_consistency"] = 88
			d["speed"] = 68
			d["agility"] = 66
			d["strength"] = 95
			d["vertical"] = 86
			d["stamina"] = 84
			d["hustle"] = 90
			d["overall_durability"] = 90
			d["intangibles"] = 84
			d["potential"] = 91
		"all_around_99":
			for k: Variant in d.keys():
				d[k] = 99
		"rookie_65":
			d["close_shot"] = 60
			d["mid_range_shot"] = 62
			d["three_point_shot"] = 60
			d["free_throw"] = 64
			d["shot_iq"] = 60
			d["offensive_consistency"] = 58
			d["layup"] = 62
			d["standing_dunk"] = 40
			d["driving_dunk"] = 44
			d["post_hook"] = 45
			d["post_fade"] = 48
			d["post_control"] = 50
			d["draw_foul"] = 55
			d["hands"] = 62
			d["pass_accuracy"] = 62
			d["ball_handle"] = 64
			d["speed_with_ball"] = 68
			d["pass_iq"] = 60
			d["pass_vision"] = 58
			d["interior_defense"] = 52
			d["perimeter_defense"] = 58
			d["steal"] = 56
			d["block"] = 46
			d["offensive_rebound"] = 48
			d["defensive_rebound"] = 54
			d["help_defense_iq"] = 56
			d["pass_perception"] = 56
			d["defensive_consistency"] = 55
			d["speed"] = 70
			d["agility"] = 68
			d["strength"] = 58
			d["vertical"] = 60
			d["stamina"] = 72
			d["hustle"] = 68
			d["overall_durability"] = 75
			d["intangibles"] = 58
			d["potential"] = 78
		_:
			# "pinoy_slasher" uses get_default_dict()
			pass
	return d


# --- Gameplay Queries ---

func can_driving_dunk() -> bool:
	return driving_dunk >= 50 and vertical >= 45


func can_standing_dunk() -> bool:
	return standing_dunk >= 50 and vertical >= 45


func get_layup_make_chance(finish_slot_key: String) -> float:
	var rating: float = 0.0
	var bonus: float = 0.0
	match finish_slot_key:
		"layup_standing":
			rating = float(close_shot) * 0.45 + float(layup) * 0.35 + float(hands) * 0.10 + float(offensive_consistency) * 0.10
			bonus = 0.03
		"layup_floater":
			rating = float(close_shot) * 0.50 + float(layup) * 0.30 + float(hands) * 0.10 + float(offensive_consistency) * 0.10
			bonus = -0.03
		"layup_reverse":
			rating = float(layup) * 0.55 + float(agility) * 0.20 + float(hands) * 0.15 + float(offensive_consistency) * 0.10
			bonus = -0.05
		_:
			# layup_running / default
			rating = float(layup) * 0.60 + float(close_shot) * 0.15 + float(hands) * 0.15 + float(offensive_consistency) * 0.10
			bonus = 0.0
	var norm: float = clampf((rating - 25.0) / 74.0, 0.0, 1.0)
	return clampf(lerpf(0.42, 0.985, norm) + bonus, 0.25, 0.99)


func get_dunk_make_chance(is_standing: bool) -> float:
	var primary: int = standing_dunk if is_standing else driving_dunk
	var rating: float = float(primary) * 0.70 + float(vertical) * 0.20 + float(hands) * 0.10
	var norm: float = clampf((rating - 50.0) / 49.0, 0.0, 1.0)
	return clampf(lerpf(0.86, 0.998, norm), 0.55, 0.998)


func get_jump_shot_rating(is_three: bool, dist_2d: float, shot_kind: ShotSolver.ShotKind) -> float:
	var primary: float = float(mid_range_shot)
	if is_three:
		primary = float(three_point_shot)
	elif dist_2d <= 2.9:
		primary = float(close_shot)
	elif shot_kind == ShotSolver.ShotKind.FADEAWAY:
		primary = float(mid_range_shot) * 0.55 + float(post_fade) * 0.45
	return clampf(primary * 0.85 + float(offensive_consistency) * 0.15, float(MIN_RATING), float(MAX_RATING))


func get_offball_speed_mult() -> float:
	var norm: float = clampf((float(speed) - 25.0) / 74.0, 0.0, 1.0)
	return lerpf(0.76, 1.12, norm)


func get_onball_speed_mult() -> float:
	var norm: float = clampf((float(speed_with_ball) - 25.0) / 74.0, 0.0, 1.0)
	return lerpf(0.74, 1.12, norm)


func get_agility_accel_mult() -> float:
	var norm: float = clampf((float(agility) - 25.0) / 74.0, 0.0, 1.0)
	return lerpf(0.76, 1.18, norm)


func get_ball_handle_burst_mult() -> float:
	var norm: float = clampf((float(ball_handle) - 25.0) / 74.0, 0.0, 1.0)
	return lerpf(0.78, 1.16, norm)


func get_vertical_jump_mult() -> float:
	var norm: float = clampf((float(vertical) - 25.0) / 74.0, 0.0, 1.0)
	return lerpf(0.74, 1.15, norm)
