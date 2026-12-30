extends CanvasLayer
## Local HUD: stat bars, status flags, clock, interaction prompt, toast, tutorial hint, vehicle readout,
## the tabbed panel (Bag / Body / Skills / Cook), character creation, and the death and game-over screens.
## Built in code and sized for touch.

const CharData := preload("res://scripts/character_data.gd")
const CharacterEditor := preload("res://scripts/character_editor.gd")
const SkillsData := preload("res://scripts/skills.gd")
const SLOTS := ["head", "torso", "legs", "feet"]
const SettingsPanelScript := preload("res://scripts/settings_panel.gd")
const ChatPanelScript := preload("res://scripts/chat_panel.gd")

var player
var controls

var _bars := {}
var _weapon: Label
var _status: HBoxContainer
var _status_ids := ""
var _clock: Label
var _prompt: Label
var _toast: Label
var _toast_t := 0.0
var _tutorial: Label
var _tutorial_t := 30.0
var _vehicle: Label
var _bag_btn: Button

var _panel: PanelContainer
var _weight_label: Label
var _tab := 0
var _tab_btns: Array[Button] = []
var _tabs: Array[Control] = []
var _inv_box: VBoxContainer
var _cont_title: Label
var _cont_box: VBoxContainer
var _craft_box: VBoxContainer
var _wound_box: VBoxContainer
var _gear_box: VBoxContainer
var _skills_box: VBoxContainer
var _cook_box: VBoxContainer
var _cook_source := ""
var _cont_id := ""
var _cont_items: Array = []
var _cont_cap := 0.0  # kg capacity when the open container is player storage (crate, locker), else 0
var _cont_filter := ""  # "" = all, else an ItemDB category
var _pause_btn: Button
var _chat_btn: Button
var chat_panel  # chat_panel.gd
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


func setup(p, c: Control) -> void:
	player = p
	controls = c
	layer = 5
	_build_stats()
	_build_overlays()
	_build_panel()
	_build_creation()
	_build_chat()
	Net.rules_changed.connect(_on_rules_changed)
	_build_pause_menu()
	_death = _build_screen("You died")
	player.inv.changed.connect(_refresh)
	player.skills.leveled.connect(func(_s, _l): _refresh())
	_refresh()


# ---------------------------------------------------------------- building

func _label(text: String, size: int = 22) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l


