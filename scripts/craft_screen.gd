extends VBoxContainer
## The Craft tab: categories on top, a list with what can be made first, and the picked one on the right with what it
## needs (have / need), how many to make and the Craft button. Cooking and repairs are rows of the same list.

const UI := preload("res://scripts/ui.gd")
const DragScroll := preload("res://scripts/drag_scroll.gd")
const SkillsData := preload("res://scripts/skills.gd")

const CATEGORIES := ["All", "Weapons", "Medical", "Building", "Storage", "Camp", "Repair", "Cooking"]
const CATEGORY_OF := {"bolt": "Weapons", "crossbow": "Weapons", "improvised_rifle": "Weapons", "improvised_mg": "Weapons", "suppressor": "Weapons", "gun_sling": "Weapons", "sibat": "Weapons", "sumpit": "Weapons", "dart": "Weapons", "bandage": "Medical", "splint": "Medical", "first_aid_kit": "Medical", "campfire_kit": "Camp",
	"rain_barrel_kit": "Camp", "barricade_kit": "Building", "wall_kit": "Building", "workbench_kit": "Building",
	"crate_kit": "Storage", "locker_kit": "Storage", "repair_kit": "Repair"}
const GOOD := UI.GOOD
const MARKS := {true: "M4 13l5 5L20 6", false: "M5 5l14 14M19 5L5 19"}
const ROW_H := 96.0
const TWO_COLUMNS := 620.0  # the list is narrower than this: one column

var hud
var player
var cook_source := ""  # "campfire" or "stove" while cooking at one

var _category := "All"
var _pick := {}  # {"kind": "recipe"/"cook"/"repair", "data": the recipe or the stack}
var _amount := 1
var _tabs: UI.Segmented
var _scroll: DragScroll
var _list: VBoxContainer
var _detail: VBoxContainer
var _columns := 0


func setup(h) -> void:
	hud = h
	player = h.player
	add_theme_constant_override("separation", 10)
	_tabs = UI.Segmented.new()
	_tabs.setup(CATEGORIES, 0, 88.0)
	for b in _tabs.get_children():
		b.focus_mode = Control.FOCUS_NONE
	_tabs.picked.connect(func(i):
		_category = CATEGORIES[i]
		_pick = {}
		_scroll.scroll_vertical = 0
		refresh())
	add_child(_tabs)
	var below := UI.hbox(16)
	below.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(below)
	_scroll = DragScroll.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_stretch_ratio = 1.05
	below.add_child(_scroll)
	_list = UI.vbox(10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.45), 0, 16))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	below.add_child(card)
	_detail = UI.vbox(8)
	card.add_child(_detail)
	_scroll.resized.connect(func():
		if is_visible_in_tree() and _column_count() != _columns:
			refresh())


## Shows every category again, or `source`'s cooking.
func open(source: String) -> void:
	cook_source = source
	_category = "Cooking" if source != "" else "All"
	_tabs.selected = CATEGORIES.find(_category)
	_pick = {}
	_amount = 1
	_scroll.scroll_vertical = 0


## Picks the recipe that makes `id`.
func show_recipe(id: String) -> void:
	open("")
	for r in _recipes():
		if r["out"] == id:
			_pick = {"kind": "recipe", "data": r}


func _column_count() -> int:
	return 2 if _scroll.size.x >= TWO_COLUMNS else 1


# ---------------------------------------------------------------- what can be made

## Everything the list can hold, in the picked category.
func _entries() -> Array:
	var out: Array = []
	for r in ItemDB.COOK:
		if _category in ["All", "Cooking"] and (cook_source != "" or _category == "Cooking" or player.inv.count_of(r["in"]) > 0):
			out.append({"kind": "cook", "data": r})
	for s in player.inv.stacks:
		if _category in ["All", "Repair"] and ItemDB.info(str(s["id"])).has("durability") and ItemDB.can_repair(str(s["id"]), int(s["dur"])):
			out.append({"kind": "repair", "data": s})
	for r in _recipes():
		if _category == "All" or CATEGORY_OF.get(r["out"], "") == _category:
			out.append({"kind": "recipe", "data": r})
	return out


