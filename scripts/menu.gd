extends Control
## Main menu built in code over a moving street. Screens: main, maps (new game), servers (multiplayer), host,
## password, character, settings. One shows at a time. The server list queries each server for its name, map,
## players, version and ping, and refreshes itself.

const DragScroll := preload("res://scripts/drag_scroll.gd")
const UI := preload("res://scripts/ui.gd")
const ServerStore := preload("res://scripts/server_store.gd")
const Rules := preload("res://scripts/server_rules.gd")
const SettingsPanel := preload("res://scripts/settings_panel.gd")
const CharacterEditor := preload("res://scripts/character_editor.gd")
const Background := preload("res://scripts/menu_background.gd")
const QueryProbe := preload("res://scripts/query_probe.gd")
const CommunityList := preload("res://scripts/community_list.gd")
const CONNECT_TIMEOUT := 12.0
const REFRESH_SECONDS := 10.0
const DIFFICULTIES := ["easy", "normal", "hard"]  # the order of the difficulty pickers
const MAP_IDS := ["town", "city", "suburb"]
const SWITCHES := [["respawn", "Respawn after death"], ["keep_inventory", "Keep items after death"],
	["pvp", "Players can hurt each other"], ["whitelist", "Whitelist only"]]
const SENSES := [["sight", "Zombie sight"], ["hearing", "Zombie hearing"], ["memory", "Zombie memory"]]
const SWITCH_HINTS := {"whitelist": "Only the players on your list can join."}

static var _passwords := {}  # "host:port" -> password that worked, until the app closes
static var save_root := "user://"  # tests point this elsewhere so that they never touch real saves

var _screens := {}
var _current := "main"
var _status: Label
var _status_card: PanelContainer
const WORLD_SCENE := "res://scenes/world.tscn"
const LOADING_SCREEN := preload("res://scripts/loading_screen.gd")
var _entering := false
var _background: Control
var _main_box: Control
var _maps := {"solo": "town", "host": "town"}  # map picked for a new game
var _map_cards := {}  # "solo"/"host" -> {map: Button}
var _credit: Control
var _server_list: VBoxContainer
var _community: Node
var _probe: Node
var _rows := {}  # "host:port" -> rows showing that server
var _info := {}  # "host:port" -> last query answer ({} = no answer)
var _address_row: Control
var _address_edit: LineEdit
var _port_edit: LineEdit
var _address_fields: Control
var _servers: Array = []
var _connecting := false
var _cancel_btn: Button
var _connect_timer := 0.0
var _refresh_timer := 0.0
var _join_target: Array = []  # [host, port] of the last join
var _password_address: Label
var _password_edit: LineEdit
var _host_rules := {}  # rule -> its control on the Host a game screen
var _host_password: LineEdit
var _host_continue := false
var _host_from: Control  # "New world / Continue", only with a saved game
var _host_maps: Control  # the map cards, for a new world
var _host_worlds: Control  # the saved worlds, for Continue
var _world_list: VBoxContainer
var _host_save := {}  # {dir, data} of the world picked to continue
var _solo_go: Button  # "Start", or "New" beside Continue
var _solo_continue: Button
var _solo_difficulty: Control


