extends Control
## Main menu built in code. Screens: main, servers, character, settings. One screen shows at a time.
## Local hosting and "Continue saved game" stay under "Local testing" until Phase 2 adds dedicated servers.

const ServerStore := preload("res://scripts/server_store.gd")
const SettingsPanel := preload("res://scripts/settings_panel.gd")
const CONNECT_TIMEOUT := 12.0

var _screens := {}
var _current := "main"
var _status: Label
var _server_list: VBoxContainer
var _lan_list: VBoxContainer
var _address_edit: LineEdit
var _servers: Array = []
var _connecting := false
var _cancel_btn: Button
var _connect_timer := 0.0


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_servers = ServerStore.load_all()
	_screens["main"] = _build_main()
	_screens["servers"] = _build_servers()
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

	Net.games_changed.connect(_refresh_lan)
	Net.connected.connect(_on_connected)
	Net.rejected.connect(_on_rejected)
	Net.connection_failed.connect(func():
		_end_connecting()
		_status.text = "Could not connect. Check the address and that the server is running.")
	_show("main")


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
	play.pressed.connect(func(): _show("servers"))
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
	return s[0]


func _build_servers() -> Control:
	var s := _screen(680, "Servers")
	var box: VBoxContainer = s[1]
	box.add_child(_label("Saved servers"))
	_server_list = VBoxContainer.new()
	_server_list.add_theme_constant_override("separation", 8)
	box.add_child(_server_list)

	_address_edit = LineEdit.new()
	_address_edit.placeholder_text = "Add a server: address or address:port"
	_address_edit.add_theme_font_size_override("font_size", 28)
	box.add_child(_address_edit)
	var add := _button("Add server", 64, 28)
	add.pressed.connect(_on_add_server)
	box.add_child(add)

	box.add_child(_label("Found on this Wi-Fi (local test games)"))
	_lan_list = VBoxContainer.new()
	box.add_child(_lan_list)

	box.add_child(_label("Local testing (temporary, replaced by dedicated servers)"))
	var host := _button("Host a local test game", 64, 28)
	host.pressed.connect(_on_host)
	box.add_child(host)
	var cont := _button("Continue saved local game", 64, 28)
	cont.pressed.connect(_on_continue)
	box.add_child(cont)

	_cancel_btn = _button("Cancel connection", 64, 28)
	_cancel_btn.visible = false
	_cancel_btn.pressed.connect(func():
		Net.leave()
		_end_connecting()
		_status.text = "Connection cancelled.")
	box.add_child(_cancel_btn)
	_back_button(box)
	return s[0]


func _build_character() -> Control:
	var s := _screen(560, "Character")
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
	var note := _label("Appearance and profession are chosen when you spawn. A full character creator comes later.", 20)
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
	for k in _screens:
		_screens[k].visible = k == screen
	if screen == "servers":
		Net.start_listening()
		_refresh_servers()
		_refresh_lan()
	else:
		Net.stop_listening()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _connecting:
			Net.leave()
			_end_connecting()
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

func _refresh_servers() -> void:
	for c in _server_list.get_children():
		c.queue_free()
	if _servers.is_empty():
		_server_list.add_child(_label("(none yet, add one below)", 22))
		return
	for i in _servers.size():
		var e: Dictionary = _servers[i]
		var row := HBoxContainer.new()
		var join := _button("%s\n%s:%d" % [e["name"], e["host"], e["port"]], 76, 24)
		join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		join.pressed.connect(_join.bind(e["host"], e["port"]))
		row.add_child(join)
		var del := _button("X", 76, 28)
		del.custom_minimum_size.x = 76
		del.pressed.connect(_remove_server.bind(i))
		row.add_child(del)
		_server_list.add_child(row)


func _refresh_lan() -> void:
	for c in _lan_list.get_children():
		c.queue_free()
	if Net.games.is_empty():
		_lan_list.add_child(_label("(searching...)", 22))
		return
	for ip in Net.games:
		var b := _button("%s  (%s)" % [Net.games[ip]["name"], ip], 64, 26)
		b.pressed.connect(_join.bind(ip, Net.GAME_PORT))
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
	_refresh_servers()


func _remove_server(i: int) -> void:
	_servers.remove_at(i)
	ServerStore.save_all(_servers)
	_refresh_servers()


# ---------------------------------------------------------------- connecting

func _join(host: String, port: int) -> void:
	if _connecting:
		return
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
	get_tree().change_scene_to_file("res://scenes/world.tscn")


func _on_rejected(reason: String) -> void:
	_end_connecting()
	_status.text = reason


func _on_continue() -> void:
	var data := SaveSystem.latest()
	if data.is_empty():
		_status.text = "No saved game found."
		return
	Net.pending_load = data
	if Net.host() != OK:
		_status.text = "Could not start the host."
		return
	get_tree().change_scene_to_file("res://scenes/world.tscn")


func _on_host() -> void:
	Net.pending_load = {}
	if Net.host() != OK:
		_status.text = "Could not start the host."
		return
	get_tree().change_scene_to_file("res://scenes/world.tscn")