func _button(text: String, w: float = 90.0, h: float = 54.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", 22)
	return b


func _build_stats() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(16, 12)
	add_child(box)
	for e in [["health", "HP", Color(0.9, 0.25, 0.25)], ["hunger", "Food", Color(0.9, 0.7, 0.2)],
			["thirst", "Water", Color(0.3, 0.6, 0.95)], ["fatigue", "Rest", Color(0.7, 0.5, 0.9)],
			["stamina", "Stam", Color(0.4, 0.85, 0.5)]]:
		var row := HBoxContainer.new()
		var caption := _label(e[1], 20)
		caption.custom_minimum_size = Vector2(64, 0)
		row.add_child(caption)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(200, 22)
		bar.show_percentage = false
		bar.max_value = 100.0
		bar.modulate = e[2]
		row.add_child(bar)
		box.add_child(row)
		_bars[e[0]] = bar
	_status = HBoxContainer.new()
	_status.add_theme_constant_override("separation", 6)
	box.add_child(_status)
	_weapon = _label("", 20)
	box.add_child(_weapon)


func _build_overlays() -> void:
	_clock = _label("", 26)
	_clock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_clock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_clock.offset_top = 10
	add_child(_clock)

	_toast = _label("", 26)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 56
	add_child(_toast)

	_vehicle = _label("", 26)
	_vehicle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_vehicle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_vehicle.offset_top = 96
	add_child(_vehicle)

	_prompt = _label("", 26)
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt.offset_bottom = -170
	add_child(_prompt)

	_tutorial = _label("Left side: move.  ATTACK: hold and drag to aim, attacks by itself.  USE: doors, search, pick up, drive.  Bag: items, body, skills.", 22)
	_tutorial.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_tutorial.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tutorial.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_tutorial.offset_bottom = -20
	add_child(_tutorial)

	_bag_btn = _button("Bag", 130, 70)
	_bag_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_bag_btn.offset_left = -150
	_bag_btn.offset_right = -16
	_bag_btn.offset_top = 14
	_bag_btn.offset_bottom = 84
	_bag_btn.pressed.connect(func(): toggle_panel())
	add_child(_bag_btn)

	_pause_btn = _button("II", 70, 70)
	_pause_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause_btn.offset_left = -236
	_pause_btn.offset_right = -166
	_pause_btn.offset_top = 14
	_pause_btn.offset_bottom = 84
	_pause_btn.pressed.connect(func(): toggle_pause())
	add_child(_pause_btn)


func _build_chat() -> void:
	_chat_btn = _button("Chat", 90, 70)
	_chat_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_chat_btn.offset_left = -340
	_chat_btn.offset_right = -250
	_chat_btn.offset_top = 14
	_chat_btn.offset_bottom = 84
	_chat_btn.pressed.connect(func(): toggle_chat())
	add_child(_chat_btn)
	chat_panel = ChatPanelScript.new()
	add_child(chat_panel)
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


## Adds a titled, scrollable column; returns the VBox that holds its rows.
func _column(parent: Control, title: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(col)
	col.add_child(_label(title, 24))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	return rows


func _tab_root(box: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 16)
	box.add_child(h)
	_tabs.append(h)
	return h


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 30
	_panel.offset_top = 30
	_panel.offset_right = -30
	_panel.offset_bottom = -30
	_panel.visible = false
	add_child(_panel)

	var root := VBoxContainer.new()
	_panel.add_child(root)

	var top := HBoxContainer.new()
	root.add_child(top)
	var names := ["Bag", "Body", "Skills", "Cook"]
	for i in names.size():
		var b := _button(names[i], 110, 54)
		b.pressed.connect(_set_tab.bind(i))
		top.add_child(b)
		_tab_btns.append(b)
	_weight_label = _label("", 22)
	_weight_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weight_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_weight_label)
	var close := _button("Close", 110, 54)
	close.pressed.connect(func(): toggle_panel(false))
	top.add_child(close)

	var bag := _tab_root(root)
	_inv_box = _column(bag, "Inventory")
	_cont_box = _column(bag, "")
	_cont_title = _cont_box.get_parent().get_parent().get_child(0)
	_craft_box = _column(bag, "Crafting")

	var body := _tab_root(root)
	_wound_box = _column(body, "Wounds")
	_gear_box = _column(body, "Clothing and climate")

	var skills_tab := _tab_root(root)
	_skills_box = _column(skills_tab, "Survivor")

	var cook := _tab_root(root)
	_cook_box = _column(cook, "Cooking")
	_set_tab(0)


func _build_pause_menu() -> void:
	_pause_menu = ColorRect.new()
	(_pause_menu as ColorRect).color = Color(0, 0, 0, 0.75)
	_pause_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_menu.visible = false
	add_child(_pause_menu)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(460, 0)
	box.position = Vector2(-230, -170)
	box.add_theme_constant_override("separation", 16)
	_pause_menu.add_child(box)
	var title := _label("Paused", 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var resume := _button("Resume", 0, 76)
	resume.pressed.connect(func(): toggle_pause(false))
	box.add_child(resume)
	var settings := _button("Settings", 0, 76)
	settings.pressed.connect(func(): _pause_settings.visible = true)
	box.add_child(settings)
	var keys := _label("Keyboard: WASD move, mouse aims, left click fires, Shift run, C sneak, E use, Tab bag, Enter chat, Esc pause, H horn, L lights", 18)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(keys)
	var leave := _button("Leave server", 0, 76)
	leave.pressed.connect(func(): get_tree().current_scene.leave_game())
	box.add_child(leave)

	_pause_settings = ColorRect.new()
	(_pause_settings as ColorRect).color = Color(0.08, 0.09, 0.1, 0.98)
	_pause_settings.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_settings.visible = false
	_pause_menu.add_child(_pause_settings)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 80
	scroll.offset_right = -80
	scroll.offset_top = 20
	scroll.offset_bottom = -20
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pause_settings.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	col.add_child(_label("Settings", 44))
	col.add_child(SettingsPanelScript.new())
	var back := _button("Back", 0, 64)
	back.pressed.connect(func(): _pause_settings.visible = false)
	col.add_child(back)


func _build_screen(text: String) -> Control:
	var root := ColorRect.new()
	root.color = Color(0, 0, 0, 0.7)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-250, -140)
	box.custom_minimum_size = Vector2(500, 0)
	box.add_theme_constant_override("separation", 18)
	root.add_child(box)
	var l := _label(text, 44)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	_death_title = l
	_death_label = _label("", 22)
	_death_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_death_label)
	_respawn_btn = _button("Respawn", 0, 76)
	_respawn_btn.pressed.connect(func(): player.respawn())
	box.add_child(_respawn_btn)
	_death_chat_btn = _button("Chat", 0, 76)
	_death_chat_btn.pressed.connect(func(): toggle_chat(true))
	box.add_child(_death_chat_btn)
	var menu := _button("Main menu", 0, 76)
	menu.pressed.connect(func(): get_tree().current_scene.leave_game())
	box.add_child(menu)
	return root


