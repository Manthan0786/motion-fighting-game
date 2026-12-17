extends CharacterBody3D
## Rig-debug humanoid — uses shared fighter visual + pose rig.


func _ready() -> void:
	var vis := preload("res://scripts/characters/fighter_humanoid_visual.gd").new()
	vis.name = "HumanoidVisual"
	vis.enable_pose_rig = true
	vis.outfit_color = Color(0.55, 0.62, 0.78)
	vis.accent_color = Color(0.2, 0.22, 0.28)
	add_child(vis)