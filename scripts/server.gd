extends Node
## Autoload "Server": dedicated server mode. Starts only when the game is run with `-- --server`:
##   godot --headless --path . -- --server --config server.cfg
## With `--upnp` (tools/start-server.bat passes it) it also asks the router to open the two UDP ports.
## It loads the config, opens the port and the info query, loads the world, logs to server_data/server.log,
## reads admin commands from the console (stdin) and saves on shutdown.

const ServerConfig := preload("res://scripts/server_config.gd")
const ServerQuery := preload("res://scripts/server_query.gd")
const QueryResponder := preload("res://scripts/query_responder.gd")
const Admin := preload("res://scripts/admin.gd")
const Rules := preload("res://scripts/server_rules.gd")

var active := false
var config: Dictionary = {}
var _log_file: FileAccess
var _thread: Thread
var _upnp_thread: Thread
var _upnp: UPNP  # set with _mapped by the thread; read only after it has finished
var _mapped: Array = []  # UDP ports the router opened for us, closed again on stop
var _mutex := Mutex.new()
var _lines: Array = []
var _stopping := false
var _file_timer := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	active = args.has("--server")
	if not active:
		set_process(false)
		return
	_start.call_deferred(args)


static func arg_value(args: PackedStringArray, name: String, fallback: String) -> String:
	var i := args.find(name)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return fallback


func _start(args: PackedStringArray) -> void:
	Engine.max_fps = 60  # no window to pace the loop, so cap it or one core runs at 100%
	var cfg_path := arg_value(args, "--config", "server.cfg")
	var loaded := ServerConfig.load_file(cfg_path)
	config = loaded["config"]
	var dir := str(config["save_dir"])
	DirAccess.make_dir_recursive_absolute(dir)
	_log_file = FileAccess.open(dir.path_join("server.log"), FileAccess.READ_WRITE)
	if _log_file:
		_log_file.seek_end()
	else:
		_log_file = FileAccess.open(dir.path_join("server.log"), FileAccess.WRITE)
	log_line("Dead Hours server %s (protocol %d)" % [Net.GAME_VERSION, Net.PROTOCOL])
	if loaded["created"]:
		log_line("No config found. Wrote a default one to %s. Edit it and restart to change settings." % cfg_path)
	else:
		log_line("Config: %s" % cfg_path)
	for e in loaded["errors"] + loaded["warnings"]:
		log_line("Config warning: " + str(e))
	if loaded["fatal"] != "":
		log_line(loaded["fatal"])
		get_tree().quit(1)
		return

	SaveSystem.dir = dir
	Net.dedicated = true
	Net.host_name = str(config["name"])
	Net.rules = Rules.sanitize(config)
	Net.password = str(config["password"])
	Net.pending_load = SaveSystem.latest()
	var err := Net.host(int(config["port"]), int(config["max_players"]))
	if err != OK:
		log_line("Cannot listen on UDP port %d (error %d). Is another server already using it?" % [config["port"], err])
		get_tree().quit(1)
		return
	var responder := QueryResponder.new()
	responder.info_provider = info
	add_child(responder)
	if responder.start(int(config["port"])) != OK:
		log_line("Warning: info query port %d is busy. The server list cannot show this server." % ServerQuery.query_port(config["port"]))
	multiplayer.peer_connected.connect(func(id: int): log_line("Peer %d connected." % id))
	multiplayer.peer_disconnected.connect(func(id: int):
		log_line("Peer %d left (%d player%s now)." % [id, Net.player_count(), "" if Net.player_count() == 1 else "s"]))
	log_line("Server '%s' on map '%s', UDP port %d (query %d), up to %d players." % [
		config["name"], config["map"], config["port"], ServerQuery.query_port(config["port"]), config["max_players"]])
	log_line("Password: %s" % ("off" if Net.password.is_empty() else "on"))
	log_line("Loaded %s." % ("saved world" if not Net.pending_load.is_empty() else "a new world"))
	GameState.map_name = str(config["map"])
	_start_console()
	if args.has("--upnp"):
		_upnp_thread = Thread.new()
		_upnp_thread.start(_open_ports.bind(int(config["port"])))
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	log_line("Ready. Type /help for admin commands.")


func info() -> Dictionary:
	return {"name": config.get("name", ""), "description": config.get("description", ""),
		"map": config.get("map", ""), "players": Net.player_count(), "max_players": config.get("max_players", 0),
		"version": Net.GAME_VERSION, "protocol": Net.PROTOCOL, "locked": not Net.password.is_empty(),
		"world": Net.world_id(), "day": GameState.day}


