extends SceneTree

const RoundManagerRes = preload("res://scripts/core/round_manager.gd")

func _initialize() -> void:
	var rm: Node = RoundManagerRes.new()
	rm.reset_round()
	rm.apply_damage("cpu", 30)
	if rm.cpu_health != 70:
		push_error("damage")
		quit(1)
	rm.apply_damage("cpu", 100)
	if rm.state != rm.RoundState.ROUND_OVER:
		push_error("round over")
		quit(1)
	print("test_round_manager: all passed")
	quit(0)