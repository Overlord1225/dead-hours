extends Node
## Autoload "SaveSystem": JSON world saves in user://saves. Only the host saves.

## The number of the save format, stored in every world as "version". From 1.0 a save keeps loading in every later
## release, solo and multiplayer: give each new field a default in world.gd _load_save, and when a stored field
## changes meaning, raise this and convert older saves there. Never raise SaveSlots.SAVES_FROM above 1.0.0 or
## SaveSlots.FORMAT_FROM above 7. tests/saves_unit.gd loads a stored 1.0 save.
##
## Ids in a save come from map positions (map_data.gd), and what no longer fits a changed map is moved (settle.gd).
## For that to hold, after 1.0:
##   1. Never rename, move, rescale or shrink a map.
##   2. Unchanged things keep their exact x/z. Moving is remove plus add.
##   3. Patch region files; do not regenerate from OSM.
##   4. Never delete or rename item, vehicle or built-object ids.
##   5. Run tools/check_map_ids.py <last release tag>: it fails below 95% of ids kept.
const SAVE_VERSION := 7

var dir := "user://saves"  # a dedicated server points this at its own save folder
var lists := ""  # where bans and the whitelist are kept, when not with the world (the menu's save slots)
var replacing := false  # a new game over an old one: the old world goes only once the new one is written or lost
var _written := {}  # path -> true once this run has saved there


func lists_dir() -> String:
	return dir if lists.is_empty() else lists


func _path(world_seed: int) -> String:
	return "%s/world_%d.json" % [dir, world_seed]


func save_world(data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var path := _path(int(data["seed"]))
	if not _keep_old(path, data):
		return false
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()  # written whole beside the old save, then swapped in: a kill cannot leave half a world
	if DirAccess.rename_absolute(path + ".tmp", path) != OK:
		return false
	_written[path] = true
	_drop_replaced(path.get_file())
	return true


## Before the first save over a world of another map or game version, that one is copied to <path>.bak. False if
## the copy failed: then nothing may be written over it.
func _keep_old(path: String, data: Dictionary) -> bool:
	if _written.has(path) or not FileAccess.file_exists(path):
		return true
	var was: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not was is Dictionary or str(was.get("map_hash", "")) == str(data.get("map_hash", "")) \
			and str(was.get("game", "")) == str(data.get("game", "")):
		return true
	return DirAccess.copy_absolute(path, path + ".bak") == OK


func delete_world(world_seed: int) -> void:
	var p := _path(world_seed)
	for at: String in [p, p + ".bak"]:
		if FileAccess.file_exists(at):
			DirAccess.remove_absolute(at)
	_written.erase(p)
	_drop_replaced("")


## Removes the worlds that the new game was started over, all but `keep`.
func _drop_replaced(keep: String) -> void:
	if not replacing:
		return
	replacing = false
	if not DirAccess.dir_exists_absolute(dir):  # nothing was ever saved here
		return
	for fn in DirAccess.get_files_at(dir):
		if fn != keep and fn != keep + ".bak" and fn.begins_with("world_") \
				and (fn.ends_with(".json") or fn.ends_with(".json.bak")):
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
