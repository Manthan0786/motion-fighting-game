extends SceneTree

const Bridge = preload("res://scripts/player/pose_combat_bridge.gd")
const Cal = preload("res://scripts/pose/pose_calibration.gd")


class StubVisual extends Node3D:
	func get_calibration() -> Node:
		return get_node_or_null("PoseCalibration")


func _initialize() -> void:
	var root := Node.new()
	root.name = "Root"
	var player := Node3D.new()
	player.name = "PlayerFighter"
	var visual := StubVisual.new()
	visual.name = "HumanoidVisual"
	var cal := Cal.new()
	cal.name = "PoseCalibration"
	cal.calibrated = true
	cal.explicit_neutral_captured = true
	visual.add_child(cal)
	player.add_child(visual)
	root.add_child(player)
	var bridge := Bridge.new()
	bridge.name = "PoseCombat"
	bridge.player_path = NodePath("../PlayerFighter")
	root.add_child(bridge)
	bridge._ready()
	if bridge._calibration == null:
		push_error("combat bridge failed to autowire calibration")
		quit(1)
	if bridge._calibration != cal:
		push_error("combat bridge wired wrong calibration node")
		quit(1)
	print("test_pose_combat_calibration: all passed")
	quit(0)