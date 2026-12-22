class_name HealthComponent
extends Node
## Reusable health, damage, death, and respawn state component.

signal health_changed(current: float, maximum: float)
signal damaged(amount: float, attacker_peer_id: int)
signal died(victim_peer_id: int, attacker_peer_id: int)
signal respawned

@export var max_health: float = 100.0
@export var respawn_delay: float = 3.0

var current_health: float = 100.0
var is_dead: bool = false
var owner_peer_id: int = 1


func _ready() -> void:
	current_health = max_health
	health_changed.emit(current_health, max_health)


func take_damage(amount: float, attacker_peer_id: int = 0) -> void:
	if is_dead or amount <= 0.0:
		return

	current_health = maxf(0.0, current_health - amount)
	health_changed.emit(current_health, max_health)
	damaged.emit(amount, attacker_peer_id)

	if current_health <= 0.0:
		is_dead = true
		died.emit(owner_peer_id, attacker_peer_id)


func reset_health() -> void:
	is_dead = false
	current_health = max_health
	health_changed.emit(current_health, max_health)
	respawned.emit()
