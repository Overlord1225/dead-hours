extends CanvasLayer
## Local HUD: health and stamina bars, status chips, clock, toast, drive readout, the tabbed panel
## (Bag / Status / Gear / Skills / Craft), chat, pause, character creation, and the death and game-over screens.
## Built in code and sized for touch. Colours and shapes come from ui.gd.

const UI := preload("res://scripts/ui.gd")
const Combat := preload("res://scripts/combat.gd")
const CharData := preload("res://scripts/character_data.gd")
const CharacterEditor := preload("res://scripts/character_editor.gd")
const SkillsData := preload("res://scripts/skills.gd")
const SORTS := ["type", "name", "weight"]
const BAG_SLOT := 104.0  # four rows of these show at once on a 720 high screen
const ACTION_W := 340.0  # the card of the tapped item
const SettingsPanelScript := preload("res://scripts/settings_panel.gd")
const ChatPanelScript := preload("res://scripts/chat_panel.gd")
const LayoutEditor := preload("res://scripts/layout_editor.gd")
const Minimap := preload("res://scripts/minimap.gd")
const DragScroll := preload("res://scripts/drag_scroll.gd")
const BagDrag := preload("res://scripts/bag_drag.gd")
const ItemText := preload("res://scripts/item_text.gd")
const StatusScreen := preload("res://scripts/status_screen.gd")
const GearScreen := preload("res://scripts/gear_screen.gd")
const CraftScreen := preload("res://scripts/craft_screen.gd")
const Containers := preload("res://scripts/container.gd")
const TABS := [["Bag", "bag"], ["Status", "hp"], ["Gear", "torso"], ["Skills", "skill"], ["Craft", "craft"]]
enum Tab { BAG, STATUS, GEAR, SKILLS, CRAFT }
const CHIP_ICONS := {"bleeding": "blood", "fracture": "hp", "infected": "blood", "sick": "hp", "heavy": "bag",
	"hungry": "food", "thirsty": "water", "tired": "moon"}
const NEEDS := [["hunger", "food", UI.FOOD], ["thirst", "water", UI.WATER], ["fatigue", "moon", UI.REST]]
const WEATHER_ICONS := {"clear": "sun", "overcast": "cloud", "rain": "rain", "storm": "storm"}

const ACTION_TOP := 100.0  # where action and message signs sit, under the clock
const TOAST_STEP := 64.0  # a message steps this far down while an action line is showing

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
var _chosen: Control  # the square of the picked item
var status_screen: StatusScreen
var gear_screen: GearScreen
var craft_screen: CraftScreen
var _skills_box: VBoxContainer
var _sel := {}  # what is picked in the bag: {"stack": s} or {"cont": index, "id": id}
var _cont_id := ""
var _cont_kind := ""  # what the open container is (container.gd), for its title
var _cont_table := ""  # its loot table: some titles depend on it
var _cont_items: Array = []
var _cont_cap := 0.0  # kg capacity when the open container is player storage (crate, locker), else 0
var _cont_filter := ""  # "" = all, else an ItemDB category; for the bag and the container alike
var _sort := 0  # index into SORTS
var _filter_row: HBoxContainer

var _pause_menu: Control
var _pause_map: Label  # which map this is
var _pause_code: Label  # joiners: the recovery code of this character
var _pause_copy: Button
var _pause_settings: Control

var _death: Control
var _respawn_btn: Button
var _death_label: Label
var _death_title: Label
var _had_items := true  # what the death screen was opened with
var _death_result := {}  # the host's answer to this death, {} until it arrives
var _death_kept := false

var _create: Control
var _create_editor

var _other_weapon := {}  # the weapon last in hand before this one, for a tap on WEAPON
var _held := {}


var _esc_was := false
var _controls_card: PanelContainer  # a PC: every action and its key
var _f1_was := false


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
	_build_controls_card()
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
	var card := UI.card(UI.GLASS, 18, "white")  # clear of the painted frame, or a last letter hides under it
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
	_needs = UI.hbox(8)  # straight under the bars; it keeps its place when hidden, so the chips never move up
	box.add_child(_needs)
	for n in NEEDS:
		var chip := _button("100", 0, 56, "Glass", n[1], 26)
		chip.add_theme_color_override("icon_normal_color", n[2])
		chip.add_theme_constant_override("icon_max_width", 34)
		chip.pressed.connect(_open_health)
		_needs.add_child(chip)
		chip.text = "888"  # one width whatever the number: a sign that resizes moves its neighbours' dirt
		chip.custom_minimum_size.x = chip.get_combined_minimum_size().x
		chip.text = "100"
	_status = HFlowContainer.new()
	_status.add_theme_constant_override("h_separation", 8)
	_status.add_theme_constant_override("v_separation", 8)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_status)


