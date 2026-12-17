extends Node
## Global pose stream state for UI, rig, and diagnostics.

signal pose_received(packet)
signal tracking_timeout()
signal packet_rejected(reason: String)

var last_packet = null
var last_seq: int = -1
var packets_accepted: int = 0
var packets_rejected: int = 0
var last_receive_mono_s: float = 0.0

func _mono_s() -> float:
	return Time.get_ticks_usec() / 1_000_000.0

func is_seq_newer(incoming: int, previous: int) -> bool:
	if previous < 0:
		return true
	if incoming <= previous:
		return false
	var diff: int = (incoming - previous) & 0xFFFFFFFF
	return diff > 0 and diff < 0x80000000

func accept_packet(packet, receive_mono_s: float, stale_threshold_ms: float) -> bool:
	var age_ms: float = (receive_mono_s - packet.capture_timestamp_s) * 1000.0
	if age_ms > stale_threshold_ms:
		_note_reject("stale")
		return false
	if not is_seq_newer(packet.seq, last_seq):
		_note_reject("out_of_order")
		return false
	last_seq = packet.seq
	last_packet = packet
	last_receive_mono_s = receive_mono_s
	packets_accepted += 1
	pose_received.emit(packet)
	return true

func _note_reject(reason: String) -> void:
	packets_rejected += 1
	packet_rejected.emit(reason)

func tracker_alive(now_mono_s: float, timeout_ms: float) -> bool:
	if last_receive_mono_s <= 0.0:
		return false
	var gap_ms: float = (now_mono_s - last_receive_mono_s) * 1000.0
	return gap_ms <= timeout_ms