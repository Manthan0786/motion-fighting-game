extends Node
## Global pose stream state for UI, rig, and diagnostics.

signal pose_received(packet)
signal packet_rejected(reason: String)

var last_packet = null
var last_seq: int = -1
var packets_accepted: int = 0
var packets_rejected: int = 0
var last_receive_time_ns: int = 0
## True after explicit mirror calibrate (`capture_now` / C) on an avatar.
var mirror_tracking_enabled: bool = false

var _receive_times_s: Array[float] = []

func is_seq_newer(incoming: int, previous: int) -> bool:
	if previous < 0:
		return true
	var diff: int = (incoming - previous) & 0xFFFFFFFF
	return diff > 0 and diff < 0x80000000

func accept_packet(packet, receive_time_ns: int, stale_threshold_ms: float) -> bool:
	var age_ms: float = (receive_time_ns - packet.capture_timestamp_ns) / 1_000_000.0
	# Swift CACurrentMediaTime (boot) vs Godot engine ticks → age often negative; only reject positive stale.
	if age_ms >= 0.0 and age_ms > stale_threshold_ms:
		_note_reject("stale")
		return false
	if not is_seq_newer(packet.seq, last_seq):
		_note_reject("out_of_order")
		return false
	last_seq = packet.seq
	last_packet = packet
	last_receive_time_ns = receive_time_ns
	packets_accepted += 1
	_record_receive_time()
	pose_received.emit(packet)
	return true


func set_mirror_tracking(enabled: bool) -> void:
	mirror_tracking_enabled = enabled


func receive_rate_hz() -> float:
	_prune_receive_times(Time.get_ticks_msec() / 1000.0)
	return float(_receive_times_s.size())


func _record_receive_time() -> void:
	var now_s: float = Time.get_ticks_msec() / 1000.0
	_prune_receive_times(now_s)
	_receive_times_s.append(now_s)


func _prune_receive_times(now_s: float) -> void:
	while _receive_times_s.size() > 0 and now_s - _receive_times_s[0] > 1.0:
		_receive_times_s.pop_front()

func _note_reject(reason: String) -> void:
	packets_rejected += 1
	packet_rejected.emit(reason)

func tracker_alive(now_ns: int, timeout_ms: float) -> bool:
	if last_receive_time_ns == 0:
		return false
	var gap_ms: float = (now_ns - last_receive_time_ns) / 1_000_000.0
	return gap_ms <= timeout_ms