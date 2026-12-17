extends Node
## Receives versioned pose packets from the Swift tracker over localhost UDP.

const PROTOCOL_VERSION := 1
const PORT := 49377
const MAX_PACKET_AGE_S := 0.25
const DISCONNECT_TIMEOUT_S := 1.0

var _peer: PacketPeerUDP
var _last_sequence: int = -1
var _last_receive_mono: float = -1.0
var last_packet: Dictionary = {}
var connected: bool = false
var packets_accepted: int = 0
var packets_rejected: int = 0
var last_reject_reason: String = ""

signal packet_accepted(packet: Dictionary)
signal packet_rejected(reason: String)
signal connection_changed(is_connected: bool)


func _ready() -> void:
	_peer = PacketPeerUDP.new()
	var err := _peer.bind(PORT, "127.0.0.1")
	if err != OK:
		push_error("PoseReceiver failed to bind UDP %d: %s" % [PORT, err])
	set_process(true)


func _process(delta: float) -> void:
	while _peer.get_available_packet_count() > 0:
		var raw: String = _peer.get_packet().get_string_from_utf8()
		_handle_raw(raw)

	var now := Time.get_ticks_usec() / 1_000_000.0
	var was_connected := connected
	if _last_receive_mono < 0.0:
		connected = false
	elif now - _last_receive_mono > DISCONNECT_TIMEOUT_S:
		connected = false
	else:
		connected = true
	if was_connected != connected:
		connection_changed.emit(connected)


func _handle_raw(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		_reject("invalid_json")
		return
	var packet: Dictionary = parsed
	if int(packet.get("protocol_version", -1)) != PROTOCOL_VERSION:
		_reject("bad_protocol_version")
		return

	var seq := int(packet.get("sequence", -1))
	if seq <= _last_sequence:
		_reject("stale_sequence")
		return

	var ts := float(packet.get("timestamp_monotonic_s", -1.0))
	var now := Time.get_ticks_usec() / 1_000_000.0
	if ts > 0.0 and now - ts > MAX_PACKET_AGE_S:
		_reject("stale_timestamp")
		return

	if not packet.has("pose_mode") or not packet.has("tracking_state"):
		_reject("missing_fields")
		return

	_last_sequence = seq
	_last_receive_mono = now
	last_packet = packet
	packets_accepted += 1
	packet_accepted.emit(packet)


func _reject(reason: String) -> void:
	packets_rejected += 1
	last_reject_reason = reason
	packet_rejected.emit(reason)