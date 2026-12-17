extends Node
class_name PoseUdpReceiver
## Non-blocking UDP listener for pose JSON packets on loopback.

const PosePacketParser = preload("res://scripts/pose/pose_packet_parser.gd")

@export var port: int = -1
@export var bind_address: String = ""

var _peer: PacketPeerUDP
var _started: bool = false

func _ready() -> void:
	if port < 0:
		port = GameConfig.UDP_PORT
	if bind_address.is_empty():
		bind_address = GameConfig.UDP_BIND_ADDRESS
	start_server()

func start_server() -> void:
	if _started:
		return
	_peer = PacketPeerUDP.new()
	var err := _peer.bind(port, bind_address)
	if err != OK:
		push_error("PoseUdpReceiver: bind %s:%d failed (%s)" % [bind_address, port, error_string(err)])
		return
	_started = true

func stop_server() -> void:
	if _peer:
		_peer.close()
	_started = false

func _process(_delta: float) -> void:
	if not _started or _peer == null:
		return
	while _peer.get_available_packet_count() > 0:
		var raw := _peer.get_packet()
		if raw.is_empty():
			continue
		_handle_datagram(raw)

func _handle_datagram(raw: PackedByteArray) -> void:
	var text := raw.get_string_from_utf8()
	var result: Dictionary = PosePacketParser.parse_json(text)
	var now_s: float = Time.get_ticks_usec() / 1_000_000.0
	if not result.get("ok", false):
		PoseBus._note_reject(str(result.get("reject_reason", "unknown")))
		return
	PoseBus.accept_packet(result["packet"], now_s, GameConfig.stale_threshold_ms)

func _exit_tree() -> void:
	stop_server()