func _ready() -> void:
	theme = UI.theme()
	for child in get_tree().root.get_children():
		if child.name == "Loading":
			child.queue_free()  # left over from a world that did not open
	_background = Background.new()
	add_child(_background)
	_background.set_map(Settings.last_map)
	for k in _maps:
		_maps[k] = Settings.last_map if MAP_IDS.has(Settings.last_map) else "town"

	_servers = ServerStore.load_all()
	_screens["main"] = _screen()
	_screens["maps"] = _build_maps()
	_screens["servers"] = _build_servers()
	_screens["host"] = _build_host()
	_screens["password"] = _build_password()
	_screens["character"] = _build_character()
	_screens["settings"] = _build_settings()
	for k in _screens:
		add_child(_screens[k])

	_status_card = UI.card(UI.GLASS, 14)
	_status_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 12)
	_status_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_status_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status = UI.label("", 26)
	_status_card.add_child(_status)
	add_child(_status_card)

	if not Net.notice.is_empty():
		_status.text = Net.notice
		Net.notice = ""

	_probe = QueryProbe.new()
	add_child(_probe)
	_probe.result.connect(_on_probe_result)
	_community = CommunityList.new()
	add_child(_community)
	_community.loaded.connect(func(_l): _refresh_list())
	_community.failed.connect(func(reason: String): print("community list: ", reason))
	Net.games_changed.connect(_refresh_list)
	Net.connected.connect(_on_connected)
	Net.rejected.connect(_on_rejected)
	Net.password_needed.connect(_on_password_needed)
	Net.connection_failed.connect(func():
		_end_connecting()
		_status.text = "Could not connect. Check the address and that the server is running.")
	_show("main")
	# The world scene and its scripts load on a thread while the menu is used.
	ResourceLoader.load_threaded_request.call_deferred(WORLD_SCENE)


## Changes to the world scene, with the loading screen drawn first.
func _enter_world() -> void:
	if _entering:
		return
	_entering = true
	LOADING_SCREEN.show_in(get_tree().root, GameState.map_name)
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


# ---------------------------------------------------------------- screens

func _screen() -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root


func _screen_titled(title: String, back: Callable) -> Control:
	var root := _screen()
	root.add_child(UI.title_bar(title, back))
	return root


## A box spanning the screen from `top` down, with the given margins.
func _area(box: Control, parent: Control, left: float, top: float, right: float, bottom: float) -> Control:
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = left
	box.offset_top = top
	box.offset_right = -right
	box.offset_bottom = -bottom
	parent.add_child(box)
	return box


## The big button in the bottom right corner.
func _go_button(parent: Control, text: String) -> Button:
	var b := UI.button(text, 240, 100, "Primary", "", 40)
	b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = -288
	b.offset_right = -48
	b.offset_top = -140
	b.offset_bottom = -40
	parent.add_child(b)
	return b


func _menu_item(text: String, icon_name: String, w: float, kind: String, action: Callable) -> Button:
	var b := UI.button(text, w, 76 if OS.has_feature("pc") else 84, kind, icon_name, 36)  # PC has a row more: Quit
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(action)
	return b


## The logo and the four ways on; Quit on a PC.
func _fill_main() -> void:
	var root: Control = _screens["main"]
	for c in root.get_children():
		c.queue_free()
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.position = Vector2(101, 38)
	logo.size = Vector2(316, 290)
	# the logo on its own black sign, on two poles that run off the screen
	root.add_child(UI.post(Rect2(118, 20, 34, 2000)))
	root.add_child(UI.post(Rect2(606, 330, 34, 2000)))
	var sign_panel := Panel.new()
	sign_panel.add_theme_stylebox_override("panel", UI.plate("black", UI.BONE, 0))
	sign_panel.position = Vector2(64, 24)
	sign_panel.size = Vector2(390, 318)
	root.add_child(sign_panel)
	root.add_child(logo)

	var col := UI.vbox(12)
	col.position = Vector2(64, 356)
	root.add_child(col)
	var first := _menu_item("Solo", "", 684, "Primary", _show.bind("maps"))
	first.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(first)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	col.add_child(grid)
	grid.add_child(_menu_item("Multiplayer", "", 336, "", _show.bind("servers")))
	grid.add_child(_menu_item("Character", "", 336, "", _show.bind("character")))
	grid.add_child(_menu_item("Settings", "", 336, "", _show.bind("settings")))
	if OS.has_feature("pc"):
		grid.add_child(_menu_item("Quit", "", 336, "", func(): get_tree().quit()))

	var version := UI.label(Net.GAME_VERSION, 24, UI.TEXT)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 28)
	version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(version)