func _build_creation() -> void:
	_create = ColorRect.new()
	(_create as ColorRect).color = Color(0.05, 0.06, 0.08, 0.96)
	_create.set_anchors_preset(Control.PRESET_FULL_RECT)
	_create.visible = false
	add_child(_create)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 60
	scroll.offset_right = -60
	scroll.offset_top = 20
	scroll.offset_bottom = -20
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_create.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)

	var title := _label("Create your survivor", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.add_child(_label("Name: " + Net.player_name + "  (change it in the main menu)", 22))
	_create_editor = CharacterEditor.new()
	_create_editor.setup(Net.character)
	box.add_child(_create_editor)
	var start := _button("Start surviving", 0, 76)
	start.pressed.connect(func():
		var choice: Dictionary = _create_editor.get_data()
		Net.character = choice
		Net.save_identity()
		player.create_character(choice))
	box.add_child(start)


# ---------------------------------------------------------------- public API

func toast(text: String) -> void:
	_toast.text = text
	_toast_t = 3.0


func set_vehicle_text(text: String) -> void:
	_vehicle.text = text


## Escape: close the bag if it is open, else pause or resume. Does nothing during character creation.
func escape() -> void:
	if _create.visible:
		return
	if chat_panel.visible:
		toggle_chat(false)
	elif _panel.visible:
		toggle_panel(false)
	else:
		toggle_pause()


func is_pause_open() -> bool:
	return _pause_menu.visible


func is_panel_open() -> bool:
	return _panel.visible or _create.visible or _pause_menu.visible or chat_panel.visible


## "Pistol  7 / 12  (34)" for a gun in hand (loaded, magazine size, rounds in the bag), empty text when nothing is equipped.
func _weapon_text() -> String:
	var eq: Dictionary = player.inv.equipped
	if eq.is_empty():
		return ""
	var info: Dictionary = ItemDB.info(str(eq["id"]))
	var text: String = str(info.get("name", eq["id"]))
	if info.get("type", "") == "firearm":
		if player.reloading:
			text += "  Reloading"
		else:
			text += "  %d / %d  (%d)" % [ItemDB.loaded(int(eq["dur"])), int(info["mag"]), player.inv.count_of(str(info["ammo"]))]
	return text


func toggle_panel(force = null) -> void:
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
		if _tab == 3:
			_tab = 0
	_set_tab(_tab)


func show_container(cid: String, contents: Array, cap: float = 0.0) -> void:
	if cid != _cont_id:
		_cont_filter = ""
	_cont_id = cid
	_cont_cap = cap
	_cont_items = contents
	_cook_source = ""
	if not _panel.visible:
		toggle_panel(true)
	_set_tab(0)


## Opens the bag tab, where recipes live, at a workbench.
func show_craft() -> void:
	_cook_source = ""
	if not _panel.visible:
		toggle_panel(true)
	_set_tab(0)


func show_cook(source: String) -> void:
	_cook_source = source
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
	_death_title.text = "This world is over" if over else "You died"
	_death_chat_btn.visible = not Net.solo
	_refresh_death()
	_death.visible = true


func _death_text(had_items: bool) -> String:
	if get_tree().current_scene.world_over:
		return "You lasted until day %d. The save is deleted." % GameState.day
	var kept: bool = _death_kept if not _death_result.is_empty() else bool(Net.rules["keep_inventory"])
	var things := "Your things are in a loot bag where you fell. Only you can open it for %d days." % int(ItemDB.LOOT_BAG_OWNER_HOURS / 24.0)
	if not had_items:
		things = "You had nothing on you."
	elif kept:
		things = "You keep your things."
	elif not _death_result.get("left", true):
		things = "Nothing of yours is left."
	var cost := _death_cost()
	var after := "You will wake up beside your bed." if get_tree().current_scene.has_bed_claim else "You will wake up at a random start. Sleep in a bed to set a respawn point."
	if not Net.rules["respawn"]:
		after = "This world has no respawn. You are out until an admin runs /revive <name>."
		if multiplayer.is_server():
			after += "\nThe game goes on for the others while you stay here. You are the admin: open Chat to revive yourself."
	return things + "\n" + (cost + "\n" if cost != "" else "") + after


## The respawn button and the text follow the rules, also when they change while the player is dead.
func _refresh_death() -> void:
	var over: bool = get_tree().current_scene.world_over
	_respawn_btn.visible = not over and Net.rules["respawn"]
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
	toggle_chat(false)
	var want: bool = (not _pause_menu.visible) if force == null else bool(force)
	if want:
		toggle_panel(false)
	_pause_menu.visible = want
	_pause_settings.visible = false
	controls.enabled = not want and not _create.visible and not _panel.visible


# ---------------------------------------------------------------- tabs and refresh

func _set_tab(i: int) -> void:
	_tab = i
	for n in _tabs.size():
		_tabs[n].visible = n == i
	_tab_btns[3].visible = _cook_source != ""
	_refresh()


func _clear(box: Control) -> void:
	for c in box.get_children():
		c.queue_free()


func _refresh() -> void:
	if _panel == null or not _panel.visible:
		return
	_weight_label.text = "%.1f / %.0f kg" % [player.inv.weight(), player.inv.max_weight]
	match _tab:
		0:
			_refresh_bag()
		1:
			_refresh_body()
		2:
			_refresh_skills()
		3:
			_refresh_cook()


func _refresh_bag() -> void:
	_clear(_inv_box)
	if player.inv.stacks.is_empty():
		_inv_box.add_child(_label("(empty)", 20))
	for s in player.inv.stacks:
		var info: Dictionary = ItemDB.info(s["id"])
		var t: String = info.get("type", "")
		var row := HBoxContainer.new()
		var text := "%s x%d" % [info.get("name", s["id"]), s["count"]]
		if info.has("durability"):
			text += " (%d/%d)" % [ItemDB.dur_now(int(s["dur"])), ItemDB.dur_max(str(s["id"]), int(s["dur"]))]
		if t == "firearm":
			text += "  %d/%d loaded" % [ItemDB.loaded(int(s["dur"])), int(info["mag"])]
		var fr := ItemDB.freshness(s)
		if not fr.is_empty():
			text += " (%s)" % fr
		if player.inv.is_equipped(s):
			text = "[E] " + text
		if player.inv.is_worn(s):
			text = "[W] " + text
		var l := _label(text, 20)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		row.add_child(l)
		if t in ["food", "drink", "medical", "kit", "seed"]:
			var use := _button("Eat" if t == "food" else ("Drink" if t == "drink" else "Use"), 80, 50)
			use.pressed.connect(player.use_stack.bind(s))
			row.add_child(use)
		if t == "clothing":
			var wear := _button("Remove" if player.inv.is_worn(s) else "Wear", 100, 50)
			wear.pressed.connect(player.wear_stack.bind(s))
			row.add_child(wear)
		if t in ["melee", "firearm"]:
			var eq := _button("Unequip" if player.inv.is_equipped(s) else "Equip", 100, 50)
			eq.pressed.connect(player.equip_stack.bind(s))
			row.add_child(eq)
		if _cont_cap > 0.0 and not player.inv.is_equipped(s) and not player.inv.is_worn(s):
			var store := _button("Store", 80, 50)
			store.pressed.connect(_store.bind(s))
			row.add_child(store)
		var drop := _button("Drop", 70, 50)
		drop.pressed.connect(player.drop_stack.bind(s))
		row.add_child(drop)
		_inv_box.add_child(row)

	_clear(_cont_box)
	_cont_title.text = "Container" if _cont_id != "" else "Nearby"
	if _cont_id == "":
		_cont_box.add_child(_label("Use furniture, a car trunk or a shelf to see what is inside.", 20))
	else:
		_build_container_header()
		if _cont_items.is_empty():
			_cont_box.add_child(_label("(empty)", 20))
		elif _filtered_indices().is_empty():
			_cont_box.add_child(_label("(nothing of that kind)", 20))
	for i in _filtered_indices():
		var s: Dictionary = _cont_items[i]
		var row2 := HBoxContainer.new()
		var l2 := _label("%s x%d" % [ItemDB.item_name(s["id"]), s["count"]], 20)
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(l2)
		var take := _button("Take", 80, 50)
		take.pressed.connect(_take.bind(i))
		row2.add_child(take)
		_cont_box.add_child(row2)

	_clear(_craft_box)
	for r in ItemDB.RECIPES:
		var row3 := HBoxContainer.new()
		var need := []
		var ins: Dictionary = player.recipe_ins(r)
		for id in ins:
			need.append("%d %s" % [ins[id], ItemDB.item_name(id)])
		var desc := "%s\n%s" % [ItemDB.item_name(r["out"]), ", ".join(need)]
		if not str(r["tool"]).is_empty():
			desc += " (tool: %s)" % ItemDB.item_name(r["tool"])
		for sk in r.get("skill", {}):
			desc += " (%s %d)" % [SkillsData.LABELS[sk], r["skill"][sk]]
		if str(r.get("station", "")) != "":
			desc += " (at a %s)" % r["station"]
		var l3 := _label(desc, 18)
		l3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l3.autowrap_mode = TextServer.AUTOWRAP_WORD
		row3.add_child(l3)
		var craft := _button("Craft", 80, 50)
		craft.disabled = not player.can_craft(r)
		if craft.disabled:
			row3.modulate = Color(1, 1, 1, 0.5)  # greyed: missing items, skill, tool or station
		craft.pressed.connect(player.craft.bind(r))
		row3.add_child(craft)
		_craft_box.add_child(row3)
	var damaged: Array = []
	for s in player.inv.stacks:
		if ItemDB.info(str(s["id"])).has("durability") and ItemDB.can_repair(str(s["id"]), int(s["dur"])):
			damaged.append(s)
	if not damaged.is_empty():
		_craft_box.add_child(_label("Repair (needs a repair kit)", 20))
	for s in damaged:
		var rrow := HBoxContainer.new()
		var rl := _label("%s (%d/%d)" % [ItemDB.item_name(str(s["id"])), ItemDB.dur_now(int(s["dur"])), ItemDB.dur_max(str(s["id"]), int(s["dur"]))], 18)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rrow.add_child(rl)
		var rb := _button("Repair", 100, 50)
		rb.disabled = player.inv.count_of("repair_kit") <= 0
		rb.pressed.connect(player.repair_stack.bind(s))
		rrow.add_child(rb)
		_craft_box.add_child(rrow)


func _refresh_body() -> void:
	_clear(_wound_box)
	var effects: Array = player.status_effects()
	if effects.is_empty() and player.wounds.is_empty():
		_wound_box.add_child(_label("No wounds. You feel fine.", 20))
	for e in effects:
		var el := _label("%s: %s %s" % [str(e["name"]).to_upper(), e["cause"], e["cure"]], 18)
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.modulate = (e["color"] as Color).lightened(0.3)
		_wound_box.add_child(el)
	for wd in player.wounds:
		var row := HBoxContainer.new()
		var state := "treated" if wd["treated"] else ("broken" if wd["type"] == "fracture" else ("bleeding" if player.wound_bleed(wd) > 0.0 else "clotted"))
		var l := _label("%s: %s (%s)" % [str(wd["part"]).capitalize(), wd["type"], state], 20)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		if not wd["treated"]:
			var need: String = "splint" if wd["type"] == "fracture" else "bandage"
			var b := _button("Use " + need, 150, 50)
			b.disabled = player.inv.count_of(need) <= 0
			b.pressed.connect(player.treat_wound.bind(wd))
			row.add_child(b)
		_wound_box.add_child(row)

	_clear(_gear_box)
	_gear_box.add_child(_label("Outside %d C, %s.%s" % [int(GameState.temperature()), GameState.weather,
		"  The heat makes you thirsty." if player.heat > 1.0 else ""], 20))
	for slot in SLOTS:
		var row2 := HBoxContainer.new()
		var worn: Variant = player.inv.worn.get(slot)
		var text := "%s: %s" % [slot.capitalize(), ItemDB.item_name(worn["id"]) if worn != null else "-"]
		var l2 := _label(text, 20)
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(l2)
		if worn != null:
			var rm := _button("Remove", 100, 50)
			rm.pressed.connect(player.take_off.bind(slot))
			row2.add_child(rm)
		_gear_box.add_child(row2)
	_gear_box.add_child(_label("Wear items from the Bag tab. Tougher clothes stop bites.", 18))


func _refresh_skills() -> void:
	_clear(_skills_box)
	var prof := str(player.profession)
	if CharData.PROFESSIONS.has(prof):
		_skills_box.add_child(_label("Profession: " + CharData.PROFESSIONS[prof]["name"], 22))
		var perks := _label(CharData.perks_text(prof), 18)
		perks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_skills_box.add_child(perks)
	for sk in SkillsData.NAMES:
		var lv: int = player.skills.lvl(sk)
		var pr: Dictionary = player.skills.progress(sk)
		var col := VBoxContainer.new()
		var head := _label("%s  Lv %d %s" % [SkillsData.LABELS[sk], lv, SkillsData.LEVEL_NAMES[lv]], 22)
		col.add_child(head)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 22)
		bar.show_percentage = false
		bar.max_value = maxf(1.0, pr["need"])
		bar.value = pr["cur"] if pr["need"] > 0.0 else bar.max_value
		col.add_child(bar)
		var xp_text := "%d XP (max level)" % int(pr["total"]) if pr["need"] <= 0.0 else "%d / %d XP to level %d" % [
			int(pr["cur"]), int(pr["need"]), lv + 1]
		col.add_child(_label(xp_text + "  -  " + SkillsData.HINTS[sk], 16))
		_skills_box.add_child(col)


