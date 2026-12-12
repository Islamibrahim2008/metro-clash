extends Node
## Global game state (autoload: GameState)

signal health_changed(current: int, maximum: int)
signal coins_changed(total: int)
signal player_died

var max_health: int = 100
var health: int = 100
var coins: int = 0
var checkpoint_pos: Vector3 = Vector3.ZERO
var has_checkpoint: bool = false
var _stopping: bool = false


func damage(amount: int) -> void:
	if health <= 0:
		return
	health = max(health - amount, 0)
	health_changed.emit(health, max_health)
	if health == 0:
		player_died.emit()


func heal(amount: int) -> void:
	health = min(health + amount, max_health)
	health_changed.emit(health, max_health)


func add_coins(amount: int) -> void:
	coins += amount
	coins_changed.emit(coins)


func set_checkpoint(pos: Vector3) -> void:
	checkpoint_pos = pos
	has_checkpoint = true


func revive() -> void:
	health = max_health
	health_changed.emit(health, max_health)


## Short freeze-frame on impact (real-time seconds).
func hit_stop(t: float) -> void:
	if _stopping or t <= 0.0:
		return
	_stopping = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(t, true, false, true).timeout
	Engine.time_scale = 1.0
	_stopping = false


func reset() -> void:
	health = max_health
	coins = 0
	has_checkpoint = false
	health_changed.emit(health, max_health)
	coins_changed.emit(coins)
