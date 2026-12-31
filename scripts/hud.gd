extends CanvasLayer
## Local HUD: health and stamina bars, status chips, clock, toast, drive readout, quick slots, the tabbed panel
## (Bag / Health / Skills / Craft), chat, pause, character creation, and the death and game-over screens.
## Built in code and sized for touch. Colours and shapes come from ui.gd.

const UI := preload("res://scripts/ui.gd")
const CharData := preload("res://scripts/character_data.gd")
const CharacterEditor := preload("res://scripts/character_editor.gd")
const SkillsData := preload("res://scripts/skills.gd")
const SLOTS := ["head", "torso", "legs", "feet"]
const SLOT_NAMES := {"head": "Head", "torso": "Body", "legs": "Legs", "feet": "Feet"}
const SettingsPanelScript := preload("res://scripts/settings_panel.gd")
const ChatPanelScript := preload("res://scripts/chat_panel.gd")
const LayoutEditor := preload("res://scripts/layout_editor.gd")
const Minimap := preload("res://scripts/minimap.gd")
const TABS := [["Bag", "bag"], ["Health", "hp"], ["Skills", "skill"], ["Craft", "craft"]]
const CHIP_ICONS := {"bleeding": "blood", "fracture": "hp", "infected": "blood", "sick": "hp", "heavy": "bag",
	"hungry": "food", "thirsty": "water", "tired": "moon"}
const NEEDS := [["hunger", "food", Color("#e8b04a")], ["thirst", "water", Color("#6fbcf0")], ["fatigue", "moon", Color("#bfa3e6")]]
const WEATHER_ICONS := {"clear": "sun", "overcast": "cloud", "rain": "rain", "storm": "storm"}

var player
var controls

var _root: Control
var _health: ProgressBar
var _stamina: ProgressBar
var _status: HFlowContainer
var _status_ids := ""
var _needs: HBoxContainer
var _need_labels: Array[Label] = []
var _clock: Label
var _clock_icon: TextureRect
var _toast: Label
var _toast_card: Control
var _toast_t := 0.0
var _vehicle: Label  # progress of a task: repairing, burying
var _vehicle_card: Control
var _drive_card: Control
var _speed: Label
var _fuel: ProgressBar
var _bag_btn: Button
var _pause_btn: Button
var _chat_btn: Button
var minimap: Minimap
var chat_panel  # chat_panel.gd

var _panel: Control
var _tab := 0
var _tab_btns: Array[Button] = []
var _tabs: Array[Control] = []
var _inv_box: VBoxContainer
var _cont_box: VBoxContainer
var _action: PanelContainer
var _wound_box: VBoxContainer
var _need_box: VBoxContainer
var _gear_box: VBoxContainer
var _skills_box: VBoxContainer
var _craft_box: VBoxContainer
var _recipe_card: PanelContainer
var _sel := {}  # what is picked in the bag: {"stack": s} or {"cont": index, "id": id}
var _pick := {}  # what is picked on the Craft tab: {"recipe": r}, {"cook": r} or {"repair": s}
var _cook_source := ""
var _cont_id := ""
var _cont_items: Array = []
var _cont_cap := 0.0  # kg capacity when the open container is player storage (crate, locker), else 0
var _cont_filter := ""  # "" = all, else an ItemDB category

var _pause_menu: Control
var _pause_settings: Control

var _death: Control
var _respawn_btn: Button
var _death_chat_btn: Button
var _death_label: Label
var _death_title: Label
var _had_items := true  # what the death screen was opened with
var _death_result := {}  # the host's answer to this death, {} until it arrives
var _death_kept := false

var _create: Control
var _create_editor

var _other_weapon := {}  # the weapon last in hand before this one, for a tap on WEAPON
var _held := {}
var _quick_keys := [false, false, false]


func setup(p, c: Control) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # the pause menu works while the game is stopped
	player = p
	controls = c
	layer = 5
	_root = Control.new()
	_root.theme = UI.theme()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_stats()
	_build_overlays()
	minimap = Minimap.new()
	_root.add_child(minimap)
	minimap.setup(self, get_tree().current_scene)
	_build_panel()
	_build_creation()
	_build_chat()
	Net.rules_changed.connect(_on_rules_changed)
	_build_pause_menu()
	_build_death()
	player.inv.changed.connect(_refresh)
	player.skills.leveled.connect(func(_s, _l): _refresh())
	_refresh()


# ---------------------------------------------------------------- building

func _button(text: String, w := 0.0, h := 92.0, kind := "", icon_name := "", size := 32) -> Button:
	var b := UI.button(text, w, h, kind, icon_name, size)
	b.focus_mode = Control.FOCUS_NONE  # Space and Enter are game keys
	return b


func _bar(parent: Control, h: float, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, h)
	bar.show_percentage = false
	bar.max_value = 100.0
	bar.step = 0.0
	bar.add_theme_stylebox_override("fill", UI.box(color))
	parent.add_child(bar)
	return bar


## A pill holding an optional icon and a line of text. Returns [card, icon, label].
func _pill(size := 28) -> Array:
	var card := UI.card(UI.GLASS, 10, "white")
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := UI.hbox(10)
	card.add_child(row)
	var pic := UI.icon_rect(null, UI.INK)
	row.add_child(pic)
	var l := UI.label("", size, UI.INK)
	row.add_child(l)
	return [card, pic, l]


func _top_center(card: Control, top: float) -> void:
	card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.offset_top = top
	_root.add_child(card)


func _build_stats() -> void:
	var box := UI.vbox(8)
	box.position = Vector2(32, 28)
	box.size = Vector2(330, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(box)
	_health = _bar(box, 24, UI.HEALTH)
	_stamina = _bar(box, 12, UI.BONE)
	_status = HFlowContainer.new()
	_status.add_theme_constant_override("h_separation", 8)
	_status.add_theme_constant_override("v_separation", 8)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_status)
	_needs = UI.hbox(8)
	box.add_child(_needs)
	for n in NEEDS:
		var chip := _button("100", 0, 56, "Glass", n[1], 26)
		chip.add_theme_color_override("icon_normal_color", n[2])
		chip.add_theme_constant_override("icon_max_width", 34)
		chip.pressed.connect(_open_health)
		_needs.add_child(chip)


