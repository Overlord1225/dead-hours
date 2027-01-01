extends Node
## Autoload "SaveSystem": JSON world saves in user://saves. Only the host saves.

var dir := "user://saves"  # a dedicated server points this at its own save folder
var lists := ""  # where bans and the whitelist are kept, when not with the world (the menu's save slots)
var replacing := false  # a new game over an old one: the old world goes only once the new one is written or lost


func lists_dir() -> String:
	return dir if lists.is_empty() else lists


func _path(world_seed: int) -> String:
	return "%s/world_%d.json" % [dir, world_seed]


func save_world(data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var path := _path(int(data["seed"]))
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()  # written whole beside the old save, then swapped in: a kill cannot leave half a world
	if DirAccess.rename_absolute(path + ".tmp", path) != OK:
		return false
	_drop_replaced(path.get_file())
	return true


func delete_world(world_seed: int) -> void:
	var p := _path(world_seed)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)
	_drop_replaced("")


## Removes the worlds that the new game was started over, all but `keep`.
func _drop_replaced(keep: String) -> void:
	if not replacing:
		return
	replacing = false
	if not DirAccess.dir_exists_absolute(dir):  # nothing was ever saved here
		return
	for fn in DirAccess.get_files_at(dir):
		if fn != keep and fn.begins_with("world_") and fn.ends_with(".json"):
			DirAccess.remove_absolute(dir + "/" + fn)


## Every save of this folder, the most recently written first.
func all() -> Array:
	var d := DirAccess.open(dir)
	if d == null:
		return []
	var found: Array = []  # [time, data]
	for fn in d.get_files():
		if fn.begins_with("world_") and fn.ends_with(".json"):
			var p := dir + "/" + fn
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if parsed is Dictionary and parsed.has("seed"):
				found.append([FileAccess.get_modified_time(p), parsed])
	found.sort_custom(func(a, b): return a[0] > b[0])
	return found.map(func(f): return f[1])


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
