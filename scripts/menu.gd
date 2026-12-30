extends Control
## Main menu built in code. Screens: main, play, local, host, solo, servers, password, character, settings. One shows at a time.
## The server list queries each server for its name, map, players, version and ping.

const ServerStore := preload("res://scripts/server_store.gd")
const Rules := preload("res://scripts/server_rules.gd")
const SettingsPanel := preload("res://scripts/settings_panel.gd")
const CharacterEditor := preload("res://scripts/character_editor.gd")
const QueryProbe := preload("res://scripts/query_probe.gd")
const CommunityList := preload("res://scripts/community_list.gd")
const CONNECT_TIMEOUT := 12.0
const DIFFICULTIES := ["easy", "normal", "hard"]  # the order of the difficulty pickers

static var _passwords := {}  # "host:port" -> password that worked, until the app closes
static var save_root := "user://"  # tests point this elsewhere so that they never touch real saves

var _screens := {}
var _current := "main"
var _status: Label
const WORLD_SCENE := "res://scenes/world.tscn"
const LOADING_SCREEN := preload("res://scripts/loading_screen.gd")
var _entering := false
var _server_list: VBoxContainer
var _lan_list: VBoxContainer
var _community_list: VBoxContainer
var _community: Node
var _probe: Node
var _rows := {}  # "host:port" -> buttons showing that server (saved and community lists)
var _info := {}  # "host:port" -> last query answer ({} = no answer)
var _row_names := {}  # button -> name to show before the server answers
var _address_edit: LineEdit
var _servers: Array = []
var _connecting := false
var _cancel_btn: Button
var _connect_timer := 0.0
var _join_target: Array = []  # [host, port] of the last join
var _password_address: Label
var _password_edit: LineEdit
var _host_rules := {}  # rule -> its control on the Game settings screen
var _host_password: LineEdit
var _host_continue := false
var _solo_difficulty: OptionButton
var _solo_respawn: CheckButton


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_servers = ServerStore.load_all()
	_screens["main"] = _build_main()
	_screens["play"] = _build_play()
	_screens["local"] = _build_mode("Local game", "Host on this device. Players on the same Wi-Fi find it in their server list.", false)
	_screens["host"] = _build_host()
	_screens["solo"] = _build_mode("Solo", "Play alone. Nobody can join.", true)
	_screens["servers"] = _build_servers()
	_screens["password"] = _build_password()
	_screens["character"] = _build_character()
	_screens["settings"] = _build_settings()
	for k in _screens:
		add_child(_screens[k])

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 22)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_status.offset_top = -100
	_status.offset_bottom = -40
	_status.offset_left = 40
	_status.offset_right = -40
	add_child(_status)

	var version := Label.new()
	version.text = "v" + Net.GAME_VERSION
	version.modulate = Color(1, 1, 1, 0.5)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -140
	version.offset_top = -40
	version.offset_right = -16
	version.offset_bottom = -10
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(version)

	if not Net.notice.is_empty():
		_status.text = Net.notice
		Net.notice = ""

	_probe = QueryProbe.new()
	add_child(_probe)
	_probe.result.connect(_on_probe_result)
	_community = CommunityList.new()
	add_child(_community)
	_community.loaded.connect(func(_l): _refresh_community())
	_community.failed.connect(func(reason: String):
		_community_note("Could not load the community list.")
		print("community list: ", reason))
	Net.games_changed.connect(_refresh_lan)
	Net.connected.connect(_on_connected)
	Net.rejected.connect(_on_rejected)
	Net.password_needed.connect(_on_password_needed)
	Net.connection_failed.connect(func():
		_end_connecting()
		_status.text = "Could not connect. Check the address and that the server is running.")
	_show("main")
	# The world scene and its scripts load on a thread while the menu is used.
	ResourceLoader.load_threaded_request.call_deferred(WORLD_SCENE)


## Changes to the world scene, with "Loading..." drawn first.
func _enter_world() -> void:
	if _entering:
		return
	_entering = true
	add_child(LOADING_SCREEN.new())
	for i in 3:  # two frames drawn before the main thread is busy
		await get_tree().process_frame
	var scene: PackedScene = null
	if ResourceLoader.load_threaded_get_status(WORLD_SCENE) in [ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED]:
		scene = ResourceLoader.load_threaded_get(WORLD_SCENE)
	if scene != null:
		get_tree().change_scene_to_packed(scene)
	else:
		get_tree().change_scene_to_file(WORLD_SCENE)


func _exit_tree() -> void:
	Net.stop_listening()


# ---------------------------------------------------------------- building blocks

