extends CanvasLayer

@onready var _label: Label = $Panel/Label
var _visible: bool = false

func _ready() -> void:
	visible = GameConfig.debug_overlay_enabled
	_visible = visible
	var tracker := get_node_or_null("/root/LatencyTracker")
	if tracker:
		tracker.stats_updated.connect(_on_stats)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F3:
		_visible = not _visible
		visible = _visible

func _on_stats(median_ms: float, p95_ms: float, rate_hz: float, fps: float) -> void:
	var alive := PoseBus.tracker_alive(Time.get_ticks_usec() / 1_000_000.0, GameConfig.tracker_timeout_ms)
	_label.text = "Debug (F3)\nPose median=%.1f ms p95=%.1f ms\nRate=%.1f Hz  FPS=%.0f\nTracker=%s  rej=%d" % [
		median_ms, p95_ms, rate_hz, fps,
		"alive" if alive else "lost",
		PoseBus.packets_rejected,
	]