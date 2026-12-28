extends SceneTree
## Renders top-down PNG previews of a map: full.png (1 px per meter) and crop_<x>_<z>.png (2 px per meter,
## equal tiles of at most 500 m). Usage: godot --headless --path . --script res://tools/render_map.gd -- <map> [out dir] [base folder]
## Default out dir: build/maps/<map> in the project folder.

const MapData := preload("res://scripts/map_data.gd")
const MapRenderer := preload("res://scripts/map_renderer.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var name: String = args[0] if args.size() > 0 else "town"
	var out: String = args[1] if args.size() > 1 else ProjectSettings.globalize_path("res://build/maps/" + name)
	var base: String = args[2] if args.size() > 2 else MapData.DEFAULT_BASE
	var map = MapData.load_map(name, base)
	if not map.ok():
		for e in map.errors:
			print("ERROR  ", e)
		quit(1)
		return
	var started := Time.get_ticks_msec()
	var files := MapRenderer.render_all(map, out)
	for f in files:
		print("wrote ", f)
	print("map '%s': %d image(s) in %d ms" % [name, files.size(), Time.get_ticks_msec() - started])
	quit(0 if not files.is_empty() else 1)