func _button(text: String, h: float = 76.0, size: int = 32) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_size_override("font_size", size)
	return b


func _label(text: String, size: int = 24) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l


## A centered column of the given width. Returns [screen root, content box].
func _screen(width: float, title_text: String) -> Array:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 30
	scroll.offset_bottom = -110
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(width, 0)
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	var title := _label(title_text, 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	return [root, box]


func _back_button(box: Control) -> void:
	var back := _button("Back", 64, 28)
	back.pressed.connect(func(): _show("main"))
	box.add_child(back)


# ---------------------------------------------------------------- screens

func _build_main() -> Control:
	var s := _screen(560, "DEAD HOURS")
	var box: VBoxContainer = s[1]
	var play := _button("Play")
	play.pressed.connect(func(): _show("play"))
	box.add_child(play)
	var character := _button("Character")
	character.pressed.connect(func(): _show("character"))
	box.add_child(character)
	var settings := _button("Settings")
	settings.pressed.connect(func(): _show("settings"))
	box.add_child(settings)
	if OS.has_feature("pc"):
		var quit := _button("Quit")
		quit.pressed.connect(func(): get_tree().quit())
		box.add_child(quit)
	var credit := _label("Map data © OpenStreetMap contributors", 18)
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credit.modulate = Color(1, 1, 1, 0.5)
	box.add_child(credit)
	return s[0]


func _build_play() -> Control:
	var s := _screen(560, "Play")
	var box: VBoxContainer = s[1]
	for e in [["Server", "servers"], ["Local game", "local"], ["Solo", "solo"]]:
		var b := _button(e[0])
		b.pressed.connect(_show.bind(e[1]))
		box.add_child(b)
	_back_button(box)
	return s[0]


## Local (Wi-Fi host) and solo (this device only) share a screen: new game or continue.
func _build_mode(title: String, note: String, solo: bool) -> Control:
	var s := _screen(560, title)
	var box: VBoxContainer = s[1]
	var n := _label(note, 22)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD
	n.modulate = Color(1, 1, 1, 0.7)
	box.add_child(n)
	var pick := OptionButton.new()
	pick.add_theme_font_size_override("font_size", 28)
	pick.custom_minimum_size = Vector2(0, 64)
	pick.add_item("Map: Town (small)")
	pick.add_item("Map: Bayanihan Bay (City, 1.5 km)")
	pick.set_item_metadata(0, "town")
	pick.set_item_metadata(1, "city")
	pick.add_item("Map: Villa Sampaguita (10 km)")
	pick.set_item_metadata(2, "suburb")
	box.add_child(pick)
	_map_pick[solo] = pick
	if solo:
		_solo_difficulty = _difficulty_pick("Difficulty: ")
		box.add_child(_solo_difficulty)
		_solo_respawn = CheckButton.new()
		_solo_respawn.text = "Respawn"
		_solo_respawn.custom_minimum_size = Vector2(0, 64)
		_solo_respawn.add_theme_font_size_override("font_size", 28)
		_setting(box, _solo_respawn, "Off: the world ends when you die. A saved world that has it on keeps it.")
	var new_game := _button("New game")
	new_game.pressed.connect(_start_solo.bind(false) if solo else _open_host.bind(false))
	box.add_child(new_game)
	var cont := _button("Continue")
	cont.pressed.connect(_start_solo.bind(true) if solo else _open_host.bind(true))
	box.add_child(cont)
	var back := _button("Back", 64, 28)
	back.pressed.connect(func(): _show("play"))
	box.add_child(back)
	return s[0]


func _difficulty_pick(prefix: String) -> OptionButton:
	var pick := OptionButton.new()
	pick.add_theme_font_size_override("font_size", 28)
	pick.custom_minimum_size = Vector2(0, 64)
	for d in DIFFICULTIES:
		pick.add_item(prefix + d.capitalize())
	pick.selected = DIFFICULTIES.find(Rules.DEFAULTS["difficulty"])
	return pick


## One setting on the Game settings screen: its control with a short explanation under it.
func _setting(box: VBoxContainer, control: Control, note: String) -> void:
	box.add_child(control)
	var l := _label(note, 20)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.modulate = Color(1, 1, 1, 0.6)
	box.add_child(l)


func _switch(box: VBoxContainer, key: String, title: String, note: String) -> void:
	var b := CheckButton.new()
	b.text = title
	b.custom_minimum_size = Vector2(0, 64)
	b.add_theme_font_size_override("font_size", 28)
	_host_rules[key] = b
	_setting(box, b, note)


## What a local host picks before the world loads.
func _build_host() -> Control:
	var s := _screen(640, "Game settings")
	var box: VBoxContainer = s[1]
	_switch(box, "respawn", "Respawn", "Off: a player who dies is out until you revive them.")
	_host_rules["difficulty"] = _difficulty_pick("Difficulty: ")
	_setting(box, _host_rules["difficulty"], "How many zombies there are and how hard they bite.")
	_switch(box, "keep_inventory", "Keep inventory", "Players keep their items when they die. A few may still be lost and gear is damaged.")
	_switch(box, "pvp", "PvP", "Players can hurt each other.")
	_host_password = LineEdit.new()
	_host_password.placeholder_text = "Password"
	_host_password.max_length = 32
	_host_password.custom_minimum_size = Vector2(0, 64)
	_host_password.add_theme_font_size_override("font_size", 28)
	_setting(box, _host_password, "Empty: anyone who finds the game can join.")
	_switch(box, "whitelist", "Whitelist", "Only players you list can join. Add them in chat with /whitelist add <name>.")
	var start := _button("Start game")
	start.pressed.connect(_start_host)
	box.add_child(start)
	var back := _button("Back", 64, 28)
	back.pressed.connect(func(): _show("local"))
	box.add_child(back)
	return s[0]


func _build_servers() -> Control:
	var s := _screen(680, "Servers")
	var box: VBoxContainer = s[1]
	box.add_child(_label("Saved servers"))
	_server_list = VBoxContainer.new()
	_server_list.add_theme_constant_override("separation", 8)
	box.add_child(_server_list)
	var refresh := _button("Refresh", 64, 28)
	refresh.pressed.connect(_refresh_all)
	box.add_child(refresh)

	_address_edit = LineEdit.new()
	_address_edit.placeholder_text = "Add a server: address or address:port"
	_address_edit.add_theme_font_size_override("font_size", 28)
	box.add_child(_address_edit)
	var add := _button("Add server", 64, 28)
	add.pressed.connect(_on_add_server)
	box.add_child(add)

	box.add_child(_label("Community servers"))
	_community_list = VBoxContainer.new()
	_community_list.add_theme_constant_override("separation", 8)
	box.add_child(_community_list)

	box.add_child(_label("Found on this Wi-Fi"))
	_lan_list = VBoxContainer.new()
	box.add_child(_lan_list)

	_cancel_btn = _button("Cancel connection", 64, 28)
	_cancel_btn.visible = false
	_cancel_btn.pressed.connect(func():
		Net.leave()
		_end_connecting()
		_status.text = "Connection cancelled.")
	box.add_child(_cancel_btn)
	var back := _button("Back", 64, 28)
	back.pressed.connect(func(): _show("play"))
	box.add_child(back)
	return s[0]


func _build_password() -> Control:
	var s := _screen(560, "Password")
	var box: VBoxContainer = s[1]
	_password_address = _label("", 24)
	_password_address.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_password_address)
	_password_edit = LineEdit.new()
	_password_edit.placeholder_text = "Server password"
	_password_edit.max_length = 32
	_password_edit.custom_minimum_size = Vector2(0, 64)
	_password_edit.add_theme_font_size_override("font_size", 28)
	_password_edit.text_submitted.connect(func(_t): _join_with_password())
	box.add_child(_password_edit)
	var join := _button("Join", 64, 28)
	join.pressed.connect(_join_with_password)
	box.add_child(join)
	var back := _button("Back", 64, 28)
	back.pressed.connect(_leave_password)
	box.add_child(back)
	return s[0]


