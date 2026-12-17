extends Node3D

@onready var _player: FighterBase = $PlayerFighter
@onready var _cpu: FighterBase = $CpuFighter

func _ready() -> void:
	_player.opponent = _cpu
	_cpu.opponent = _player
	_player.team = "player"
	_cpu.team = "cpu"
	RoundManager.reset_round()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("kb_pause"):
		RoundManager.toggle_pause()