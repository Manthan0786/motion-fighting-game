extends Node3D

const PoseCalibrationRes = preload("res://scripts/pose/pose_calibration.gd")
const LayoutRes = preload("res://scripts/pose/pose_landmark_layout.gd")

@onready var _status: Label = %Status
@onready var _calibrate_btn: Button = %Calibrate

var _packet_times: Array[float] = []


func _ready() -> void:
	PoseBus.pose_received.connect(_on_pose)
	_calibrate_btn.pressed.connect(_on_calibrate)


func _process(_delta: float) -> void:
	_refresh(PoseBus.last_packet)


func _on_pose(packet) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	_packet_times.append(t)
	while _packet_times.size() > 0 and t - _packet_times[0] > 1.0:
		_packet_times.pop_front()
	_refresh(packet)


func _refresh(packet) -> void:
	var cal := _find_calibration()
	var cal_txt := "no — press C"
	if cal != null and cal.tracking_enabled():
		cal_txt = "yes"
	elif PoseBus.mirror_tracking_enabled:
		cal_txt = "yes"
	var joints := 0
	if packet != null:
		joints = packet.joints.size()
	var now_ns: int = Time.get_ticks_usec() * 1000
	var alive := PoseBus.tracker_alive(now_ns, GameConfig.tracker_timeout_ms)
	var rate_hz: float = PoseBus.receive_rate_hz()
	var gap_ms := 0.0
	if PoseBus.last_receive_time_ns > 0:
		gap_ms = (now_ns - PoseBus.last_receive_time_ns) / 1_000_000.0
	var sample := ""
	if packet != null and cal != null:
		var rig := LayoutRes.to_debug_rig_space(LayoutRes.packet_to_joint_positions(packet, cal))
		for jname in ["root", "spine", "left_shoulder"]:
			if rig.has(jname):
				var p: Vector3 = rig[jname]
				sample += "\n%s (%.2f, %.2f, %.2f)" % [jname, p.x, p.y, p.z]
	_status.text = (
		"seq=%s joints=%d cal=%s\n"
		+ "tracker=%s rate≈%.0f Hz gap=%.0fms\n"
		+ "Green stick = landmarks (left) vs avatar (right). C = calibrate.%s"
	) % [
		str(packet.seq) if packet != null else "-",
		joints,
		cal_txt,
		"alive" if alive and gap_ms <= 250.0 else "stale/lost",
		rate_hz,
		gap_ms,
		sample,
	]


func _on_calibrate() -> void:
	var driver := $RigAvatar/HumanoidVisual/PoseRigDriver
	if driver != null:
		driver.calibrate_from_last()
	_refresh(PoseBus.last_packet)


func _find_calibration() -> PoseCalibrationRes:
	return $RigAvatar/HumanoidVisual/PoseCalibration as PoseCalibrationRes


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_C:
		_on_calibrate()