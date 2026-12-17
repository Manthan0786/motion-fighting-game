extends Node
## Rolling latency stats for accepted pose packets.

signal stats_updated(median_ms: float, p95_ms: float, rate_hz: float, fps: float)

const MAX_SAMPLES := 240

var _samples_ms: Array[float] = []
var _packet_times_s: Array[float] = []
var _last_report_s: float = 0.0

func _ready() -> void:
	PoseBus.pose_received.connect(_on_pose)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_report_s < 0.5:
		return
	_last_report_s = now
	_emit_stats()

func _on_pose(packet) -> void:
	var now_ns: int = Time.get_ticks_usec() * 1000
	var ms: float = (now_ns - packet.capture_timestamp_ns) / 1_000_000.0
	if ms < 0.0 or ms > 2000.0:
		return
	_samples_ms.append(ms)
	while _samples_ms.size() > MAX_SAMPLES:
		_samples_ms.pop_front()
	_packet_times_s.append(Time.get_ticks_msec() / 1000.0)
	while _packet_times_s.size() > MAX_SAMPLES:
		_packet_times_s.pop_front()

func _emit_stats() -> void:
	var median := 0.0
	var p95 := 0.0
	if _samples_ms.size() > 0:
		var sorted := _samples_ms.duplicate()
		sorted.sort()
		median = sorted[sorted.size() / 2]
		var p95_i := int(float(sorted.size()) * 0.95)
		p95_i = clampi(p95_i, 0, sorted.size() - 1)
		p95 = sorted[p95_i]
	var rate := 0.0
	if _packet_times_s.size() >= 2:
		var span: float = _packet_times_s.back() - _packet_times_s[0]
		if span > 0.0:
			rate = float(_packet_times_s.size() - 1) / span
	var fps := Engine.get_frames_per_second()
	stats_updated.emit(median, p95, rate, fps)