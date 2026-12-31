extends RefCounted
## The save slots of the menu: 3 per map, shared by solo and hosted games. Each slot is a folder that holds one
## world file, which SaveSystem writes while that world runs.

const COUNT := 3


static func dir(root: String, map: String, slot: int) -> String:
	return root.path_join("slots/%s/%d" % [map, slot + 1])


## The world in a slot, {} when the slot is empty.
static func read(root: String, map: String, slot: int) -> Dictionary:
	var at := dir(root, map, slot)
	var files := _files(at)
	return {} if files.is_empty() else _parse(files[0])


## While the game is in pre-release, only a save of this very version can be continued.
static func old(data: Dictionary) -> bool:
	return str(data.get("game", "")) != Net.GAME_VERSION


## When the slot was last written, 0 when empty.
static func time(root: String, map: String, slot: int) -> int:
	var files := _files(dir(root, map, slot))
	return 0 if files.is_empty() else FileAccess.get_modified_time(files[0])


static func clear(root: String, map: String, slot: int) -> void:
	for p in _files(dir(root, map, slot)):
		DirAccess.remove_absolute(p)


## Once: saves from before there were slots move into free ones, newest first, so that they show as "Old version".
## Those that do not fit stay where they are.
static func adopt(root: String, maps: Array) -> void:
	var marker := root.path_join("slots/adopted")
	if FileAccess.file_exists(marker):
		return
	DirAccess.make_dir_recursive_absolute(root.path_join("slots"))
	var found := _files(root.path_join("saves"))
	found.append_array(_files(root.path_join("saves_solo")))
	found.sort_custom(func(a, b): return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	for p: String in found:
		var map := str(_parse(p).get("map", "town"))
		if not maps.has(map):
			continue
		for slot in COUNT:
			if read(root, map, slot).is_empty():
				DirAccess.make_dir_recursive_absolute(dir(root, map, slot))
				DirAccess.rename_absolute(p, dir(root, map, slot).path_join(p.get_file()))
				break
	FileAccess.open(marker, FileAccess.WRITE)


## The world files of a folder, the most recently written first. One that cannot be read is left out.
static func _files(at: String) -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(at):
		return out
	for fn in DirAccess.get_files_at(at):
		if fn.begins_with("world_") and fn.ends_with(".json") and not _parse(at.path_join(fn)).is_empty():
			out.append(at.path_join(fn))
	out.sort_custom(func(a, b): return FileAccess.get_modified_time(a) > FileAccess.get_modified_time(b))
	return out


static func _parse(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary and parsed.has("seed") else {}
