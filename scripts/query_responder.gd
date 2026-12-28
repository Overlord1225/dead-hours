extends Node
## Server side of the info query: answers "DHQ1" packets on game port + 1.
## info_provider is a Callable returning the info Dictionary. Replies are throttled per address.

const ServerQuery := preload("res://scripts/server_query.gd")
const MIN_GAP_MSEC := 200

var info_provider: Callable
var _udp := PacketPeerUDP.new()
var _last := {}  # ip -> msec of last reply


func start(game_port: int) -> Error:
	return _udp.bind(ServerQuery.query_port(game_port))


func _process(_delta: float) -> void:
	if not _udp.is_bound():
		return
	var now := Time.get_ticks_msec()
	while _udp.get_available_packet_count() > 0:
		var packet := _udp.get_packet()
		var ip := _udp.get_packet_ip()
		var port := _udp.get_packet_port()
		var nonce := ServerQuery.parse_request(packet)
		if nonce.is_empty() or now - int(_last.get(ip, -MIN_GAP_MSEC)) < MIN_GAP_MSEC:
			continue
		_last[ip] = now
		_udp.set_dest_address(ip, port)
		_udp.put_packet(ServerQuery.make_reply(info_provider.call(), nonce))
	if _last.size() > 256:
		_last.clear()


func _exit_tree() -> void:
	_udp.close()
