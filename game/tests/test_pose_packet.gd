extends SceneTree

const Parser = preload("res://scripts/pose/pose_packet_parser.gd")

func _initialize() -> void:
	var failures := 0
	failures += _test_swift_minimal()
	failures += _test_bad_version()
	failures += _test_missing_field()
	failures += _test_malformed_json()
	if failures > 0:
		push_error("test_pose_packet: %d failure(s)" % failures)
		quit(1)
	else:
		print("test_pose_packet: all passed")
		quit(0)


func _test_swift_minimal() -> int:
	var json := '{"protocol_version":1,"sequence":1,"timestamp_monotonic_s":100.0,"send_timestamp_monotonic_s":100.0,"camera_unique_id":"t","pose_mode":"vision_3d","tracking_state":"tracking","calibration_applied":false,"joints":[{"name":"human_root_3D","x":0,"y":1,"z":0,"valid":true}]}'
	var r: Dictionary = Parser.parse_json(json)
	if not r["ok"]:
		push_error("swift_minimal: %s" % r["reject_reason"])
		return 1
	return 0


func _test_bad_version() -> int:
	var r: Dictionary = Parser.parse_json('{"protocol_version":2,"sequence":1,"timestamp_monotonic_s":1,"pose_mode":"vision_3d","tracking_state":"tracking","joints":[]}')
	if r["ok"]:
		push_error("bad_version should fail")
		return 1
	return 0


func _test_missing_field() -> int:
	var r: Dictionary = Parser.parse_json('{"protocol_version":1,"sequence":1}')
	if r["ok"]:
		push_error("missing_field should fail")
		return 1
	return 0


func _test_malformed_json() -> int:
	var r: Dictionary = Parser.parse_json("{")
	if r["ok"]:
		push_error("malformed should fail")
		return 1
	return 0