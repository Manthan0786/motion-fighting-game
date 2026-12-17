extends Control

@onready var _status: Label = $VBox/Status
@onready var _stats: Label = $VBox/Stats

func _ready() -> void:
	PoseBus.pose_received.connect(_on_pose)
	PoseBus.packet_rejected.connect(_on_reject)

func _on_pose(packet) -> void:
	_status.text = "Last: seq=%d mode=%s state=%d joints=%d" % [
		packet.seq, packet.pose_mode, packet.tracking_state, packet.joints.size()
	]

func _process(_delta: float) -> void:
	var now_s := Time.get_ticks_usec() / 1_000_000.0
	var alive := PoseBus.tracker_alive(now_s, GameConfig.tracker_timeout_ms)
	_stats.text = "accepted=%d rejected=%d tracker=%s" % [
		PoseBus.packets_accepted,
		PoseBus.packets_rejected,
		"alive" if alive else "timeout"
	]

func _on_reject(reason: String) -> void:
	_status.text = "Rejected: %s" % reason