extends SceneTree

const Parser = preload("res://scripts/pose/pose_packet_parser.gd")

func _initialize() -> void:
	var failures := 0
	failures += _test_valid_minimal()
	failures += _test_bad_version()
	failures += _test_missing_field()
	failures += _test_malformed_json()
	if failures > 0:
		push_error("test_pose_packet: %d failure(s)" % failures)
		quit(1)
	else:
		print("test_pose_packet: all passed")
		quit(0)


func _test_valid_minimal() -> int:
	var json := '{"version":1,"seq":1,"capture_timestamp_ns":100,"send_timestamp_ns":110,"camera_id":"t","pose_mode":"vision_3d","tracking_state":"ok","joints":{"left_shoulder":{"x":0,"y":1,"z":0,"valid":true}}}'
	var r: Dictionary = Parser.parse_json(json)
	if not r["ok"]:
		push_error("valid_minimal: %s" % r["reject_reason"])
		return 1
	return 0


func _test_bad_version() -> int:
	var r: Dictionary = Parser.parse_json('{"version":2,"seq":1,"capture_timestamp_ns":1,"send_timestamp_ns":1,"camera_id":"t","pose_mode":"vision_3d","tracking_state":"ok","joints":{}}')
	if r["ok"]:
		push_error("bad_version should fail")
		return 1
	return 0


func _test_missing_field() -> int:
	var r: Dictionary = Parser.parse_json('{"version":1,"seq":1}')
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