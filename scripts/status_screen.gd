extends VBoxContainer
## The Status tab: the needs and effects on top, the body with its wounds below, and on the right what is wrong with
## the picked part and how to treat it. A part is picked by tapping or clicking the body or its label.

const UI := preload("res://scripts/ui.gd")
const BodyView := preload("res://scripts/body_view.gd")
const DragScroll := preload("res://scripts/drag_scroll.gd")

const PART_NAMES := {"head": "Head", "torso": "Torso", "arms": "Arms", "legs": "Legs"}
# state -> [word, colour of the body]; every state also has its own icon
const STATE := {"healthy": ["Healthy", Color("#8d8a83")], "scratched": ["Scratched", Color("#e6c62f")],
	"bleeding": ["Bleeding", Color("#e8761f")], "infected": ["Infected", Color("#c4232b")],
	"fracture": ["Broken", Color("#8b52c4")], "bandaged": ["Bandaged", Color("#f4f1e8")]}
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
const NEEDS := [["Health", "health", "heart", UI.HEALTH], ["Food", "hunger", "food", Color("#e8b04a")],
	["Water", "thirst", "water", Color("#6fbcf0")], ["Rest", "fatigue", "moon", Color("#bfa3e6")]]
const EFFECT_ICONS := {"bleeding": "blood", "fracture": "hp", "infected": "blood", "sick": "hp", "heavy": "bag",
	"hungry": "food", "thirsty": "water", "tired": "moon"}

var hud
var player
var picked := ""  # the part shown on the right, "" none

var _bars: Array[ProgressBar] = []
var _nums: Array[Label] = []
var _chips: HFlowContainer
var _weather: Label
var _stage: Control
var _body: BodyView
var _tags := {}  # part -> button
var _legend: GridContainer
var _side: VBoxContainer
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
	line.custom_minimum_size = Vector2(0, 48)
	add_child(line)
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 10)
	_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_chips)
	_weather = UI.label("", 26)
	line.add_child(_weather)

	var below := UI.hbox(16)
	below.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(below)
	_stage = Panel.new()
	_stage.add_theme_stylebox_override("panel", UI.box(UI.GLASS))
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = true
	below.add_child(_stage)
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

	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.45), 0, 14))
	right.custom_minimum_size = Vector2(480, 0)
	below.add_child(right)
	var scroll := DragScroll.new()
	right.add_child(scroll)
	_side = UI.vbox(10)
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_side)


## Opening the tab shows the part that needs help most.
func open() -> void:
	picked = ""
	for state in WORST:
		for part in PART_NAMES:
			if picked == "" and state != "bandaged" and part_state(part) == state:
				picked = part
	_shown = ""


func pick(part: String) -> void:
	picked = part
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
	var mark := _mark(state, int(side * 0.66), Color.WHITE if state in ["infected", "fracture"] else UI.INK)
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
		_nums[i].text = str(int(value))
	if _signature() != _shown:  # a wound stopped bleeding or healed, an effect started
		refresh()


func _signature() -> String:
	var out := [picked, player.infected, player.infected_part, player.infection_doses, player.infection_serious()]
	for part in PART_NAMES:
		out.append(_word(part))
	for w in player.wounds:
		out.append([w["part"], w["type"], w["treated"], player.wound_bleed(w) > 0.0])
	for e in player.status_effects():
		out.append(e["name"])
	for id in ["bandage", "splint", "antibiotics", "first_aid_kit", "rehydration_salts"]:
		out.append(player.inv.count_of(id))
	return str(out)


func refresh() -> void:
	_shown = _signature()
	_weather.text = "%d C, %s%s" % [int(GameState.temperature()), GameState.weather,
		", heat makes you thirsty" if player.heat > 1.0 else ""]
	_clear(_chips)
	for e in player.status_effects():
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.box(UI.BONE, 0, 8))
		card.custom_minimum_size = Vector2(0, 48)
		var h := UI.hbox(8)
		h.add_child(UI.icon_rect(UI.icon(EFFECT_ICONS.get(e["id"], "hp"), 30), UI.INK))
		var l := UI.label(str(e["name"]), 26, UI.INK)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
		card.add_child(h)
		_chips.add_child(card)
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
	_draw_side()
	_stage.get_node("Lines").queue_redraw()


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
	var tag_w := clampf((wide - 160.0) * 0.5 - 8.0, 192.0, 260.0)
	for part in TAGS:
		var b: Button = _tags[part]
		b.size = Vector2(tag_w, TAG_H)
		b.position = Vector2(8.0 if TAGS[part][0] else wide - tag_w - 8.0, 8.0 + float(TAGS[part][1]) * (high - TAG_H))
	_legend.reset_size()
	_legend.position = Vector2(maxf(12.0, (wide - _legend.size.x) * 0.5), _stage.size.y - legend_h - 8.0)
	_stage.get_node("Lines").queue_redraw()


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


