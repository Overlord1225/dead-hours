extends Control
## Main menu built in code over a moving street. Screens: main, maps and solo_slot (solo), the three steps of hosting (host_map,
## host_slot, host), servers (joining), password, settings, credits. One shows at a time. The server list queries
## each server for its name, map, players, version and ping, and refreshes itself.

const DragScroll := preload("res://scripts/drag_scroll.gd")
const UI := preload("res://scripts/ui.gd")
const ServerStore := preload("res://scripts/server_store.gd")
const Rules := preload("res://scripts/server_rules.gd")
const SettingsPanel := preload("res://scripts/settings_panel.gd")
const Background := preload("res://scripts/menu_background.gd")
const QueryProbe := preload("res://scripts/query_probe.gd")
const CommunityList := preload("res://scripts/community_list.gd")
const Saves := preload("res://scripts/save_slots.gd")
const CreditsRoll := preload("res://scripts/credits_roll.gd")
const CharacterEditor := preload("res://scripts/character_editor.gd")
const MyWorlds := preload("res://scripts/my_worlds.gd")
const Recovery := preload("res://scripts/recovery.gd")
const CONNECT_TIMEOUT := 10.0
const REFRESH_SECONDS := 10.0
const GO_W := 300  # Continue and Start: the two of them are as wide as the slot list
const CARD_W := 620  # a map card: wide enough that the third one is reached by scrolling
const SLOT_H := 150.0  # a save slot: tall enough that the list of three scrolls
const DIFFICULTIES := ["easy", "normal", "hardcore"]  # the order of the difficulty pickers
const MAP_IDS := ["suburb", "city", "ulap", "playtest"]  # in the order shown
const HIDDEN_MAPS := ["playtest"]  # kept for tests and dedicated servers, not offered to players
# The "respawn" box is worded the other way round: ticked is permadeath, which is "respawn" off.
const SWITCHES := [["respawn", "Permadeath"], ["keep_inventory", "Keep items after death"],
	["pvp", "Players can hurt each other"], ["whitelist", "Whitelist only"],
	["hordes", "Zombie hordes"], ["refill", "Loot refill"]]
const SENSES := [["sight", "Zombie sight"], ["hearing", "Zombie hearing"], ["memory", "Zombie memory"]]
const BACK := {"solo_slot": "maps", "host_slot": "host_map", "host": "host_slot", "servers": "host_map", "password": "servers", "characters": "servers"}  # else main
const SWITCH_HINTS := {"respawn": "Gone for good on death. Cannot be changed later.",
	"whitelist": "Only the players on your list can join.",
	"refill": "Undermines the planned self-sustainability."}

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
@warning_ignore("unused_private_class_variable")
var _main_box: Control
var _maps := {"solo": "suburb", "host": "suburb"}  # map picked for a new game
var _map_cards := {}  # "solo"/"host" -> {map: Button}
const MAP_WORDS := {"suburb": "Streets and family homes", "city": "Tall buildings on the bay", "ulap": "Terraces and forest",
	"playtest": "Every kind of thing, close together"}
var _server_list: VBoxContainer
var _community: Node
var _probe: Node
var _rows := {}  # "host:port" -> rows showing that server
var _info := {}  # "host:port" -> last query answer ({} = no answer)
var _address_row: Control
var _address_edit: LineEdit
var _port_edit: LineEdit
var _address_fields: Control
var _add_button: Button
var _code_button: Button
var _code_edit: LineEdit  # a recovery code for the next join
var _character_list: VBoxContainer
var _character_status := {}  # "host:port" -> [{label, id}] on the characters screen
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
var _password_check: Button  # the password field shows only when ticked
var _before_hardcore: Variant = null  # Permadeath as it was before Hardcore ticked it
var _slot_boxes := {}  # "solo"/"host" -> the list of the map's save slots
var _slot_pick := {"solo": -1, "host": -1}  # -1 = choose one when the slots are shown
var _go := {}  # "solo"/"host" -> "Start", or "New" on a used slot
var _continue := {}  # "solo"/"host" -> Continue, greyed out on an empty or old slot
var _solo_go: Button
var _solo_continue: Button
var _solo_difficulty: Control
var _host_filled := ""  # "map/slot" whose settings the Host a game screen shows
var _host_saved := {}  # the rules stored in that slot's world; {} for an empty slot
var _host_made := false  # the slot holds a world: its set up is fixed, apart from the password and the whitelist
var _host_where: Label  # which map and slot the settings are for
var _asking: Control  # the "are you sure" box, over everything
var _creation: Control  # the character screen, made when a new survivor is needed
var _creation_from := "solo_slot"  # the screen its Back returns to


func _ready() -> void:
	theme = UI.theme()
	GameState.new_character = {}
	for child in get_tree().root.get_children():
		if child.name == "Loading":
			child.queue_free()  # left over from a world that did not open
	Sfx.menu_music(true)
	_background = Background.new()
	add_child(_background)
	_background.set_map(Settings.last_map)
	for k in _maps:
		_maps[k] = Settings.last_map if MAP_IDS.has(Settings.last_map) and not HIDDEN_MAPS.has(Settings.last_map) else "suburb"

	_servers = ServerStore.load_all()
	_screens["main"] = _screen()
	_screens["maps"] = _build_maps()
	_screens["solo_slot"] = _build_solo_slot()
	_screens["host_map"] = _build_host_map()
	_screens["host_slot"] = _build_host_slot()
	_screens["host"] = _build_host()
	_screens["servers"] = _build_servers()
	_screens["password"] = _build_password()
	_screens["characters"] = _build_characters()
	_screens["settings"] = _build_settings()
	_screens["credits"] = _build_credits()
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
	if Net.rejoin:
		Net.rejoin = false
		_show("servers")
		_join(Net.last_ip, Net.last_port, Net.join_password)
		if _connecting:
			_status.text = "You were away. Rejoining %s:%d ..." % [Net.last_ip, Net.last_port]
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