func _build_overlays() -> void:
	var clock := _pill(28)
	_top_center(clock[0], 26)
	_clock_icon = clock[1]
	_clock = clock[2]
	# One width all day: a sign that resized with the digits showed its dirt somewhere new every minute.
	_clock.custom_minimum_size.x = _clock.get_theme_font("font").get_string_size("Day 888, 00:00", HORIZONTAL_ALIGNMENT_LEFT, -1,
		_clock.get_theme_font_size("font_size")).x
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var toast_pill := _pill(28)
	_top_center(toast_pill[0], ACTION_TOP)
	_toast_card = toast_pill[0]
	_toast = toast_pill[2]
	_toast_card.visible = false
	var task := _pill(28)
	_top_center(task[0], ACTION_TOP)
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
	_speed.custom_minimum_size.x = _speed.get_theme_font("font").get_string_size("888", HORIZONTAL_ALIGNMENT_LEFT, -1,
		_speed.get_theme_font_size("font_size")).x
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
	_bag_btn = _corner_button("menu", LayoutEditor.BAG_AT, true, func(): toggle_panel())
	_pause_btn.visible = not Settings.desktop  # a PC has Escape and the bag key
	_bag_btn.visible = not Settings.desktop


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


## Over everything else, and takes no clicks: the game goes on under it.
func _build_controls_card() -> void:
	_controls_card = UI.card(UI.GLASS, 14)
	_controls_card.set_anchors_preset(Control.PRESET_CENTER)
	_controls_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_controls_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_controls_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_card.visible = false
	_root.add_child(_controls_card)


## Every action with its keys as they are now, in two columns.
func _fill_controls_card() -> void:
	_clear(_controls_card)
	var columns := UI.hbox(48)
	_controls_card.add_child(columns)
	var column: VBoxContainer
	for i in Settings.ACTIONS.size():
		if i == 0 or i == 2:
			column = UI.vbox(2)
			columns.add_child(column)
		var group: Array = Settings.ACTIONS[i]
		column.add_child(UI.label(group[0], 24, UI.YELLOW, true))
		for a: Array in group[1]:
			var keys: Array = Settings.binds[a[0]].filter(func(code): return code != 0).map(Settings.code_name)
			var row := UI.hbox(24)
			var what := UI.label(a[1], 20)
			what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(what)
			row.add_child(UI.label(", ".join(keys) if not keys.is_empty() else "-", 20, UI.YELLOW))
			column.add_child(row)


func _build_chat() -> void:
	_chat_btn = _corner_button("chat", LayoutEditor.CHAT_AT, true, func(): toggle_chat())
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
		_toast_t = 0.0  # a message just shown is in the list: its pill would lie under the chat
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
	var scroll := DragScroll.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	# The way out comes first: under the tabs it was pushed off a 720 high screen.
	var close := _button("", 96, 80, "", "x")
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func(): toggle_panel(false))
	rail.add_child(close)
	for i in TABS.size():
		var b := _button(TABS[i][0], 120, 104, "Flat", TABS[i][1], 22)
		b.add_theme_constant_override("icon_max_width", 34)
		b.toggle_mode = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.pressed.connect(_on_tab.bind(i))
		rail.add_child(b)
		_tab_btns.append(b)

	var content := UI.vbox(16)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 176
	content.offset_top = 12
	content.offset_right = -48
	content.offset_bottom = -12
	_panel.add_child(content)

	var bag := _tab_root(content)
	var left := UI.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag.add_child(left)
	_filter_row = UI.hbox(8)
	left.add_child(_filter_row)
	var pair := UI.hbox(40)
	pair.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(pair)
	_inv_box = _column(pair, "")
	_cont_box = _column(pair, "")
	var drag := BagDrag.new()
	add_child(drag)
	drag.setup(_inv_box, _cont_box, _panel)

	status_screen = StatusScreen.new()
	_add_screen(content, status_screen)
	gear_screen = GearScreen.new()
	_add_screen(content, gear_screen)

	var skills_tab := _tab_root(content)
	_skills_box = _column(skills_tab, "")

	craft_screen = CraftScreen.new()
	_add_screen(content, craft_screen)
	# What can be done with the tapped item floats by its square, so that it takes no room from the lists.
	_action = UI.card(UI.PAN, 12, "white")
	_action.visible = false
	_panel.add_child(_action)
	_set_tab(Tab.BAG)


