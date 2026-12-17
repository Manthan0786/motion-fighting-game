extends CharacterBody3D
class_name FighterBase

@export var team: String = "player"
@export var move_speed: float = 4.0

var opponent: FighterBase = null
var blocking: bool = false
var stunned_until: float = 0.0


func _physics_process(delta: float) -> void:
	if opponent != null:
		_face_opponent()
	move_and_slide()

func is_active() -> bool:
	return RoundManager.state == RoundManager.RoundState.FIGHTING

func is_stunned() -> bool:
	return Time.get_ticks_msec() / 1000.0 < stunned_until

func apply_stun(seconds: float) -> void:
	stunned_until = Time.get_ticks_msec() / 1000.0 + seconds

func receive_hit(damage: int, _attacker: FighterBase) -> void:
	if blocking:
		damage = int(damage * 0.25)
	RoundManager.apply_damage(team, damage)
	if damage > 0:
		apply_stun(0.35)

func _face_opponent() -> void:
	if opponent == null:
		return
	var dir := opponent.global_position - global_position
	dir.y = 0
	if dir.length_squared() > 0.01:
		look_at(global_position + dir.normalized(), Vector3.UP)