## One of the pair of big buttons in the bottom right corner, `place` buttons in from the right. Both are the same size.
func _go_button(parent: Control, text: String, place := 0) -> Button:
	var b := UI.button(text, GO_W, 100, "Primary", "", 32)
	b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_right = -48 - place * (GO_W + 12)
	b.offset_left = b.offset_right - GO_W
	b.offset_top = -140
	b.offset_bottom = -40
	parent.add_child(b)
	return b


func _menu_item(text: String, icon_name: String, w: float, kind: String, action: Callable) -> Button:
	var b := UI.button(text, w, 76, kind, icon_name, 36)  # five of them fit a 720 high screen
	b.pressed.connect(action)
	return b


## The logo, the four ways on and Exit, stacked down the middle.
func _fill_main() -> void:
	var root: Control = _screens["main"]
	for c in root.get_children():
		c.queue_free()
	# Everything hangs from the middle of the top edge, so that it stays centred on any screen.
	var side := Control.new()
	side.set_anchors_preset(Control.PRESET_CENTER_TOP)
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(side)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# the picture has no margin of its own: keep it well inside the painted frame, 9 px in from the sign's edge
	logo.position = Vector2(-111, 32)
	logo.size = Vector2(222, 194)
	# the logo on its own black sign, on two poles that run off the screen
	side.add_child(UI.post(Rect2(-132, 20, 34, 2000)))
	side.add_child(UI.post(Rect2(98, 20, 34, 2000)))
	var sign_panel := Panel.new()
	sign_panel.add_theme_stylebox_override("panel", UI.plate("black", UI.BONE, 0))
	sign_panel.position = Vector2(-145, 8)
	sign_panel.size = Vector2(290, 240)
	side.add_child(sign_panel)
	side.add_child(logo)

	var col := UI.vbox(10)
	col.position = Vector2(-220, 256)
	side.add_child(col)
	col.add_child(_menu_item("Solo", "", 440, "Primary", _show.bind("maps")))
	col.add_child(_menu_item("Multiplayer", "", 440, "", _open_host))
	col.add_child(_menu_item("Settings", "", 440, "", _show.bind("settings")))
	col.add_child(_menu_item("Credits", "", 440, "", _show.bind("credits")))
	col.add_child(_menu_item("Exit", "", 440, "", func(): get_tree().quit()))

	var version := UI.label(Net.GAME_VERSION, 24, UI.TEXT)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 28)
	version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(version)


