extends Control

@onready var status_label: Label = $VBox/Status
@onready var details_label: Label = $VBox/Details


func _ready() -> void:
	PoseReceiver.packet_accepted.connect(_on_packet)
	PoseReceiver.packet_rejected.connect(_on_reject)
	PoseReceiver.connection_changed.connect(_on_connection)


func _on_packet(packet: Dictionary) -> void:
	status_label.text = "Connected · seq %d · %s · %s" % [
		int(packet.get("sequence", 0)),
		str(packet.get("tracking_state", "?")),
		str(packet.get("pose_mode", "?")),
	]
	var joints: Array = packet.get("joints", [])
	details_label.text = "joints=%d accepted=%d rejected=%d" % [
		joints.size(),
		PoseReceiver.packets_accepted,
		PoseReceiver.packets_rejected,
	]


func _on_reject(reason: String) -> void:
	details_label.text = "Rejected: %s (total rejected %d)" % [reason, PoseReceiver.packets_rejected]


func _on_connection(is_connected: bool) -> void:
	if not is_connected:
		status_label.text = "Tracker disconnected (no packet < 1s)"