## One of the tabs that lives in its own script.
func _add_screen(content: Control, screen: Control) -> void:
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(screen)
	screen.setup(self)
	_tabs.append(screen)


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
	var paused := UI.label("Menu", 80, UI.INK, true)
	paused.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	paused.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var heading := UI.vbox(0)
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	sign_card.add_child(heading)
	heading.add_child(paused)
	_pause_map = UI.label("", 28, UI.INK)
	_pause_map.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_child(_pause_map)
	box.add_child(sign_card)
	box.add_child(UI.tape(22))
	_pause_code = UI.wrapped("", 24, UI.TEXT)
	_pause_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_pause_code)
	_pause_copy = _button("Copy code", 0, 64, "Glass", "", 28)
	_pause_copy.pressed.connect(func():
		DisplayServer.clipboard_set(get_tree().current_scene.my_code())
		_pause_copy.text = "Recovery code copied")
	box.add_child(_pause_copy)
	var resume := _button("Resume", 0, 84, "Primary", "play", 36)
	resume.pressed.connect(func(): toggle_pause(false))
	box.add_child(resume)
	var settings := _button("Settings", 0, 84, "", "gear", 36)
	settings.pressed.connect(func(): _pause_settings.visible = true)
	box.add_child(settings)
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
	box.get_parent().offset_top = 96  # the day clock stays clear above
	var clock := TextureRect.new()
	clock.texture = load("res://assets/ui/clock.png")
	clock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	clock.custom_minimum_size = Vector2(0, 110)
	box.add_child(clock)
	_death_title = _title(box, "You died", 72)
	_death_label = UI.wrapped("", 28, UI.TEXT)
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_death_label)
	_respawn_btn = _button("Respawn", 460, 84, "Primary", "bed", 36)
	_respawn_btn.pressed.connect(func(): player.respawn())
	_respawn_btn.custom_minimum_size.x = 340
	var menu := _button("Main menu", 340, 84, "", "", 36)
	menu.pressed.connect(func(): get_tree().current_scene.leave_game())
	var row := UI.hbox(14)  # side by side: stacked, they run off a screen 720 high
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for b in [_respawn_btn, menu]:
		row.add_child(b)


func _build_creation() -> void:
	_create = Control.new()
	_create.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_create.visible = false
	_root.add_child(_create)
	_create.add_child(UI.steel())
	_create_editor = CharacterEditor.new()
	_create_editor.setup(Net.character, Net.player_name)
	_create_editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_create_editor.offset_left = 32
	_create_editor.offset_top = 16
	_create_editor.offset_right = -32
	_create_editor.offset_bottom = -20
	_create.add_child(_create_editor)
	_create_editor.back_pressed.connect(func(): get_tree().current_scene.leave_game())
	_create_editor.start_pressed.connect(func():
		var choice: Dictionary = _create_editor.get_data()
		Net.character = choice
		var chosen: String = _create_editor.name_edit.text.strip_edges()
		if not chosen.is_empty():
			Net.player_name = chosen
			player.display_name = chosen  # replicated: the others see the new name at once
		Net.save_identity()
		player.create_character(choice))


# ---------------------------------------------------------------- public API

func toast(text: String) -> void:
	# Long lines wrap, so that they stay clear of the minimap and of the health bars.
	var limit := maxf(240.0, _root.size.x - 2.0 * maxf(Minimap.FROM_RIGHT + 24.0, LayoutEditor.STATUS_AT.end.x + 40.0))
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


## The one line for what the player is busy with: "Prying... 40%". Toasts step below it meanwhile.
func set_action(verb: String, percent: int) -> void:
	set_vehicle_text("%s... %d%%" % [verb, percent])


func set_vehicle_text(text: String) -> void:
	if text == _vehicle.text:
		return
	_vehicle.text = text
	# As wide as with three digits in every number, so that the sign and its dirt stay put while it counts.
	var widest := RegEx.create_from_string("\\d+").sub(text, "888", true)
	_vehicle.custom_minimum_size.x = _vehicle.get_theme_font("font").get_string_size(widest, HORIZONTAL_ALIGNMENT_LEFT, -1,
		_vehicle.get_theme_font_size("font_size")).x
	_vehicle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vehicle_card.reset_size()


## Escape or the phone's back: close the bag if it is open, else pause or resume. During character creation it leaves.
func escape() -> void:
	if _create.visible:
		get_tree().current_scene.leave_game()
		return
	if _controls_card.visible:
		_controls_card.visible = false
	elif minimap.is_open():
		minimap.close()
	elif chat_panel.visible:
		toggle_chat(false)
	elif _panel.visible:
		toggle_panel(false)
	else:
		toggle_pause()


## The bag key does nothing over the pause menu or the big map.
func bag_key_allowed() -> bool:
	return not _pause_menu.visible and not minimap.is_open()


func is_pause_open() -> bool:
	return _pause_menu.visible


func is_panel_open() -> bool:
	return _panel.visible or _create.visible or _pause_menu.visible or chat_panel.visible or minimap.is_open()


## The bag, craft and container screen.
func panel_open() -> bool:
	return _panel.visible


