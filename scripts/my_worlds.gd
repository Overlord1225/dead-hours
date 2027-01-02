extends RefCounted
## The worlds this device has a character in, as a joiner saw them last. Kept here so that the list works with
## the host offline. One entry per world: {id, host, port, server, map, name, profession, day, alive, played, code}.

static var path := "user://worlds.json"  # tests point this elsewhere


## The most recently played first.
static func load_all() -> Array:
	if not FileAccess.file_exists(path):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Array:
		return []
	var out: Array = (parsed as Array).filter(func(e): return e is Dictionary and e.has("id") and e.has("host"))
	out.sort_custom(func(a, b): return float(a.get("played", 0)) > float(b.get("played", 0)))
	return out


static func record(entry: Dictionary) -> void:
	var list: Array = load_all().filter(func(e): return e["id"] != entry["id"])
	list.append(entry)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(list))
