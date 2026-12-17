class_name PosePacket
extends RefCounted
## Parsed pose datagram (see docs/UDP_PROTOCOL.md).

const PROTOCOL_VERSION: int = 1

enum TrackingState { OK, DEGRADED, LOST, UNKNOWN }

var version: int = 0
var seq: int = 0
var capture_timestamp_s: float = 0.0
var send_timestamp_s: float = 0.0
var capture_timestamp_ns: int = 0  ## derived for latency display
var send_timestamp_ns: int = 0
var camera_id: String = ""
var pose_mode: String = ""
var tracking_state: TrackingState = TrackingState.UNKNOWN
var calibration_applied: bool = false
var joints: Dictionary = {}  # name -> {x,y,z,valid,confidence?}

static func tracking_state_from_string(s: String) -> TrackingState:
	match s:
		"ok", "tracking":
			return TrackingState.OK
		"degraded":
			return TrackingState.DEGRADED
		"lost":
			return TrackingState.LOST
		_:
			return TrackingState.UNKNOWN