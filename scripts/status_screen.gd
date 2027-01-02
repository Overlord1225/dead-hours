extends VBoxContainer
## The Status tab: the needs and effects on top and the body with its wounds below. Tapping or clicking a part (on the
## body or its label) or an effect opens a small popup beside it that says what is wrong and treats it.

const UI := preload("res://scripts/ui.gd")
const BodyView := preload("res://scripts/body_view.gd")

const PART_NAMES := {"head": "Head", "torso": "Torso", "arms": "Arms", "legs": "Legs"}
# state -> [word, colour of the body]; every state also has its own icon
const STATE := {"healthy": ["Healthy", UI.LINE], "scratched": ["Scratched", UI.YELLOW],
	"bleeding": ["Bleeding", UI.ORANGE], "infected": ["Infected", UI.HEALTH],
	"fracture": ["Broken", UI.PURPLE], "bandaged": ["Bandaged", UI.BONE]}
const MARKS := {
	"healthy": "M4 13l5 5L20 6",
	"scratched": "M8 4L5 20M14 4l-3 16M20 4l-3 16",
	"bleeding": "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z",
	"infected": "M12 7a5 5 0 1 0 .1 0M12 2v5M12 17v5M2 12h5M17 12h5M5 5l3 3M16 16l3 3M19 5l-3 3M8 16l-3 3",
	"fracture": "M3 21l7-7 3 2-1-6 3 1 6-8",
	"bandaged": "M3 15L15 3l6 6L9 21zM9 11l.1 0M15 13l.1 0M12 12l.1 0",
}
const WORST := ["infected", "bleeding", "fracture", "scratched", "bandaged"]  # worst first
# where each label sits: [on the left, height as a share of the body]
const TAGS := {"head": [true, 0.02], "arms": [true, 0.45], "torso": [false, 0.22], "legs": [false, 0.68]}
const TAG_H := 96.0
const TAG_W := 300.0
const POPUP_W := 420.0
const POPUP_GAP := 80.0  # from the middle of the part to the popup
const NEEDS := [["Health", "health", "heart", UI.HEALTH], ["Food", "hunger", "food", UI.FOOD],
	["Water", "thirst", "water", UI.WATER], ["Rest", "fatigue", "moon", UI.REST]]
const EFFECT_ICONS := {"bleeding": "blood", "fracture": "hp", "infected": "blood", "sick": "hp", "heavy": "bag",
	"hungry": "food", "thirsty": "water", "tired": "moon"}

var hud
var player
var picked := ""  # the part the popup is about, "" none
var effect := ""  # the status effect it is about instead, "" none

var _bars: Array[ProgressBar] = []
var _nums: Array[Label] = []
var _chips: HFlowContainer
var _weather: Label
var _stage: Control
var _body: BodyView
var _tags := {}  # part -> button
var _legend: GridContainer
var _popup: PanelContainer
var _side: VBoxContainer  # what is in the popup
var _chip_btns := {}  # effect id -> button
var _shown := ""  # what is drawn now; a change redraws


func setup(h) -> void:
	hud = h
	player = h.player
	add_theme_constant_override("separation", 10)
	var needs := UI.hbox(12)
	add_child(needs)
	for n in NEEDS:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.box(UI.GLASS, 0, 8))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		needs.add_child(card)
		var row := UI.hbox(10)
		card.add_child(row)
		var pic := UI.icon_rect(UI.icon(n[2], 40), n[3])
		pic.custom_minimum_size = Vector2(44, 48)
		row.add_child(pic)
		var words := UI.vbox(4)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		var head := UI.hbox(8)
		words.add_child(head)
		var name_label := UI.label(n[0], 26)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_label)
		var num := UI.label("0", 30, UI.TEXT, true)
		head.add_child(num)
		_nums.append(num)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 12)
		bar.show_percentage = false
		bar.step = 0.0
		bar.add_theme_stylebox_override("fill", UI.box(n[3]))
		words.add_child(bar)
		_bars.append(bar)
	var line := UI.hbox(12)
	line.custom_minimum_size = Vector2(0, 88)
	add_child(line)
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 10)
	_chips.add_theme_constant_override("v_separation", 8)
	_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_chips)
	_weather = UI.label("", 26)
	line.add_child(_weather)

	_stage = Panel.new()
	_stage.add_theme_stylebox_override("panel", UI.box(UI.GLASS))
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = true
	add_child(_stage)
	_body = BodyView.new(true)
	_body.tapped.connect(pick)
	_stage.add_child(_body)
	var lines := Control.new()  # from each label to its part, over the body
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.name = "Lines"
	lines.draw.connect(_draw_lines.bind(lines))
	_stage.add_child(lines)
	for part in TAGS:
		var b := Button.new()
		b.name = "Tag_" + part
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(pick.bind(part))
		_stage.add_child(b)
		_tags[part] = b
	_legend = GridContainer.new()
	_legend.add_theme_constant_override("h_separation", 14)
	_legend.add_theme_constant_override("v_separation", 8)
	_stage.add_child(_legend)
	for state in STATE:
		var row := UI.hbox(8)
		row.add_child(chip_mark(state, 36))
		row.add_child(UI.label(STATE[state][0], 26))
		_legend.add_child(row)
	_stage.resized.connect(_place)

	_popup = PanelContainer.new()
	_popup.name = "Popup"
	_popup.top_level = true  # placed on the screen, not by this box
	_popup.visible = false
	_popup.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.97), 0, 14, 3, UI.YELLOW))
	add_child(_popup)
	_side = UI.vbox(8)
	_side.custom_minimum_size = Vector2(POPUP_W - 28.0, 0)
	_popup.add_child(_side)