func toggle_panel(force = null) -> void:
	minimap.close()
	var want_open: bool = (not _panel.visible) if force == null else bool(force)
	if want_open:
		toggle_chat(false)
		if not _panel.visible and _tab == Tab.STATUS:
			status_screen.open()
	_panel.visible = want_open
	controls.enabled = not want_open and not _create.visible
	if not want_open:
		_cont_id = ""
		_cont_cap = 0.0
		_cont_items = []
		craft_screen.open("")
		_sel = {}
	_set_tab(_tab)


## Whether the bag is up with the container `cid` beside it.
func is_showing(cid: String) -> bool:
	return _panel.visible and _cont_id == cid


func show_container(cid: String, contents: Array, cap: float = 0.0, kind: String = "", table: String = "") -> void:
	if cid != _cont_id:
		_sel = {}
	if cid != _cont_id or not _panel.visible:
		Sfx.play("open")
	_cont_id = cid
	_cont_cap = cap
	_cont_kind = kind
	_cont_table = table
	_cont_items = contents
	craft_screen.cook_source = ""
	if not _panel.visible:
		toggle_panel(true)
	_set_tab(Tab.BAG)


## Opens the Craft tab, at a workbench.
func show_craft() -> void:
	_open_craft("")


func show_cook(source: String) -> void:
	_open_craft(source)


## Opens the Craft tab on the recipe that makes `id`.
func show_recipe(id: String) -> void:
	toggle_panel(true)
	craft_screen.show_recipe(id)
	_set_tab(Tab.CRAFT)


func _open_craft(source: String) -> void:
	if not _panel.visible:
		toggle_panel(true)
	craft_screen.open(source)
	_set_tab(Tab.CRAFT)


func show_creation() -> void:
	toggle_chat(false)
	toggle_panel(false)
	_create.visible = true
	controls.enabled = false


func hide_creation() -> void:
	_create.visible = false
	controls.enabled = not _panel.visible


func show_death(had_items: bool = true) -> void:
	toggle_pause(false)
	toggle_panel(false)
	var over: bool = get_tree().current_scene.world_over
	_had_items = had_items
	_death_result = {}
	_death_title.text = "This world is over" if over else "You died on day %d" % GameState.day
	_refresh_death()
	_death.visible = true


func _death_text(had_items: bool) -> String:
	if get_tree().current_scene.world_over:
		return "You lasted until day %d. The save is deleted." % GameState.day
	if not Net.rules["respawn"]:
		return "This world has permadeath. Your character is gone for good."
	var kept: bool = _death_kept if not _death_result.is_empty() else bool(Net.rules["keep_inventory"])
	var things := "Your backpack is where you fell. It's yours for %d days." % int(ItemDB.LOOT_BAG_OWNER_HOURS / 24.0)
	if not had_items:
		things = "You had nothing on you."
	elif kept:
		things = "You keep your things."
	elif not _death_result.get("left", true):
		things = "Nothing of yours is left."
	var cost := _death_cost()
	var after := "" if get_tree().current_scene.has_bed_claim else "You will wake where you first started. Sleep in a bed to set a respawn point."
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
		_pause_map.text = str(UI.MAPS.get(GameState.map_name, [GameState.map_name])[0])
		var code: String = get_tree().current_scene.my_code()
		_pause_code.visible = code != ""
		_pause_copy.visible = code != ""
		_pause_copy.text = "Copy code"
		_pause_code.text = "Recovery code %s\nNote it: it brings this character back after a reinstall." % code
	_pause_menu.visible = want
	_pause_settings.visible = false
	controls.enabled = not want and not _create.visible and not _panel.visible


# ---------------------------------------------------------------- tabs and refresh

func _open_health() -> void:
	toggle_panel(true)
	status_screen.open()
	_set_tab(Tab.STATUS)


func _on_tab(i: int) -> void:
	if i == Tab.STATUS:
		status_screen.open()
	_set_tab(i)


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
		Tab.BAG:
			_refresh_bag()
		Tab.STATUS:
			status_screen.refresh()
		Tab.GEAR:
			gear_screen.refresh()
		Tab.SKILLS:
			_refresh_skills()
		Tab.CRAFT:
			craft_screen.refresh()


# ---------------------------------------------------------------- bag

## How many squares fit across half of the bag screen.
func _columns() -> int:
	return clampi(int((_root.size.x - 224.0 - 40.0) * 0.5 / 122.0), 3, 5)


func _grid(parent: Control, cells: Array, fill := 0, side := 112.0) -> void:
	var grid := GridContainer.new()
	grid.columns = _columns()
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	for cell in cells:
		grid.add_child(cell)
	for i in maxi(0, fill * grid.columns - cells.size()):
		grid.add_child(UI.slot("", 0, -1.0, false, side))