## A tall card: a large picture of the map, its name, what it is and a short line. The one last played wears a tag.
func _map_card(map: String) -> Button:
	var b := UI.button("", 0, 0, "Glass")
	b.toggle_mode = true
	for state in ["pressed", "hover_pressed"]:  # the chosen card is light
		b.add_theme_stylebox_override(state, UI.plate("white", UI.INK, 0))
	b.custom_minimum_size.x = CARD_W
	var col := UI.vbox(2)
	_area(col, b, 8, 8, 8, 12)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = load("res://assets/ui/map-%s.webp" % map)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pic)
	var words := UI.vbox(0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset := MarginContainer.new()
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["margin_left", "margin_right"]:
		inset.add_theme_constant_override(side, 20)
	inset.add_theme_constant_override("margin_top", 10)
	inset.add_child(words)
	col.add_child(inset)
	var title := UI.label(UI.MAPS[map][0], 38, UI.TEXT, true)
	var sub := UI.label(UI.MAPS[map][1], 26, UI.TEXT)
	var line := UI.label(MAP_WORDS[map], 22, UI.DIM)
	title.uppercase = true
	for l: Label in [title, sub, line]:
		l.clip_text = true
		words.add_child(l)
	var tag := UI.card(UI.PAN, 12, "red")
	tag.name = "LastPlayed"
	tag.position = Vector2(8, 24)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag_words := UI.label("Last played", 24, UI.TEXT, true)
	tag_words.uppercase = true
	tag.add_child(tag_words)
	tag.visible = map == Settings.played_map
	b.add_child(tag)
	# a chosen card turns light, so its words turn dark
	b.toggled.connect(func(on: bool):
		title.add_theme_color_override("font_color", UI.INK if on else UI.TEXT)
		sub.add_theme_color_override("font_color", UI.INK if on else UI.TEXT)
		line.add_theme_color_override("font_color", UI.INK if on else UI.DIM))
	return b


## Solo and Multiplayer, step 1: which map, tall cards side by side that scroll. Tapping one goes on to its save slots.
func _map_screen(kind: String, title: String, subtitle: String) -> Control:
	var s := _screen()
	var veil := UI.shade(Color(0.05, 0.05, 0.04, 0.72))
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(veil)
	var back := UI.button("", 104, 80, "Glass", "back")
	back.position = Vector2(48, 28)
	back.pressed.connect(_show.bind("main"))
	s.add_child(back)
	var head := UI.label(title, 64, UI.TEXT, true)
	head.uppercase = true
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_top = 28
	head.offset_bottom = 108
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(head)
	var words := UI.label(subtitle, 26, UI.DIM)
	words.position = Vector2(48, 116)
	s.add_child(words)
	var across := DragScroll.new()
	across.sideways()
	across.mouse_drag = true
	_area(across, s, 46, 160, 46, 36)
	var row := UI.hbox(22)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	across.add_child(row)
	_map_cards[kind] = {}
	for map in MAP_IDS.filter(func(m): return not HIDDEN_MAPS.has(m)):
		var card := _map_card(map)
		card.pressed.connect(func():
			_pick_map(kind, map, false)
			_show(kind + "_slot"))
		row.add_child(card)
		_map_cards[kind][map] = card
	_pick_map(kind, _maps[kind], false)
	return s


## The street behind changes at once with the choice.
@warning_ignore("shadowed_variable_base_class")
func _pick_map(kind: String, map: String, show := true) -> void:
	if _maps[kind] != map:
		_slot_pick[kind] = -1
	_maps[kind] = map
	for id in _map_cards[kind]:
		_map_cards[kind][id].button_pressed = id == map
	if show:
		_show_slots(kind)
		_background.set_map(map)


func _difficulty_pick(w := 500.0, h := 76.0) -> Control:
	var pick := UI.Segmented.new()
	pick.setup(DIFFICULTIES.map(func(d): return d.capitalize()), DIFFICULTIES.find(Rules.DEFAULTS["difficulty"]), h)
	pick.custom_minimum_size = Vector2(w, 0)
	pick.swipe = true
	return pick


func _build_maps() -> Control:
	return _map_screen("solo", "Solo", "Choose a map")


## Solo, step 2: which save slot of that map, and how hard a new game in it is.
func _build_solo_slot() -> Control:
	var s := _screen_titled("Save slot", _show.bind("maps"))
	_solo_difficulty = _difficulty_pick(500, 70)
	_solo_difficulty.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_solo_difficulty.offset_left = -548
	_solo_difficulty.offset_right = -48
	_solo_difficulty.offset_top = 36
	_solo_difficulty.offset_bottom = 106
	s.add_child(_solo_difficulty)
	var hint := UI.label("Hardcore: death is permanent and ends the world.", 22, UI.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.offset_left = -548
	hint.offset_right = -48
	hint.offset_top = 114
	s.add_child(hint)
	_slot_boxes["solo"] = _slot_list(s)
	_start_buttons(s, "solo", _start_solo)
	_solo_go = _go["solo"]
	_solo_continue = _continue["solo"]
	return s


## The box the save slots go in, inside a list that drags.
func _slot_list(s: Control) -> VBoxContainer:
	var scroll := DragScroll.new()
	scroll.mouse_drag = true
	_area(scroll, s, 260, 160, 260, 160)
	var slots := UI.vbox(12)
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(slots)
	return slots


## New and Continue in the bottom right corner. `start` takes whether to continue.
func _start_buttons(s: Control, kind: String, start: Callable) -> void:
	_go[kind] = _go_button(s, "Start")
	_go[kind].pressed.connect(start.bind(false))
	var b := _go_button(s, "Continue", 1)
	b.pressed.connect(start.bind(true))
	_continue[kind] = b


# ---------------------------------------------------------------- save slots

## Lists the slots of the picked map and sets the buttons for the chosen one.
func _show_slots(kind: String) -> void:
	if not _slot_boxes.has(kind):
		return
	Saves.adopt(save_root, MAP_IDS)
	Saves.split(save_root, MAP_IDS)
	var map: String = _maps[kind]
	var worlds: Array = []
	for i in Saves.COUNT:
		worlds.append(Saves.read(save_root, map, i, kind))
	if _slot_pick[kind] < 0:
		_slot_pick[kind] = _first_choice(kind, map, worlds)
	var pick: int = _slot_pick[kind]
	var box: VBoxContainer = _slot_boxes[kind]
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	for i in Saves.COUNT:
		box.add_child(_slot_row(kind, i, worlds[i], i == pick))
	var data: Dictionary = worlds[pick]
	var usable := not data.is_empty() and not Saves.old(data)
	_continue[kind].disabled = not usable
	_continue[kind].text = "Continue (day %d)" % int(data.get("day", 1)) if usable else "Continue"
	_go[kind].text = "Start" if data.is_empty() else "New"
	_go[kind].disabled = not data.is_empty()  # the save is deleted first
	if kind == "host":
		_host_where.text = "%s, slot %d" % [UI.MAPS.get(map, [map])[0], pick + 1]  # the tests' map has no name
	if kind == "host" and _host_filled != "%s/%d" % [map, pick]:
		_host_filled = "%s/%d" % [map, pick]
		_fill_host(data if usable else {})


## The newest world that can be continued, else the first empty slot, else slot 1.
func _first_choice(kind: String, map: String, worlds: Array) -> int:
	var best := -1
	var newest := 0
	for i in worlds.size():
		if not worlds[i].is_empty() and not Saves.old(worlds[i]) and Saves.time(save_root, map, i, kind) > newest:
			newest = Saves.time(save_root, map, i, kind)
			best = i
	if best >= 0:
		return best
	return maxi(0, worlds.find({}))


func _slot_row(kind: String, slot: int, data: Dictionary, on: bool) -> Control:
	var row := UI.hbox(12)
	var h := SLOT_H
	var card := UI.button("", 0, h, "Glass")
	card.toggle_mode = true
	card.button_pressed = on
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.pressed.connect(func():
		_slot_pick[kind] = slot
		_show_slots(kind))
	row.add_child(card)
	var line := UI.hbox(24)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 24
	line.offset_right = -line.offset_left
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(line)
	var words: Array = slot_words(data)
	var ink: Color = UI.INK if on else (UI.DIM if data.is_empty() else UI.TEXT)
	var number := UI.label(str(slot + 1), 56, ink, true)
	number.custom_minimum_size.x = 50
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(number)
	var text := UI.vbox(0)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(text)
	var stale := not data.is_empty() and Saves.old(data)
	for part in [[words[0], 36, UI.HOT if stale and not on else ink, true], [words[1], 27, ink, false]]:
		var l := UI.label(part[0], part[1], part[2], part[3])
		l.clip_text = true
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.add_child(l)
	if not data.is_empty():
		var del := UI.button("", 116, h, "Glass", "trash")
		for state in ["normal", "hover"]:
			del.add_theme_stylebox_override(state, UI.plate("red", UI.BONE, 0))
		del.pressed.connect(_ask_delete.bind(kind, slot, data))
		row.add_child(del)
	return row


## The two lines of a slot: [title, details].
static func slot_words(data: Dictionary) -> Array:
	if data.is_empty():
		return ["Empty", "Start a new game here"]
	var who := str(data.get("name", ""))
	var day := int(data.get("day", 1))
	if Saves.old(data):
		var parts := [str(data.get("game", "")), "day %d" % day, who]
		return ["Old version", "%s. Cannot be continued" % ", ".join(parts.filter(func(p): return p != ""))]
	@warning_ignore("integer_division")
	var minutes := int(data.get("played", 0.0)) / 60
	@warning_ignore("integer_division")
	var played := "%d h %d min" % [minutes / 60, minutes % 60] if minutes >= 60 else "%d min" % minutes
	return ["Day %d%s" % [day, "" if who.is_empty() else ", " + who],
		"%s, played %s" % [str(Rules.sanitize(data.get("rules", {}))["difficulty"]).capitalize(), played]]


func _ask_delete(kind: String, slot: int, data: Dictionary) -> void:
	var words: Array = slot_words(data)
	_ask("Delete slot %d?" % (slot + 1), "%s. This world is lost for good.%s" % [words[0], others_warning(data)], "Delete", func():
		Saves.clear(save_root, _maps[kind], slot, kind)
		_host_filled = ""
		_show_slots(kind))


## The warning for a world in which other players have characters, "" for one without.
static func others_warning(data: Dictionary) -> String:
	var players: Variant = data.get("players", {})
	if not players is Dictionary:
		return ""
	var names: Dictionary = data.get("names", {})
	var others: Array = players.keys().filter(func(uid): return uid != Net.player_uid)
	if others.is_empty():
		return ""
	var who := ", ".join(PackedStringArray(others.slice(0, 4).map(func(uid): return str(names.get(uid, "?")))))
	if others.size() > 4:
		who += " and more"
	return "\nWarning: %d other player%s a character in it (%s). %s lost too." % [others.size(),
		" has" if others.size() == 1 else "s have", who, "It is" if others.size() == 1 else "They are"]


## A box over the screen: "Keep" closes it, `yes` does `action`.
func _ask(title: String, body: String, yes: String, action: Callable) -> void:
	_close_ask()
	_asking = _screen()
	_asking.add_child(UI.shade(Color(0.05, 0.05, 0.04, 0.7)))
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_asking.add_child(middle)
	var card := UI.card(UI.PAN, 40)
	card.custom_minimum_size = Vector2(760, 0)
	# A plate keeps little room above and below, which put the buttons over its painted frame.
	var face: StyleBox = card.get_theme_stylebox("panel")
	face.content_margin_top = 28
	face.content_margin_bottom = 32
	middle.add_child(card)
	var col := UI.vbox(18)
	card.add_child(col)
	col.add_child(UI.label(title, 48, UI.TEXT, true))
	col.add_child(UI.wrapped(body, 32, UI.TEXT))
	var row := UI.hbox(20)
	col.add_child(row)
	var keep := UI.button("Keep", 320, 92)
	keep.pressed.connect(_close_ask)
	row.add_child(keep)
	var go := UI.button(yes, 320, 92, "Primary")
	go.pressed.connect(func():
		_close_ask()
		action.call())
	row.add_child(go)
	add_child(_asking)


func _close_ask() -> void:
	if _asking:
		_asking.queue_free()
		_asking = null


## A button in the top right corner, level with the title.
func _corner_button(parent: Control, text: String, action: Callable) -> Button:
	var b := UI.button(text, 280, 92, "Primary")
	b.pressed.connect(action)
	b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	b.offset_left = -328
	b.offset_right = -48
	b.offset_top = 32
	b.offset_bottom = 124
	parent.add_child(b)
	return b


## Hosting, step 1: which map. Joining someone else's game is the corner button.
func _build_host_map() -> Control:
	var s := _map_screen("host", "Multiplayer", "Host a game: choose a map")
	var join := _corner_button(s, "JOIN A GAME", _show.bind("servers"))
	for state in ["normal", "hover"]:
		join.add_theme_stylebox_override(state, UI.plate("red", UI.BONE, 0))
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		join.add_theme_color_override(state, UI.TEXT)
	return s


## Hosting, step 2: which save slot of that map.
func _build_host_slot() -> Control:
	var s := _screen_titled("Save slot", _show.bind("host_map"))
	_slot_boxes["host"] = _slot_list(s)
	_go_button(s, "Next").pressed.connect(_show.bind("host"))
	return s


## Hosting, step 3: what a host picks before the world loads. All of it fits one screen.
func _build_host() -> Control:
	var s := _screen_titled("Set up", _show.bind("host_slot"))
	var across := UI.hbox(48)
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_area(across, s, 48, 144, 48, 0)

	var col := UI.vbox(8)
	col.custom_minimum_size = Vector2(480, 0)
	across.add_child(col)
	_host_where = UI.label("", 30, UI.BONE)
	_host_where.clip_text = true
	col.add_child(_host_where)
	col.add_child(UI.label("Difficulty", 28))
	_host_rules["difficulty"] = _difficulty_pick(480, 64)
	_host_rules["difficulty"].picked.connect(func(_i): _lock_permadeath())
	col.add_child(_host_rules["difficulty"])
	_password_check = UI.Check.new("Password", "Players must type it to join.")
	col.add_child(_password_check)
	_host_password = LineEdit.new()
	_host_password.placeholder_text = "Server password"
	_host_password.max_length = 32
	_host_password.custom_minimum_size = Vector2(480, 64)
	_host_password.visible = false
	col.add_child(_host_password)
	_host_password.text_changed.connect(func(_t): _status.text = "")
	_password_check.toggled.connect(func(on: bool):
		_host_password.visible = on
		_status.text = "")

	var list := UI.vbox(2)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	across.add_child(list)
	for e in SWITCHES:
		var box := UI.Check.new(e[1], SWITCH_HINTS.get(e[0], ""))
		list.add_child(box)
		_host_rules[e[0]] = box
	# unticking permadeath asks first; `pressed` comes from a finger only, never from filling the screen
	var permadeath: Button = _host_rules["respawn"]
	permadeath.pressed.connect(func():
		if permadeath.button_pressed:
			return
		permadeath.button_pressed = true
		_ask("Turn permadeath off?", "Players who die will come back. This cannot be changed after the world is created.", "Turn it off",
			func(): permadeath.button_pressed = false))
	# ticking refill asks first, the same way
	var refill: Button = _host_rules["refill"]
	refill.pressed.connect(func():
		if not refill.button_pressed:
			return
		refill.button_pressed = false
		_ask("Turn loot refill on?", "Emptied containers fill up again. This undermines the self-sustainability (farming and so on) planned for later.", "Turn it on",
			func(): refill.button_pressed = true))
	for e in SENSES:  # below the password
		var l := UI.label(e[1], 28)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var pick := UI.Segmented.new()
		var words: Array = Rules.CHOICES[e[0]]
		pick.setup(words.map(func(w): return w.capitalize()), words.find(Rules.DEFAULTS[e[0]]), 56)
		pick.custom_minimum_size = Vector2(270, 0)
		_host_row(col, l, pick)
		_host_rules[e[0]] = pick
	_start_buttons(s, "host", _start_host)
	return s


func _host_row(list: Control, words: Control, control: Control) -> void:
	var row := UI.hbox(12)
	row.custom_minimum_size = Vector2(0, 56)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	row.add_child(control)
	list.add_child(row)


func _build_servers() -> Control:
	var s := _screen_titled("Join a game", _show.bind("host_map"))

	var col := UI.vbox(10)
	_area(col, s, 48, 150, 48, 40)
	var scroll := DragScroll.new()
	scroll.mouse_drag = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	_server_list = UI.vbox(8)
	_server_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_server_list)

	_address_row = UI.hbox(10)
	col.add_child(_address_row)
	var add := UI.button("Add by address", 260, 80, "Glass")
	_address_row.add_child(add)
	_add_button = add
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
		edit.text_changed.connect(func(_t): _status.text = "")  # the complaint was about what is being changed
	add.pressed.connect(func():
		if _address_fields.visible and _address_edit.text != "":
			_on_add_server()
		else:
			_address_fields.visible = not _address_fields.visible
			_status.text = ""
			if _address_fields.visible:
				_address_edit.grab_focus())
	_cancel_btn = UI.button("Cancel connection", 300, 80)
	_cancel_btn.visible = false
	_cancel_btn.pressed.connect(func():
		Net.leave()
		_end_connecting()
		_status.text = "Connection cancelled.")
	_cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END  # the bottom right corner
	_code_button = UI.button("Recovery code", 280, 80, "Glass")
	_address_row.add_child(_code_button)
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "XXXX-XXXX-XXXX, then tap the server"
	_code_edit.max_length = 20
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.visible = false
	_code_edit.text_changed.connect(func(_t): _status.text = "")
	_address_row.add_child(_code_edit)
	_address_row.add_child(_cancel_btn)  # last, so that it ends the row
	_code_button.pressed.connect(func():
		_code_edit.visible = not _code_edit.visible
		_add_button.visible = not _code_edit.visible
		_address_fields.visible = false
		_code_edit.text = ""
		_status.text = ""
		if _code_edit.visible:
			_code_edit.grab_focus())
	_corner_button(s, "MY CHARACTERS", _show.bind("characters"))
	return s


func _build_characters() -> Control:
	var s := _screen_titled("My characters", _show.bind("servers"))
	var col := UI.vbox(10)
	_area(col, s, 48, 150, 48, 40)
	col.add_child(UI.label("Worlds with my characters. Note each recovery code: it brings that character back after a reinstall.", 24, UI.DIM))
	var scroll := DragScroll.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	_character_list = UI.vbox(8)
	_character_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_character_list)
	return s


