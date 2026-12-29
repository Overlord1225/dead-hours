extends Node
## World/Chat: proximity chat and admin commands. The server checks every line, then sends chat only to
## players in range. The node exists on every peer so the RPC paths match.

signal message(speaker: String, peer: int, text: String)
signal notice(text: String)  # command replies and server notices, for this player only

const Chat := preload("res://scripts/chat.gd")
const Admin := preload("res://scripts/admin.gd")
const COMMAND_MAX := 200
const SERVER_NAME := "Server"

var world
var _times := {}  # peer id -> recent send times, for the rate limit


## Client entry point: chat text or a /command.
func send(text: String) -> void:
	if not text.strip_edges().is_empty():
		_submit.rpc_id(1, text)


@rpc("any_peer", "call_local", "reliable")
func _submit(text: String) -> void:
	if not multiplayer.is_server():
		return
	var peer: int = world._sender()
	var speaker: Node = world.entities.get_node_or_null(str(peer))
	if not Net.is_verified(peer) or speaker == null:
		return
	if text.strip_edges().begins_with("/"):
		var line := Chat.clean(text, COMMAND_MAX)
		if not is_admin_peer(peer) and not _allowed(peer):
			return
		_log("%s (%d): %s" % [speaker.display_name, peer, line])
		var reply := run_command(line, peer, false)
		if not reply.is_empty():
			_system.rpc_id(peer, reply)
		return
	var said := Chat.clean(text)
	if said.is_empty():
		return
	if speaker.dead:
		_system.rpc_id(peer, "You cannot talk while dead.")
		return
	if not _allowed(peer):
		return
	_log("%s (%d): %s" % [speaker.display_name, peer, said])
	for id in _listeners():
		var listener: Node = world.entities.get_node_or_null(str(id))
		if listener and Chat.in_range(speaker.position, listener.position):
			_deliver.rpc_id(id, speaker.display_name, peer, said)


func _allowed(peer: int) -> bool:
	if not _times.has(peer):
		_times[peer] = []
	if Chat.allow(_times[peer], Time.get_ticks_msec()):
		return true
	_system.rpc_id(peer, "Too many messages. Wait a few seconds.")
	return false


## Everyone in the game: ready clients, and the host player on a phone-hosted game.
func _listeners() -> Array:
	var ids: Array = world._ready_peers.keys()
	if not Net.dedicated:
		ids.append(1)
	return ids


func _log(text: String) -> void:
	if Server.active:
		Server.log_line(text)


@rpc("authority", "call_local", "reliable")
func _deliver(speaker: String, peer: int, text: String) -> void:
	message.emit(speaker, peer, text)


@rpc("authority", "call_local", "reliable")
func _system(text: String) -> void:
	notice.emit(text)


# ---------------------------------------------------------------- commands (server)

func is_admin_peer(peer: int) -> bool:
	if Net.dedicated:
		return Server.is_admin(str(Net.peer_uids.get(peer, "")))
	return peer == 1


## Runs a command line and returns the reply for the sender.
func run_command(line: String, peer: int, from_console: bool) -> String:
	return Admin.run(line, {"admin": from_console or is_admin_peer(peer), "handlers": {
		"players": _cmd_players, "save": _cmd_save, "say": _cmd_say, "time": _cmd_time,
		"weather": _cmd_weather, "stop": _cmd_stop}})


func _usage(cmd: String) -> String:
	return "Usage: %s" % Admin.COMMANDS[cmd]["usage"]


func _cmd_players(_args: Array) -> String:
	var rows: Array = []
	for id in _listeners():
		var p: Node = world.entities.get_node_or_null(str(id))
		var uid: String = Net.player_uid if id == 1 else str(Net.peer_uids.get(id, ""))
		rows.append("%d  %s  %s" % [id, p.display_name if p else "?", uid])
	return "%d player%s%s" % [rows.size(), "" if rows.size() == 1 else "s", "" if rows.is_empty() else "\n" + "\n".join(rows)]


func _cmd_save(_args: Array) -> String:
	world.save_now()
	return "Saved."


func _cmd_say(args: Array) -> String:
	var text := Chat.clean(" ".join(PackedStringArray(args)))
	if text.is_empty():
		return _usage("say")
	_log("%s: %s" % [SERVER_NAME, text])
	for id in _listeners():
		_deliver.rpc_id(id, SERVER_NAME, 0, text)
	return "Sent."


func _cmd_time(args: Array) -> String:
	var hour: String = str(args[0]) if args.size() == 1 else ""
	if not hour.is_valid_float() or hour.to_float() < 0.0 or hour.to_float() >= 24.0:
		return _usage("time")
	GameState.time = hour.to_float()
	GameState.weather_until = GameState.abs_hours() + 4.0
	_push_clock()
	return "Time set to %s." % GameState.clock_text()


func _cmd_weather(args: Array) -> String:
	var w: String = str(args[0]).to_lower() if args.size() == 1 else ""
	if not GameState.WEATHERS.has(w):
		return _usage("weather")
	GameState.weather = w
	GameState.weather_until = GameState.abs_hours() + randf_range(3.0, 8.0)
	_push_clock()
	return "Weather set to %s." % w


func _push_clock() -> void:
	GameState._sync.rpc(GameState.day, GameState.time, GameState.weather)


func _cmd_stop(_args: Array) -> String:
	if Net.dedicated:
		Server.shutdown.call_deferred("stop command")
	else:
		world.leave_game.call_deferred()
	return "Stopping."
