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
	var p := {"udp": udp, "nonce": nonce, "sent": now, "resent": false, "port": ServerQuery.query_port(port)}
	if not host.is_valid_ip_address():  # a name: a UDP socket takes only an address, so look it up first
		p["dns"] = IP.resolve_hostname_queue_item(host, IP.TYPE_IPV4)
		_pending[key] = p
	elif _send_first(p, host):
		_pending[key] = p
	else:
		result.emit.call_deferred(key, {})
	return key


func _send_first(p: Dictionary, ip: String) -> bool:
	if p["udp"].connect_to_host(ip, p["port"]) != OK:
		return false
	p["sent"] = Time.get_ticks_msec()
	p["udp"].put_packet(ServerQuery.make_request(p["nonce"]))
	return true


## Waits for the lookup of a host name. Keeps the probe pending, or ends it.
func _resolve(key: String, p: Dictionary, now: int) -> void:
	var status := IP.get_resolve_item_status(p["dns"])
	if status == IP.RESOLVER_STATUS_WAITING and now - int(p["sent"]) <= TIMEOUT_MSEC:
		return
	var ip := IP.get_resolve_item_address(p["dns"]) if status == IP.RESOLVER_STATUS_DONE else ""
	IP.erase_resolve_item(p["dns"])
	p.erase("dns")
	if ip.is_empty() or not _send_first(p, ip):
		_finish(key, {})


func cancel_all() -> void:
	for key in _pending:
		if _pending[key].has("dns"):
			IP.erase_resolve_item(_pending[key]["dns"])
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
		if p.has("dns"):
			_resolve(key, p, now)
			continue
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
