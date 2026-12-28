extends Node
## Autoload "Net": hosting, joining, and LAN discovery over UDP broadcast.

signal games_changed
signal connected
signal connection_failed

const GAME_PORT := 8910
const DISCOVERY_PORT := 8911
const MAGIC := "DEADHOURS1"
const MAX_PLAYERS := 4

var games := {}  # ip -> {name, last_seen_msec}

var _broadcaster: PacketPeerUDP
var _listener: PacketPeerUDP
var _broadcast_timer := 0.0
var host_name := "Survivor"

var player_name := ""
var player_uid := ""  # stable per device; keys this player's saved character on the host
var last_ip := ""  # last joined host, for "Rejoin"
var notice := ""  # one-shot message for the menu (e.g. "Host disconnected")
var pending_load: Dictionary = {}  # save data the world should load when hosting


func _ready() -> void:
	multiplayer.connected_to_server.connect(func(): connected.emit())
	multiplayer.connection_failed.connect(func(): connection_failed.emit())
	_load_identity()


func _load_identity() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://player.cfg") == OK:
		player_uid = str(cfg.get_value("player", "uid", ""))
		player_name = str(cfg.get_value("player", "name", ""))
	if player_uid.is_empty():
		player_uid = "%08x%08x" % [randi(), randi()]
	if player_name.is_empty():
		player_name = "Survivor%d" % (randi() % 90 + 10)
	host_name = player_name
	save_identity()


func save_identity() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "uid", player_uid)
	cfg.set_value("player", "name", player_name)
	cfg.save("user://player.cfg")
	host_name = player_name


func host() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(GAME_PORT, MAX_PLAYERS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	stop_listening()
	_broadcaster = PacketPeerUDP.new()
	_broadcaster.set_broadcast_enabled(true)
	_broadcaster.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	return OK


func join(ip: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, GAME_PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	last_ip = ip
	stop_listening()
	return OK


func leave() -> void:
	multiplayer.multiplayer_peer = null
	if _broadcaster:
		_broadcaster.close()
		_broadcaster = null


func start_listening() -> void:
	if _listener:
		return
	_listener = PacketPeerUDP.new()
	if _listener.bind(DISCOVERY_PORT) != OK:
		_listener = null


func stop_listening() -> void:
	if _listener:
		_listener.close()
		_listener = null


func local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			out.append(a)
	return out


func _process(delta: float) -> void:
	if _broadcaster:
		_broadcast_timer -= delta
		if _broadcast_timer <= 0.0:
			_broadcast_timer = 1.0
			_broadcaster.put_packet((MAGIC + "|" + host_name).to_utf8_buffer())
	if _listener:
		var changed := false
		while _listener.get_available_packet_count() > 0:
			var ip := _listener.get_packet_ip()
			var text := _listener.get_packet().get_string_from_utf8()
			if text.begins_with(MAGIC + "|"):
				if not games.has(ip):
					changed = true
				games[ip] = {"name": text.get_slice("|", 1), "seen": Time.get_ticks_msec()}
		var now := Time.get_ticks_msec()
		for ip in games.keys():
			if now - games[ip]["seen"] > 4000:
				games.erase(ip)
				changed = true
		if changed:
			games_changed.emit()
