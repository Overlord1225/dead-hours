extends Node
## World/Chat: chat and admin commands. The server checks every line, then sends chat to every player.
## The node exists on every peer so the RPC paths match.

signal message(speaker: String, peer: int, text: String)
signal notice(text: String)  # command replies and server notices, for this player only

const Chat := preload("res://scripts/chat.gd")
const Admin := preload("res://scripts/admin.gd")
const Moderation := preload("res://scripts/moderation.gd")
const Rules := preload("res://scripts/server_rules.gd")
const TP_DISTANCE := 1.5
const COMMAND_MAX := 200
const SERVER_NAME := "[SERVER]"  # player names cannot contain brackets
const REFUSED_MAX := 20  # players the whitelist turned away that /whitelist add can still find by name

var world
var _times := {}  # peer id -> recent send times, for the rate limit
var _bans  # server only: moderation.gd
var _listed  # server only: moderation.gd, the whitelist
var _refused := {}  # server only: uid -> name, oldest first


func _ready() -> void:
	if multiplayer.is_server():
		_bans = Moderation.new(SaveSystem.lists_dir())
		_listed = Moderation.new(SaveSystem.lists_dir(), "whitelist.json", "whitelist")
		for list in [_bans, _listed]:
			if list.warning != "":
				push_warning(list.warning)
				_log(list.warning)


func is_banned(uid: String) -> bool:
	return _bans != null and _bans.has(uid)


## The whitelist: everyone when it is off, else admins and listed players. The local host never asks.
func may_join(uid: String) -> bool:
	return not Net.rules["whitelist"] or (Net.dedicated and Server.is_admin(uid)) or (_listed != null and _listed.has(uid))


## Keeps a player the whitelist turned away, so that an admin can add them by name. Both values come from the client.
func note_refused(uid: String, name: String) -> void:
	uid = Chat.clean(uid, 64)
	name = Chat.clean_name(name)
	_refused.erase(uid)  # so that it moves to the end
	_refused[uid] = name
	while _refused.size() > REFUSED_MAX:
		_refused.erase(_refused.keys()[0])
	_log("Refused %s (%s): not on the whitelist." % [name, uid])
	if not Net.dedicated:
		_system.rpc_id(1, "%s tried to join and is not on the whitelist. Let them in with /whitelist add %s" % [name, name])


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
		_log("%s (%d): %s" % [Chat.clean_name(speaker.display_name), peer, line])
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
	_log("%s (%d): %s" % [Chat.clean_name(speaker.display_name), peer, said])
	for id in _listeners():
		_deliver.rpc_id(id, Chat.clean_name(speaker.display_name), peer, said)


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
	var body: Node = world.entities.get_node_or_null(str(peer))  # peer 0 is the server: no body
	if body:
		body.show_bubble(text)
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
		"weather": _cmd_weather, "stop": _cmd_stop, "unban": _cmd_unban, "whitelist": _cmd_whitelist,
		"revive": _cmd_revive, "kick": _cmd_kick.bind(peer), "ban": _cmd_ban.bind(peer), "tp": _cmd_tp.bind(peer),
		"respawn": _cmd_rule.bind("respawn", peer), "difficulty": _cmd_rule.bind("difficulty", peer),
		"sight": _cmd_rule.bind("sight", peer), "hearing": _cmd_rule.bind("hearing", peer),
		"memory": _cmd_rule.bind("memory", peer),
		"keepinventory": _cmd_rule.bind("keep_inventory", peer), "pvp": _cmd_rule.bind("pvp", peer)}})


func _usage(cmd: String) -> String:
	return "Usage: %s" % Admin.COMMANDS[cmd]["usage"]


func _cmd_players(_args: Array) -> String:
	var rows: Array = []
	for id in _listeners():
		var p: Node = world.entities.get_node_or_null(str(id))
		var uid: String = Net.player_uid if id == 1 else str(Net.peer_uids.get(id, ""))
		rows.append("#%d  %s  %s" % [id, Chat.clean_name(p.display_name) if p else "?", uid])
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
	GameState.weather_until = GameState.abs_hours() + GameState.spell_hours(GameState.weather)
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


func _cmd_revive(args: Array) -> String:
	if Net.solo:
		return "This setting is for local and server games."
	if args.is_empty():
		return _usage("revive")
	var found := Chat.find_player(args, world.fallen)
	if found.has("error"):
		var name := " ".join(PackedStringArray(args))
		return "No dead player called %s." % name if str(found["error"]).begins_with("No player") else str(found["error"])
	world.revive(found["uid"])
	return "Revived %s." % found["name"]


## /respawn, /difficulty, /sight, /hearing, /memory, /keepinventory and /pvp. Everyone else is told about a change.
func _cmd_rule(args: Array, key: String, sender: int) -> String:
	var cmd := key.replace("_", "")
	if Net.solo and key != "difficulty":
		return "This setting is for local and server games."
	if args.is_empty():
		return "%s %s" % [Rules.text(key, Net.rules), _usage(cmd)]
	var value: Variant = null
	if args.size() == 1:
		if not Rules.CHOICES.has(key):
			value = Rules.on_off(str(args[0]))
		elif Rules.CHOICES[key].has(Rules.word(key, str(args[0]))):
			value = Rules.word(key, str(args[0]))
	if value == null:
		return _usage(cmd)
	if Net.solo and Net.rules["difficulty"] == "hardcore":
		return "A hardcore world stays hardcore."
	world.set_rule(key, value)
	if Net.solo:  # a solo game has permadeath on hardcore only
		world.set_rule("respawn", Net.rules["difficulty"] != "hardcore")
	var said := Rules.text(key, Net.rules)
	if key == "respawn" and value:
		if not Net.rules["respawn"]:
			return "Difficulty is hardcore, which is always permadeath."
		said = "Warning: permadeath is now OFF. Dead players come back."
	for id in _listeners():
		if id != sender:
			_system.rpc_id(id, said)
	return said