func _build_character() -> Control:
	var s := _screen(640, "Character")
	var box: VBoxContainer = s[1]
	box.add_child(_label("Your name"))
	var name_edit := LineEdit.new()
	name_edit.text = Net.player_name
	name_edit.placeholder_text = "Your name"
	name_edit.max_length = 14
	name_edit.add_theme_font_size_override("font_size", 32)
	name_edit.text_changed.connect(func(t: String):
		Net.player_name = t.strip_edges() if not t.strip_edges().is_empty() else "Survivor"
		Net.save_identity())
	box.add_child(name_edit)
	var editor := CharacterEditor.new()
	editor.setup(Net.character)
	editor.changed.connect(func():
		Net.character = editor.get_data()
		Net.save_identity())
	box.add_child(editor)
	var note := _label("This is your character on every server. You confirm it when you first join.", 20)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.modulate = Color(1, 1, 1, 0.6)
	box.add_child(note)
	_back_button(box)
	return s[0]


func _build_settings() -> Control:
	var s := _screen(640, "Settings")
	var box: VBoxContainer = s[1]
	var panel := SettingsPanel.new()
	box.add_child(panel)
	_back_button(box)
	return s[0]


# ---------------------------------------------------------------- navigation

func _show(screen: String) -> void:
	_current = screen
	_status.text = "" if screen == "host" else _status.text
	for k in _screens:
		_screens[k].visible = k == screen
	if screen == "servers":
		Net.start_listening()
		_refresh_all()
	else:
		Net.stop_listening()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _connecting:
			Net.leave()
			_end_connecting()
		elif _current == "password":
			_leave_password()
		elif _current == "host":
			_show("local")
		elif _current in ["local", "solo", "servers"]:
			_show("play")
		elif _current != "main":
			_show("main")
		else:
			get_tree().quit()


