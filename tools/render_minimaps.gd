extends SceneTree
## Makes the minimap pictures the game ships with: assets/map/<map>_<hash>.png, and from each the picture of the map
## in the menu and on the loading screen: assets/ui/map-<map>.webp. Run it after a map changes, then
## import (godot --headless --import). Usage: godot --headless --path . --script res://tools/render_minimaps.gd
## A map without a picture still gets a minimap: the game draws one while it runs, which takes a while.

const MapData := preload("res://scripts/map_data.gd")
const MapRenderer := preload("res://scripts/map_renderer.gd")
const CARD_SIDE := 1000  # pixels: it covers a phone screen while the world loads


func _init() -> void:
	var dir := "res://assets/map"
	DirAccess.make_dir_recursive_absolute(dir)
	var failed := 0
	# Names after "--" draw only those maps.
	var names := OS.get_cmdline_user_args()
	for name in (Array(names) if not names.is_empty() else ["town", "city", "suburb", "ulap"]):
		var map = MapData.load_map(name)
		var path := MapRenderer.mini_path(map)
		for file in DirAccess.get_files_at(dir):
			if file.begins_with(name + "_") and not file.begins_with(path.get_file()):
				DirAccess.remove_absolute(dir.path_join(file))
		var started := Time.get_ticks_msec()
		var img := MapRenderer.render_mini(map)
		if not map.ok() or img.save_png(path) != OK:
			failed += 1
			continue
		var side := CARD_SIDE
		img.resize(side, roundi(side * img.get_height() / float(img.get_width())),
			Image.INTERPOLATE_NEAREST if img.get_width() < side else Image.INTERPOLATE_LANCZOS)
		if img.save_webp("res://assets/ui/map-%s.webp" % name, true, 0.85) != OK:
			failed += 1
		print("wrote %s %s in %d ms" % [path, img.get_size(), Time.get_ticks_msec() - started])
	quit(failed)
