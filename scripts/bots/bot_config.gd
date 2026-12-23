class_name BotConfig
extends Resource
## Configuration profile for offline AI bot behavior and difficulty scaling.

enum Difficulty {
	EASY,
	MEDIUM,
	HARD,
}

@export var difficulty: Difficulty = Difficulty.MEDIUM
@export var patrol_speed_scale: float = 0.78
@export var detection_range: float = 28.0
@export var reaction_interval: float = 0.32
@export var retreat_health_ratio: float = 0.25
@export var respawn_delay: float = 3.5
@export var fire_interval: float = 0.72
@export var aim_jitter: float = 0.35
@export var attack_range: float = 24.0
@export var aggression: float = 0.85


static func from_string(diff_name: String) -> Difficulty:
	match diff_name.to_lower().strip_edges():
		"easy":
			return Difficulty.EASY
		"hard":
			return Difficulty.HARD
		_:
			return Difficulty.MEDIUM


static func create_preset(diff: Difficulty) -> BotConfig:
	var cfg := BotConfig.new()
	cfg.difficulty = diff
	match diff:
		Difficulty.EASY:
			cfg.patrol_speed_scale = 0.65
			cfg.detection_range = 20.0
			cfg.reaction_interval = 0.55
			cfg.retreat_health_ratio = 0.35
			cfg.fire_interval = 1.15
			cfg.aim_jitter = 0.65
			cfg.attack_range = 19.0
			cfg.aggression = 0.60
		Difficulty.HARD:
			cfg.patrol_speed_scale = 0.92
			cfg.detection_range = 36.0
			cfg.reaction_interval = 0.18
			cfg.retreat_health_ratio = 0.18
			cfg.fire_interval = 0.48
			cfg.aim_jitter = 0.18
			cfg.attack_range = 29.0
			cfg.aggression = 1.0
		_:
			cfg.patrol_speed_scale = 0.78
			cfg.detection_range = 28.0
			cfg.reaction_interval = 0.32
			cfg.retreat_health_ratio = 0.25
			cfg.fire_interval = 0.72
			cfg.aim_jitter = 0.35
			cfg.attack_range = 24.0
			cfg.aggression = 0.85
	return cfg
