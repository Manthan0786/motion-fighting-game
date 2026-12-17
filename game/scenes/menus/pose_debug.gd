extends Control

@onready var status_label: Label = $VBox/Status
@onready var details_label: Label = $VBox/Details


func _ready() -> void:
	PoseBus.pose_received.connect(_on_packet)
	PoseBus.packet_rejected.connect(_on_reject)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec() / 1_000_000.0
	if not PoseBus.tracker_alive(now, GameConfig.tracker_timeout_ms):
		status_label.text = "Tracker disconnected (no packet < 1s)"


func _on_packet(packet) -> void:
	status_label.text = "Connected · seq %d · %d · %s" % [
		packet.seq,
		packet.tracking_state,
		packet.pose_mode,
	]
	details_label.text = "joints=%d accepted=%d rejected=%d" % [
		packet.joints.size(),
		PoseBus.packets_accepted,
		PoseBus.packets_rejected,
	]


func _on_reject(reason: String) -> void:
	details_label.text = "Rejected: %s (total rejected %d)" % [reason, PoseBus.packets_rejected]