## The tab opens with nothing on top of the body.
func open() -> void:
	picked = ""
	effect = ""
	_shown = ""


func close() -> void:
	picked = ""
	effect = ""
	refresh()


## A press anywhere else closes the popup. What was pressed then gets the press, so another part moves it there.
func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _popup.visible \
			and is_visible_in_tree() and not _popup.get_global_rect().has_point(e.position):
		close()


func pick(part: String) -> void:
	picked = part
	effect = ""
	refresh()


## An effect chip was tapped. What is about a part of the body opens that part.
func pick_effect(id: String) -> void:
	var part := ""
	match id:
		"infected":
			part = player.infected_part
		"bleeding", "fracture":
			for w in player.wounds:
				if part == "" and (w["type"] == "fracture" if id == "fracture" else player.wound_bleed(w) > 0.0):
					part = w["part"]
	if part != "":
		pick(part)
		return
	picked = ""
	effect = id
	refresh()


# ---------------------------------------------------------------- what is wrong

func _wounds_of(part: String) -> Array:
	return player.wounds.filter(func(w): return w["part"] == part)


## The one state a part is coloured by, the worst of what it has.
func part_state(part: String) -> String:
	if player.infected and player.infected_part == part:
		return "infected"
	var found: Array = _wounds_of(part).map(_wound_state)
	for state in WORST:
		if state in found:
			return state
	return "healthy"


func _wound_state(w: Dictionary) -> String:
	if w["treated"]:
		return "bandaged"
	if w["type"] == "fracture":
		return "fracture"
	return "bleeding" if player.wound_bleed(w) > 0.0 else "scratched"


func _word(part: String) -> String:
	var state := part_state(part)
	if state == "bandaged" and _wounds_of(part).all(func(w): return w["type"] == "fracture"):
		return "Splinted"
	return STATE[state][0]


static func _mark(state: String, px: int, color: Color) -> TextureRect:
	var img := Image.new()
	img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="%s" fill="none" stroke="#ffffff" stroke-width="2.8"/></svg>' % MARKS[state], px / 24.0)
	return UI.icon_rect(ImageTexture.create_from_image(img), color)


## A square of the state's colour with the state's icon on it.
static func chip_mark(state: String, side: float) -> Control:
	var back := ColorRect.new()
	back.color = UI.INK
	back.custom_minimum_size = Vector2(side, side)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := ColorRect.new()
	face.color = STATE[state][1]
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.position = Vector2(3, 3)
	face.size = Vector2(side - 6, side - 6)
	back.add_child(face)
	var mark := _mark(state, int(side * 0.66), UI.BONE if state in ["infected", "fracture"] else UI.INK)
	mark.size = Vector2(side, side)
	back.add_child(mark)
	return back


# ---------------------------------------------------------------- drawing

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	for i in NEEDS.size():
		var value: float = player.get(NEEDS[i][1])
		_bars[i].max_value = player.max_health if i == 0 else 100.0
		_bars[i].value = value
		_nums[i].text = str(ceili(value))
	if _signature() != _shown:  # a wound stopped bleeding or healed, an effect started
		refresh()


func _signature() -> String:
	var out := [picked, effect, player.infected, player.infected_part, player.infection_doses, player.infection_serious()]
	for part in PART_NAMES:
		out.append(_word(part))
	for w in player.wounds:
		out.append([w["part"], w["type"], w["treated"], player.wound_bleed(w) > 0.0, w.get("need", 1)])
	for e in player.status_effects():
		out.append(e["name"])
	for id in ["bandage", "splint", "antibiotics", "penicillin", "first_aid_kit", "trauma_kit", "rehydration_salts"]:
		out.append(player.inv.count_of(id))
	return str(out)


