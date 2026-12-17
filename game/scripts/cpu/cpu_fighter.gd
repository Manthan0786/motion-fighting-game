extends FighterBase

enum State { IDLE, APPROACH, ATTACK, DEFEND, RECOVER, STUNNED, DEFEATED }

@export var preferred_distance: float = 2.2
@export var reaction_delay: float = 0.35

var _state: State = State.IDLE
var _timer: float = 0.0
var _rng := RandomNumberGenerator.new()

@onready var _punch_box: Area3D = $AttackPivot/PunchHitbox

func _ready() -> void:
	_rng.randomize()
	RoundManager.health_changed.connect(_on_health)

func _physics_process(delta: float) -> void:
	if RoundManager.cpu_health <= 0:
		_state = State.DEFEATED
	if is_stunned():
		_state = State.STUNNED
	_tick_state(delta)
	super._physics_process(delta)

func _tick_state(delta: float) -> void:
	_timer -= delta
	match _state:
		State.IDLE, State.RECOVER:
			velocity = Vector3.ZERO
			if _timer <= 0.0:
				_state = State.APPROACH
		State.APPROACH:
			_move_toward_opponent(delta)
			if _distance_to_opponent() <= preferred_distance:
				if _timer <= 0.0 and _rng.randf() > 0.35:
					_state = State.ATTACK
					_timer = 0.0
				else:
					_state = State.DEFEND
					_timer = reaction_delay
		State.DEFEND:
			velocity = Vector3.ZERO
			blocking = true
			if _timer <= 0.0:
				blocking = false
				_state = State.RECOVER
				_timer = 0.4
		State.ATTACK:
			velocity = Vector3.ZERO
			blocking = false
			_state = State.RECOVER
			_timer = 0.7
			_do_punch()
		State.STUNNED:
			velocity = Vector3.ZERO
			blocking = false
			if not is_stunned():
				_state = State.RECOVER
				_timer = 0.3
		State.DEFEATED:
			velocity = Vector3.ZERO

func _distance_to_opponent() -> float:
	if opponent == null:
		return 999.0
	return global_position.distance_to(opponent.global_position)

func _move_toward_opponent(_delta: float) -> void:
	if opponent == null:
		return
	var dir := opponent.global_position - global_position
	dir.y = 0
	if dir.length_squared() < 0.01:
		velocity = Vector3.ZERO
		return
	velocity = dir.normalized() * move_speed * 0.75

func _do_punch() -> void:
	if _punch_box.has_method("set_active"):
		_punch_box.set_active(true)
		await get_tree().create_timer(0.12).timeout
		_punch_box.set_active(false)

func _on_health(who: String, value: int) -> void:
	if who == team and value <= 0:
		_state = State.DEFEATED