func _build_overlays() -> void:
	var clock := _pill(28)
	_top_center(clock[0], 26)
	_clock_icon = clock[1]
	_clock = clock[2]
	var toast_pill := _pill(28)
	_top_center(toast_pill[0], 100)
	_toast_card = toast_pill[0]
	_toast = toast_pill[2]
	_toast_card.visible = false
	var task := _pill(28)
	_top_center(task[0], 164)
	_vehicle_card = task[0]
	_vehicle = task[2]
	_vehicle_card.visible = false

	_drive_card = UI.card(UI.GLASS, 14)
	_drive_card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_drive_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_drive_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_drive_card.offset_bottom = -34
	_drive_card.visible = false
	_root.add_child(_drive_card)
	var row := UI.hbox(18)
	_drive_card.add_child(row)
	_speed = UI.label("0", 52, UI.TEXT, true)
	row.add_child(_speed)
	row.add_child(UI.label("km/h", 28, UI.DIM))
	row.add_child(UI.icon_rect(UI.icon("fuel", 40), UI.BONE))
	_fuel = ProgressBar.new()
	_fuel.custom_minimum_size = Vector2(180, 18)
	_fuel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fuel.show_percentage = false
	_fuel.step = 0.0
	row.add_child(_fuel)

	# Pause alone in the corner, Bag down the right edge: neither is hit while going for the other.
	_pause_btn = _corner_button("pause", LayoutEditor.PAUSE_AT, true, func(): toggle_pause())
	_bag_btn = _corner_button("bag", LayoutEditor.BAG_AT, true, func(): toggle_panel())


func _corner_button(icon_name: String, at: Rect2, from_right: bool, action: Callable) -> Button:
	var b := _button("", at.size.x, at.size.y, "", icon_name)
	b.anchor_left = 1.0 if from_right else 0.0
	b.anchor_right = b.anchor_left
	b.offset_left = at.position.x
	b.offset_top = at.position.y
	b.offset_right = at.position.x + at.size.x
	b.offset_bottom = at.position.y + at.size.y
	b.pressed.connect(action)
	_root.add_child(b)
	return b


func _build_chat() -> void:
	_chat_btn = _corner_button("chat", LayoutEditor.CHAT_AT, false, func(): toggle_chat())
	chat_panel = ChatPanelScript.new()
	_root.add_child(chat_panel)
	chat_panel.setup(get_tree().current_scene.get_node("Chat"))
	chat_panel.closed.connect(func(): toggle_chat(false))
	chat_panel.line_added.connect(func(text: String):
		if not chat_panel.visible:
			toast(text if text.length() <= 70 else text.left(69) + "…"))


func toggle_chat(force = null) -> void:
	var want_open: bool = (not chat_panel.visible) if force == null else bool(force)
	if want_open == chat_panel.visible:
		return
	if want_open:
		if _create.visible or _pause_menu.visible or (player.dead and Net.solo):
			return
		minimap.close()
		if _panel.visible:
			toggle_panel(false)
		chat_panel.open()
	else:
		chat_panel.shut()
	if player.dead:
		_death.visible = not want_open  # the dead run commands from chat, and the screen is in its way
	controls.enabled = not is_panel_open()


func is_chat_open() -> bool:
	return chat_panel.visible


## A titled, scrollable column; returns the VBox that holds its rows.
func _column(parent: Control, title: String, stretch := 1.0) -> VBoxContainer:
	var col := UI.vbox(10)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = stretch
	parent.add_child(col)
	if title != "":
		col.add_child(UI.label(title, 34, UI.TEXT, true))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var rows := UI.vbox(10)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	return rows


func _tab_root(parent: Control) -> HBoxContainer:
	var h := UI.hbox(32)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(h)
	_tabs.append(h)
	return h


func _build_panel() -> void:
	_panel = Control.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.visible = false
	_root.add_child(_panel)
	_panel.add_child(UI.steel())
	var rail_bg := ColorRect.new()
	rail_bg.color = Color(UI.INK, 0.62)
	rail_bg.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	rail_bg.offset_right = 136
	_panel.add_child(rail_bg)
	var rail := UI.vbox(8)
	rail.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	rail.offset_left = 8
	rail.offset_top = 8
	rail.offset_bottom = -12
	rail.offset_right = 128
	_panel.add_child(rail)
	for i in TABS.size():
		var b := _button(TABS[i][0], 120, 112, "Flat", TABS[i][1], 25)
		b.toggle_mode = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.pressed.connect(_set_tab.bind(i))
		rail.add_child(b)
		_tab_btns.append(b)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(gap)
	var close := _button("", 96, 96, "", "x")
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func(): toggle_panel(false))
	rail.add_child(close)

	var content := UI.vbox(16)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 176
	content.offset_top = 32
	content.offset_right = -48
	content.offset_bottom = -32
	_panel.add_child(content)

	var bag := _tab_root(content)
	var left := UI.vbox(16)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag.add_child(left)
	var pair := UI.hbox(40)
	pair.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(pair)
	_inv_box = _column(pair, "")
	_cont_box = _column(pair, "")
	_action = UI.card(UI.PAN, 20, "white")
	_action.custom_minimum_size = Vector2(0, 148)
	left.add_child(_action)

	var health := _tab_root(content)
	_wound_box = _column(health, "Wounds")
	_need_box = _column(health, "Needs")
	_gear_box = _column(health, "Wearing")

	var skills_tab := _tab_root(content)
	_skills_box = _column(skills_tab, "")

	var craft := _tab_root(content)
	_craft_box = _column(craft, "")
	_recipe_card = UI.card(UI.PAN, 32)
	_recipe_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	craft.add_child(_recipe_card)
	_set_tab(0)


## A dimmed full screen with a column in the middle. Returns [screen, column].
func _overlay(color: Color, w: float) -> Array:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	_root.add_child(root)
	root.add_child(UI.shade(color))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var box := UI.vbox(14)
	box.custom_minimum_size = Vector2(w, 0)
	center.add_child(box)
	return [root, box]


