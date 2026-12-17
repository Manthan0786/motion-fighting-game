extends Area3D
## Active only during attacks; damages opponent hurtboxes.

@export var damage: int = 12
@export var owner_team: String = "player"

var active: bool = false

func _ready() -> void:
	monitoring = false
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func set_active(on: bool) -> void:
	active = on
	monitoring = on

func _on_area_entered(area: Area3D) -> void:
	if not active:
		return
	if area.name != "Hurtbox":
		return
	var fighter := area.get_parent() as FighterBase
	if fighter == null or fighter.team == owner_team:
		return
	fighter.receive_hit(damage, null)
	set_active(false)

func _on_body_entered(_body: Node3D) -> void:
	pass