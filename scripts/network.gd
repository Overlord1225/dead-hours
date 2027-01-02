extends Node
## Autoload "Net": hosting, joining, and LAN discovery over UDP broadcast.

signal games_changed
signal connected
signal connection_failed
signal rejected(reason: String)
@warning_ignore("unused_signal")
signal rules_changed
signal password_needed(wrong: bool)  # client: the server asks for a password we do not have, or ours is wrong

const Rules := preload("res://scripts/server_rules.gd")
const QueryResponder := preload("res://scripts/query_responder.gd")

const GAME_PORT := 8910
const DISCOVERY_PORT := 8899  # LAN broadcast. Not the server query port (game port + 1)
const MAGIC := "DEADHOURS1"
const MAX_PLAYERS := 4
const GAME_VERSION := "1.0.0"
const PROTOCOL := 29  # raise when the network messages change in a way old clients cannot understand
const AUTH_TIMEOUT := 10.0  # a peer that has not given the password by then loses its slot

var games := {}  # ip -> {name, port, seen (msec)}

var _broadcaster: PacketPeerUDP
var _listener: PacketPeerUDP
var _broadcast_timer := 0.0
var _responder: Node  # answers the server list for a game hosted from the menu
var _max_players := MAX_PLAYERS
var host_name := "Survivor"

var player_name := ""
var player_uid := ""  # stable per device; keys this player's saved character on the host
var character: Dictionary = {}  # look and profession chosen in the Character screen (see character_data.gd)
var last_ip := ""  # last joined host, for "Rejoin"
var last_port := GAME_PORT
var recovery_code := ""  # client: sent once with the next join, "" = none
var rejoin := false  # client: the menu is to join the last host again at once
var notice := ""  # one-shot message for the menu (e.g. "Host disconnected")
var pending_load: Dictionary = {}  # save data the world should load when hosting
var client_version := GAME_VERSION  # what this client announces; tests override it
var _map_hashes := {}  # map name -> data hash
var _verified := {}  # server side: peer id -> true once the version check passed
var dedicated := false  # true when running as a headless dedicated server (no local player)
var peer_uids := {}  # server side: peer id -> that player's device uid, set when its world loads
var ready_peers := {}  # peer id -> true once the host has sent that client its world; the host shares it with the clients
var _host_port := GAME_PORT
var rules: Dictionary = Rules.DEFAULTS.duplicate()  # the live rules (see server_rules.gd), the same on every peer
var solo := false  # hosting a solo game
var password := ""  # host: players must give this to join, "" = off. Never logged or sent.
var join_password := ""  # client: what to answer with, set before join()
var _nonces := {}  # server side: peer id -> the nonce it must answer with


func _ready() -> void:
	multiplayer.connected_to_server.connect(func(): _hello.rpc_id(1, client_version, PROTOCOL))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(func(id: int):
		_nonces.erase(id)
		_verified.erase(id)
		peer_uids.erase(id)
		ready_peers.erase(id))
	multiplayer.connection_failed.connect(func(): connection_failed.emit())
	_load_identity()


func _load_identity() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://player.cfg") == OK:
		player_uid = str(cfg.get_value("player", "uid", ""))
		player_name = str(cfg.get_value("player", "name", ""))
		var parsed: Variant = JSON.parse_string(str(cfg.get_value("player", "character", "{}")))
		character = preload("res://scripts/character_data.gd").sanitize(parsed if parsed is Dictionary else {})
	if player_uid.is_empty():
		player_uid = "%08x%08x" % [randi(), randi()]
	if player_name.is_empty():
		player_name = "Survivor%d" % (randi() % 90 + 10)
	host_name = player_name
	if character.is_empty():
		character = preload("res://scripts/character_data.gd").defaults()
	save_identity()


func save_identity() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "uid", player_uid)
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "character", JSON.stringify(character))
	cfg.save("user://player.cfg")
	host_name = player_name


func host(port: int = GAME_PORT, max_players: int = MAX_PLAYERS, solo_game: bool = false) -> Error:
	var peer := ENetMultiplayerPeer.new()
	if solo_game:
		peer.set_bind_ip("127.0.0.1")  # only this device can connect
	var err := peer.create_server(port, max_players)
	if err != OK:
		return err
	_host_port = port
	multiplayer.multiplayer_peer = peer
	solo = solo_game
	stop_listening()
	if solo_game:
		return OK
	_broadcaster = PacketPeerUDP.new()
	_broadcaster.set_broadcast_enabled(true)
	_broadcaster.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	if not dedicated:  # a dedicated server makes its own (server.gd)
		_max_players = max_players
		_responder = QueryResponder.new()
		_responder.info_provider = _query_info
		add_child(_responder)
		if _responder.start(port) != OK:
			push_warning("The info query port is busy. The server list cannot show this game.")
	return OK


func _query_info() -> Dictionary:
	return {"name": host_name, "description": "", "map": GameState.map_name, "players": player_count(),
		"max_players": _max_players, "version": GAME_VERSION, "protocol": PROTOCOL, "locked": not password.is_empty(),
		"world": world_id(), "day": GameState.day}


## Host: the id of the world being played, "" while it loads.
func world_id() -> String:
	var world := get_tree().current_scene
	var id: Variant = world.get("world_id") if world else null
	return "" if id == null else str(id)