## One recipe for each thing made: of several ways, the one that scores best. A tie above nothing goes to the later.
static func one_per_out(recipes: Array, score: Callable) -> Array:
	var best := {}  # out -> [score, recipe], in the order first met
	for r in recipes:
		var s: float = score.call(r)
		if not best.has(r["out"]) or s > best[r["out"]][0] or (s == best[r["out"]][0] and s > 0.0):
			best[r["out"]] = [s, r]
	return best.values().map(func(b): return b[1])


func _recipes() -> Array:
	return one_per_out(ItemDB.RECIPES, _nearness)


## 2 for a recipe that can be made now, else the share of its things and tool in the bag.
func _nearness(r: Dictionary) -> float:
	if player.can_craft(r):
		return 2.0
	var need: Dictionary = player.recipe_ins(r)
	if str(r["tool"]) != "":
		need[r["tool"]] = 1
	var got := 0.0
	for id in need:
		got += minf(1.0, float(player.inv.count_of(id)) / int(need[id]))
	return got / need.size()


func _out(e: Dictionary) -> String:
	return str(e["data"]["id" if e["kind"] == "repair" else "out"])


func _ins(e: Dictionary) -> Dictionary:
	match e["kind"]:
		"recipe": return player.recipe_ins(e["data"])
		"cook": return {e["data"]["in"]: 1}
	return {"repair_kit": 1}


## How many times it can be made now.
func _times(e: Dictionary) -> int:
	if e["kind"] == "cook" and cook_source == "":
		return 0
	if e["kind"] == "recipe" and not player.can_craft(e["data"]):
		return 0
	if e["kind"] == "cook" and e["data"].get("boil", false):
		return player.cook_count(e["data"])
	var n := 999
	var ins := _ins(e)
	for id in ins:
		n = mini(n, player.inv.count_of(id) / int(ins[id]))
	return mini(n, 1) if e["kind"] == "repair" else n


## The first thing in the way, in a few words.
## "plank" -> "planks" for more than one. Stuff that is not counted in ones keeps its name.
static func plural(name: String, n: int) -> String:
	if n == 1 or name.ends_with("s") or ["cloth", "duct tape", "rope", "wire", "ammo", "water", "metal", "meat", "bread"].any(
			func(m): return name.ends_with(m)):
		return name
	return name + ("es" if name.ends_with("ch") else "s")


func _lacks(e: Dictionary) -> String:
	if e["kind"] == "cook" and cook_source == "":
		return "Needs a fire or stove"
	var r: Dictionary = e["data"]
	if e["kind"] == "recipe" and not player.has_station(str(r.get("station", ""))):
		return "Needs a %s" % r["station"]
	if e["kind"] == "cook" and r.get("boil", false) and player.cook_count(r) <= 0:
		return "Fill a kettle at a tap"
	var ins := _ins(e)
	for id in ins:
		var short: int = int(ins[id]) - player.inv.count_of(id)
		if short > 0:
			return "Need %d %s" % [short, plural(ItemDB.item_name(id).to_lower(), short)]
	if e["kind"] == "recipe":
		for sk in r.get("skill", {}):
			if player.skills.lvl(sk) < int(r["skill"][sk]):
				return "Needs more %s" % str(SkillsData.LABELS[sk]).to_lower()
		if str(r["tool"]) != "":
			return "Needs a %s" % ItemDB.item_name(r["tool"]).to_lower()
	return ""


func _chosen(e: Dictionary) -> bool:
	if _pick.is_empty() or _pick["kind"] != e["kind"]:
		return false
	return _pick["data"]["out"] == e["data"]["out"] if e["kind"] == "recipe" else is_same(_pick["data"], e["data"])


func _choose(e: Dictionary) -> void:
	_pick = e
	_amount = 1
	refresh()


# ---------------------------------------------------------------- drawing

func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


static func _mark(yes: bool, px: int, color: Color) -> TextureRect:
	var img := Image.new()
	img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="%s" fill="none" stroke="#ffffff" stroke-width="3.4"/></svg>' % MARKS[yes], px / 24.0)
	var r := UI.icon_rect(ImageTexture.create_from_image(img), color)
	r.custom_minimum_size = Vector2(px, px)
	return r


