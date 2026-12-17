extends Control

func _ready() -> void:
	$VBox/KeyboardFight.pressed.connect(_start_arena)
	$VBox/MotionFight.pressed.connect(_start_motion_arena)
	$VBox/Training.pressed.connect(_start_training)
	$VBox/RigDebug.pressed.connect(_start_rig)

func _start_arena() -> void:
	get_tree().change_scene_to_file("res://scenes/arena/arena.tscn")

func _start_motion_arena() -> void:
	get_tree().change_scene_to_file("res://scenes/arena/motion_arena.tscn")

func _start_training() -> void:
	get_tree().change_scene_to_file("res://scenes/training/training_mode.tscn")

func _start_rig() -> void:
	get_tree().change_scene_to_file("res://scenes/menus/rig_debug.tscn")