# ---------------------------------------------------------------- player commands (server)

func _names() -> Dictionary:
	var names := {}
	for id in _listeners():
		var p: Node = world.entities.get_node_or_null(str(id))
		if p:
			names[id] = Chat.clean_name(p.display_name)
	return names


## The player that kick or ban acts on: {"peer", "name"}, or {"error"}.
func _removable(args: Array, sender: int, cmd: String) -> Dictionary:
	var names := _names()
	var found := Chat.take_name(args, names)
	if found.has("error"):
		return {"error": found["error"] if not args.is_empty() else _usage(cmd)}
	var peer: int = found["peer"]
	if found["used"] != args.size():
		return {"error": _usage(cmd)}
	if peer == sender:
		return {"error": "You cannot %s yourself." % cmd}
	if peer == 1:
		return {"error": "You cannot %s the host." % cmd}
	return {"peer": peer, "name": names[peer]}


func _cmd_kick(args: Array, sender: int) -> String:
	var who := _removable(args, sender, "kick")
	if who.has("error"):
		return who["error"]
	Net.reject_peer(who["peer"], "You were kicked from the server.")
	return "Kicked %s." % who["name"]


func _cmd_ban(args: Array, sender: int) -> String:
	var who := _removable(args, sender, "ban")
	if who.has("error"):
		return who["error"]
	var uid := str(Net.peer_uids.get(who["peer"], ""))
	if uid.is_empty():
		return "%s has not finished joining. Try again." % who["name"]
	_bans.add(uid, who["name"])
	Net.reject_peer(who["peer"], "You are banned from this server.")
	return "Banned %s." % who["name"]


func _cmd_unban(args: Array) -> String:
	if args.is_empty():
		return _usage("unban")
	var who := " ".join(PackedStringArray(args))
	return "Unbanned %s." % who if _bans.remove(who) else "%s is not on the ban list." % who


## /whitelist add <player> takes a connected player, one the whitelist turned away, or a device id.
func _cmd_whitelist(args: Array) -> String:
	if Net.solo:
		return "This setting is for local and server games."
	var action := str(args[0]).to_lower() if not args.is_empty() else ""
	if args.size() < 2 or not action in ["add", "remove"]:
		return _usage("whitelist")
	var rest := args.slice(1)
	var wanted := " ".join(PackedStringArray(rest))
	if action == "remove":
		return "Removed %s. Use /kick if they should leave now." % wanted if _listed.remove(wanted) else "%s is not on the whitelist." % wanted
	var known := _refused.duplicate()
	for id in _listeners():
		var p: Node = world.entities.get_node_or_null(str(id))
		var uid: String = Net.player_uid if id == 1 else str(Net.peer_uids.get(id, ""))
		if p and not uid.is_empty():
			known[uid] = Chat.clean_name(p.display_name)
	var found := Chat.find_player(rest, known)
	if found.has("error"):
		if wanted.length() == 16 and wanted.is_valid_hex_number() and wanted == wanted.to_lower():
			found = {"uid": wanted, "name": wanted}
		elif str(found["error"]).begins_with("No player"):
			return "No player called %s has tried to join. Ask them to try once, then run this again." % wanted
		else:
			return found["error"]
	_listed.add(found["uid"], found["name"])
	var reply := "Added %s to the whitelist." % found["name"]
	return reply if Net.rules["whitelist"] else reply + " The whitelist is off, so anyone can join."


## /tp Ana moves the sender to Ana; /tp Ana Ben moves Ana to Ben.
func _cmd_tp(args: Array, sender: int) -> String:
	var names := _names()
	var first := Chat.take_name(args, names)
	if first.has("error"):
		return first["error"] if not args.is_empty() else _usage("tp")
	var mover: int = sender
	var target: int = first["peer"]
	var rest := args.slice(first["used"])
	if not rest.is_empty():
		var second := Chat.take_name(rest, names)
		if second.has("error"):
			return second["error"]
		if second["used"] != rest.size():
			return _usage("tp")
		mover = first["peer"]
		target = second["peer"]
	if not names.has(mover):
		return "The console has no character. Use /tp <player> <player>."
	if mover == target:
		return "Name two different players."
	for id in [mover, target]:
		if world.entities.get_node(str(id)).dead:
			return "%s is dead." % names[id]
	_teleport.rpc_id(mover, _beside(world.entities.get_node(str(target)).position))
	return "Moved %s to %s." % [names[mover], names[target]]


## A free spot next to pos, or pos itself when every side is blocked.
func _beside(pos: Vector3) -> Vector3:
	for offset in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var spot: Vector3 = pos + offset * TP_DISTANCE
		if not world.is_solid_cell(Vector2i(floori(spot.x), floori(spot.z))):
			return spot
	return pos


@rpc("authority", "call_local", "reliable")
func _teleport(pos: Vector3) -> void:
	var p: Node = world.local_player()
	if p:
		p.teleport(pos)
