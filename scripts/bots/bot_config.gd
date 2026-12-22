class_name BotConfig
extends Resource
## Configuration profile for offline AI bot behavior and difficulty scaling.

enum Difficulty {
	EASY,
	MEDIUM,
	HARD,
}

@export var difficulty: Difficulty = Difficulty.MEDIUM
@export var patrol_speed_scale: float = 0.75
@export var detection_range: float = 28.0
@export var reaction_interval: float = 0.35
@export var retreat_health_ratio: float = 0.25
@export var respawn_delay: float = 3.5