## From what was recorded on this device; the servers are then asked which of these worlds are up now.
func _show_characters() -> void:
	for c in _character_list.get_children():
		_character_list.remove_child(c)
		c.queue_free()
	_character_status.clear()
	var worlds := MyWorlds.load_all()
	if worlds.is_empty():
		_character_list.add_child(UI.label("No characters yet. Join a game first.", 28, UI.DIM))
	for e: Dictionary in worlds:
		_character_list.add_child(_character_row(e))
	_probe.cancel_all()
	for key in _character_status:
		var at: PackedStringArray = str(key).rsplit(":", true, 1)
		_probe.probe(at[0], int(at[1]))


func _character_row(e: Dictionary) -> Control:
	var row := UI.hbox(8)
	var card := UI.button("", 0, 86, "Glass")
	row.add_child(card)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.pressed.connect(func():
		_show("servers")
		_join(str(e["host"]), int(e["port"])))
	var text := UI.vbox(0)
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text.offset_left = 24
	text.offset_right = -24
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(text)
	var when := Time.get_date_string_from_unix_time(int(e.get("played", 0)) + int(Time.get_time_zone_from_system()["bias"]) * 60)
	# two lines of two: who and where, then the code and whether the host is up
	var lines := [[
		["%s, %s, %s" % [e.get("name", "?"), e.get("profession", "?"), "alive" if e.get("alive", true) else "dead"], 26, UI.TEXT, true],
		["%s (%s), day %d, last played %s" % [e.get("server", "?"), UI.MAPS.get(e.get("map", ""), [e.get("map", "?")])[0],
			int(e.get("day", 1)), when], 22, UI.TEXT, false]],
		[["Recovery code %s" % e.get("code", "?"), 22, UI.YELLOW, false],
		["Checking the host...", 22, UI.DIM, false]]]
	var status: Label
	for pair in lines:
		var line := UI.hbox(24)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.add_child(line)
		for i in pair.size():
			var part: Array = pair[i]
			var l := UI.label(part[0], part[1], part[2], part[3])
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if i == 1:  # the second takes the rest of the line, cut off if it is long
				l.clip_text = true
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(l)
			status = l
	var copy := UI.button("Copy", 150, 86, "Glass")
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(str(e.get("code", "")))
		_status.text = "Recovery code copied.")
	row.add_child(copy)
	var key: String = QueryProbe.key_of(str(e["host"]), int(e["port"]))
	if not _character_status.has(key):
		_character_status[key] = []
	_character_status[key].append({"label": status, "id": str(e["id"])})
	return row


