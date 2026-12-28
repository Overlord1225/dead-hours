extends Node
## Autoload "SaveSystem": JSON world saves in user://saves. Only the host saves.

var dir := "user://saves"  # a dedicated server points this at its own save folder


func _path(world_seed: int) -> String:
	return "%s/world_%d.json" % [dir, world_seed]


func save_world(data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(_path(int(data["seed"])), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	return true


func delete_world(world_seed: int) -> void:
	var p := _path(world_seed)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)


## Most recently written save, or {} when there is none.
func latest() -> Dictionary:
	var d := DirAccess.open(dir)
	if d == null:
		return {}
	var best_path := ""
	var best_time := -1
	for fn in d.get_files():
		if fn.begins_with("world_") and fn.ends_with(".json"):
			var p := dir + "/" + fn
			var t := FileAccess.get_modified_time(p)
			if t > best_time:
				best_time = t
				best_path = p
	if best_path.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(best_path))
	if parsed is Dictionary:
		return parsed
	return {}
