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

func _on_pose(_packet) -> void:
	var now_s: float = Time.get_ticks_msec() / 1000.0
	_packet_times_s.append(now_s)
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
	var rate: float = PoseBus.receive_rate_hz()
	var fps := Engine.get_frames_per_second()
	stats_updated.emit(median, p95, rate, fps)