static func live_words(info: Dictionary, id: String) -> String:
	if info.is_empty():
		return "Host offline"
	if str(info.get("world", "")) != id:
		return "Host online, but it runs another world now"
	return "Online now: day %d, %d / %d players" % [info["day"], info["players"], info["max_players"]]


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


const CREDIT_EMAIL := "deadhoursofficial@gmail.com"  # the creator's public address; no line while empty
const SOUND_CREDITS := [  # every file, source and licence: assets/audio/credits.txt
	"Music: Cleyton Kauffman",
	"Effects: Kenney (www.kenney.nl), rubberduck, qubodup, artisticdude",
	"Voice: Nocturnal_Vanguard (AuraVoice)",
	"BMacZero, GGBotNet, Ben Jaszczak and others (Free Firearm Sound Library)",
	"Joseph SARDIN (BigSoundBank), Craig Smith (USC sound effects library)",
	"Ambience: Ylmir, IgnasD, isaiah658, Wolfgang_",
]


## The one place for credits, scrolling up the screen as at the end of a film. The map licence (ODbL) requires
## the OpenStreetMap line, so keep it easy to find.
func _build_credits() -> Control:
	var s := _screen_titled("Credits", _show.bind("main"))
	var veil := UI.shade(Color(UI.INK, 0.72))  # the words stay readable over the street
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(veil)
	s.move_child(veil, 0)
	var col := UI.vbox(14)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := func(text: String, size: int, color: Color, bold := false):
		var l := UI.label(text, size, color, bold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(l)
	var gap := func():
		var c := Control.new()
		c.custom_minimum_size = Vector2(0, 40)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(c)
	add.call("Dead Hours", 64, UI.BONE, true)
	add.call("Christian Angelo Pila, Creator", 34, UI.TEXT)
	if CREDIT_EMAIL != "":
		add.call(CREDIT_EMAIL, 28, UI.DIM)
	gap.call()
	add.call("Map data", 40, UI.YELLOW, true)
	add.call(UI.CREDIT, 34, UI.TEXT)
	var names: Array = UI.CREDIT_MAPS.map(func(id): return UI.MAPS[id][0])
	add.call("Used for " + ", ".join(names) + ".", 28, UI.DIM)
	add.call("Open Database License: openstreetmap.org/copyright", 28, UI.DIM)
	gap.call()
	add.call("Sounds and music", 40, UI.YELLOW, true)
	for line in SOUND_CREDITS:
		add.call(line, 28, UI.TEXT)
	add.call("All CC0", 28, UI.DIM)
	_area(CreditsRoll.new(col), s, 48, 150, 48, 0)
	return s


func _build_settings() -> Control:
	var s := _screen_titled("Settings", _show.bind("main"))
	_area(SettingsPanel.new(), s, 48, 160, 64, 24)
	return s


# ---------------------------------------------------------------- navigation

## Bottom middle, except where Continue and Start are: there it keeps to the bottom left, clear of them.
func _place_status() -> void:
	var left := _current in ["host", "solo_slot"]
	_status_card.anchor_left = 0.0 if left else 0.5
	_status_card.anchor_right = _status_card.anchor_left
	_status_card.grow_horizontal = Control.GROW_DIRECTION_END if left else Control.GROW_DIRECTION_BOTH
	var w := _status_card.get_combined_minimum_size().x
	_status_card.offset_left = 48.0 if left else -w * 0.5
	_status_card.offset_right = _status_card.offset_left + w


func _show(screen: String) -> void:
	# A message belongs to the screen it came up on. One about a join still under way stays.
	if screen != _current and not _connecting:
		_status.text = ""
	_current = screen
	_close_ask()
	if _creation and screen != "creation":
		_creation.queue_free()
		_creation = null
	if screen == "main":
		_fill_main()
		_background.set_map(Settings.last_map)
	elif screen == "maps":
		_background.set_map(_maps["solo"])
	elif screen == "solo_slot":
		_background.set_map(_maps["solo"])
		_show_slots("solo")
	elif screen == "host_map":
		_background.set_map(_maps["host"])
	elif screen in ["host_slot", "host"]:
		_background.set_map(_maps["host"])
		_show_slots("host")
	for k in _screens:
		_screens[k].visible = k == screen
	if screen == "characters":
		_show_characters()
	if screen == "servers":
		Net.start_listening()
		_refresh_all()
	else:
		Net.stop_listening()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _entering:
			return  # the world is loading: nothing to go back to, and quitting now would cut it off
		if _asking:
			_close_ask()
		elif _connecting:
			Net.leave()
			_end_connecting()
		elif _current == "password":
			_leave_password()
		elif _current == "creation":
			_show(_creation_from)
		elif _current != "main":
			_show(BACK.get(_current, "main"))
		else:
			get_tree().quit()


## Escape goes back as the phone's back does, but never quits.
func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE \
			and (_current != "main" or _asking or _connecting):
		get_viewport().set_input_as_handled()
		_notification(NOTIFICATION_WM_GO_BACK_REQUEST)


func _process(delta: float) -> void:
	_status_card.visible = _status.text != ""
	_place_status()
	if _connecting:
		_connect_timer -= delta
		if _connect_timer <= 0.0:
			Net.leave()
			_end_connecting()
			_status.text = "Connection timed out after 10 s. Check the address."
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
	for row in _character_status.get(key, []):
		if is_instance_valid(row["label"]):
			row["label"].text = live_words(info, row["id"])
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
		_address_fields.visible = false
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
	var typed := _code_edit.text.strip_edges()
	if not typed.is_empty() and Recovery.normalize(typed).is_empty():
		_status.text = "A recovery code is 12 letters and numbers, like XXXX-XXXX-XXXX."
		return
	Net.recovery_code = Recovery.normalize(typed)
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

## Starts the steps of hosting from the first.
func _open_host() -> void:
	_slot_pick["host"] = -1
	_host_filled = ""
	_show("host_map")


## Hardcore is always permadeath, so its box cannot be unticked. A saved world's box shows what the world was
## created with and is locked; one without permadeath cannot be turned hardcore.
func _lock_permadeath() -> void:
	var box: Button = _host_rules["respawn"]
	var stored: Variant = Rules.on_off(_host_saved.get("respawn"))
	if stored == true and DIFFICULTIES[_host_rules["difficulty"].selected] == "hardcore":
		_host_rules["difficulty"].selected = DIFFICULTIES.find("normal")
		_status.text = "This world has no permadeath, so it cannot be hardcore."
	var hardcore: bool = DIFFICULTIES[_host_rules["difficulty"].selected] == "hardcore"
	box.disabled = _host_made or stored != null or hardcore
	if stored != null:
		box.button_pressed = not stored
	elif hardcore:
		if _before_hardcore == null:
			_before_hardcore = box.button_pressed
		box.button_pressed = true
	elif _before_hardcore != null:  # back from hardcore: what was chosen before it
		box.button_pressed = _before_hardcore
		_before_hardcore = null
	box.hint = "Fixed when this world was created." if stored != null else SWITCH_HINTS["respawn"]
	box.queue_redraw()


## The settings of the world in the chosen slot, or the defaults for a new one.
func _fill_host(data: Dictionary) -> void:
	_host_made = not data.is_empty()
	_host_saved = data.get("rules", {})
	_before_hardcore = null
	var saved: Dictionary = Rules.sanitize(_host_saved)
	for key in _host_rules:
		if Rules.CHOICES.has(key):
			_host_rules[key].selected = Rules.CHOICES[key].find(saved[key])
		else:
			_host_rules[key].button_pressed = saved[key] != (key == "respawn")  # ticked "respawn" is permadeath
			_host_rules[key].queue_redraw()
	for key in _host_rules:
		if Rules.CHOICES.has(key):
			_host_rules[key].lock(_host_made)
		elif key != "whitelist":
			_host_rules[key].disabled = _host_made
	_lock_permadeath()
	_host_password.text = str(data.get("password", ""))
	_password_check.button_pressed = _host_password.text != ""


func _start_host(continue_game := false) -> void:
	_start_slot("host", continue_game)


func _start_solo(continue_game: bool) -> void:
	_start_slot("solo", continue_game)


## Continue loads the chosen slot; a new game needs an empty one.
func _start_slot(kind: String, continue_game: bool) -> void:
	if _slot_pick[kind] < 0:
		_show_slots(kind)
	var slot: int = _slot_pick[kind]
	var data := Saves.read(save_root, _maps[kind], slot, kind)
	if kind == "host" and _password_check.button_pressed and _host_password.text.strip_edges().is_empty():
		_status.text = "Type a password, or untick Password."  # never open a game that was meant to be closed
		return
	if continue_game:
		if data.is_empty() or Saves.old(data):
			_status.text = "No saved game found."
			return
		_start_local(kind, slot, data)
	elif data.is_empty():
		_start_local(kind, slot, {})


## The character screen, before anything of the world is loaded. `start` runs once the survivor is confirmed.
func _make_survivor(start: Callable) -> void:
	_creation_from = _current
	_show("creation")
	_creation = _screen()
	_creation.add_child(UI.steel())
	var editor: CharacterEditor = CharacterEditor.new()
	editor.setup(Net.character, Net.player_name)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.offset_left = 32
	editor.offset_top = 16
	editor.offset_right = -32
	editor.offset_bottom = -20
	_creation.add_child(editor)
	editor.back_pressed.connect(func(): _show(_creation_from))
	editor.start_pressed.connect(func():
		Net.character = editor.get_data()
		var chosen: String = editor.name_edit.text.strip_edges()
		if not chosen.is_empty():
			Net.player_name = chosen
		Net.save_identity()
		start.call(Net.character))
	add_child(_creation)
	move_child(_status_card, -1)  # a message stays over it


## data is the save to continue, or {} for a new game in the slot. On the host screen what is chosen there wins
## over what the save holds. Solo takes the difficulty picker for a new game and the save's rules for Continue;
## in both cases the difficulty alone decides whether the character can respawn. A world that has no character of
## this player yet asks for one first; `survivor` is that character.
func _start_local(kind: String, slot: int, data: Dictionary, survivor: Dictionary = {}) -> void:
	var players: Variant = data.get("players", {})
	if survivor.is_empty() and not (players is Dictionary and players.has(Net.player_uid)):
		_make_survivor(func(made: Dictionary): _start_local(kind, slot, data, made))
		return
	var solo := kind == "solo"
	var rules := {}
	var password := str(data.get("password", ""))
	if not solo:
		for key in _host_rules:
			rules[key] = Rules.CHOICES[key][_host_rules[key].selected] if Rules.CHOICES.has(key) \
				else _host_rules[key].button_pressed != (key == "respawn")
		if not data.is_empty():  # an existing world keeps its set up, apart from the whitelist
			rules = Rules.sanitize(data.get("rules", {})).merged({"whitelist": rules["whitelist"]}, true)
		var kept := Rules.keep_permadeath(rules, data.get("rules", {}))
		if kept["respawn"] != rules["respawn"]:
			push_warning("This world was created with permadeath %s, and that cannot change." % ("off" if kept["respawn"] else "on"))
		rules = kept
		password = _host_password.text.strip_edges() if _password_check.button_pressed else ""
	else:
		if data.is_empty():
			rules["difficulty"] = DIFFICULTIES[_solo_difficulty.selected]
		else:
			rules = (data.get("rules", {}) as Dictionary).duplicate()
		rules["respawn"] = Rules.sanitize(rules)["difficulty"] != "hardcore"  # solo: permadeath on hardcore only
		rules = Rules.keep_permadeath(rules, data.get("rules", {}))
	SaveSystem.dir = Saves.dir(save_root, _maps[kind], slot, kind)
	SaveSystem.lists = save_root.path_join("saves_solo" if solo else "saves")  # bans outlive a world
	Net.pending_load = data
	Net.rules = Rules.sanitize(rules)
	Net.password = password
	GameState.map_name = _maps[kind]
	if Net.host(Net.GAME_PORT, 1 if solo else Net.MAX_PLAYERS, solo) != OK:
		Net.leave()  # drops the rules and the password
		_status.text = "Could not start the game. Is another game already using port %d?" % Net.GAME_PORT
		return
	SaveSystem.replacing = data.is_empty()  # the old world is kept until the new one is written
	GameState.new_character = survivor
	_enter_world()