func _title(box: Control, text: String, size: int) -> Label:
	var l := UI.label(text, size, UI.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	return l


func _build_pause_menu() -> void:
	var made := _overlay(UI.SHADE, 460)
	_pause_menu = made[0]
	var box: VBoxContainer = made[1]
	var sign_card := UI.card(UI.PAN, 20, "yellow")
	sign_card.custom_minimum_size = Vector2(0, 150)
	var paused := UI.label("Paused" if Net.solo else "Menu", 80, UI.INK, true)
	paused.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	paused.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sign_card.add_child(paused)
	box.add_child(sign_card)
	box.add_child(UI.tape(22))
	var resume := _button("Resume", 0, 84, "Primary", "play", 36)
	resume.pressed.connect(func(): toggle_pause(false))
	box.add_child(resume)
	var settings := _button("Settings", 0, 84, "", "gear", 36)
	settings.pressed.connect(func(): _pause_settings.visible = true)
	box.add_child(settings)
	# Alone there is no chat button, so the commands are reached from here.
	if Net.solo and not OS.has_feature("pc"):
		var commands := _button("Commands", 0, 84, "", "chat", 36)
		commands.pressed.connect(func():
			toggle_pause(false)
			toggle_chat(true))
		box.add_child(commands)
	var leave := _button("Save and leave" if multiplayer.is_server() else "Leave server", 0, 84, "", "exit", 36)
	leave.pressed.connect(func(): get_tree().current_scene.leave_game())
	box.add_child(leave)

	_pause_settings = Control.new()
	_pause_settings.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_settings.visible = false
	_pause_menu.add_child(_pause_settings)
	_pause_settings.add_child(UI.steel())
	_pause_settings.add_child(UI.title_bar("Settings", func(): _pause_settings.visible = false))
	var panel := SettingsPanelScript.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 48
	panel.offset_top = 160
	panel.offset_right = -64
	panel.offset_bottom = -24
	_pause_settings.add_child(panel)


func _build_death() -> void:
	var made := _overlay(UI.DEATH, 700)
	_death = made[0]
	var box: VBoxContainer = made[1]
	var clock := TextureRect.new()
	clock.texture = load("res://assets/ui/clock.png")
	clock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	clock.custom_minimum_size = Vector2(0, 170)
	box.add_child(clock)
	_death_title = _title(box, "You died", 72)
	_death_label = UI.wrapped("", 28, UI.TEXT)
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_death_label)
	_respawn_btn = _button("Respawn", 460, 84, "Primary", "bed", 36)
	_respawn_btn.pressed.connect(func(): player.respawn())
	_death_chat_btn = _button("Chat", 460, 84, "", "chat", 36)
	_death_chat_btn.pressed.connect(func(): toggle_chat(true))
	var menu := _button("Main menu", 460, 84, "", "", 36)
	menu.pressed.connect(func(): get_tree().current_scene.leave_game())
	for b in [_respawn_btn, _death_chat_btn, menu]:
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(b)


func _build_creation() -> void:
	_create = Control.new()
	_create.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_create.visible = false
	_root.add_child(_create)
	_create.add_child(UI.steel())
	var title := UI.label("New survivor", 44, UI.TEXT, true)
	var start := _button("Start surviving", 0, 92, "Primary", "", 36)
	var who := UI.label(Net.player_name, 36, UI.BONE, true)
	_create_editor = CharacterEditor.new()
	_create_editor.setup(Net.character, who, title, start)
	_create_editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_create_editor.offset_left = 48
	_create_editor.offset_top = 16
	_create_editor.offset_right = -48
	_create_editor.offset_bottom = -16
	_create.add_child(_create_editor)
	start.pressed.connect(func():
		var choice: Dictionary = _create_editor.get_data()
		Net.character = choice
		Net.save_identity()
		player.create_character(choice))


# ---------------------------------------------------------------- public API

func toast(text: String) -> void:
	# Long lines wrap, so that they stay clear of the minimap.
	var limit := maxf(240.0, _root.size.x - 2.0 * (Minimap.FROM_RIGHT + 24.0))
	var font := _toast.get_theme_font("font")
	var px := _toast.get_theme_font_size("font_size")
	var lines: Array[String] = [""]
	for word in text.split(" "):
		var longer: String = word if lines.back() == "" else lines.back() + " " + word
		if lines.back() != "" and font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > limit:
			lines.append(word)
		else:
			lines[-1] = longer
	_toast.text = "\n".join(lines)
	_toast_t = 3.0
	_toast_card.reset_size()


func set_vehicle_text(text: String) -> void:
	_vehicle.text = text


## Escape: close the bag if it is open, else pause or resume. Does nothing during character creation.
func escape() -> void:
	if _create.visible:
		return
	if minimap.is_open():
		minimap.close()
	elif chat_panel.visible:
		toggle_chat(false)
	elif _panel.visible:
		toggle_panel(false)
	else:
		toggle_pause()


func is_pause_open() -> bool:
	return _pause_menu.visible


func is_panel_open() -> bool:
	return _panel.visible or _create.visible or _pause_menu.visible or chat_panel.visible or minimap.is_open()


func toggle_panel(force = null) -> void:
	minimap.close()
	var want_open: bool = (not _panel.visible) if force == null else bool(force)
	if want_open:
		toggle_chat(false)
	_panel.visible = want_open
	controls.enabled = not want_open and not _create.visible
	if not want_open:
		_cont_id = ""
		_cont_cap = 0.0
		_cont_items = []
		_cook_source = ""
		_sel = {}
		_pick = {}
	_set_tab(_tab)


func show_container(cid: String, contents: Array, cap: float = 0.0) -> void:
	if cid != _cont_id:
		_cont_filter = ""
		_sel = {}
	_cont_id = cid
	_cont_cap = cap
	_cont_items = contents
	_cook_source = ""
	if not _panel.visible:
		toggle_panel(true)
	_set_tab(0)


## Opens the Craft tab, at a workbench.
func show_craft() -> void:
	_cook_source = ""
	_pick = {}
	if not _panel.visible:
		toggle_panel(true)
	_set_tab(3)


