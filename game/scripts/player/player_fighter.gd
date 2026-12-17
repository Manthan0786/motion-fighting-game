extends FighterBase

@export var keyboard_only: bool = true  ## false = motion classifier drives attacks

var _attack_cooldown: float = 0.0

@onready var _punch_box: Area3D = $AttackPivot/PunchHitbox
@onready var _kick_box: Area3D = $AttackPivot/KickHitbox

func _physics_process(delta: float) -> void:
	if not is_active() or is_stunned():
		velocity = Vector3.ZERO
		super._physics_process(delta)
		return
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	var input_dir := Vector3.ZERO
	if Input.is_action_pressed("kb_move_left"):
		input_dir.x -= 1
	if Input.is_action_pressed("kb_move_right"):
		input_dir.x += 1
	if Input.is_action_pressed("kb_move_forward"):
		input_dir.z -= 1
	if Input.is_action_pressed("kb_move_back"):
		input_dir.z += 1
	input_dir = input_dir.normalized()
	velocity = input_dir * move_speed
	blocking = Input.is_action_pressed("kb_block")
	if keyboard_only and _attack_cooldown <= 0.0:
		if Input.is_action_just_pressed("kb_punch"):
			trigger_attack(_punch_box, 0.45)
		elif Input.is_action_just_pressed("kb_kick"):
			trigger_attack(_kick_box, 0.55)
	super._physics_process(delta)

func trigger_attack(box: Area3D, cd: float) -> void:
	_attack_cooldown = cd
	if box.has_method("set_active"):
		box.set_active(true)
		await get_tree().create_timer(0.12).timeout
		box.set_active(false)