func _process(delta: float) -> void:
	if _connecting:
		_connect_timer -= delta
		if _connect_timer <= 0.0:
			Net.leave()
			_end_connecting()
			_status.text = "Connection timed out. Check the address and that the server is running."


# ---------------------------------------------------------------- server list

func _refresh_all() -> void:
	_probe.cancel_all()
	_rows.clear()
	_info.clear()
	_row_names.clear()
	_refresh_servers()
	_refresh_community()
	_refresh_lan()
	if _community.servers.is_empty():
		_community_note("Loading...")
		_community.fetch()


## One tappable server row. It shows the name at once and fills in details when the query answers.
func _server_row(e: Dictionary, deletable: int) -> Control:
	var row := HBoxContainer.new()
	var join := _button("%s\n%s:%d" % [e["name"], e["host"], e["port"]], 76, 24)
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join.pressed.connect(_join.bind(e["host"], e["port"]))
	row.add_child(join)
	if deletable >= 0:
		var del := _button("X", 76, 28)
		del.custom_minimum_size.x = 76
		del.pressed.connect(_remove_server.bind(deletable))
		row.add_child(del)
	var key: String = QueryProbe.key_of(e["host"], e["port"])
	if not _rows.has(key):
		_rows[key] = []
		_probe.probe(e["host"], e["port"])
	_rows[key].append(join)
	_row_names[join] = e["name"]
	if _info.has(key):
		_show_info(join, key, _info[key])
	return row


func _on_probe_result(key: String, info: Dictionary) -> void:
	_info[key] = info
	for b in _rows.get(key, []):
		if is_instance_valid(b):
			_show_info(b, key, info)


func _show_info(b: Button, key: String, info: Dictionary) -> void:
	if info.is_empty():
		b.text = "%s\n%s  (no answer)" % [_row_names.get(b, key), key]
		b.modulate = Color(1, 1, 1, 0.6)
		return
	var mismatch: bool = info["version"] != Net.GAME_VERSION or info["protocol"] != Net.PROTOCOL
	b.text = "%s  [%s]%s\n%d/%d players  %d ms  v%s%s" % [info["name"], info["map"], "  password" if info["locked"] else "",
		info["players"], info["max_players"], info["ping"], info["version"], "   (needs the same version)" if mismatch else ""]
	b.modulate = Color(1, 0.7, 0.5) if mismatch else Color.WHITE


func _refresh_servers() -> void:
	for c in _server_list.get_children():
		c.queue_free()
	if _servers.is_empty():
		_server_list.add_child(_label("(none yet, add one below)", 22))
		return
	for i in _servers.size():
		_server_list.add_child(_server_row(_servers[i], i))


func _refresh_community() -> void:
	for c in _community_list.get_children():
		c.queue_free()
	if _community.servers.is_empty():
		_community_note("(none listed yet)")
		return
	for e in _community.servers:
		_community_list.add_child(_server_row(e, -1))


func _community_note(text: String) -> void:
	for c in _community_list.get_children():
		c.queue_free()
	_community_list.add_child(_label(text, 22))


func _refresh_lan() -> void:
	for c in _lan_list.get_children():
		c.queue_free()
	if Net.games.is_empty():
		_lan_list.add_child(_label("(searching...)", 22))
		return
	for ip in Net.games:
		var b := _button("%s  (%s)" % [Net.games[ip]["name"], ip], 64, 26)
		b.pressed.connect(_join.bind(ip, int(Net.games[ip].get("port", Net.GAME_PORT))))
		_lan_list.add_child(b)


func _on_add_server() -> void:
	var parsed := ServerStore.parse_address(_address_edit.text, Net.GAME_PORT)
	if parsed.is_empty():
		_status.text = "That is not a valid address. Use name-or-ip, or name-or-ip:port."
		return
	ServerStore.add(_servers, parsed["host"], parsed["host"], parsed["port"])
	ServerStore.save_all(_servers)
	_address_edit.text = ""
	_status.text = ""
	_refresh_all()


