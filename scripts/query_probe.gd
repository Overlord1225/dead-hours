extends Node
## Client side of the info query. probe(host, port) starts a query; `result` fires once per probe with
## the server info (plus "ping" in ms), or {} when the server did not answer in time.

signal result(key: String, info: Dictionary)

const ServerQuery := preload("res://scripts/server_query.gd")
const TIMEOUT_MSEC := 2500
const RESEND_MSEC := 900

var _pending := {}  # key -> {udp, nonce, sent, resent}


static func key_of(host: String, port: int) -> String:
	return "%s:%d" % [host, port]


## Starts a query for the server at its GAME port. Returns the key used in `result`.
func probe(host: String, port: int) -> String:
	var key := key_of(host, port)
	if _pending.has(key):
		return key
	var udp := PacketPeerUDP.new()
	var nonce := "%08x" % randi()
	var now := Time.get_ticks_msec()
	if udp.connect_to_host(host, ServerQuery.query_port(port)) != OK:
		result.emit.call_deferred(key, {})
		return key
	udp.put_packet(ServerQuery.make_request(nonce))
	_pending[key] = {"udp": udp, "nonce": nonce, "sent": now, "resent": false}
	return key


func cancel_all() -> void:
	for key in _pending:
		_pending[key]["udp"].close()
	_pending.clear()


func _process(_delta: float) -> void:
	if _pending.is_empty():
		return
	var now := Time.get_ticks_msec()
	for key in _pending.keys():
		var p: Dictionary = _pending[key]
		var udp: PacketPeerUDP = p["udp"]
		var done := false
		while udp.get_available_packet_count() > 0:
			var info := ServerQuery.parse_reply(udp.get_packet(), p["nonce"])
			if not info.is_empty():
				info["ping"] = now - int(p["sent"])
				_finish(key, info)
				done = true
				break
		if done:
			continue
		if not p["resent"] and now - int(p["sent"]) > RESEND_MSEC:
			p["resent"] = true
			udp.put_packet(ServerQuery.make_request(p["nonce"]))
		if now - int(p["sent"]) > TIMEOUT_MSEC:
			_finish(key, {})


func _finish(key: String, info: Dictionary) -> void:
	var p: Dictionary = _pending[key]
	p["udp"].close()
	_pending.erase(key)
	result.emit(key, info)


func _exit_tree() -> void:
	cancel_all()