func _map_card(map: String, h: float) -> Button:
	var b := UI.button("", 500, h, "Glass")
	b.toggle_mode = true
	var row := UI.hbox(22)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var pic := TextureRect.new()
	pic.texture = load("res://assets/ui/map-%s.webp" % map)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.custom_minimum_size = Vector2(h, h)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pic)
	var words := UI.vbox(0)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(words)
	var title := UI.label(UI.MAPS[map][0], 34, UI.TEXT, true)
	var sub := UI.label(UI.MAPS[map][1], 26, UI.DIM)
	words.add_child(title)
	words.add_child(sub)
	# a chosen card turns light, so its words turn dark
	b.toggled.connect(func(on: bool):
		title.add_theme_color_override("font_color", UI.INK if on else UI.TEXT)
		sub.add_theme_color_override("font_color", UI.INK if on else UI.DIM))
	return b


func _map_column(kind: String, h: float) -> VBoxContainer:
	var col := UI.vbox(8)
	_map_cards[kind] = {}
	for map in MAP_IDS:
		var card := _map_card(map, h)
		card.pressed.connect(_pick_map.bind(kind, map))
		col.add_child(card)
		_map_cards[kind][map] = card
	_pick_map(kind, _maps[kind], false)
	return col


## The street behind changes at once with the choice.
func _pick_map(kind: String, map: String, show := true) -> void:
	_maps[kind] = map
	for id in _map_cards[kind]:
		_map_cards[kind][id].button_pressed = id == map
	if kind == "solo":
		_show_solo_buttons()
	if show:
		_background.set_map(map)
		_show_credit()


func _show_credit() -> void:
	if _credit:
		_credit.visible = _current == "maps" and _maps["solo"] in UI.CREDIT_MAPS


func _difficulty_pick() -> Control:
	var pick := UI.Segmented.new()
	pick.setup(DIFFICULTIES.map(func(d): return d.capitalize()), DIFFICULTIES.find(Rules.DEFAULTS["difficulty"]), 76)
	pick.custom_minimum_size = Vector2(500, 0)
	return pick


## Solo: map and difficulty on one screen, and Continue for a map with a saved world.
func _build_maps() -> Control:
	var s := _screen_titled("Solo", _show.bind("main"))
	var col := _map_column("solo", 128)
	col.position = Vector2(48, 150)
	s.add_child(col)
	_solo_difficulty = _difficulty_pick()
	col.add_child(_solo_difficulty)
	_solo_go = _go_button(s, "Start")
	_solo_go.pressed.connect(_start_solo.bind(false))
	_solo_continue = _go_button(s, "Continue")
	_solo_continue.custom_minimum_size = Vector2(420, 100)
	_solo_continue.offset_left = -732
	_solo_continue.offset_right = -312
	_solo_continue.pressed.connect(_start_solo.bind(true))
	_solo_continue.visible = false
	_credit = UI.card(UI.PAN, 14, "white")
	_credit.add_child(UI.label(UI.CREDIT, 24, UI.INK))
	_credit.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 32)
	_credit.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	s.add_child(_credit)
	return s


func _show_solo_buttons() -> void:
	if _solo_continue == null:
		return
	var data := _solo_save(_maps["solo"])
	_solo_continue.visible = not data.is_empty()
	_solo_continue.text = "Continue (day %d)" % int(data.get("day", 1))
	_solo_go.text = "Start" if data.is_empty() else "New"


## The newest solo save on `map`, {} when there is none.
func _solo_save(map: String) -> Dictionary:
	SaveSystem.dir = _save_dir(true)
	for data: Dictionary in SaveSystem.all():
		if str(data.get("map", "town")) == map:
			return data
	return {}


