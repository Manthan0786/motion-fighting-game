extends CanvasLayer

@onready var _player_bar: ProgressBar = %PlayerHealth
@onready var _cpu_bar: ProgressBar = %CpuHealth
@onready var _status: Label = %RoundStatus

func _ready() -> void:
	RoundManager.health_changed.connect(_on_health)
	RoundManager.round_over.connect(_on_round_over)
	_on_health("player", RoundManager.player_health)
	_on_health("cpu", RoundManager.cpu_health)

func _on_health(who: String, value: int) -> void:
	if who == "player":
		_player_bar.value = value
	elif who == "cpu":
		_cpu_bar.value = value

func _on_round_over(winner: String) -> void:
	_status.text = "Round over — %s wins (R restart)" % winner

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		if RoundManager.state == RoundManager.RoundState.ROUND_OVER:
			get_tree().reload_current_scene()