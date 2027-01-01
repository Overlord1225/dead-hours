extends HBoxContainer
## The Gear tab: the character with its clothes and weapon, turned by a drag, seven slots around it, and on the right
## the picked slot: what is in it, to take off, and what in the bag fits it.

const UI := preload("res://scripts/ui.gd")
const ItemText := preload("res://scripts/item_text.gd")
const BodyView := preload("res://scripts/body_view.gd")
const DragScroll := preload("res://scripts/drag_scroll.gd")

const SLOT_NAMES := {"head": "Head", "torso": "Shirt", "mid": "Middle", "outer": "Outer", "weapon": "Weapon", "legs": "Legs",
	"feet": "Feet", "belt": "Belt", "back": "Back"}
const LAYERS := ["torso", "mid", "outer"]  # the tops, worn one over another
const LEFT := ["head", "legs", "feet"]
const RIGHT := ["weapon", "back", "belt"]
const SIDE := 124.0

var hud
var player
var picked := "torso"

var _body: BodyView
var _slots := {}  # slot -> VBoxContainer holding its square and name
var _side: VBoxContainer


func setup(h) -> void:
	hud = h
	player = h.player
	add_theme_constant_override("separation", 16)
	var stage := PanelContainer.new()
	stage.add_theme_stylebox_override("panel", UI.box(UI.GLASS, 0, 16))
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(stage)
	var across := UI.hbox(8)
	stage.add_child(across)
	across.add_child(_slot_column(LAYERS))
	across.add_child(_slot_column(LEFT))
	var middle := UI.vbox(4)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	across.add_child(middle)
	_body = BodyView.new(false, true)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(_body)
	var hint := UI.label("Drag to turn", 26, UI.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(hint)
	across.add_child(_slot_column(RIGHT))

	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.45), 0, 14))
	right.custom_minimum_size = Vector2(480, 0)
	add_child(right)
	var scroll := DragScroll.new()
	right.add_child(scroll)
	_side = UI.vbox(10)
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_side)


func _slot_column(names: Array) -> VBoxContainer:
	var col := UI.vbox(16)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	for slot in names:
		var box := UI.vbox(4)
		box.custom_minimum_size = Vector2(SIDE, 0)
		col.add_child(box)
		_slots[slot] = box
	return col


func pick(slot: String) -> void:
	picked = slot
	refresh()


## The stack in a slot, {} for none.
func _in_slot(slot: String) -> Dictionary:
	if slot == "weapon":
		return player.inv.equipped
	return player.inv.worn.get(slot, {})


## What in the bag could go in the picked slot and is not in it.
func _fitting() -> Array:
	var here := _in_slot(picked)
	return player.inv.stacks.filter(func(s):
		if not here.is_empty() and is_same(here, s):
			return false
		var info: Dictionary = ItemDB.info(str(s["id"]))
		if picked == "weapon":
			return info.get("type", "") in ["melee", "firearm"]
		return info.get("type", "") == "clothing" and ItemDB.wear_slot(str(s["id"])) == picked)


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


## What it does, and how worn it is.
func _facts(s: Dictionary) -> String:
	var id := str(s["id"])
	var said := ItemText.about(id)
	if not ItemText.figures(id).is_empty():
		said += "\n" + ", ".join(ItemText.figures(id))
	if ItemDB.info(id).has("durability"):
		said += "\n%d of %d left" % [ItemDB.dur_now(int(s["dur"])), ItemDB.dur_max(id, int(s["dur"]))]
	return said


func _wear(s: Dictionary) -> void:
	if picked == "weapon":
		player.equip_stack(s)
	else:
		player.wear_stack(s)


func _take_off() -> void:
	if picked == "weapon":
		player.equip_stack(player.inv.equipped)  # puts it away
	else:
		player.take_off(picked)


func refresh() -> void:
	player._update_look()  # what is worn may have changed this frame
	var held: Dictionary = player.inv.equipped
	_body.dress(player.look_data(), "" if held.is_empty() else str(held["id"]))
	for slot in _slots:
		var box: VBoxContainer = _slots[slot]
		_clear(box)
		var s := _in_slot(slot)
		var id := "" if s.is_empty() else str(s["id"])
		var b := UI.slot(id, 1, -1.0, slot == picked, SIDE)
		if id == "":  # an empty slot can still be picked
			b.disabled = false
			var style: StyleBox = UI.box(Color(UI.INK, 0.55), 0, 0, 7 if slot == picked else 3, UI.YELLOW if slot == picked else Color(UI.BONE, 0.28))
			for state in ["normal", "hover", "pressed", "hover_pressed"]:
				b.add_theme_stylebox_override(state, style)
		b.name = "Slot_" + slot
		# deferred: hiding the screen under a resting finger releases the slot, and it cannot be rebuilt mid-hide
		b.pressed.connect(pick.bind(slot), CONNECT_DEFERRED)
		box.add_child(b)
		var cap := UI.label(SLOT_NAMES[slot], 26)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(cap)

	_clear(_side)
	var here := _in_slot(picked)
	_side.add_child(UI.wrapped("%s: %s" % [SLOT_NAMES[picked], "nothing" if here.is_empty() else ItemDB.item_name(here["id"])], 32, UI.TEXT))
	if not here.is_empty():
		_side.add_child(UI.wrapped(_facts(here), 26, UI.TEXT))
		var off := UI.button("Put away" if picked == "weapon" else "Take off", 0, 88, "", "", 30)
		off.name = "TakeOff"
		off.focus_mode = Control.FOCUS_NONE
		off.pressed.connect(_take_off)
		_side.add_child(off)
	if picked in LAYERS:
		var weight := 0.0
		for slot in LAYERS:
			weight += float(ItemDB.info(str(player.inv.worn.get(slot, {}).get("id", ""))).get("weight", 0.0))
		_side.add_child(UI.wrapped("All tops: stop %d%% of bites, warmth %d%%, %s." % [roundi(player._protection("torso") * 100.0),
			roundi(player.layer_warmth() * 100.0), UI.weight_text(weight)], 24, UI.DIM))
		if player.layer_warmth() > player.WARM_ENOUGH:
			_side.add_child(UI.wrapped("In the heat this much makes you thirstier.", 24, UI.DIM))
	_side.add_child(UI.label("In your bag", 30, UI.TEXT, true))
	var fitting := _fitting()
	if fitting.is_empty():
		_side.add_child(UI.wrapped("Nothing here fits this slot.", 26, UI.DIM))
	for s in fitting:
		var id := str(s["id"])
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.62), 0, 8))
		var row := UI.hbox(10)
		card.add_child(row)
		var pic := UI.icon_rect(UI.item_icon(id, 64), UI.item_tint(id))
		pic.custom_minimum_size = Vector2(72, 72)
		row.add_child(pic)
		var words := UI.vbox(0)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.add_child(UI.wrapped(ItemDB.item_name(id), 26, UI.TEXT))
		words.add_child(UI.wrapped(_facts(s), 22, UI.TEXT))
		row.add_child(words)
		var b := UI.button("Hold" if picked == "weapon" else "Wear", 128, 88, "Primary", "", 28)
		b.name = "Wear_" + id
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_wear.bind(s))
		row.add_child(b)
		_side.add_child(card)
