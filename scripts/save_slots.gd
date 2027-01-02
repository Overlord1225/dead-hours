extends RefCounted
## The save slots of the menu: 3 per map for solo games and 3 for hosted ones. Each slot is a folder that holds one
## world file, which SaveSystem writes while that world runs. A dedicated server keeps its own save_dir.

const COUNT := 3
const Rules := preload("res://scripts/server_rules.gd")
const FOLDERS := {"solo": "slots", "host": "slots_host"}


static func dir(root: String, map: String, slot: int, kind := "solo") -> String:
	return root.path_join("%s/%s/%d" % [FOLDERS[kind], map, slot + 1])


## The world in a slot, {} when the slot is empty.
static func read(root: String, map: String, slot: int, kind := "solo") -> Dictionary:
	var at := dir(root, map, slot, kind)
	var files := _files(at)
	return {} if files.is_empty() else _parse(files[0])


## The oldest version whose saves still load. Builds before 1.0 give no promise; from 1.0 on every save keeps
## loading, so this never goes above 1.0.0.
const SAVES_FROM := "0.26.0"


## The oldest save format that still loads: before it, ids were list positions (save_system.gd SAVE_VERSION).
const FORMAT_FROM := 7


## A save from before SAVES_FROM or FORMAT_FROM, or one that does not say, cannot be continued.
static func old(data: Dictionary) -> bool:
	return older_than(str(data.get("game", "")), SAVES_FROM) or int(data.get("version", 0)) < FORMAT_FROM


static func older_than(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in 3:
		var n := int(x[i]) if i < x.size() else 0
		var m := int(y[i]) if i < y.size() else 0
		if n != m:
			return n < m
	return false


## When the slot was last written, 0 when empty.
static func time(root: String, map: String, slot: int, kind := "solo") -> int:
	var files := _files(dir(root, map, slot, kind))
	return 0 if files.is_empty() else FileAccess.get_modified_time(files[0])


static func clear(root: String, map: String, slot: int, kind := "solo") -> void:
	for p in _files(dir(root, map, slot, kind)):
		DirAccess.remove_absolute(p)
		if FileAccess.file_exists(p + ".bak"):
			DirAccess.remove_absolute(p + ".bak")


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
		var kind := "solo" if p.get_base_dir() == root.path_join("saves_solo") else "host"
		for slot in COUNT:
			if read(root, map, slot, kind).is_empty():
				DirAccess.make_dir_recursive_absolute(dir(root, map, slot, kind))
				DirAccess.rename_absolute(p, dir(root, map, slot, kind).path_join(p.get_file()))
				break
	FileAccess.open(marker, FileAccess.WRITE)


## Once: 0.26.0 kept solo and hosted worlds in the same slots. A world that shows it was hosted moves to the same
## slot of Host; the rest stay in Solo.
static func split(root: String, maps: Array) -> void:
	var marker := root.path_join("slots_host/split")
	if FileAccess.file_exists(marker):
		return
	DirAccess.make_dir_recursive_absolute(root.path_join("slots_host"))
	for map: String in maps:
		for slot in COUNT:
			if not _hosted(read(root, map, slot)) or not read(root, map, slot, "host").is_empty():
				continue
			DirAccess.make_dir_recursive_absolute(dir(root, map, slot, "host"))
			for p: String in _files(dir(root, map, slot)):
				DirAccess.rename_absolute(p, dir(root, map, slot, "host").path_join(p.get_file()))
	FileAccess.open(marker, FileAccess.WRITE)


## Only a hosted world can have a password, a second player, or a rule other than the difficulty changed. One with
## none of these looks like a solo world and counts as one.
static func _hosted(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	if str(data.get("password", "")) != "":
		return true
	for key in ["players", "starts"]:
		if data.get(key) is Dictionary and (data[key] as Dictionary).size() > 1:
			return true
	var rules: Dictionary = Rules.sanitize(data.get("rules", {}))
	# In 0.26.0 respawn was on unless a host turned it off.
	var was: Dictionary = Rules.DEFAULTS.merged({"respawn": true}, true)
	return rules.keys().any(func(k): return k != "difficulty" and rules[k] != was[k] \
		and not (k == "respawn" and rules["difficulty"] == "hardcore"))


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