func _say(text: String, color := UI.TEXT, size := 26) -> void:
	_side.add_child(UI.wrapped(text, size, color))


## A thing that treats: its picture, how many there are, and Use.
func _item_row(id: String, call: Callable) -> void:
	var have: int = player.inv.count_of(id)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.62), 0, 8))
	card.name = "Use_" + id
	var row := UI.hbox(10)
	card.add_child(row)
	var pic := UI.icon_rect(UI.item_icon(id, 56), UI.BONE)
	pic.custom_minimum_size = Vector2(64, 64)
	row.add_child(pic)
	var words := UI.vbox(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(UI.wrapped(ItemDB.item_name(id), 26, UI.TEXT))
	words.add_child(UI.label("You have %d" % have, 24, UI.TEXT if have > 0 else UI.HOT))
	row.add_child(words)
	var b := UI.button("Use", 128, 88, "Primary", "", 28)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = have <= 0
	b.pressed.connect(call)
	row.add_child(b)
	_side.add_child(card)


func _craft_button(id: String) -> void:
	var b := UI.button("Craft a %s" % ItemDB.item_name(id).to_lower(), 0, 92, "Primary", "craft", 30)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): hud.show_recipe(id))
	_side.add_child(b)


func _use(id: String) -> void:
	for s in player.inv.stacks:
		if s["id"] == id:
			player.use_stack(s)
			break
	refresh()


func _treat(w: Dictionary) -> void:
	player.treat_wound(w)
	refresh()


func _draw_side() -> void:
	_clear(_side)
	var infected_here: bool = player.infected and player.infected_part == picked
	var open_wounds: Array = []
	var broken: Array = []
	if picked == "":
		_say("No wounds." if player.wounds.is_empty() else "Tap a body part.", UI.TEXT, 34)
		if player.wounds.is_empty():
			_say("Tap a part of the body to look at it.", UI.DIM)
	else:
		var head := UI.hbox(12)
		head.add_child(chip_mark(part_state(picked), 48))
		head.add_child(UI.label("%s: %s" % [PART_NAMES[picked], _word(picked).to_lower()], 34, UI.TEXT, true))
		_side.add_child(head)
		for w in _wounds_of(picked):
			var state := _wound_state(w)
			var how: String = {"bandaged": "splinted" if w["type"] == "fracture" else "bandaged", "fracture": "not splinted",
				"bleeding": "bleeding", "scratched": "not bleeding"}[state]
			_say("%s: %s" % ["Broken bone" if w["type"] == "fracture" else str(w["type"]).capitalize(), how])
			if not w["treated"]:
				(broken if w["type"] == "fracture" else open_wounds).append(w)
		if _wounds_of(picked).is_empty() and not infected_here:
			_say("Nothing wrong here.", UI.DIM)
	# The infection is in the whole body: say so wherever they look, and offer the cure on its part.
	if player.infected:
		var doses := 2 if player.infection_serious() and player.infection_doses == 0 else 1
		var have: int = player.inv.count_of("antibiotics")
		if infected_here:
			_say("Infected: use antibiotics.", UI.HOT, 30)
			_say("Two doses are needed." if doses == 2 else ("One more dose cures it." if player.infection_doses > 0 else "One dose cures it."))
			if have <= 0:
				_say("You have no antibiotics. Search for some.", UI.HOT)
			_item_row("antibiotics", _use.bind("antibiotics"))
		else:
			_say("Your %s is infected. Tap it and use antibiotics." % PART_NAMES[player.infected_part].to_lower(), UI.HOT)
	# with none of what it takes, the button that makes it stands in its place
	if not open_wounds.is_empty():
		if player.inv.count_of("bandage") > 0:
			_item_row("bandage", _treat.bind(open_wounds[0]))
		else:
			_craft_button("bandage")
	if not broken.is_empty():
		if player.inv.count_of("splint") > 0:
			_item_row("splint", _treat.bind(broken[0]))
		else:
			_craft_button("splint")
	if not open_wounds.is_empty() or not broken.is_empty():
		if player.inv.count_of("first_aid_kit") > 0:
			_item_row("first_aid_kit", _use.bind("first_aid_kit"))
		else:
			_say("No first aid kit (treats all).", UI.DIM, 24)
	for e in player.status_effects():
		if e["id"] in ["bleeding", "fracture", "infected"]:
			continue
		_say(str(e["name"]), (e["color"] as Color).lightened(0.3), 30)
		_say("%s %s" % [e["cause"], e["cure"]], UI.TEXT, 24)
		if e["id"] == "sick":
			_item_row("rehydration_salts", _use.bind("rehydration_salts"))