func _row(e: Dictionary) -> Button:
	var times := _times(e)
	var chosen := _chosen(e)
	var b := Button.new()
	b.name = "%s_%s" % [e["kind"], _out(e)]
	b.custom_minimum_size = Vector2(0, ROW_H)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.clip_contents = true
	var style: StyleBox = UI.box(UI.YELLOW if chosen else Color(UI.INK, 0.66))
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, style)
	b.pressed.connect(_choose.bind(e))
	var ink: Color = UI.INK if chosen else UI.TEXT
	var pic := UI.icon_rect(UI.item_icon(_out(e), 56), UI.item_tint(_out(e), ink))
	pic.position = Vector2(6, 18)
	pic.size = Vector2(60, 60)
	b.add_child(pic)
	var called := ItemDB.item_name(_out(e))
	if e["kind"] == "repair":
		called = "Repair " + called.to_lower()
	elif e["data"].get("boil", false):
		called = "Boil kettle"
	var name_label := UI.label(called, 26, ink)
	name_label.position = Vector2(72, 12)
	b.add_child(name_label)
	var mark := _mark(times > 0, 22, UI.INK if chosen else (GOOD if times > 0 else UI.HOT))
	mark.position = Vector2(72, 60)
	b.add_child(mark)
	var words := ("Can cook %d" if e["kind"] == "cook" else "Can make %d") % times
	if e["kind"] == "repair":
		var s: Dictionary = e["data"]
		words = "%d/%d durability" % [ItemDB.dur_now(int(s["dur"])), ItemDB.dur_max(str(s["id"]), int(s["dur"]))]
	var note := UI.label(words if times > 0 else _lacks(e), 24, ink if chosen or times > 0 else UI.HOT)
	note.position = Vector2(102, 56)
	b.add_child(note)
	return b


func refresh() -> void:
	_columns = _column_count()
	var entries := _entries()
	if not _pick.is_empty():
		var now := entries.filter(_chosen)
		_pick = {} if now.is_empty() else now[0]
	var ready: Array = entries.filter(func(e): return _times(e) > 0)
	var rest: Array = entries.filter(func(e): return _times(e) == 0)
	if _pick.is_empty() and not entries.is_empty():
		_pick = ready[0] if not ready.is_empty() else rest[0]
		_amount = 1
	_clear(_list)
	for group in [["Can make now (%d)" % ready.size(), ready], ["Missing something (%d)" % rest.size(), rest]]:
		if group[1].is_empty():
			continue
		_list.add_child(UI.label(group[0], 30, UI.TEXT, true))
		var grid := GridContainer.new()
		grid.columns = _columns
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		_list.add_child(grid)
		for e in group[1]:
			grid.add_child(_row(e))
	if entries.is_empty():
		_list.add_child(UI.wrapped("Nothing to repair." if _category == "Repair" else "Nothing here.", 28, UI.DIM))
	_draw_detail()