func show_cook(source: String) -> void:
	_cook_source = source
	_pick = {}
	if not _panel.visible:
		toggle_panel(true)
	_set_tab(3)


func show_creation() -> void:
	toggle_chat(false)
	toggle_panel(false)
	_create.visible = true
	controls.enabled = false


func hide_creation() -> void:
	_create.visible = false
	controls.enabled = not _panel.visible


func show_death(had_items: bool = true) -> void:
	toggle_chat(false)
	toggle_panel(false)
	var over: bool = get_tree().current_scene.world_over
	_had_items = had_items
	_death_result = {}
	_death_title.text = "This world is over" if over else "You died on day %d" % GameState.day
	_death_chat_btn.visible = not Net.solo
	_refresh_death()
	_death.visible = true


func _death_text(had_items: bool) -> String:
	if get_tree().current_scene.world_over:
		return "You lasted until day %d. The save is deleted." % GameState.day
	var kept: bool = _death_kept if not _death_result.is_empty() else bool(Net.rules["keep_inventory"])
	var things := "Your loot bag is where you fell. It's yours for %d days." % int(ItemDB.LOOT_BAG_OWNER_HOURS / 24.0)
	if not had_items:
		things = "You had nothing on you."
	elif kept:
		things = "You keep your things."
	elif not _death_result.get("left", true):
		things = "Nothing of yours is left."
	var cost := _death_cost()
	var after := "" if get_tree().current_scene.has_bed_claim else "You will wake where you first started. Sleep in a bed to set a respawn point."
	if not Net.rules["respawn"]:
		after = "This world has no respawn. You are out until an admin runs /revive <name>."
		if multiplayer.is_server():
			after += "\nThe game goes on for the others while you stay here. You are the admin: open Chat to revive yourself."
	return "\n".join([things, cost, after].filter(func(t): return t != ""))


## The respawn button and the text follow the rules, also when they change while the player is dead.
func _refresh_death() -> void:
	var world := get_tree().current_scene
	_respawn_btn.visible = not world.world_over and Net.rules["respawn"]
	_respawn_btn.text = "Respawn at bed" if world.has_bed_claim else "Respawn"
	_death_label.text = _death_text(_had_items)


func _on_rules_changed() -> void:
	if player.dead:
		player.respawning = false  # a refused Respawn press
		_refresh_death()


## "Lost: 3 Water bottle, Pistol. Broken: Lead pipe. Your weapons and clothes are damaged.", only what applies.
func _death_cost() -> String:
	var parts: Array = []
	var lost: Array = _death_result.get("lost", []).map(func(l): return ("%d %s" % [l["count"], ItemDB.item_name(l["id"])]) if int(l["count"]) > 1 else ItemDB.item_name(l["id"]))
	if not lost.is_empty():
		parts.append("Lost: %s." % ", ".join(lost))
	var broken: Array = _death_result.get("broken", []).map(func(id): return ItemDB.item_name(id))
	if not broken.is_empty():
		parts.append("Broken: %s." % ", ".join(broken))
	if int(_death_result.get("damaged", 0)) > 0:
		parts.append("Your weapons and clothes are damaged.")
	return " ".join(parts)


func show_death_result(result: Dictionary, kept: bool) -> void:
	_death_result = result
	_death_kept = kept
	_refresh_death()


func hide_death() -> void:
	_death.visible = false


func toggle_pause(force = null) -> void:
	minimap.close()
	toggle_chat(false)
	var want: bool = (not _pause_menu.visible) if force == null else bool(force)
	if want:
		toggle_panel(false)
	_pause_menu.visible = want
	_pause_settings.visible = false
	get_tree().paused = want and Net.solo  # with others in the world nobody can stop it
	controls.enabled = not want and not _create.visible and not _panel.visible


# ---------------------------------------------------------------- tabs and refresh

func _open_health() -> void:
	toggle_panel(true)
	_set_tab(1)


func _set_tab(i: int) -> void:
	_tab = i
	for n in _tabs.size():
		_tabs[n].visible = n == i
		_tab_btns[n].set_pressed_no_signal(n == i)
	_refresh()


func _clear(box: Control) -> void:
	for c in box.get_children():
		c.queue_free()


func _refresh() -> void:
	if _panel == null or not _panel.visible:
		return
	match _tab:
		0:
			_refresh_bag()
		1:
			_refresh_body()
		2:
			_refresh_skills()
		3:
			_refresh_craft()


# ---------------------------------------------------------------- bag

## How many squares fit across half of the bag screen.
func _columns() -> int:
	return clampi(int((_root.size.x - 224.0 - 40.0) * 0.5 / 122.0), 3, 5)


func _grid(parent: Control, cells: Array, fill := 0) -> void:
	var grid := GridContainer.new()
	grid.columns = _columns()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	parent.add_child(grid)
	for cell in cells:
		grid.add_child(cell)
	for i in maxi(0, fill * grid.columns - cells.size()):
		grid.add_child(UI.slot(""))


## Share of a new item's durability left, -1 for things that do not wear.
func _wear_share(id: String, dur: int) -> float:
	var full := float(ItemDB.info(id).get("durability", 0))
	return -1.0 if full <= 0.0 else clampf(ItemDB.dur_now(dur) / full, 0.0, 1.0)


func _cell(id: String, count: int, dur: int, selected: bool, tap: Callable, mark := "") -> Button:
	var b := UI.slot(id, count, _wear_share(id, dur), selected)
	b.pressed.connect(tap)
	if mark != "":
		var l := UI.label(mark, 18, UI.RED if selected else UI.HOT, true)
		l.position = Vector2(10, 6)
		b.add_child(l)
	return b


func _select(sel: Dictionary) -> void:
	_sel = sel
	_refresh()


