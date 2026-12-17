extends Node
## Round flow: health, pause, win/loss.

enum RoundState { WAITING, FIGHTING, PAUSED, ROUND_OVER }

signal health_changed(who: String, value: int)
signal round_over(winner: String)

var state: RoundState = RoundState.WAITING
var player_health: int = 100
var cpu_health: int = 100

func reset_round() -> void:
	player_health = 100
	cpu_health = 100
	state = RoundState.FIGHTING
	health_changed.emit("player", player_health)
	health_changed.emit("cpu", cpu_health)

func apply_damage(target: String, amount: int) -> void:
	if state != RoundState.FIGHTING:
		return
	if target == "player":
		player_health = maxi(0, player_health - amount)
		health_changed.emit("player", player_health)
	elif target == "cpu":
		cpu_health = maxi(0, cpu_health - amount)
		health_changed.emit("cpu", cpu_health)
	_check_over()

func _check_over() -> void:
	if player_health <= 0 or cpu_health <= 0:
		state = RoundState.ROUND_OVER
		var winner := "cpu" if player_health <= 0 else "player"
		round_over.emit(winner)

func toggle_pause() -> void:
	if state == RoundState.FIGHTING:
		state = RoundState.PAUSED
		get_tree().paused = true
	elif state == RoundState.PAUSED:
		state = RoundState.FIGHTING
		get_tree().paused = false