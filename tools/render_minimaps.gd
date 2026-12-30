extends SceneTree
## Makes the minimap pictures the game ships with: assets/map/<map>_<hash>.png. Run it after a map changes, then
## import (godot --headless --import). Usage: godot --headless --path . --script res://tools/render_minimaps.gd
## A map without a picture still gets a minimap: the game draws one while it runs, which takes a while.

const MapData := preload("res://scripts/map_data.gd")
const MapRenderer := preload("res://scripts/map_renderer.gd")


func _init() -> void:
	var dir := "res://assets/map"
	DirAccess.make_dir_recursive_absolute(dir)
	var failed := 0
	for name in ["town", "city", "suburb"]:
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
		print("wrote %s %s in %d ms" % [path, img.get_size(), Time.get_ticks_msec() - started])
	quit(failed)