func _remove_server(i: int) -> void:
	_servers.remove_at(i)
	ServerStore.save_all(_servers)
	_refresh_all()


# ---------------------------------------------------------------- connecting

func _join(host: String, port: int, password := "") -> void:
	if _connecting:
		return
	_join_target = [host, port]
	Net.join_password = password if not password.is_empty() else str(_passwords.get("%s:%d" % [host, port], ""))
	_status.text = "Connecting to %s:%d ..." % [host, port]
	if Net.join(host, port) != OK:
		_status.text = "Could not start the connection."
		return
	_connecting = true
	_connect_timer = CONNECT_TIMEOUT
	_cancel_btn.visible = true


func _end_connecting() -> void:
	_connecting = false
	_cancel_btn.visible = false


func _on_connected() -> void:
	_end_connecting()
	if not Net.join_password.is_empty():
		_passwords["%s:%d" % _join_target] = Net.join_password
	_enter_world()


func _on_password_needed(wrong: bool) -> void:
	_end_connecting()
	var address := "%s:%d" % _join_target
	_passwords.erase(address)
	_password_address.text = address
	_password_edit.text = ""
	_show("password")
	_status.text = "Wrong password. Ask the host." if wrong else "This server needs a password."


func _join_with_password() -> void:
	var password := _password_edit.text.strip_edges()
	if password.is_empty():
		return
	_show("servers")
	_join(_join_target[0], _join_target[1], password)


func _leave_password() -> void:
	_status.text = ""
	_show("servers")


func _on_rejected(reason: String) -> void:
	_end_connecting()
	_status.text = reason


var _map_pick := {}  # solo flag -> OptionButton on that mode screen


func _save_dir(solo: bool) -> String:
	return save_root.path_join("saves_solo" if solo else "saves")


## The newest local or solo save, or {} with a message when there is none.
func _saved_game(solo: bool) -> Dictionary:
	SaveSystem.dir = _save_dir(solo)
	var data := SaveSystem.latest()
	if data.is_empty():
		_status.text = "No saved game found."
	return data


## The Game settings screen: the defaults for a new game, the save's values for Continue.
func _open_host(continue_game: bool) -> void:
	var data := {}
	if continue_game:
		data = _saved_game(false)
		if data.is_empty():
			return
	_host_continue = continue_game
	var saved: Dictionary = Rules.sanitize(data.get("rules", {}))
	for key in _host_rules:
		if key == "difficulty":
			_host_rules[key].selected = DIFFICULTIES.find(saved[key])
		else:
			_host_rules[key].button_pressed = saved[key]
	_host_password.text = str(data.get("password", ""))
	_show("host")


## What is chosen here wins over what the save holds.
func _start_host() -> void:
	var rules := {}
	for key in _host_rules:
		rules[key] = DIFFICULTIES[_host_rules[key].selected] if key == "difficulty" else _host_rules[key].button_pressed
	var data := {}
	if _host_continue:
		data = _saved_game(false)
		if data.is_empty():
			return
	_start_local(false, data, Rules.sanitize(rules), _host_password.text.strip_edges())


## Solo takes the difficulty (from the picker for a new game, from the save for Continue) and respawn: the switch, or
## a save made with it on. The "respawn" in an older solo save's rules says nothing: it was on and ignored.
func _start_solo(continue_game: bool) -> void:
	var data := {}
	var difficulty: String = DIFFICULTIES[_solo_difficulty.selected]
	var respawn := _solo_respawn.button_pressed
	if continue_game:
		data = _saved_game(true)
		if data.is_empty():
			return
		difficulty = Rules.sanitize(data.get("rules", {}))["difficulty"]
		respawn = respawn or bool(data.get("solo_respawn", false))
	_start_local(true, data, Rules.sanitize({"difficulty": difficulty, "respawn": respawn}), "")


## data is the save to continue, or {} for a new game on the picked map.
func _start_local(solo: bool, data: Dictionary, rules: Dictionary, password: String) -> void:
	SaveSystem.dir = _save_dir(solo)
	Net.pending_load = data
	Net.rules = rules
	Net.password = password
	if data.is_empty():
		var pick: OptionButton = _map_pick[solo]
		GameState.map_name = str(pick.get_item_metadata(pick.selected))
	else:
		GameState.map_name = str(data.get("map", "town"))
	if Net.host(Net.GAME_PORT, 1 if solo else Net.MAX_PLAYERS, solo) != OK:
		Net.leave()  # drops the rules and the password
		_status.text = "Could not start the game. Is another game already using port %d?" % Net.GAME_PORT
		return
	_enter_world()
