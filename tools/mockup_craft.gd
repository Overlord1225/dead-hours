extends SceneTree
## Design mock-up of the new Craft screen (batch 3). Not used by the game: it draws the screen from the real recipes
## and a made-up bag, and saves build/screenshots/mockup_craft_list.png (one that can be made, amount 2) and
## mockup_craft_missing.png (one that lacks things).
## Usage: godot --path . --script res://tools/mockup_craft.gd    (needs a window)

const SIZE := Vector2i(1600, 720)
const CATEGORIES := ["All", "Medical", "Building", "Storage", "Camp", "Repair", "Cooking"]
const BAG := {"cloth": 11, "plank": 8, "nails": 14, "bandage": 2, "water_bottle": 1, "hammer": 1}
const VIEWS := ["list", "missing"]
const GOOD := Color("#8fd47f")
const MARKS := {"yes": "M4 13l5 5L20 6", "no": "M5 5l14 14M19 5L5 19"}

var UI: GDScript
var DB: Node
var canvas: SubViewport
var page: Control
var view := 0
var wait := 0
var booted := false


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		UI = load("res://scripts/ui.gd")
		DB = root.get_node("ItemDB")
		DisplayServer.window_set_size(SIZE)
		canvas = SubViewport.new()
		canvas.size = SIZE
		canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(canvas)
		_build()
		return false
	wait += 1
	if wait < 20:
		return false
	var path := ProjectSettings.globalize_path("res://build/screenshots/mockup_craft_%s.png" % VIEWS[view])
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := canvas.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])
	view += 1
	wait = 0
	if view >= VIEWS.size():
		return true
	_build()
	return false


func _put(c: Control, x: float, y: float, w: float, h: float, into: Control = null) -> Control:
	(into if into else page).add_child(c)
	c.position = Vector2(x, y)
	c.size = Vector2(w, h)
	return c


func _text(t: String, x: float, y: float, size: int, color: Color, bold := false, into: Control = null) -> Label:
	var l: Label = UI.label(t, size, color, bold)
	(into if into else page).add_child(l)
	l.position = Vector2(x, y)
	return l


func _rect(x: float, y: float, w: float, h: float, color: Color, into: Control = null) -> void:
	var r := ColorRect.new()
	r.color = color
	_put(r, x, y, w, h, into)


func _mark(yes: bool, x: float, y: float, px: int, color: Color, into: Control = null) -> void:
	var img := Image.new()
	img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="%s" fill="none" stroke="#ffffff" stroke-width="3.4"/></svg>' % MARKS["yes" if yes else "no"], px / 24.0)
	_put(UI.icon_rect(ImageTexture.create_from_image(img), color), x, y, px, px, into)


## How many times `recipe` can be made from the made-up bag.
func _times(recipe: Dictionary) -> int:
	if recipe.has("skill") or recipe.has("station"):  # the made-up crafter has neither
		return 0
	if recipe["tool"] != "" and not BAG.has(recipe["tool"]):
		return 0
	var n := 99
	for id in recipe["ins"]:
		n = mini(n, int(BAG.get(id, 0)) / int(recipe["ins"][id]))
	return n


## The first thing in the way, in a few words.
func _lacks(r: Dictionary) -> String:
	if r.has("station"):
		return "Needs a workbench"
	for id in r["ins"]:
		var short := int(r["ins"][id]) - int(BAG.get(id, 0))
		if short > 0:
			return "Need %d more %s" % [short, str(DB.item_name(id)).to_lower()]
	if r.has("skill"):
		return "Needs more skill"
	return "Needs a " + str(DB.item_name(r["tool"])).to_lower()


func _build() -> void:
	if page:
		page.queue_free()
	page = Control.new()
	page.theme = UI.theme()
	page.size = Vector2(SIZE)
	canvas.add_child(page)
	page.add_child(UI.steel())
	_rect(0, 0, 136, 720, Color(UI.INK, 0.62))
	var tabs := [["Bag", "bag"], ["Status", "hp"], ["Skills", "skill"], ["Craft", "craft"]]
	for i in tabs.size():
		var b: Button = UI.button(tabs[i][0], 120, 112, "Flat", tabs[i][1], 25)
		b.toggle_mode = true
		b.button_pressed = i == 3
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		_put(b, 8, 8 + i * 120, 120, 112)
	_put(UI.button("", 96, 96, "", "x"), 20, 612, 96, 96)
	var seg = UI.Segmented.new()
	_put(seg, 152, 12, 1424, 88)
	seg.setup(CATEGORIES, 0, 88.0)

	var picked: Dictionary = {}
	for r in DB.RECIPES:
		if r["out"] == ("barricade_kit" if view == 0 else "first_aid_kit"):
			picked = r
	_list(picked)
	_recipe(picked)