func log_line(msg: String) -> void:
	var line := "[%s] %s" % [Time.get_datetime_string_from_system(false, true), msg]
	print(line)
	if _log_file:
		_log_file.store_line(line)
		_log_file.flush()


# ---------------------------------------------------------------- router ports

## Runs on its own thread: looking for the router blocks for a few seconds.
func _open_ports(port: int) -> void:
	var ports := [port, ServerQuery.query_port(port)]
	var by_hand := "Players outside your network cannot join until you forward UDP %d and %d on the router yourself (see SERVER.md)." % ports
	log_line.call_deferred("Asking the router to open UDP ports %d and %d (UPnP)..." % ports)
	var upnp := UPNP.new()
	var err := upnp.discover()
	var gateway := upnp.get_gateway() if err == UPNP.UPNP_RESULT_SUCCESS else null
	if gateway == null or not gateway.is_valid_gateway():
		log_line.call_deferred("COULD NOT OPEN PORTS: no router with UPnP answered (error %d). %s" % [err, by_hand])
		return
	for p in ports:
		err = upnp.add_port_mapping(p, p, "Dead Hours", "UDP")
		if err != UPNP.UPNP_RESULT_SUCCESS:
			log_line.call_deferred("COULD NOT OPEN PORTS: the router refused UDP %d (error %d). %s" % [p, err, by_hand])
			return
		_upnp = upnp
		_mapped.append(p)
	log_line.call_deferred("The router opened UDP ports %d and %d." % ports)


func _exit_tree() -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_close_ports()


func _close_ports() -> void:
	for p in _mapped:
		var err := _upnp.delete_port_mapping(p, "UDP")
		if err == UPNP.UPNP_RESULT_SUCCESS:
			log_line("The router closed UDP port %d." % p)
		else:
			log_line("COULD NOT CLOSE UDP port %d on the router (error %d). Remove it in the router's admin page." % [p, err])
	_mapped.clear()


# ---------------------------------------------------------------- console and admin

func _start_console() -> void:
	_thread = Thread.new()
	_thread.start(_read_stdin)


func _read_stdin() -> void:
	while true:
		var line := OS.read_string_from_stdin()
		if line.is_empty():  # end of input (no console attached)
			log_line.call_deferred("Console input closed. Admin commands are unavailable until restart.")
			return
		_mutex.lock()
		for l in line.split("\n", false):  # piped input can arrive as several lines at once
			_lines.append(l.strip_edges())
		_mutex.unlock()


func _process(delta: float) -> void:
	_file_timer -= delta
	if _file_timer <= 0.0:
		_file_timer = 1.0
		_read_command_file()
	_mutex.lock()
	var lines := _lines
	_lines = []
	_mutex.unlock()
	for l in lines:
		if not str(l).is_empty():
			log_line(run_command(str(l)))


## Services have no console, so commands can also be dropped into <save_dir>/console.txt, one per line.
## The server reads the file once a second, runs the lines as console commands and deletes it.
func _read_command_file() -> void:
	var path := str(config["save_dir"]).path_join("console.txt")
	if not FileAccess.file_exists(path):
		return
	var text := FileAccess.get_file_as_string(path)
	DirAccess.remove_absolute(path)
	for l in text.split("\n", false):
		if not l.strip_edges().is_empty():
			log_line("> " + l.strip_edges())
			log_line(run_command(l.strip_edges()))


## Runs a console line (the console is always admin). The world's Chat node carries out the commands.
func run_command(line: String) -> String:
	var world := get_tree().current_scene
	var chat: Node = world.get_node_or_null("Chat") if world else null
	if chat == null:  # still loading, or the map failed: stopping must work all the same
		return Admin.run(line, {"admin": true, "handlers": {"stop": func(_args):
			shutdown.call_deferred("stop command")
			return "Stopping."}})
	return chat.run_command(line, 0, true)


func is_admin(uid: String) -> bool:
	return not uid.is_empty() and (config.get("admins", []) as Array).has(uid)


func shutdown(reason: String) -> void:
	if _stopping:
		return
	_stopping = true
	log_line("Shutting down (%s). Saving the world." % reason)
	var w := get_tree().current_scene
	if w and w.has_method("save_now"):
		w.save_now()
	Net.leave()
	log_line("Saved. Bye.")
	get_tree().quit()


func _notification(what: int) -> void:
	if active and what == NOTIFICATION_WM_CLOSE_REQUEST and not _stopping:
		log_line("Close request received (signal or window). Saving the world.")
		var w := get_tree().current_scene
		if w and w.has_method("save_now"):
			w.save_now()
		log_line("Saved. Bye.")