func _refresh_bag() -> void:
	_clear(_inv_box)
	var head := UI.hbox(20)
	head.custom_minimum_size = Vector2(0, 72)
	head.add_child(UI.label("Bag", 34, UI.TEXT, true))
	var weight := ProgressBar.new()
	weight.custom_minimum_size = Vector2(0, 14)
	weight.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weight.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	weight.show_percentage = false
	weight.max_value = player.inv.max_weight
	weight.step = 0.0
	weight.value = player.inv.weight()
	head.add_child(weight)
	head.add_child(UI.label("%.1f / %.0f kg" % [player.inv.weight(), player.inv.max_weight], 28))
	_inv_box.add_child(head)
	var cells: Array = []
	var held: Dictionary = {}
	for s: Dictionary in player.inv.stacks:
		var chosen: bool = _sel.has("stack") and is_same(_sel["stack"], s)
		if chosen:
			held = s
		var mark := "IN HAND" if player.inv.is_equipped(s) else ("WORN" if player.inv.is_worn(s) else "")
		cells.append(_cell(str(s["id"]), int(s["count"]), int(s["dur"]), chosen, _select.bind({"stack": s}), mark))
	_grid(_inv_box, cells, 3)

	_clear(_cont_box)
	if _cont_id != "":
		_build_container_header()
		var shown: Array = []
		for i in _filtered_indices():
			var s: Dictionary = _cont_items[i]
			var chosen: bool = _sel.get("cont", -1) == i and _sel.get("id", "") == s["id"]
			shown.append(_cell(str(s["id"]), int(s["count"]), int(s.get("dur", 0)), chosen, _select.bind({"cont": i, "id": s["id"]})))
		_grid(_cont_box, shown, 2)
	_refresh_action(held)