## Share of a new item's durability left, -1 for things that do not wear.
func _wear_share(id: String, dur: int) -> float:
	var full := float(ItemDB.info(id).get("durability", 0))
	return -1.0 if full <= 0.0 else clampf(ItemDB.dur_now(dur) / full, 0.0, 1.0)


func _cell(id: String, count: int, dur: int, selected: bool, tap: Callable, mark := "", side := 112.0) -> Button:
	var b := UI.slot(id, count, _wear_share(id, dur), selected, side)
	b.pressed.connect(tap)
	if mark != "":
		var l := UI.label(mark, 18, UI.RED if selected else UI.HOT, true)
		l.position = Vector2(10, 6)
		b.add_child(l)
	return b


## A second tap on the picked square puts it down again.
func _select(sel: Dictionary) -> void:
	var again: bool = is_same(sel["stack"], _sel.get("stack")) if sel.has("stack") \
		else sel["cont"] == _sel.get("cont", -1) and sel["id"] == _sel.get("id", "")
	_sel = {} if again else sel
	_refresh()


func _refresh_bag() -> void:
	_build_filters()
	_clear(_inv_box)
	var head := UI.hbox(20)
	head.custom_minimum_size = Vector2(0, 56)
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
	head.add_child(UI.label("%d%% of %d kg" % [roundi(player.inv.weight() / player.inv.max_weight * 100.0), roundi(player.inv.max_weight)], 28))
	_inv_box.add_child(head)
	var cells: Array = []
	var held: Dictionary = {}
	_chosen = null
	for g: Array in _grouped(player.inv.stacks, func(i): return _sel.has("stack") and is_same(_sel["stack"], player.inv.stacks[i])):
		var s: Dictionary = player.inv.stacks[g[0]]
		var chosen: bool = _sel.has("stack") and is_same(_sel["stack"], s)
		if chosen:
			held = s
		var mark := "IN HAND" if player.inv.is_equipped(s) else ("WORN" if player.inv.is_worn(s) else "")
		cells.append(_cell(str(s["id"]), int(g[1]), int(s["dur"]), chosen, _select.bind({"stack": s}), mark, BAG_SLOT))
		if _cont_id != "" and not player.inv.is_equipped(s) and not player.inv.is_worn(s):
			_can_drag(cells.back(), str(s["id"]), _drag_store.bind(s))
		if chosen:
			_chosen = cells.back()
	_grid(_inv_box, cells, 4, BAG_SLOT)

	_clear(_cont_box)
	if _cont_id != "":
		_build_container_header()
		var shown: Array = []
		for g: Array in _grouped(_cont_items, func(i): return _sel.get("cont", -1) == i):
			var i: int = g[0]
			var s: Dictionary = _cont_items[i]
			var chosen: bool = _sel.get("cont", -1) == i and _sel.get("id", "") == s["id"]
			shown.append(_cell(str(s["id"]), int(g[1]), int(s.get("dur", 0)), chosen, _select.bind({"cont": i, "id": s["id"]}), "", BAG_SLOT))
			_can_drag(shown.back(), str(s["id"]), _take.bind(i))
			if chosen:
				_chosen = shown.back()
		_grid(_cont_box, shown, 2, BAG_SLOT)
	_refresh_action(held)