## What a host picks before the world loads.
func _build_host() -> Control:
	var s := _screen_titled("Host a game", _show.bind("servers"))
	var col := UI.vbox(8)
	col.position = Vector2(48, 150)
	s.add_child(col)
	_host_maps = _map_column("host", 96)
	col.add_child(_host_maps)
	_host_worlds = DragScroll.new()
	_host_worlds.custom_minimum_size = Vector2(530, 3 * 96 + 2 * 8)
	col.add_child(_host_worlds)
	_world_list = UI.vbox(8)
	_world_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host_worlds.add_child(_world_list)
	_host_rules["difficulty"] = _difficulty_pick()
	col.add_child(_host_rules["difficulty"])
	_host_password = LineEdit.new()
	_host_password.placeholder_text = "Password, optional"
	_host_password.max_length = 32
	_host_password.custom_minimum_size = Vector2(500, 72)
	col.add_child(_host_password)

	var right := UI.vbox(4)
	_area(right, s, 620, 142, 48, 160)
	var from := UI.Segmented.new()
	from.setup(["New world", "Continue"], 0, 72)
	from.picked.connect(func(i): _open_host(i == 1))
	_host_from = from
	right.add_child(from)
	var scroll := DragScroll.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(scroll)
	var list := UI.vbox(4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for e in SWITCHES:
		var row := UI.hbox(20)
		row.custom_minimum_size = Vector2(0, 72)
		var l := UI.label(e[1], 32)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
		var sw := UI.Switch.new()
		row.add_child(sw)
		list.add_child(row)
		_host_rules[e[0]] = sw
		if SWITCH_HINTS.has(e[0]):
			list.add_child(UI.label(SWITCH_HINTS[e[0]], 22, UI.DIM))
	for e in SENSES:
		var row := UI.hbox(20)
		row.custom_minimum_size = Vector2(0, 72)
		var l := UI.label(e[1], 32)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(l)
		var pick := UI.Segmented.new()
		var words: Array = Rules.CHOICES[e[0]]
		pick.setup(words.map(func(w): return w.capitalize()), words.find(Rules.DEFAULTS[e[0]]), 72)
		pick.custom_minimum_size = Vector2(360, 0)
		row.add_child(pick)
		list.add_child(row)
		_host_rules[e[0]] = pick
	_go_button(s, "Start").pressed.connect(_start_host)
	return s


func _build_servers() -> Control:
	var s := _screen_titled("Multiplayer", _show.bind("main"))
	var host := UI.button("Host a game", 280, 92, "Primary")
	host.pressed.connect(func(): _open_host(false))
	host.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	host.offset_left = -328
	host.offset_right = -48
	host.offset_top = 32
	host.offset_bottom = 124
	s.add_child(host)

	var col := UI.vbox(10)
	_area(col, s, 48, 150, 48, 40)
	var scroll := DragScroll.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	_server_list = UI.vbox(8)
	_server_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_server_list)

	_address_row = UI.hbox(10)
	col.add_child(_address_row)
	var add := UI.button("Add by address", 260, 80, "Glass")
	_address_row.add_child(add)
	_address_fields = UI.hbox(10)
	_address_fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address_fields.visible = false
	_address_row.add_child(_address_fields)
	_address_fields.add_child(UI.label("Address", 28))
	_address_edit = LineEdit.new()
	_address_edit.placeholder_text = "name or IP"
	_address_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address_fields.add_child(_address_edit)
	_address_fields.add_child(UI.label("Port", 28))
	_port_edit = LineEdit.new()
	_port_edit.text = str(Net.GAME_PORT)
	_port_edit.max_length = 5
	_port_edit.custom_minimum_size = Vector2(150, 0)
	_port_edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	_address_fields.add_child(_port_edit)
	for edit: LineEdit in [_address_edit, _port_edit]:
		edit.text_submitted.connect(func(_t): _on_add_server())
	add.pressed.connect(func():
		if _address_fields.visible and _address_edit.text != "":
			_on_add_server()
		else:
			_address_fields.visible = not _address_fields.visible
			if _address_fields.visible:
				_address_edit.grab_focus())
	_cancel_btn = UI.button("Cancel connection", 300, 80)
	_cancel_btn.visible = false
	_cancel_btn.pressed.connect(func():
		Net.leave()
		_end_connecting()
		_status.text = "Connection cancelled.")
	_address_row.add_child(_cancel_btn)
	return s


