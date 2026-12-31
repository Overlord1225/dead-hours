extends SceneTree
## Design mock-up of the new Craft screen. Not used by the game: it draws the screen from the real recipes and a
## made-up bag, and saves build/screenshots/mockup_craft_*.png.
## Usage: godot --path . --script res://tools/mockup_craft.gd    (needs a window)

const SIZE := Vector2i(1600, 720)
const CATEGORIES := ["All", "Medical", "Building", "Storage", "Camp", "Repair", "Cooking"]
const OF := {"bandage": "Medical", "splint": "Medical", "first_aid_kit": "Medical", "campfire_kit": "Camp",
	"rain_barrel_kit": "Camp", "barricade_kit": "Building", "wall_kit": "Building", "workbench_kit": "Building",
	"crate_kit": "Storage", "locker_kit": "Storage", "repair_kit": "Repair"}
const BAG := {"cloth": 11, "plank": 5, "nails": 14, "bandage": 2, "water_bottle": 1, "hammer": 1}
const VIEWS := ["list", "missing"]  # one that can be made, one that lacks something

var UI: GDScript
var items: Node
var screen: Control
var view := 0
var wait := 0
var booted := false


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		UI = load("res://scripts/ui.gd")
		items = root.get_node("ItemDB")
		DisplayServer.window_set_size(SIZE)
		root.content_scale_size = SIZE
		_draw_screen()
		return false
	wait += 1
	if wait < 20:
		return false
	var path := ProjectSettings.globalize_path("res://build/screenshots/mockup_craft_%s.png" % VIEWS[view])
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := root.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])
	view += 1
	wait = 0
	if view >= VIEWS.size():
		return true
	_draw_screen()
	return false


func _at(c: Control, r: Rect2) -> Control:
	screen.add_child(c)
	c.position = r.position
	c.size = r.size
	return c


func _text(text: String, at: Vector2, size: int, color: Color, bold := false) -> void:
	var l: Label = UI.label(text, size, color, bold)
	screen.add_child(l)
	l.position = at


func _panel(r: Rect2, color: Color) -> void:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", UI.box(color))
	_at(p, r)


## How many times `recipe` can be made from the made-up bag.
func _times(recipe: Dictionary) -> int:
	var n := 99
	for id in recipe["ins"]:
		n = mini(n, int(BAG.get(id, 0)) / int(recipe["ins"][id]))
	if recipe["tool"] != "" and not BAG.has(recipe["tool"]):
		n = 0
	if recipe.has("skill") or recipe.has("station"):  # the made-up crafter has neither
		n = 0
	return n


func _draw_screen() -> void:
	if screen != null:
		screen.queue_free()
	screen = Control.new()
	screen.theme = UI.theme()
	root.add_child(screen)
	screen.size = Vector2(SIZE)
	_at(UI.steel(), Rect2(Vector2.ZERO, SIZE))
	_panel(Rect2(0, 0, 136, SIZE.y), Color(UI.INK, 0.62))
	var y := 8
	for t in [["Bag", "bag"], ["Status", "hp"], ["Skills", "skill"], ["Craft", "craft"]]:
		var b: Button = UI.button(t[0], 120, 112, "Primary" if t[0] == "Craft" else "Flat", t[1], 25)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		_at(b, Rect2(8, y, 120, 112))
		y += 120
	_at(UI.button("", 96, 96, "", "x"), Rect2(20, 610, 96, 96))

	var x := 160
	for c in CATEGORIES:
		var chip: Button = UI.button(c, 0, 64, "Primary" if c == "All" else "Glass", "", 26)
		var w: int = 44 + str(c).length() * 14
		_at(chip, Rect2(x, 14, w, 64))
		x += w + 10

	var recipes: Array = items.RECIPES.duplicate()
	recipes.sort_custom(func(a, b): return mini(_times(a), 1) > mini(_times(b), 1))
	var picked: Dictionary = {}
	for r in recipes:
		if r["out"] == ("splint" if view == 0 else "wall_kit"):
			picked = r
	var ready: Array = recipes.filter(func(r): return _times(r) > 0)
	var rest: Array = recipes.filter(func(r): return _times(r) == 0)
	var at_y := 92
	for group in [["Can make now", ready], ["Missing something", rest]]:
		_text(group[0], Vector2(160, at_y), 30, UI.TEXT, true)
		at_y += 44
		var i := 0
		for r in group[1]:
			var row := Rect2(160 + (i % 2) * 358, at_y + (i / 2) * 82, 348, 74)
			if row.end.y > 712:
				break
			var chosen: bool = r == picked
			_panel(row, UI.YELLOW if chosen else Color(UI.INK, 0.6))
			var ink: Color = UI.INK if chosen else (UI.TEXT if _times(r) > 0 else UI.DIM)
			_at(UI.icon_rect(UI.item_icon(r["out"], 56), ink), Rect2(row.position + Vector2(10, 9), Vector2(56, 56)))
			_text(items.item_name(r["out"]), row.position + Vector2(78, 10), 24, ink, true)
			var note: String = "x%d possible" % _times(r) if _times(r) > 0 else _lacks(r)
			_text(note, row.position + Vector2(78, 42), 19, UI.INK if chosen else (UI.TEXT if _times(r) > 0 else UI.HOT))
			i += 1
		at_y += ((i + 1) / 2) * 82 + 8
	_recipe(picked)