## Container title, Take all and the category chips, shown above the container's squares.
func _build_container_header() -> void:
	var top := UI.hbox(12)
	top.custom_minimum_size = Vector2(0, 72)
	var title := UI.label("Container", 34, UI.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	if _cont_cap > 0.0:
		top.add_child(UI.label("Stored %.1f / %.0f kg" % [ItemDB.stacks_weight(_cont_items), _cont_cap], 24, UI.DIM))
	var all := _button("Take all", 160, 72, "", "", 28)
	all.disabled = _filtered_indices().is_empty()
	all.pressed.connect(_take_all)
	top.add_child(all)
	_cont_box.add_child(top)
	var chips := HFlowContainer.new()
	for cat in [""] + ItemDB.CATEGORIES:
		var chip := _button("All" if cat == "" else str(ItemDB.CATEGORY_LABELS[cat]), 0, 48, "Glass", "", 24)
		chip.toggle_mode = true
		chip.button_pressed = _cont_filter == cat
		chip.pressed.connect(_set_filter.bind(cat))
		chips.add_child(chip)
	_cont_box.add_child(chips)


## What an item does, in a few words.
func _describe(id: String) -> String:
	var info: Dictionary = ItemDB.info(id)
	var parts: Array = []
	match str(info.get("type", "")):
		"food", "drink":
			if info.get("hunger", 0.0) > 0.0:
				parts.append("+%d food" % int(info["hunger"]))
			if info.get("thirst", 0.0) > 0.0:
				parts.append("+%d water" % int(info["thirst"]))
			if info.get("raw", false) or info.get("dirty", false):
				parts.append("cook it first")
		"medical":
			if info.get("treat_all", false):
				parts.append("Treats every wound")
			elif info.get("treat", "") == "wound":
				parts.append("Stops bleeding")
			elif info.get("treat", "") == "fracture":
				parts.append("Splints a broken bone")
			elif info.get("cure_infection", false):
				parts.append("Cures infection")
			elif info.get("cure_sick", false):
				parts.append("Cures sickness")
		"melee", "firearm":
			parts.append("%d damage" % int(info["damage"]))
		"ammo":
			parts.append("Ammunition")
		"clothing":
			parts.append("Stops %d%% of bites" % int(float(info.get("protect", 0.0)) * 100.0))
			if info.get("rain", false):
				parts.append("keeps rain off")
		"kit":
			parts.append("Place it where you stand")
		"seed":
			parts.append("Plant it")
		"material":
			parts.append("For crafting")
	return ", ".join(parts)


func _facts(s: Dictionary) -> String:
	var id := str(s["id"])
	var info: Dictionary = ItemDB.info(id)
	var parts: Array = [_describe(id), "%s kg%s" % [str(snappedf(float(info.get("weight", 0.1)), 0.01)), " each" if int(s["count"]) > 1 else ""]]
	if info.has("durability"):
		parts.append("%d/%d left" % [ItemDB.dur_now(int(s["dur"])), ItemDB.dur_max(id, int(s["dur"]))])
	if info.get("type", "") == "firearm":
		parts.append("%d/%d loaded" % [ItemDB.loaded(int(s["dur"])), int(info["mag"])])
	var fresh := ItemDB.freshness(s)
	if fresh != "":
		parts.append(fresh)
	return ", ".join(parts.filter(func(t): return t != ""))


## The bar under the bag: the picked item and what can be done with it.
func _refresh_action(held: Dictionary) -> void:
	_clear(_action)
	var from_cont: int = _sel.get("cont", -1)
	var s: Dictionary = held
	if from_cont >= 0 and from_cont < _cont_items.size() and _cont_items[from_cont]["id"] == _sel.get("id", ""):
		s = _cont_items[from_cont]
	else:
		from_cont = -1
	var row := UI.hbox(14)
	_action.add_child(row)
	if s.is_empty():
		var hint := UI.label("Tap an item.", 28, UI.INK)
		row.add_child(hint)
		return
	var id := str(s["id"])
	var t := str(ItemDB.info(id).get("type", ""))
	row.add_child(UI.icon_rect(UI.item_icon(id, 100), UI.INK))
	var words := UI.vbox(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(UI.label(ItemDB.item_name(id) + (" x%d" % s["count"] if int(s["count"]) > 1 else ""), 34, UI.INK, true))
	words.add_child(UI.wrapped(_facts(s), 24, UI.INK))
	row.add_child(words)
	var acts: Array = []  # [text, call]
	if from_cont >= 0:
		acts.append(["Take", _take.bind(from_cont)])
	else:
		if t in ["food", "drink", "medical", "kit", "seed"]:
			acts.append(["Eat" if t == "food" else ("Drink" if t == "drink" else "Use"), player.use_stack.bind(s)])
		if t == "clothing":
			acts.append(["Remove" if player.inv.is_worn(s) else "Wear", player.wear_stack.bind(s)])
		if t in ["melee", "firearm"]:
			acts.append(["Unequip" if player.inv.is_equipped(s) else "Equip", player.equip_stack.bind(s)])
		if _cont_cap > 0.0 and not player.inv.is_equipped(s) and not player.inv.is_worn(s):
			acts.append(["Store", _store.bind(s)])
		acts.append(["Drop", player.drop_stack.bind(s)])
	if from_cont < 0 and t in ["food", "drink", "medical", "kit", "seed"]:
		var word := UI.label("Slot", 30, UI.INK)
		word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(word)
		for i in 3:
			var pick := _button(str(i + 1), 72, 92, "Glass")
			pick.toggle_mode = true
			pick.button_pressed = Settings.quick_items[i] == id
			pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pick.pressed.connect(_set_quick.bind(i, id))
			row.add_child(pick)
	for i in acts.size():
		var b := _button(acts[i][0], 150, 92, "Primary" if i == 0 else "", "drop" if acts[i][0] == "Drop" else "")
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.pressed.connect(acts[i][1])
		row.add_child(b)


# ---------------------------------------------------------------- health

func _line(box: Control, color: Color = UI.PAN) -> HBoxContainer:
	var card := UI.card(color, 14)
	box.add_child(card)
	var row := UI.hbox(12)
	card.add_child(row)
	return row


func _refresh_body() -> void:
	_clear(_wound_box)
	var effects: Array = player.status_effects()
	if effects.is_empty() and player.wounds.is_empty():
		_wound_box.add_child(UI.label("No wounds.", 28, UI.DIM))
	for wd in player.wounds:
		var row := _line(_wound_box)
		var state := "treated" if wd["treated"] else ("broken" if wd["type"] == "fracture" else ("bleeding" if player.wound_bleed(wd) > 0.0 else "clotted"))
		var words := UI.vbox(0)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_child(UI.label(str(wd["part"]).capitalize(), 32, UI.TEXT, true))
		words.add_child(UI.wrapped("%s, %s" % [str(wd["type"]).capitalize(), state], 24, UI.DIM if wd["treated"] else UI.HOT))
		row.add_child(words)
		if not wd["treated"]:
			var need: String = "splint" if wd["type"] == "fracture" else "bandage"
			var b := _button(need.capitalize(), 150, 80, "Primary", "", 28)
			b.disabled = player.inv.count_of(need) <= 0
			b.pressed.connect(player.treat_wound.bind(wd))
			row.add_child(b)
	for e in effects:
		_wound_box.add_child(UI.label(str(e["name"]), 28, (e["color"] as Color).lightened(0.3), true))
		_wound_box.add_child(UI.wrapped("%s %s" % [e["cause"], e["cure"]], 22))

	_clear(_need_box)
	for n in [["health", "heart", UI.HEALTH]] + NEEDS:
		var row := UI.hbox(12)
		row.custom_minimum_size = Vector2(0, 56)
		row.add_child(UI.icon_rect(UI.icon(n[1], 40), n[2]))
		var bar := _bar(row, 20, n[2])
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.value = player.get(n[0])
		var num := UI.label(str(int(player.get(n[0]))), 28)
		num.custom_minimum_size = Vector2(48, 0)
		row.add_child(num)
		_need_box.add_child(row)

	_clear(_gear_box)
	_gear_box.add_child(UI.wrapped("%d C outside, %s.%s" % [int(GameState.temperature()), GameState.weather,
		"  The heat makes you thirsty." if player.heat > 1.0 else ""], 24))
	for slot in SLOTS:
		var row := _line(_gear_box)
		var worn: Variant = player.inv.worn.get(slot)
		row.add_child(UI.slot("" if worn == null else str(worn["id"]), 1, -1.0, false, 72))
		var l := UI.wrapped(SLOT_NAMES[slot] if worn == null else ItemDB.item_name(worn["id"]), 28, UI.DIM if worn == null else UI.TEXT)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		if worn != null:
			var rm := _button("Remove", 130, 72, "", "", 26)
			rm.pressed.connect(player.take_off.bind(slot))
			row.add_child(rm)


# ---------------------------------------------------------------- skills

func _refresh_skills() -> void:
	_clear(_skills_box)
	var prof := str(player.profession)
	if CharData.PROFESSIONS.has(prof):
		_skills_box.add_child(UI.label(CharData.PROFESSIONS[prof]["name"], 34, UI.TEXT, true))
		_skills_box.add_child(UI.wrapped(CharData.perks_text(prof), 24))
	for sk in SkillsData.NAMES:
		var lv: int = player.skills.lvl(sk)
		var pr: Dictionary = player.skills.progress(sk)
		var row := UI.hbox(20)
		row.custom_minimum_size = Vector2(0, 80)
		var name_label := UI.label(SkillsData.LABELS[sk], 32)
		name_label.custom_minimum_size = Vector2(170, 0)
		row.add_child(name_label)
		var steps := UI.hbox(8)
		steps.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for i in SkillsData.MAX_LEVEL:
			var step := ProgressBar.new()
			step.custom_minimum_size = Vector2(60, 26)
			step.show_percentage = false
			step.max_value = 1.0
			step.step = 0.0
			step.value = 1.0 if i < lv else (pr["cur"] / pr["need"] if i == lv and pr["need"] > 0.0 else 0.0)
			step.add_theme_stylebox_override("background", UI.bar_back())
			step.add_theme_stylebox_override("fill", UI.box(UI.YELLOW if i < lv else UI.DIM))
			steps.add_child(step)
		row.add_child(steps)
		row.add_child(UI.wrapped(SkillsData.HINTS[sk], 22))
		_skills_box.add_child(row)


# ---------------------------------------------------------------- craft

func _choose(pick: Dictionary) -> void:
	_pick = pick
	_refresh()


func _picked(kind: String, what: Variant) -> bool:
	return _pick.has(kind) and is_same(_pick[kind], what)


func _refresh_craft() -> void:
	_clear(_craft_box)
	var ready: Array = []
	var missing: Array = []
	for r in ItemDB.RECIPES:
		var cell := _cell(str(r["out"]), int(r["count"]), 0, _picked("recipe", r), _choose.bind({"recipe": r}))
		if player.can_craft(r):
			ready.append(cell)
		else:
			cell.modulate = Color(1, 1, 1, 0.5)
			missing.append(cell)
	var repairs: Array = []
	for s in player.inv.stacks:
		if ItemDB.info(str(s["id"])).has("durability") and ItemDB.can_repair(str(s["id"]), int(s["dur"])):
			repairs.append(_cell(str(s["id"]), 1, int(s["dur"]), _picked("repair", s), _choose.bind({"repair": s})))
	var cooking: Array = []
	if _cook_source != "":
		for r in ItemDB.COOK:
			var cell := _cell(str(r["out"]), player.inv.count_of(r["in"]), 0, _picked("cook", r), _choose.bind({"cook": r}))
			if player.inv.count_of(r["in"]) <= 0:
				cell.modulate = Color(1, 1, 1, 0.5)
			cooking.append(cell)
	for group in [["Cook on the " + _cook_source, cooking], ["Can make now", ready], ["Repair", repairs], ["Missing parts", missing]]:
		if group[1].is_empty():
			continue
		_craft_box.add_child(UI.label(group[0], 34, UI.TEXT, true))
		_grid(_craft_box, group[1])
	_refresh_recipe()


## A line "Cloth 2  (you have 6)" with its picture.
func _ingredient(box: Control, id: String, need: int) -> void:
	var row := UI.hbox(14)
	row.add_child(UI.slot(id, need, -1.0, false, 80))
	var have: int = player.inv.count_of(id)
	var l := UI.label("%s, you have %d" % [ItemDB.item_name(id), have], 28, UI.TEXT if have >= need else UI.HOT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	box.add_child(row)


func _refresh_recipe() -> void:
	_clear(_recipe_card)
	var box := UI.vbox(12)
	_recipe_card.add_child(box)
	if _pick.is_empty():
		box.add_child(UI.label("Tap something to make.", 28, UI.DIM))
		return
	var id := ""
	var note: Array = []
	var verb := "Make"
	var act: Callable
	var can := true
	var ins := {}
	if _pick.has("recipe"):
		var r: Dictionary = _pick["recipe"]
		id = r["out"]
		ins = player.recipe_ins(r)
		if str(r["tool"]) != "":
			note.append("Needs a %s" % ItemDB.item_name(r["tool"]).to_lower())
		for sk in r.get("skill", {}):
			note.append("%s %d" % [SkillsData.LABELS[sk], r["skill"][sk]])
		if str(r.get("station", "")) != "":
			note.append("At a %s" % r["station"])
		act = player.craft.bind(r)
		can = player.can_craft(r)
	elif _pick.has("cook"):
		var r: Dictionary = _pick["cook"]
		id = r["out"]
		ins = {r["in"]: 1}
		verb = "Cook"
		act = player.cook.bind(r)
		can = _cook_source != "" and player.inv.count_of(r["in"]) > 0
	else:
		var s: Dictionary = _pick["repair"]
		if not player.inv.stacks.any(func(o): return is_same(o, s)) or not ItemDB.can_repair(str(s["id"]), int(s["dur"])):
			_pick = {}
			box.add_child(UI.label("Tap something to make.", 28, UI.DIM))
			return
		id = s["id"]
		ins = {"repair_kit": 1}
		verb = "Repair"
		note.append("%d/%d left" % [ItemDB.dur_now(int(s["dur"])), ItemDB.dur_max(id, int(s["dur"]))])
		act = player.repair_stack.bind(s)
		can = player.inv.count_of("repair_kit") > 0
	var head := UI.hbox(20)
	head.add_child(UI.icon_rect(UI.item_icon(id, 110), UI.item_tint(id)))
	var words := UI.vbox(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(UI.wrapped(ItemDB.item_name(id), 40, UI.TEXT))
	words.add_child(UI.wrapped(_describe(id), 24))
	head.add_child(words)
	box.add_child(head)
	for part in ins:
		_ingredient(box, part, int(ins[part]))
	if not note.is_empty():
		box.add_child(UI.wrapped(". ".join(note), 24))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gap)
	var make := _button(verb, 0, 92, "Primary")
	make.disabled = not can
	make.pressed.connect(act)
	box.add_child(make)


# ---------------------------------------------------------------- containers

## Indices into _cont_items that pass the category filter.
func _filtered_indices() -> Array:
	var out: Array = []
	for i in _cont_items.size():
		if _cont_filter == "" or ItemDB.category(str(_cont_items[i]["id"])) == _cont_filter:
			out.append(i)
	return out


func _free_weight() -> float:
	return maxf(player.inv.max_weight - player.inv.weight(), 0.0)


func _set_filter(cat: String) -> void:
	_cont_filter = cat
	_refresh()


## Puts a whole stack from the bag into the open crate or locker.
func _store(s: Dictionary) -> void:
	var id: String = str(s["id"])
	var count: int = int(s["count"])
	var dur: int = int(s.get("dur", 0))
	_sel = {}
	player.inv.remove_ref(s, count)
	get_tree().current_scene.store_in_container.rpc_id(1, _cont_id, id, count, dur)


func _take_all() -> void:
	get_tree().current_scene.take_all.rpc_id(1, _cont_id, _free_weight(), _cont_filter)


func _take(i: int) -> void:
	if i >= _cont_items.size():
		return
	var s: Dictionary = _cont_items[i]
	var unit: float = float(ItemDB.info(s["id"]).get("weight", 0.1))
	var count: int = int(s["count"])
	var free := _free_weight()
	var fit: int = count if unit <= 0.0 else mini(count, int(floor(free / unit + 0.0001)))
	if fit <= 0:
		toast("Too heavy: %s weighs %.1f kg, you have %.1f kg free" % [ItemDB.item_name(s["id"]), unit, free])
		return
	if fit < count:
		toast("Too heavy: taking %d of %d" % [fit, count])
	get_tree().current_scene.take_from_container.rpc_id(1, _cont_id, i, fit, str(s["id"]))


# ---------------------------------------------------------------- every frame

## One chip per status effect: its icon and name. A tap opens Health. Rebuilt only when the set changes.
func _refresh_status(effects: Array) -> void:
	var key := ""
	for e in effects:
		key += str(e["id"]) + str(e["name"]) + ","
	if key == _status_ids:
		return
	_status_ids = key
	_clear(_status)
	for e in effects:
		var chip := _button(str(e["name"]), 0, 56, "Primary", CHIP_ICONS.get(e["id"], "hp"), 26)
		if e["id"] == "bleeding":  # the one that kills soonest gets the red sign
			var red := UI.plate("red", UI.BONE)
			for state in ["normal", "hover", "pressed", "hover_pressed"]:
				chip.add_theme_stylebox_override(state, red)
			for c in ["font_color", "font_hover_color", "font_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
				chip.add_theme_color_override(c, UI.BONE)
		chip.add_theme_constant_override("icon_max_width", 34)
		chip.pressed.connect(_open_health)
		_status.add_child(chip)


func _weapons() -> Array:
	return player.inv.stacks.filter(func(s): return ItemDB.info(str(s["id"])).get("type", "") in ["melee", "firearm"])


## The first carried stack of what the player put in a quick slot.
func _quick_stack(i: int) -> Dictionary:
	for s in player.inv.stacks:
		if s["id"] == Settings.quick_items[i]:
			return s
	return {}


func use_quick(i: int) -> void:
	var id: String = str(Settings.quick_items[i]) if Settings.quick_items[i] != null else ""
	var s := _quick_stack(i)
	if id == "":
		toast("Pick an item in the bag, then tap its slot number")
	elif s.is_empty():
		toast("No %s left" % ItemDB.item_name(id))
	else:
		player.use_stack(s)


## Puts an item in a quick slot, or takes it out of the one it is in.
func _set_quick(i: int, id: String) -> void:
	var was: bool = Settings.quick_items[i] == id
	for j in 3:
		if Settings.quick_items[j] == id:
			Settings.quick_items[j] = ""
	if not was:
		Settings.quick_items[i] = id
	Settings.save_settings()
	_refresh()


## Swaps to the weapon last in hand, or the first other one.
func swap_weapon() -> void:
	var spare := _weapons().filter(func(s): return not player.inv.is_equipped(s))
	for s in spare:
		if is_same(s, _other_weapon):
			player.equip_stack(s)
			return
	if spare.is_empty():
		toast("No other weapon")
	else:
		player.equip_stack(spare[0])


func _rounds(s: Dictionary) -> String:
	var info: Dictionary = ItemDB.info(str(s["id"]))
	if info.get("type", "") != "firearm":
		return ""
	return "%d / %d" % [ItemDB.loaded(int(s["dur"])), player.inv.count_of(str(info["ammo"]))]


func _tick_controls() -> void:
	var quick: Array = []
	for i in 3:
		var id: String = str(Settings.quick_items[i]) if Settings.quick_items[i] != null else ""
		quick.append({} if id == "" else {"id": id, "count": player.inv.count_of(id)})
	controls.quick = quick
	var eq: Dictionary = player.inv.equipped
	if eq.is_empty() != _held.is_empty() or (not eq.is_empty() and not is_same(eq, _held)):
		if not _held.is_empty():
			_other_weapon = _held
		_held = eq
	controls.weapon_id = "" if eq.is_empty() else str(eq["id"])
	controls.ammo_text = "" if eq.is_empty() else _rounds(eq)
	var carried := _weapons()
	var wheel: Array = [{"id": "", "text": "", "held": eq.is_empty()}]
	for s in carried.slice(0, 7):
		wheel.append({"id": str(s["id"]), "text": _rounds(s), "held": player.inv.is_equipped(s)})
	controls.weapons = wheel
	controls.set_use(player.near_verb if not _panel.visible and not player.dead else "")

	var playing: bool = not is_panel_open() and not player.dead
	var typing: bool = get_viewport().gui_get_focus_owner() is LineEdit
	var tapped: int = controls.take_quick()
	for i in 3:
		var down := Input.is_physical_key_pressed(KEY_1 + i) and not typing
		if down and not _quick_keys[i]:
			tapped = i
		_quick_keys[i] = down
	var weapon: int = controls.take_weapon()
	if playing and player.driving == null and player.riding == null:
		if tapped >= 0:
			use_quick(tapped)
		if weapon == -1:
			swap_weapon()
		elif weapon == 0 and not player.inv.equipped.is_empty():
			player.equip_stack(player.inv.equipped)  # puts it away
		elif weapon > 0 and weapon - 1 < carried.size() and not player.inv.is_equipped(carried[weapon - 1]):
			player.equip_stack(carried[weapon - 1])

	controls.blocked = [_bag_btn.get_global_rect(), _pause_btn.get_global_rect()]
	if minimap.small.visible:
		controls.blocked.append(minimap.small.get_global_rect())
	if _chat_btn.visible:
		controls.blocked.append(_chat_btn.get_global_rect())
	for chip in _status.get_children() + (_needs.get_children() if _needs.visible else []):
		controls.blocked.append(chip.get_global_rect())


func _process(delta: float) -> void:
	if player == null:
		return
	_health.value = player.health
	_stamina.value = player.stamina
	_refresh_status(player.status_effects())
	_needs.visible = Settings.always_needs
	if _needs.visible:
		for i in NEEDS.size():
			(_needs.get_child(i) as Button).text = str(int(player.get(NEEDS[i][0])))
	_clock.text = GameState.clock_text().replace("  ", ", ")
	_clock_icon.texture = UI.icon("moon" if GameState.is_night() else WEATHER_ICONS.get(GameState.weather, "sun"), 40)
	_toast_t -= delta
	_toast_card.visible = _toast_t > 0.0

	var car = player.driving if player.driving != null else player.riding
	_drive_card.visible = car != null and not player.dead
	if car != null:
		_speed.text = str(int(absf(car.speed if car == player.driving else car._est_speed) * 3.6))
		_fuel.max_value = car.max_fuel
		_fuel.value = car.fuel
	_vehicle_card.visible = car == null and _vehicle.text != ""
	_chat_btn.visible = not Net.solo and Settings.chat_enabled
	_tick_controls()
	_respawn_btn.disabled = player.respawning