## Two columns of 96 px rows in a list that scrolls: what can be made first.
func _list(picked: Dictionary) -> void:
	var clip := Control.new()
	clip.clip_contents = true
	_put(clip, 152, 110, 722, 600)
	var ready: Array = DB.RECIPES.filter(func(r): return _times(r) > 0)
	var rest: Array = DB.RECIPES.filter(func(r): return _times(r) == 0)
	var at := 0.0
	for group in [["Can make now (%d)" % ready.size(), ready], ["Missing something (%d)" % rest.size(), rest]]:
		_text(group[0], 4, at, 30, UI.TEXT, true, clip)
		at += 42
		for i in group[1].size():
			var r: Dictionary = group[1][i]
			var x: float = (i % 2) * 346.0
			var y: float = at + int(i / 2) * 104.0
			var chosen: bool = r == picked
			var can := _times(r) > 0
			_rect(x, y, 336, 96, UI.YELLOW if chosen else Color(UI.INK, 0.66), clip)
			var ink: Color = UI.INK if chosen else UI.TEXT
			_put(UI.icon_rect(UI.item_icon(r["out"], 56), ink), x + 6, y + 18, 60, 60, clip)
			_text(DB.item_name(r["out"]), x + 72, y + 14, 26, ink, false, clip)
			_mark(can, x + 72, y + 60, 22, UI.INK if chosen else (GOOD if can else UI.HOT), clip)
			_text("Can make %d" % _times(r) if can else _lacks(r), x + 100, y + 57, 24, ink if chosen or can else UI.HOT, false, clip)
		at += int((group[1].size() + 1) / 2) * 104.0 + 4
	_rect(696, 0, 26, 600, Color(UI.INK, 0.5), clip)  # the wide scroll bar
	_rect(696, 0, 26, 600.0 * minf(1.0, 600.0 / at), Color(UI.BONE, 0.6), clip)


func _recipe(r: Dictionary) -> void:
	var most := _times(r)
	var amount := 2 if view == 0 else 1
	_rect(890, 110, 686, 600, Color(UI.INK, 0.45))
	_put(UI.slot(r["out"], 1, -1.0, false, 96), 910, 126, 96, 96)
	_text(DB.item_name(r["out"]), 1026, 126, 40, UI.TEXT, true)
	_text("Makes %d. You have %d." % [int(r["count"]) * amount, int(BAG.get(r["out"], 0))], 1026, 188, 26, UI.TEXT)
	_text("Ingredients", 914, 236, 30, UI.TEXT, true)
	var head := _text("have / need", 1330, 242, 26, UI.TEXT)
	head.size = Vector2(160, 26)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var y := 276.0
	for id in r["ins"]:
		var need := int(r["ins"][id]) * amount
		var have := int(BAG.get(id, 0))
		var enough := have >= need
		_rect(910, y, 646, 52, UI.INK)
		_put(UI.icon_rect(UI.item_icon(id, 46), UI.BONE), 920, y + 2, 48, 48)
		_text(DB.item_name(id), 982, y + 10, 28, UI.TEXT)
		var count := _text("%d / %d" % [have, need], 1290, y + 2, 34, GOOD if enough else UI.HOT, true)
		count.size = Vector2(200, 40)
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_mark(enough, 1508, y + 10, 32, GOOD if enough else UI.HOT)
		y += 58
	var notes: Array = []  # [met, words]
	if r["tool"] != "":
		notes.append([BAG.has(r["tool"]), "%s in your bag" % DB.item_name(r["tool"])])
	for sk in r.get("skill", {}):
		notes.append([false, "%s level %d (you have 0)" % [str(sk).capitalize(), r["skill"][sk]]])
	if r.has("station"):
		notes.append([false, "At a workbench (none near)"])
	for n in notes:
		_mark(n[0], 918, y + 4, 28, GOOD if n[0] else UI.HOT)
		_text(n[1], 958, y + 4, 26, UI.TEXT)
		y += 34
	_text("Amount", 914, 538, 30, UI.TEXT, true)
	var minus: Button = UI.button("-", 96, 88, "Glass", "", 48)
	minus.disabled = amount <= 1
	_put(minus, 1064, 512, 96, 88)
	var n_label := _text(str(amount), 1170, 528, 48, UI.TEXT, true)
	n_label.size = Vector2(100, 48)
	n_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plus: Button = UI.button("+", 96, 88, "Glass", "", 48)
	plus.disabled = amount >= most
	_put(plus, 1280, 512, 96, 88)
	var all: Button = UI.button("Max %d" % most, 160, 88, "Glass", "", 30)
	all.disabled = most == 0
	_put(all, 1396, 512, 160, 88)
	var make: Button = UI.button("Craft %d" % amount if most > 0 else "Cannot craft yet", 646, 92, "Primary", "craft", 36)
	make.disabled = most == 0
	_put(make, 910, 610, 646, 92)