func refresh() -> void:
	_shown = _signature()
	_weather.text = "%d C, %s%s" % [int(GameState.temperature()), GameState.weather,
		", heat makes you thirsty" if player.heat > 1.0 else ""]
	_draw_chips()
	var colors := {}
	var pulsing: Array = []
	var bandaged: Array = []
	for part in PART_NAMES:
		var state := part_state(part)
		# a bandaged part keeps the body's grey under its white band
		colors[part] = STATE["healthy" if state == "bandaged" else state][1]
		if state in ["infected", "bleeding", "fracture", "scratched"]:
			pulsing.append(part)
		if _wounds_of(part).any(func(w): return w["treated"]):
			bandaged.append(part)
		_draw_tag(part, state)
	_body.paint(colors, pulsing, bandaged, picked)
	_draw_popup()
	_stage.get_node("Lines").queue_redraw()


## The buttons stay while the effects do, so that a press that closes the popup still reaches the chip under it.
func _draw_chips() -> void:
	var found: Array = player.status_effects()
	var ids: Array = found.map(func(e): return e["id"])
	if ids != _chip_btns.keys():
		_clear(_chips)
		_chip_btns = {}
		for id in ids:
			var b := Button.new()
			b.name = "Chip_" + id
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(88, 88)
			b.icon = UI.icon(EFFECT_ICONS.get(id, "hp"), 30)
			b.add_theme_font_size_override("font_size", 26)
			for s in ["normal", "hover", "pressed", "hover_pressed"]:
				b.add_theme_stylebox_override(s, UI.box(UI.BONE, 0, 12))
			for s in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
					"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
				b.add_theme_color_override(s, UI.INK)
			b.pressed.connect(pick_effect.bind(id))
			_chips.add_child(b)
			_chip_btns[id] = b
	for e in found:
		_chip_btns[e["id"]].text = str(e["name"])


func _draw_tag(part: String, state: String) -> void:
	var b: Button = _tags[part]
	_clear(b)
	var chosen := part == picked
	var style := UI.box(Color(UI.INK, 0.95), 0, 0, 7 if chosen else 3, UI.YELLOW if chosen else Color(UI.BONE, 0.75))
	for s in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(s, style)
	var row := UI.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.position = Vector2(12, 0)
	row.custom_minimum_size = Vector2(0, TAG_H)
	row.add_child(chip_mark(state, 52))
	var words := UI.vbox(0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(UI.label(PART_NAMES[part], 30, UI.TEXT, true))
	words.add_child(UI.label(_word(part), 26))
	row.add_child(words)
	b.add_child(row)


## Puts the body, the labels and the legend where the stage's size leaves room.
func _place() -> void:
	var wide := _stage.size.x
	_legend.columns = 6  # one row if it fits, else two
	if _legend.get_combined_minimum_size().x > wide - 16.0:
		_legend.columns = 3
	var legend_h := _legend.get_combined_minimum_size().y
	var high := _stage.size.y - legend_h - 20.0
	var body_w := minf(360.0, wide)
	_body.position = Vector2((wide - body_w) * 0.5, 4)
	_body.size = Vector2(body_w, high)
	var tag_w := clampf((wide - 160.0) * 0.5 - 8.0, 192.0, TAG_W)
	for part in TAGS:
		var b: Button = _tags[part]
		b.size = Vector2(tag_w, TAG_H)
		b.position = Vector2(8.0 if TAGS[part][0] else wide - tag_w - 8.0, 8.0 + float(TAGS[part][1]) * (high - TAG_H))
	_legend.reset_size()
	_legend.position = Vector2(maxf(12.0, (wide - _legend.size.x) * 0.5), _stage.size.y - legend_h - 8.0)
	_stage.get_node("Lines").queue_redraw()
	_place_popup.call_deferred()


func _draw_lines(on: Control) -> void:
	for part in TAGS:
		var b: Button = _tags[part]
		var to := _body.position + _body.part_point(part)
		var from := b.position + Vector2(b.size.x if TAGS[part][0] else 0.0, b.size.y * 0.5)
		var ink: Color = UI.YELLOW if part == picked else Color(UI.BONE, 0.75)
		on.draw_line(from, to, ink, 4.0, true)
		on.draw_rect(Rect2(to - Vector2(7, 7), Vector2(14, 14)), ink)


static func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _say(text: String, color := UI.TEXT, size := 28) -> void:
	var l := UI.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(POPUP_W - 28.0, 0)
	_side.add_child(l)


func _title(mark: Control, text: String) -> void:
	var head := UI.hbox(12)
	head.add_child(mark)
	head.add_child(UI.label(text, 34, UI.TEXT, true))
	_side.add_child(head)


## A thing they carry that treats this: its picture, name and how many, all one button.
func _item_button(id: String, call: Callable) -> void:
	var have: int = player.inv.count_of(id)
	if have <= 0:
		return
	var b := UI.button("%s (%d)" % [ItemDB.item_name(id), have], 0, 92, "Primary", "", 28)
	b.name = "Use_" + id
	b.icon = UI.item_icon(id, 56)
	for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)  # its own colours, not the button's ink
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(call)
	_side.add_child(b)