func _lacks(r: Dictionary) -> String:
	if r.has("station"):
		return "Needs a workbench"
	if r.has("skill"):
		return "Needs more skill"
	if r["tool"] != "" and not BAG.has(r["tool"]):
		return "Needs a " + r["tool"]
	for id in r["ins"]:
		if int(BAG.get(id, 0)) < int(r["ins"][id]):
			return "Not enough " + str(items.item_name(id)).to_lower()
	return ""


func _recipe(r: Dictionary) -> void:
	var max_times := _times(r)
	var amount := 2 if view == 0 else 1
	_panel(Rect2(892, 92, 692, 614), Color(UI.INK, 0.6))
	_at(UI.slot(r["out"], 1, -1.0, false, 96), Rect2(916, 108, 96, 96))
	_text(items.item_name(r["out"]), Vector2(1036, 108), 44, UI.TEXT, true)
	_text("Gives %d. You have %d." % [int(r["count"]) * amount, int(BAG.get(r["out"], 0))], Vector2(1036, 170), 24, UI.DIM)
	_text("Ingredients", Vector2(916, 216), 30, UI.TEXT, true)
	var y := 262
	for id in r["ins"]:
		var need := int(r["ins"][id]) * amount
		var have := int(BAG.get(id, 0))
		_panel(Rect2(916, y, 644, 76), UI.INK)
		_at(UI.icon_rect(UI.item_icon(id, 56), UI.BONE), Rect2(928, y + 10, 56, 56))
		_text(items.item_name(id), Vector2(1000, y + 20), 28, UI.TEXT)
		_text("%d / %d" % [have, need], Vector2(1430, y + 14), 36, Color("#8fd47f") if have >= need else UI.HOT, true)
		y += 84
	var needs: Array = []
	if r["tool"] != "":
		needs.append("Tool: %s (%s)" % [r["tool"], "you have it" if BAG.has(r["tool"]) else "missing"])
	if r.has("skill"):
		needs.append("Crafting level 1 (you have 0)")
	if r.has("station"):
		needs.append("At a workbench (none near)")
	if not needs.is_empty():
		_text("\n".join(needs), Vector2(916, y), 22, UI.HOT if max_times == 0 else UI.DIM)
	_text("Amount", Vector2(916, 544), 28, UI.TEXT, true)
	_at(UI.button("-", 88, 80, "Glass", "", 44), Rect2(1052, 526, 88, 80))
	_text(str(amount), Vector2(1176, 536), 44, UI.TEXT, true)
	_at(UI.button("+", 88, 80, "Glass", "", 44), Rect2(1236, 526, 88, 80))
	_at(UI.button("Max (%d)" % max_times, 200, 80, "Glass", "", 30), Rect2(1360, 526, 200, 80))
	var make: Button = UI.button("Craft %d" % amount if max_times > 0 else "Cannot craft yet", 644, 76, "Primary", "craft", 36)
	make.disabled = max_times == 0
	_at(make, Rect2(916, 618, 644, 76))