func _draw_detail() -> void:
	_clear(_detail)
	if _pick.is_empty():
		_detail.add_child(UI.wrapped("A damaged weapon or piece of clothing shows here." if _category == "Repair" else Settings.words("Tap something to make.", "Click something to make."), 28, UI.DIM))
		return
	var kind: String = _pick["kind"]
	var id := _out(_pick)
	var most := _times(_pick)
	_amount = clampi(_amount, 1, maxi(1, most))

	var head := UI.hbox(16)
	head.add_child(UI.slot(id, 1, -1.0, false, 88))
	var words := UI.vbox(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(UI.wrapped(ItemDB.item_name(id), 36, UI.TEXT))
	var made := ""
	match kind:
		"recipe": made = "Makes %d. You have %d." % [int(_pick["data"]["count"]) * _amount, player.inv.count_of(id)]
		"cook": made = "Boils the water in the kettle." if _pick["data"].get("boil", false) \
			else "Cooks %d. You have %d." % [_amount, player.inv.count_of(id)]
		"repair":
			var s: Dictionary = _pick["data"]
			made = "%d/%d durability." % [ItemDB.dur_now(int(s["dur"])), ItemDB.dur_max(id, int(s["dur"]))]
	words.add_child(UI.wrapped(made, 26, UI.TEXT))
	head.add_child(words)
	_detail.add_child(head)

	var scroll := DragScroll.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(scroll)
	var rows := UI.vbox(6)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var title := UI.hbox(8)
	var what := UI.label("Ingredients", 30, UI.TEXT, true)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(what)
	title.add_child(UI.label("have / need", 26))
	rows.add_child(title)
	var ins := _ins(_pick)
	for part in ins:
		var need: int = int(ins[part]) * _amount
		var have: int = player.inv.count_of(part)
		var enough := have >= need
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.box(UI.INK, 0, 2))
		var row := UI.hbox(10)
		card.add_child(row)
		var pic := UI.icon_rect(UI.item_icon(part, 40), UI.item_tint(part))
		pic.custom_minimum_size = Vector2(44, 44)
		row.add_child(pic)
		var l := UI.label(ItemDB.item_name(part), 28)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		row.add_child(l)
		row.add_child(UI.label("%d / %d" % [have, need], 34, GOOD if enough else UI.HOT, true))
		row.add_child(_mark(enough, 32, GOOD if enough else UI.HOT))
		rows.add_child(card)
	for note in _notes():
		var row := UI.hbox(10)
		row.add_child(_mark(note[0], 28, GOOD if note[0] else UI.HOT))
		row.add_child(UI.wrapped(note[1], 26, UI.TEXT))
		rows.add_child(row)

	if kind != "repair":
		var amount := UI.hbox(10)
		var label := UI.label("Amount", 30, UI.TEXT, true)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		amount.add_child(label)
		var minus := _small("-", 96, _amount > 1, func(): _set_amount(_amount - 1), 48)
		minus.name = "Minus"
		amount.add_child(minus)
		var n := UI.label(str(_amount), 48, UI.TEXT, true)
		n.custom_minimum_size = Vector2(80, 0)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		amount.add_child(n)
		var plus := _small("+", 96, _amount < most, func(): _set_amount(_amount + 1), 48)
		plus.name = "Plus"
		amount.add_child(plus)
		var all := _small("Max %d" % most, 150, most > 1, func(): _set_amount(most), 30)
		all.name = "Max"
		amount.add_child(all)
		_detail.add_child(amount)

	var verb: String = {"recipe": "Craft", "cook": "Cook", "repair": "Repair"}[kind]
	var text := verb if kind == "repair" else "%s %d" % [verb, _amount]
	if most == 0:
		text = "Cannot %s yet" % verb.to_lower()
	var make := UI.button(text, 0, 92, "Primary", "craft", 36)
	make.name = "Make"
	make.focus_mode = Control.FOCUS_NONE
	make.disabled = most == 0
	make.pressed.connect(_make)
	_detail.add_child(make)


func _small(text: String, w: float, on: bool, call: Callable, size: int) -> Button:
	var b := UI.button(text, w, 88, "Glass", "", size)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not on
	b.pressed.connect(call)
	return b


func _set_amount(n: int) -> void:
	_amount = n
	_draw_detail()


## [met, words] for what is needed and not used up.
func _notes() -> Array:
	var notes: Array = []
	if _pick["kind"] == "cook":
		notes.append([cook_source != "", "At the %s" % cook_source if cook_source != "" else "At a campfire or a powered stove"])
	if _pick["kind"] != "recipe":
		return notes
	var r: Dictionary = _pick["data"]
	if str(r["tool"]) != "":
		notes.append([player.inv.count_of(r["tool"]) > 0, "%s in your bag" % ItemDB.item_name(r["tool"])])
	for sk in r.get("skill", {}):
		notes.append([player.skills.lvl(sk) >= int(r["skill"][sk]),
			"%s level %d (you have %d)" % [SkillsData.LABELS[sk], r["skill"][sk], player.skills.lvl(sk)]])
	if str(r.get("station", "")) != "":
		var near: bool = player.has_station(r["station"])
		notes.append([near, "At a %s (%s)" % [r["station"], "one is near" if near else "none near"]])
	return notes


func _make() -> void:
	var e := _pick
	var times := mini(_amount, _times(e))
	_amount = 1
	if e["kind"] == "repair":
		player.start_repair(e["data"])
	else:
		for i in times:
			if e["kind"] == "recipe":
				player.start_craft(e["data"])
			else:
				player.cook(e["data"])
		if times > 1:
			hud.toast("%s %d x %s" % ["Crafting" if e["kind"] == "recipe" else "Cooking", times * int(e["data"].get("count", 1)), ItemDB.item_name(e["data"]["out"])])
	refresh()