func _craft_button(id: String) -> void:
	var b := UI.button("Craft a %s" % ItemDB.item_name(id).to_lower(), 0, 92, "Primary", "craft", 30)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): hud.show_recipe(id))
	_side.add_child(b)


func _use(id: String) -> void:
	for st in player.inv.stacks:
		if st["id"] == id:
			player.use_stack(st)
			break
	_after_treating()


func _treat(w: Dictionary) -> void:
	if w["type"] == "fracture":
		player.start_splint(w)
	else:
		player.start_bandage(w)
	_after_treating()


## With nothing left to press, the popup goes.
func _after_treating() -> void:
	refresh()
	if _side.find_children("*", "Button", true, false).is_empty():
		close()


func _draw_popup() -> void:
	_clear(_side)
	if effect != "":
		_effect_popup()
	elif picked != "":
		_part_popup()
	_popup.visible = picked != "" or effect != ""
	if _popup.visible:
		_place_popup()
		_place_popup.call_deferred()  # again once the labels know their height


## Each thing wrong with the part on its own line, with the button that treats only that right under it. Bleeding first.
func _part_popup() -> void:
	var infected_here: bool = player.infected and player.infected_part == picked
	var open_wounds: Array = []
	var broken: Array = []
	var bleeds := false
	for w in _wounds_of(picked):
		if not w["treated"]:
			(broken if w["type"] == "fracture" else open_wounds).append(w)
			bleeds = bleeds or _wound_state(w) == "bleeding"
	_title(chip_mark(part_state(picked), 48), PART_NAMES[picked])
	# with nothing carried for it, the button that makes it stands in its place
	var kits := ["first_aid_kit", "trauma_kit"].filter(func(id): return player.inv.count_of(id) > 0)
	var kit := not kits.is_empty()
	if not open_wounds.is_empty():
		var need := int(open_wounds[0].get("need", 1))
		_say(("Bleeding" if bleeds else "Scratched") + (": needs %d bandages" % need if need > 1 else ""),
			(STATE["bleeding" if bleeds else "scratched"][1] as Color), 30)
		if player.inv.count_of("bandage") > 0:
			_item_button("bandage", _treat.bind(open_wounds[0]))
		elif not kit:
			_craft_button("bandage")
	if infected_here:
		_say("Infected: use antibiotics", UI.HOT, 30)
		var cures := ["antibiotics", "penicillin"].filter(func(id): return player.inv.count_of(id) > 0)
		for id in cures:
			_item_button(id, _use.bind(id))
		if cures.is_empty():
			_say("No antibiotics", UI.HOT)
	if not broken.is_empty():
		_say("Broken bone", (STATE["fracture"][1] as Color).lightened(0.35), 30)
		if player.inv.count_of("splint") > 0:
			_item_button("splint", _treat.bind(broken[0]))
		elif not kit:
			_craft_button("splint")
	if kit and not (open_wounds.is_empty() and broken.is_empty()):
		for id in kits:
			_say("%s: treats all wounds" % ItemDB.item_name(id))
			_item_button(id, _use.bind(id))
	if not infected_here and open_wounds.is_empty() and broken.is_empty():
		_say("Healthy" if _wounds_of(picked).is_empty() else "%s, healing" % _word(picked))


func _effect_popup() -> void:
	for e in player.status_effects():
		if e["id"] != effect:
			continue
		_title(UI.icon_rect(UI.icon(EFFECT_ICONS.get(effect, "hp"), 40), (e["color"] as Color).lightened(0.3)), str(e["name"]))
		_say(str(e["cure"]))
		if effect == "sick":
			for id in ["stomach_pills", "rehydration_salts", "antibiotics", "penicillin"]:
				_item_button(id, _use.bind(id))
		return
	effect = ""  # it has passed


## Beside the part or under the chip, and always whole on the screen.
func _place_popup() -> void:
	if not _popup.visible or not is_visible_in_tree():
		return
	_popup.reset_size()
	var screen := get_viewport_rect().size
	var box := _popup.size
	var at := Vector2.ZERO
	if picked != "":
		var point: Vector2 = _body.get_global_position() + _body.part_point(picked)
		var left: bool = TAGS[picked][0]
		at = Vector2(point.x - POPUP_GAP - box.x if left else point.x + POPUP_GAP, point.y - box.y * 0.5)
	elif _chip_btns.has(effect):
		var chip: Rect2 = _chip_btns[effect].get_global_rect()
		at = Vector2(chip.position.x, chip.end.y + 8.0)
	_popup.position = at.clamp(Vector2(8, 8), (screen - box - Vector2(8, 8)).max(Vector2(8, 8)))