func _build_password() -> Control:
	var s := _screen_titled("Password", _leave_password)
	var col := UI.vbox(14)
	col.position = Vector2(48, 160)
	s.add_child(col)
	_password_address = UI.label("", 28, UI.DIM)
	col.add_child(_password_address)
	_password_edit = LineEdit.new()
	_password_edit.placeholder_text = "Server password"
	_password_edit.max_length = 32
	_password_edit.custom_minimum_size = Vector2(560, 84)
	_password_edit.text_submitted.connect(func(_t): _join_with_password())
	col.add_child(_password_edit)
	var join := UI.button("Join", 560, 92, "Primary")
	join.pressed.connect(_join_with_password)
	col.add_child(join)
	return s


func _build_character() -> Control:
	var s := _screen()
	var editor := CharacterEditor.new()
	var name_edit := LineEdit.new()
	name_edit.text = Net.player_name
	name_edit.placeholder_text = "Your name"
	name_edit.max_length = 14
	name_edit.custom_minimum_size = Vector2(0, 76)
	name_edit.add_theme_font_size_override("font_size", 34)
	name_edit.text_changed.connect(func(t: String):
		Net.player_name = t.strip_edges() if not t.strip_edges().is_empty() else "Survivor"
		Net.save_identity())
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 100)  # the title bar sits over it
	editor.setup(Net.character, name_edit, spacer)
	editor.changed.connect(func():
		Net.character = editor.get_data()
		Net.save_identity())
	_area(editor, s, 48, 24, 48, 24)
	s.add_child(UI.title_bar("Character", _show.bind("main")))
	return s


func _build_settings() -> Control:
	var s := _screen_titled("Settings", _show.bind("main"))
	_area(SettingsPanel.new(), s, 48, 160, 64, 24)
	return s


# ---------------------------------------------------------------- navigation

func _show(screen: String) -> void:
	_current = screen
	_status.text = "" if screen == "host" else _status.text
	if screen == "main":
		_fill_main()
		_background.set_map(Settings.last_map)
	elif screen == "maps":
		_background.set_map(_maps["solo"])
		_show_solo_buttons()
	elif screen == "host":
		_background.set_map(_maps["host"])
	for k in _screens:
		_screens[k].visible = k == screen
	_show_credit()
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
			_show("servers")
		elif _current != "main":
			_show("main")
		else:
			get_tree().quit()


func _process(delta: float) -> void:
	_status_card.visible = _status.text != ""
	if _connecting:
		_connect_timer -= delta
		if _connect_timer <= 0.0:
			Net.leave()
			_end_connecting()
			_status.text = "Connection timed out. Check the address and that the server is running."
	elif _current == "servers":
		_refresh_timer -= delta
		if _refresh_timer <= 0.0:
			_probe_all()


# ---------------------------------------------------------------- server list

func _refresh_all() -> void:
	_probe.cancel_all()
	_info.clear()
	_refresh_list()
	_probe_all()


## Asks every listed server again; the rows update as the answers come.
func _probe_all() -> void:
	_refresh_timer = REFRESH_SECONDS
	for key in _rows:
		var at: PackedStringArray = str(key).rsplit(":", true, 1)
		_probe.probe(at[0], int(at[1]))
	if _community.servers.is_empty():
		_community.fetch()


## Saved, public and Wi-Fi games in one list.
func _refresh_list() -> void:
	for c in _server_list.get_children():
		_server_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	for i in _servers.size():
		_server_list.add_child(_server_row(_servers[i], i))
	for e in _community.servers:
		_server_list.add_child(_server_row(e, -1))
	for ip in Net.games:
		_server_list.add_child(_server_row({"name": str(Net.games[ip]["name"]), "host": ip,
			"port": int(Net.games[ip].get("port", Net.GAME_PORT))}, -1, true))
	if _server_list.get_child_count() == 0:
		_server_list.add_child(UI.label("Looking for games...", 28, UI.DIM))


