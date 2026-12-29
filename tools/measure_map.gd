extends SceneTree
## Prints what a map costs: load time, memory held and at its peak, chunks, buildings, files on disk.
## Usage: godot --headless --path . --script res://tools/measure_map.gd -- [map]
## Memory is Godot's static memory, which only the editor and debug builds count.

const MapData := preload("res://scripts/map_data.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var name: String = args[0] if args.size() > 0 else "town"
	var before := OS.get_static_memory_usage()
	var started := Time.get_ticks_usec()
	var map = MapData.load_map(name)
	var load_ms := (Time.get_ticks_usec() - started) / 1000.0
	var held := OS.get_static_memory_usage() - before
	var peak := OS.get_static_memory_peak_usage() - before
	if not map.ok():
		for e in map.errors.slice(0, 20):
			print("ERROR  ", e)
		quit(1)
		return
	var large: int = map.large_buildings().size()
	var ordinary := 0
	var chunks: Array = map.data_chunks()
	for c in chunks:
		ordinary += map.plan(c)["buildings"].filter(func(b): return not b.has("large")).size()
		map.drop_plan(c)
	print("map %s: load_map %.0f ms, held %.0f MB, peak %.0f MB" % [name, load_ms, held / 1048576.0, peak / 1048576.0])
	print("chunks %d in the map, %d with data; buildings %d (%d large); %.1f MB on disk" % [map.chunk_count(),
		chunks.size(), ordinary + large, large, _size("%s/%s" % [MapData.DEFAULT_BASE, name]) / 1048576.0])
	quit(0)


func _size(dir: String) -> int:
	var total := 0
	for file in DirAccess.get_files_at(dir):
		total += FileAccess.open("%s/%s" % [dir, file], FileAccess.READ).get_length()
	for sub in DirAccess.get_directories_at(dir):
		total += _size("%s/%s" % [dir, sub])
	return total
