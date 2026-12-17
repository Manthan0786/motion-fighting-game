extends Node3D

@onready var _status: Label = %Status
@onready var _calibrate_btn: Button = %Calibrate

func _ready() -> void:
	PoseBus.pose_received.connect(_refresh)
	_calibrate_btn.pressed.connect(_on_calibrate)

func _process(_delta: float) -> void:
	_refresh(PoseBus.last_packet)

func _refresh(packet) -> void:
	var cal: Node = _find_calibration()
	var cal_txt := "yes" if cal != null and cal.calibrated else "no"
	var joints := 0
	if packet != null:
		joints = packet.joints.size()
	_status.text = "seq=%s joints=%d cal=%s blend tracking via UDP" % [
		str(packet.seq) if packet != null else "-",
		joints,
		cal_txt,
	]

func _on_calibrate() -> void:
	var humanoid := $PlaceholderHumanoid
	var driver := humanoid.get_node_or_null("PoseRigDriver")
	if driver != null:
		driver.calibrate_from_last()

func _find_calibration() -> Node:
	var humanoid := $PlaceholderHumanoid
	return humanoid.get_node_or_null("PoseCalibration")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_C:
		_on_calibrate()