## One tappable server row. It shows the name at once and fills in details when the query answers.
func _server_row(e: Dictionary, deletable: int, wifi := false) -> Control:
	var row := UI.hbox(8)
	var join := UI.button("", 0, 100, "Glass")
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join.pressed.connect(_join.bind(e["host"], e["port"]))
	row.add_child(join)
	var cells := UI.hbox(20)
	cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cells.offset_left = 24
	cells.offset_right = -24
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	join.add_child(cells)
	var parts := {}
	for part in [["name", 0, str(e["name"])], ["map", 340, "%s:%d" % [e["host"], e["port"]]], ["players", 120, ""], ["ping", 210, "Wi-Fi" if wifi else ""]]:
		var l := UI.label(part[2], 32 if part[0] == "name" else 26, UI.TEXT if part[0] in ["name", "players"] else UI.DIM, part[0] == "name")
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.custom_minimum_size = Vector2(part[1], 0)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if part[1] == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cells.add_child(l)
		parts[part[0]] = l
	var lock := UI.icon_rect(UI.icon("lock", 40), UI.BONE)
	lock.custom_minimum_size = Vector2(44, 0)
	lock.modulate.a = 0.0
	cells.add_child(lock)
	parts["lock"] = lock
	parts["wifi"] = wifi
	parts["row"] = row
	if deletable >= 0:
		var del := UI.button("", 92, 100, "Glass", "x")
		del.pressed.connect(_remove_server.bind(deletable))
		row.add_child(del)
	var key: String = QueryProbe.key_of(e["host"], e["port"])
	if not _rows.has(key):
		_rows[key] = []
		_probe.probe(e["host"], e["port"])
	_rows[key].append(parts)
	if _info.has(key):
		_show_info(parts, _info[key])
	return row


func _on_probe_result(key: String, info: Dictionary) -> void:
	_info[key] = info
	for parts in _rows.get(key, []):
		if is_instance_valid(parts["row"]):
			_show_info(parts, info)


func _show_info(parts: Dictionary, info: Dictionary) -> void:
	var row: Control = parts["row"]
	if info.is_empty():
		parts["players"].text = ""
		parts["ping"].text = "No answer"
		row.modulate = Color(1, 1, 1, 0.6)
		return
	var mismatch: bool = info["version"] != Net.GAME_VERSION or info["protocol"] != Net.PROTOCOL
	parts["name"].text = str(info["name"])
	parts["map"].text = str(UI.MAPS.get(info["map"], [info["map"]])[0])
	parts["players"].text = "%d / %d" % [info["players"], info["max_players"]]
	parts["ping"].text = "Needs %s" % info["version"] if mismatch else ("Wi-Fi" if parts["wifi"] else "%d ms" % info["ping"])
	parts["lock"].modulate.a = 1.0 if info["locked"] else 0.0
	row.modulate = UI.HOT if mismatch else Color.WHITE


func _on_add_server() -> void:
	var address := _address_edit.text.strip_edges()
	var port := _port_edit.text.strip_edges()
	if not address.is_empty() and not address.contains(":") and not port.is_empty():
		address += ":" + port
	var parsed := ServerStore.parse_address(address, Net.GAME_PORT)
	if parsed.is_empty():
		_status.text = "That is not a valid address and port."
		return
	ServerStore.add(_servers, parsed["host"], parsed["host"], parsed["port"])
	ServerStore.save_all(_servers)
	_address_edit.text = ""
	_port_edit.text = str(Net.GAME_PORT)
	_address_fields.visible = false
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


# ---------------------------------------------------------------- saves and starting

func _save_dir(solo: bool) -> String:
	return save_root.path_join("saves_solo" if solo else "saves")


