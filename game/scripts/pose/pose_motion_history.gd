extends RefCounted
## Ring buffer of joint snapshots for velocity-based classification.

var _frames: Array[Dictionary] = []
var _max_frames: int = 12

func push(positions: Dictionary, time_s: float) -> void:
	_frames.append({"t": time_s, "p": positions.duplicate(true)})
	while _frames.size() > _max_frames:
		_frames.pop_front()

func velocity(joint: String, window_s: float) -> Vector3:
	if _frames.size() < 2:
		return Vector3.ZERO
	var newest = _frames.back()
	var newest_t: float = newest["t"]
	var newest_p: Vector3 = newest["p"].get(joint, Vector3.ZERO)
	for i in range(_frames.size() - 2, -1, -1):
		var f = _frames[i]
		var dt: float = newest_t - f["t"]
		if dt >= window_s:
			var old_p: Vector3 = f["p"].get(joint, Vector3.ZERO)
			return (newest_p - old_p) / dt
	return Vector3.ZERO

func height_delta(joint: String, window_s: float) -> float:
	var v := velocity(joint, window_s)
	return v.y * window_s