func join(ip: String, port: int = GAME_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	last_ip = ip
	last_port = port
	stop_listening()
	return OK


func leave() -> void:
	_verified.clear()
	peer_uids.clear()
	ready_peers.clear()
	_nonces.clear()
	password = ""
	rules = Rules.DEFAULTS.duplicate()
	solo = false
	multiplayer.multiplayer_peer = null
	if _broadcaster:
		_broadcaster.close()
		_broadcaster = null
	if _responder:
		_responder.free()  # now, so that the port is free for the next game
		_responder = null


## Server side: true for the host itself and for peers that passed the version check.
func is_verified(id: int) -> bool:
	return id == 1 or _verified.has(id)


## Whether a peer has the world, so that synchronizers may send to it. Peer 0 means "everybody": never.
func is_peer_ready(id: int) -> bool:
	return id == 1 or ready_peers.has(id)


## Call before adding a synchronizer to the tree. The engine tells a peer the path of a synchronizer only once.
## If the peer does not have the node by then, that copy never gets an update.
func gate_sync(sync: MultiplayerSynchronizer) -> void:
	sync.visibility_update_mode = MultiplayerSynchronizer.VISIBILITY_PROCESS_NONE  # update_syncs() does it
	sync.add_visibility_filter(is_peer_ready)
	sync.add_to_group("gated_syncs")


## Call after ready_peers has grown.
func update_syncs() -> void:
	for sync in get_tree().get_nodes_in_group("gated_syncs"):
		sync.update_visibility()


## Server side: players currently in the game (the local host player counts, a dedicated server has none).
func player_count() -> int:
	return _verified.size() + (0 if dedicated else 1)


@rpc("any_peer", "reliable")
func _hello(version: String, protocol: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != GAME_VERSION or protocol != PROTOCOL:
		reject_peer(id, "Version mismatch. The server runs %s and you have %s. Install the same version to play." % [
			GAME_VERSION, version])
		return
	if password.is_empty():
		_admit(id)
		return
	_nonces[id] = Crypto.new().generate_random_bytes(16).hex_encode()
	_secret_ask.rpc_id(id, _nonces[id])


func _admit(id: int) -> void:
	_verified[id] = true
	_accepted.rpc_id(id, GameState.map_name, map_hash(GameState.map_name))


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server() or password.is_empty():
		return
	get_tree().create_timer(AUTH_TIMEOUT).timeout.connect(func():
		if not _verified.has(id):
			_drop(id))


func _drop(id: int) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and multiplayer.get_peers().has(id):
		multiplayer.multiplayer_peer.disconnect_peer(id)


## What a client sends instead of the password. The nonce is new each time, so an overheard answer is useless.
static func password_proof(secret: String, nonce: String) -> String:
	return (nonce + ":" + secret).sha256_text()


# New RPCs here must start with "_secret_": Godot numbers RPCs by name, and 0.9.0 clients must still find
# _accepted, _hello and _rejected.
@rpc("authority", "reliable")
func _secret_ask(nonce: String) -> void:
	if join_password.is_empty():
		password_needed.emit(false)
		leave.call_deferred()
		return
	_secret_answer.rpc_id(1, password_proof(join_password, nonce))


@rpc("any_peer", "reliable")
func _secret_answer(proof: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not _nonces.has(id):
		return
	var nonce: String = _nonces[id]
	_nonces.erase(id)  # one try per nonce
	if proof == password_proof(password, nonce):
		_admit(id)
		return
	if dedicated:
		Server.log_line("Peer %d gave a wrong password." % id)
	_secret_refused.rpc_id(id)
	get_tree().create_timer(0.5).timeout.connect(_drop.bind(id))


@rpc("authority", "reliable")
func _secret_refused() -> void:
	password_needed.emit(true)
	leave.call_deferred()


## Server side: tell a client why it must go, then disconnect it.
func reject_peer(id: int, reason: String) -> void:
	_rejected.rpc_id(id, reason)
	get_tree().create_timer(0.5).timeout.connect(_drop.bind(id))


## Client side: the server says which map it runs. This client must have the same map files.
@rpc("authority", "reliable")
@warning_ignore("shadowed_global_identifier")
func _accepted(map_name: String, hash: String) -> void:
	var problem := map_problem(map_name, hash)
	if problem != "":
		_rejected(problem)
		return
	GameState.map_name = map_name
	connected.emit()


## Hash of a map's data files, cached. Empty if the map does not load.
func map_hash(map_name: String) -> String:
	if not _map_hashes.has(map_name):
		var m = preload("res://scripts/map_data.gd").load_map(map_name)
		_map_hashes[map_name] = m.data_hash if m.ok() else ""
	return _map_hashes[map_name]


## Empty if this install has the map with the same data; otherwise a message for the player.
@warning_ignore("shadowed_global_identifier")
func map_problem(map_name: String, hash: String) -> String:
	var mine := map_hash(map_name)
	if mine == "":
		return "The server runs the map '%s', which this install does not have. Update the game." % map_name
	if mine != hash:
		return "The map '%s' differs from the server's copy. Install the same version to play." % map_name
	return ""


@rpc("authority", "reliable")
func _rejected(reason: String) -> void:
	notice = reason
	rejected.emit(reason)
	leave.call_deferred()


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
			_broadcaster.put_packet(("%s|%s|%d" % [MAGIC, host_name, _host_port]).to_utf8_buffer())
	if _listener:
		var changed := false
		while _listener.get_available_packet_count() > 0:
			var text := _listener.get_packet().get_string_from_utf8()
			var ip := _listener.get_packet_ip()  # the sender of the packet just taken
			if text.begins_with(MAGIC + "|"):
				if not games.has(ip):
					changed = true
				var port := int(text.get_slice("|", 2)) if text.count("|") >= 2 else GAME_PORT
				games[ip] = {"name": text.get_slice("|", 1), "port": port if port > 0 else GAME_PORT,
					"seen": Time.get_ticks_msec()}
		var now := Time.get_ticks_msec()
		for ip in games.keys():
			if now - games[ip]["seen"] > 4000:
				games.erase(ip)
				changed = true
		if changed:
			games_changed.emit()