func _refresh_cook() -> void:
	_clear(_cook_box)
	_cook_box.add_child(_label("Cooking on the " + _cook_source, 20))
	for r in ItemDB.COOK:
		var have: int = player.inv.count_of(r["in"])
		var row := HBoxContainer.new()
		var l := _label("%s  ->  %s  (you have %d)" % [ItemDB.item_name(r["in"]), ItemDB.item_name(r["out"]), have], 20)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := _button("Cook", 90, 50)
		b.disabled = have <= 0
		b.pressed.connect(player.cook.bind(r))
		row.add_child(b)
		_cook_box.add_child(row)


## Indices into _cont_items that pass the category filter.
func _filtered_indices() -> Array:
	var out: Array = []
	for i in _cont_items.size():
		if _cont_filter == "" or ItemDB.category(str(_cont_items[i]["id"])) == _cont_filter:
			out.append(i)
	return out


func _free_weight() -> float:
	return maxf(player.inv.max_weight - player.inv.weight(), 0.0)


## Bag weight, Take All and the category chips, shown above the container list.
func _build_container_header() -> void:
	var top := HBoxContainer.new()
	var wl := _label("Bag %.1f / %.0f kg" % [player.inv.weight(), player.inv.max_weight], 20)
	if _cont_cap > 0.0:
		wl.text += "   Stored %.1f / %.0f kg" % [ItemDB.stacks_weight(_cont_items), _cont_cap]
	wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(wl)
	var all := _button("Take all", 130, 50)
	all.disabled = _filtered_indices().is_empty()
	all.pressed.connect(_take_all)
	top.add_child(all)
	_cont_box.add_child(top)
	var chips := HFlowContainer.new()
	for cat in [""] + ItemDB.CATEGORIES:
		var chip := _button("All" if cat == "" else str(ItemDB.CATEGORY_LABELS[cat]), 90, 48)
		chip.toggle_mode = true
		chip.button_pressed = _cont_filter == cat
		chip.pressed.connect(_set_filter.bind(cat))
		chips.add_child(chip)
	_cont_box.add_child(chips)