## Container title, Take all and the category chips, shown above the container's squares.
func _build_container_header() -> void:
	var top := UI.hbox(12)
	top.custom_minimum_size = Vector2(0, 72)
	var title := UI.label(Containers.title_of(_cont_kind, _cont_table), 34, UI.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	if _cont_cap > 0.0:
		top.add_child(UI.label("Stored %d%% of %d kg" % [roundi(ItemDB.stacks_weight(_cont_items) / _cont_cap * 100.0), roundi(_cont_cap)], 24, UI.DIM))
	var all := _button("Take all", 160, 72, "", "", 28)
	all.disabled = _shown(_cont_items).is_empty()
	all.pressed.connect(_take_all)
	top.add_child(all)
	_cont_box.add_child(top)


## The category chips and the sort order, over the bag and the container.
func _build_filters() -> void:
	_clear(_filter_row)
	for cat in [""] + ItemDB.CATEGORIES:
		var chip := _button("All" if cat == "" else str(ItemDB.CATEGORY_LABELS[cat]), 0, 56, "Glass", "", 24)
		chip.toggle_mode = true
		chip.button_pressed = _cont_filter == cat
		chip.pressed.connect(_set_filter.bind(cat))
		_filter_row.add_child(chip)
	var sort := _button("Sort: %s" % SORTS[_sort], 200, 56, "", "", 24)
	sort.pressed.connect(func():
		_sort = (_sort + 1) % SORTS.size()
		_refresh())
	_filter_row.add_child(sort)


## The indices of the stacks of `items` that pass the filter, in the order picked: by type, then name; by name; or
## heaviest first. The stacks themselves stay where they are.
func _shown(items: Array) -> Array:
	var keys := {}
	for i in items.size():
		var id := str(items[i]["id"])
		var cat := ItemDB.category(id)
		if _cont_filter != "" and cat != _cont_filter:
			continue
		var called := ItemDB.item_name(id)
		match SORTS[_sort]:
			"type": keys[i] = [ItemDB.CATEGORIES.find(cat), called, i]
			"name": keys[i] = [called, i]
			"weight": keys[i] = [-float(ItemDB.info(id).get("weight", 0.1)) * int(items[i]["count"]), called, i]
	var out: Array = keys.keys()
	out.sort_custom(func(a, b): return keys[a] < keys[b])
	return out


## The squares to show for `items`: [index, count]. Clothes of the same kind and condition that are not being worn
## share one square, which stands for one of them: `picked(index)` says which, if one was tapped. Only the screen
## joins them; in the bag, in saves and on the wire each stays its own stack.
func _grouped(items: Array, picked: Callable) -> Array:
	var out: Array = []
	var at := {}  # "id:dur" -> index in out
	for i in _shown(items):
		var s: Dictionary = items[i]
		var id := str(s["id"])
		if str(ItemDB.info(id).get("type", "")) != "clothing" or is_same(items, player.inv.stacks) and player.inv.is_worn(s):
			out.append([i, int(s["count"])])
			continue
		var key := "%s:%d" % [id, int(s.get("dur", 0))]
		if not at.has(key):
			at[key] = out.size()
			out.append([i, int(s["count"])])
			continue
		var g: Array = out[at[key]]
		g[1] += int(s["count"])
		if picked.call(i):
			g[0] = i
	return out


func _can_drag(cell: Button, id: String, drop: Callable) -> void:
	cell.set_meta("item", id)
	cell.set_meta("drag", drop)


func _drag_store(s: Dictionary) -> void:
	if _cont_cap <= 0.0:
		toast("Nothing can be stored here")
		return
	_store(s)


## Tears a piece of clothing into cloth: less from one that is nearly worn through.
func _tear(s: Dictionary) -> void:
	var id := str(s["id"])
	var n := int(ItemDB.info(id).get("tear", 0))
	if n <= 0 or player.inv.is_worn(s):
		return
	if ItemDB.dur_now(int(s["dur"])) * 2 < int(ItemDB.info(id).get("durability", 0)):
		n = maxi(1, n / 2)
	_sel = {}
	player.inv.remove_ref(s, 1)
	var got: int = player.inv.add("cloth", n)
	if got < n:
		get_tree().current_scene.request_drop.rpc_id(1, "cloth", n - got, 0, player.position)
	Sfx.play("pickup")
	toast("Tore it into %d cloth" % n)


## The figures a player acts on: what it gives, its weight, then condition, rounds, what is fitted and freshness.
func _facts(s: Dictionary) -> String:
	var id := str(s["id"])
	var info: Dictionary = ItemDB.info(id)
	var parts: Array = ItemText.figures(id)
	parts.append(UI.weight_text(float(info.get("weight", 0.1))) + (" each" if int(s["count"]) > 1 else ""))
	if info.has("durability"):
		parts.append("%d/%d durability" % [ItemDB.dur_now(int(s["dur"])), ItemDB.dur_max(id, int(s["dur"]))])
	if info.get("type", "") == "firearm" and int(info["mag"]) > 0:
		parts.append("%d/%d loaded" % [ItemDB.loaded(int(s["dur"])), int(Combat.attached(Combat.stats(info), ItemDB.mods_of(int(s["dur"])))["mag"])])
	for part: String in Combat.ATTACHMENT_BITS:
		if ItemDB.mods_of(int(s["dur"])) & int(Combat.ATTACHMENT_BITS[part]):
			parts.append(ItemDB.item_name(part).to_lower())
	var fresh := ItemDB.freshness(s)
	if fresh != "":
		parts.append(fresh)
	return ", ".join(parts.filter(func(t): return t != ""))


## The card by the picked square: the item and what can be done with it.
func _refresh_action(held: Dictionary) -> void:
	_clear(_action)
	var from_cont: int = _sel.get("cont", -1)
	var s: Dictionary = held
	if from_cont >= 0 and from_cont < _cont_items.size() and _cont_items[from_cont]["id"] == _sel.get("id", ""):
		s = _cont_items[from_cont]
	else:
		from_cont = -1
	if s.is_empty():
		_chosen = null
		_action.visible = false
		return
	var id := str(s["id"])
	var t := str(ItemDB.info(id).get("type", ""))
	var card := UI.vbox(6)
	card.custom_minimum_size = Vector2(ACTION_W, 0)
	_action.add_child(card)
	card.add_child(UI.label(ItemDB.item_name(id) + (" x%d" % s["count"] if int(s["count"]) > 1 else ""), 26, UI.INK, true))
	var about := ItemText.about(id)
	if about != "":
		var words := UI.wrapped(about, 19, UI.INK)
		words.custom_minimum_size = Vector2(ACTION_W, 0)
		card.add_child(words)
	var facts := UI.wrapped(_facts(s), 20, UI.INK)
	facts.custom_minimum_size = Vector2(ACTION_W, 0)
	card.add_child(facts)
	var row := UI.hbox(8)
	card.add_child(row)
	var acts: Array = []  # [text, call]
	if from_cont >= 0:
		acts.append(["Take", _take.bind(from_cont)])
		if t in ["food", "drink", "medical"]:
			acts.append(["Eat" if t == "food" else ("Drink" if t == "drink" else "Use"), player.use_from_storage.bind(_cont_id, s)])
	else:
		if t in ["food", "drink", "medical", "kit", "seed", "attachment"]:
			acts.append(["Eat" if t == "food" else ("Drink" if t == "drink" else "Use"), player.use_stack.bind(s)])
		if t == "clothing":
			acts.append(["Remove" if player.inv.is_worn(s) else "Wear", player.wear_stack.bind(s)])
			if int(ItemDB.info(id).get("tear", 0)) > 0 and not player.inv.is_worn(s):
				acts.append(["Tear", _tear.bind(s)])
		if ItemDB.is_weapon(str(s["id"])):
			acts.append(["Unequip" if player.inv.is_equipped(s) else "Equip", player.equip_stack.bind(s)])
		if _cont_cap > 0.0 and not player.inv.is_equipped(s) and not player.inv.is_worn(s):
			acts.append(["Store", _store.bind(s)])
		acts.append(["Drop", player.drop_stack.bind(s)])
	for i in acts.size():
		var b := _button(acts[i][0], 0, 68, "Primary" if i == 0 else "", "", 26)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(acts[i][1])
		row.add_child(b)


## Keeps the card by its square, below it or above where there is no room, while the square is in view.
func _place_action() -> void:
	if not is_instance_valid(_chosen) or not _panel.visible or _tab != Tab.BAG:
		_action.visible = false
		return
	var cell := _chosen.get_global_rect()
	var view := _chosen.get_parent_control()
	while view != null and not view is ScrollContainer:
		view = view.get_parent_control()
	var size := _action.get_combined_minimum_size()
	var at := Vector2(cell.position.x, cell.end.y + 6.0)
	if at.y + size.y > _panel.size.y - 8.0:
		at.y = cell.position.y - size.y - 6.0
	at.x = clampf(at.x, 144.0, _panel.size.x - size.x - 8.0)
	_action.size = size
	_action.global_position = at
	_action.visible = view == null or view.get_global_rect().has_point(cell.get_center())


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


# ---------------------------------------------------------------- containers

## Indices into _cont_items that pass the category filter.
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
	var t := float(s.get("t", 0.0))
	player.inv.remove_ref(s, count)
	player.report_state()  # before the store, so that an item is never in both places
	get_tree().current_scene.store_in_container.rpc_id(1, _cont_id, id, count, dur, t)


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
		toast("Too heavy: %s weighs %s, you have %s free" % [ItemDB.item_name(s["id"]), UI.weight_text(unit), UI.weight_text(free)])
		return
	if fit < count:
		toast("Too heavy: taking %d of %d" % [fit, count])
	get_tree().current_scene.take_from_container.rpc_id(1, _cont_id, i, fit, str(s["id"]))


# ---------------------------------------------------------------- every frame

## One chip per status effect: its icon and name. A tap opens Status. Rebuilt only when the set changes.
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
	# A third row would lie over the RUN button: then the chips show their icons only.
	var rows := 1
	var x := 0.0
	for chip in _status.get_children():
		var w: float = chip.get_combined_minimum_size().x
		if x > 0.0 and x + w > 330.0:
			rows += 1
			x = 0.0
		x += w + 8.0
	if rows > 2:
		for chip in _status.get_children():
			chip.tooltip_text = chip.text
			chip.text = ""
			chip.custom_minimum_size.x = 58


func _weapons() -> Array:
	return player.inv.stacks.filter(func(s): return ItemDB.is_weapon(str(s["id"])))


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
	if info.get("throwable", false):
		return str(player.inv.count_of(str(s["id"])))
	if info.get("type", "") != "firearm":
		return ""
	if int(info["mag"]) == 0:
		return str(player.inv.count_of(str(info["ammo"])))
	return "%d / %d" % [ItemDB.loaded(int(s["dur"])), player.inv.count_of(str(info["ammo"]))]


func _tick_controls() -> void:
	var eq: Dictionary = player.inv.equipped
	if eq.is_empty() != _held.is_empty() or (not eq.is_empty() and not is_same(eq, _held)):
		if not _held.is_empty():
			_other_weapon = _held
		_held = eq
	controls.weapon_id = "" if eq.is_empty() else str(eq["id"])
	controls.ammo_text = "" if eq.is_empty() else _rounds(eq)
	var carried := _weapons()
	var wheel: Array = [{"id": "", "text": "", "held": eq.is_empty()}]
	for s in carried.slice(0, 5):
		wheel.append({"id": str(s["id"]), "text": _rounds(s), "held": player.inv.is_equipped(s)})
	controls.weapons = wheel
	controls.set_use(player.near_verb if not _panel.visible and not player.dead else "", player.near_prompt)

	var playing: bool = not is_panel_open() and not player.dead
	var weapon: int = controls.take_weapon()
	if playing and player.driving == null and player.riding == null:
		if weapon >= 0:
			player.choose_weapon()  # also when what is picked is already in hand
		if weapon == -1:
			swap_weapon()
		elif weapon == 0 and not player.inv.equipped.is_empty():
			player.equip_stack(player.inv.equipped)  # puts it away
		elif weapon > 0 and weapon - 1 < carried.size() and not player.inv.is_equipped(carried[weapon - 1]):
			player.equip_stack(carried[weapon - 1])

	controls.blocked = []
	for b: Button in [_bag_btn, _pause_btn]:
		if b.visible:
			controls.blocked.append(b.get_global_rect())
	if minimap.small.visible:
		controls.blocked.append(minimap.small.get_global_rect())
	if _chat_btn.visible:
		controls.blocked.append(_chat_btn.get_global_rect())
	for chip in _status.get_children() + (_needs.get_children() if Settings.always_needs else []):
		controls.blocked.append(chip.get_global_rect())


## F1 unless changed, on a PC: shows and hides the list of controls.
func _poll_controls_key() -> void:
	if not OS.has_feature("pc"):
		return
	var focus := get_viewport().gui_get_focus_owner()
	var down: bool = Settings.capturing or Settings.down("controls")
	if down and not _f1_was and not Settings.capturing and not (focus is LineEdit or focus is TextEdit):
		_controls_card.visible = not _controls_card.visible
		if _controls_card.visible:
			_fill_controls_card()
	_f1_was = down


## Escape pauses and resumes. Polled here: a paused player does not run, the HUD does.
func _poll_escape() -> void:
	if Settings.capturing:  # the rebinding page takes Escape to cancel
		_esc_was = true
		return
	var esc := Input.is_key_pressed(KEY_ESCAPE)
	if esc and not _esc_was and (player.created or _create.visible) and not player._world().loading and (not player.dead or is_chat_open()):
		escape()
	_esc_was = esc


func _process(delta: float) -> void:
	if player != null:
		_poll_escape()
		_poll_controls_key()
	if player == null:
		return
	_health.max_value = player.max_health
	_health.value = player.health
	_stamina.max_value = player.max_stamina
	_stamina.value = player.stamina
	_refresh_status(player.status_effects())
	_needs.modulate.a = 1.0 if Settings.always_needs else 0.0
	for i in NEEDS.size():
		var chip := _needs.get_child(i) as Button
		chip.mouse_filter = Control.MOUSE_FILTER_STOP if Settings.always_needs else Control.MOUSE_FILTER_IGNORE
		chip.text = str(ceili(player.get(NEEDS[i][0])))
	_clock.text = GameState.clock_text().replace("  ", ", ")
	_clock_icon.texture = UI.icon("moon" if GameState.daylight() < 0.5 else WEATHER_ICONS.get(GameState.weather, "sun"), 40)
	_toast_t -= delta
	_toast_card.visible = _toast_t > 0.0

	var car = player.driving if player.driving != null else player.riding
	_drive_card.visible = car != null and not player.dead
	if car != null:
		_speed.text = str(int(absf(car.speed if car == player.driving else car._est_speed) * 3.6))
		_fuel.max_value = car.max_fuel
		_fuel.value = car.fuel
	_vehicle_card.visible = car == null and _vehicle.text != ""
	var top := ACTION_TOP + (TOAST_STEP if _vehicle_card.visible else 0.0)
	if _toast_card.offset_top != top:
		_toast_card.offset_top = top
		_toast_card.reset_size()
	# Only in the world and with others: not over the bag, a menu, the big map or the death screen.
	var full_screen: bool = _panel.visible or _create.visible or _pause_menu.visible or minimap.is_open() \
		or player.dead or player._world().loading
	_chat_btn.visible = not Settings.desktop and not Net.solo and Settings.chat_enabled and not full_screen
	_place_action()
	_tick_controls()
	_respawn_btn.disabled = player.respawning
