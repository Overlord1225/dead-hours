extends SceneTree
## Draws every item's picture (scripts/item_icons.gd) into assets/ui/items, and a sheet of them all to look at in
## build/screenshots/icons.png. Run after an item or its model changes, then --import:
## godot --headless --path . --script res://tools/bake_icons.gd

const COLUMNS := 12


func _process(_delta: float) -> bool:
	var db: Node = root.get_node("/root/ItemDB")
	var icons: GDScript = load("res://scripts/item_icons.gd")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(icons.DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/screenshots"))
	var ids: Array = db.ITEMS.keys() + ["key"]
	var side: int = icons.SIDE
	var sheet := Image.create(COLUMNS * side, int(ceil(float(ids.size()) / COLUMNS)) * side, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#262320"))
	for i in ids.size():
		var img: Image = icons.draw(ids[i])
		img.save_png(ProjectSettings.globalize_path(icons.path(ids[i])))
		sheet.blend_rect(img, Rect2i(0, 0, side, side), Vector2i(i % COLUMNS, i / COLUMNS) * side)
	sheet.save_png(ProjectSettings.globalize_path("res://build/screenshots/icons.png"))
	print("drew %d pictures" % ids.size())
	quit()
	return true