func _set_filter(cat: String) -> void:
	_cont_filter = cat
	_refresh()


## Puts a whole stack from the bag into the open crate or locker.
func _store(s: Dictionary) -> void:
	var id: String = str(s["id"])
	var count: int = int(s["count"])
	var dur: int = int(s.get("dur", 0))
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


## One chip per status effect: a coloured icon letter and its name. Rebuilt only when the set changes.
func _refresh_status(effects: Array) -> void:
	var key := ""
	for e in effects:
		key += str(e["id"]) + str(e["name"]) + ","
	if key == _status_ids:
		return
	_status_ids = key
	_clear(_status)
	for e in effects:
		var chip := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.55)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 4
		sb.content_margin_right = 8
		sb.content_margin_top = 2
		sb.content_margin_bottom = 2
		chip.add_theme_stylebox_override("panel", sb)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var icon := PanelContainer.new()
		var isb := StyleBoxFlat.new()
		isb.bg_color = e["color"]
		isb.set_corner_radius_all(12)
		isb.content_margin_left = 8
		isb.content_margin_right = 8
		icon.add_theme_stylebox_override("panel", isb)
		var il := _label(str(e["icon"]), 18)
		il.add_theme_color_override("font_color", Color(0, 0, 0))
		icon.add_child(il)
		row.add_child(icon)
		row.add_child(_label(str(e["name"]), 18))
		chip.add_child(row)
		_status.add_child(chip)


func _process(delta: float) -> void:
	if player == null:
		return
	for k in _bars:
		_bars[k].value = player.get(k)
	_refresh_status(player.status_effects())
	_weapon.text = _weapon_text()
	_clock.text = GameState.clock_text() + ("  (night)" if GameState.is_night() else "") \
		+ ("" if GameState.weather == "clear" else "  " + GameState.weather)
	_prompt.text = player.near_prompt if not _panel.visible and not player.dead else ""
	if controls:
		controls.set_use(player.near_verb if not _panel.visible and not player.dead else "")

	_toast_t -= delta
	_toast.visible = _toast_t > 0.0
	_tutorial_t -= delta
	_tutorial.visible = _tutorial_t > 0.0
	_vehicle.visible = _vehicle.text != ""

	controls.blocked = [_bag_btn.get_global_rect(), _pause_btn.get_global_rect(), _chat_btn.get_global_rect()]
	_respawn_btn.disabled = player.respawning