## Every saved world of this device, hosted and solo, newest first: [{solo, dir, data, time}].
func _saved_worlds() -> Array:
	var out: Array = []
	for solo in [false, true]:
		SaveSystem.dir = _save_dir(solo)
		for data: Dictionary in SaveSystem.all():
			out.append({"solo": solo, "dir": SaveSystem.dir, "data": data,
				"time": FileAccess.get_modified_time("%s/world_%d.json" % [SaveSystem.dir, int(data.get("seed", 0))])})
	out.sort_custom(func(a, b): return a["time"] > b["time"])
	return out


## The Host a game screen: the defaults for a new world, the values of the world picked for Continue.
func _open_host(continue_game: bool, world := {}) -> void:
	var worlds := _saved_worlds()
	_host_from.visible = not worlds.is_empty()
	if continue_game and worlds.is_empty():
		_status.text = "No saved game found."
		return
	_host_continue = continue_game
	_host_from.selected = 1 if continue_game else 0
	_host_save = (worlds[0] if world.is_empty() else world) if continue_game else {}
	var data: Dictionary = _host_save.get("data", {})
	var saved: Dictionary = Rules.sanitize(data.get("rules", {}))
	for key in _host_rules:
		if Rules.CHOICES.has(key):
			_host_rules[key].selected = Rules.CHOICES[key].find(saved[key])
		else:
			_host_rules[key].button_pressed = saved[key]
			_host_rules[key].queue_redraw()
	_host_password.text = str(data.get("password", ""))
	_host_maps.visible = not continue_game
	_host_worlds.visible = continue_game
	for c in _world_list.get_children():
		_world_list.remove_child(c)
		c.queue_free()
	if continue_game:
		_pick_map("host", str(data.get("map", "town")), false)
		_background.set_map(_maps["host"])
		for w: Dictionary in worlds:
			var map := str(w["data"].get("map", "town"))
			var b := UI.button("%s  -  day %d%s" % [UI.MAPS.get(map, [map])[0], int(w["data"].get("day", 1)), "  -  solo" if w["solo"] else ""],
				500, 96, "Glass", "", 30)
			b.toggle_mode = true
			b.button_pressed = w["dir"] == _host_save["dir"] and int(w["data"]["seed"]) == int(data["seed"])
			b.pressed.connect(_open_host.bind(true, w))
			_world_list.add_child(b)
	_show("host")


## What is chosen here wins over what the save holds.
func _start_host() -> void:
	var rules := {}
	for key in _host_rules:
		rules[key] = Rules.CHOICES[key][_host_rules[key].selected] if Rules.CHOICES.has(key) else _host_rules[key].button_pressed
	var data: Dictionary = _host_save.get("data", {}) if _host_continue else {}
	if _host_continue and data.is_empty():
		return
	# A continued world is saved back where it came from, solo ones too.
	_start_local(false, data, Rules.sanitize(rules), _host_password.text.strip_edges(), str(_host_save.get("dir", "")))


## Solo takes only the difficulty: from the picker for a new game, from the save for Continue.
func _start_solo(continue_game: bool) -> void:
	var data := {}
	var difficulty: String = DIFFICULTIES[_solo_difficulty.selected]
	if continue_game:
		data = _solo_save(_maps["solo"])
		if data.is_empty():
			_status.text = "No saved game found."
			return
		difficulty = Rules.sanitize(data.get("rules", {}))["difficulty"]
	_start_local(true, data, Rules.sanitize({"difficulty": difficulty}), "")


## data is the save to continue, or {} for a new game on the picked map.
func _start_local(solo: bool, data: Dictionary, rules: Dictionary, password: String, dir := "") -> void:
	SaveSystem.dir = _save_dir(solo) if dir.is_empty() else dir
	Net.pending_load = data
	Net.rules = rules
	Net.password = password
	if data.is_empty():
		GameState.map_name = _maps["solo" if solo else "host"]
	else:
		GameState.map_name = str(data.get("map", "town"))
	if Net.host(Net.GAME_PORT, 1 if solo else Net.MAX_PLAYERS, solo) != OK:
		Net.leave()  # drops the rules and the password
		_status.text = "Could not start the game. Is another game already using port %d?" % Net.GAME_PORT
		return
	_enter_world()
