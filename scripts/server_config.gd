extends RefCounted
## Dedicated server settings, read from an ini-style file (see SERVER.md).

const MAPS := ["town", "city", "suburb"]  # maps this build can run. More arrive with the handcrafted maps.
const DEFAULT_TEXT := """; Dead Hours dedicated server. Edit, then restart the server.
[server]
name="A Dead Hours server"
description=""
map="town"
; UDP. Players connect here. The info/ping query listens on this port + 1, so open both.
port=8910
max_players=8
; Device ids of admins, comma separated. The server command /players lists the ids of connected players.
admins=""
; Folder for the world save and server.log. Relative paths are relative to where the server starts.
save_dir="server_data"
"""


static func defaults() -> Dictionary:
	return {"name": "A Dead Hours server", "description": "", "map": "town", "port": 8910,
		"max_players": 8, "admins": [], "save_dir": "server_data"}


## Parses config text. Returns {config: Dictionary, errors: Array[String]}. Bad values fall back to
## the default and add an error; nothing here ever throws, so a typo cannot stop the server booting.
static func parse(text: String) -> Dictionary:
	var out := defaults()
	var errors: Array = []
	var cf := ConfigFile.new()
	var err := cf.parse(text)
	if err != OK:
		errors.append("Config file is not valid (parse error %d). Using defaults." % err)
		return {"config": out, "errors": errors}
	out["name"] = _clean(str(cf.get_value("server", "name", out["name"])), 40, out["name"])
	out["description"] = _clean(str(cf.get_value("server", "description", "")), 120, "")
	var map := str(cf.get_value("server", "map", out["map"])).strip_edges().to_lower()
	if MAPS.has(map):
		out["map"] = map
	else:
		errors.append("Unknown map '%s'. Available: %s. Using '%s'." % [map, ", ".join(MAPS), out["map"]])
	out["port"] = _int(cf, "port", out["port"], 1024, 65534, errors)
	out["max_players"] = _int(cf, "max_players", out["max_players"], 1, 32, errors)
	var admins: Array = []
	for a in str(cf.get_value("server", "admins", "")).split(",", false):
		var id := a.strip_edges()
		if not id.is_empty():
			admins.append(id)
	out["admins"] = admins
	var dir := str(cf.get_value("server", "save_dir", out["save_dir"])).strip_edges()
	out["save_dir"] = dir if not dir.is_empty() else out["save_dir"]
	return {"config": out, "errors": errors}


## Loads the file. A missing file is created from the template so a first start just works.
static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(DEFAULT_TEXT)
		var r := parse(DEFAULT_TEXT)
		r["created"] = f != null
		return r
	var r := parse(FileAccess.get_file_as_string(path))
	r["created"] = false
	return r


static func _clean(s: String, max_len: int, fallback: String) -> String:
	var t := s.strip_edges().replace("\n", " ").replace("\r", " ")
	if t.length() > max_len:
		t = t.substr(0, max_len)
	return t if not t.is_empty() or fallback.is_empty() else fallback


static func _int(cf: ConfigFile, key: String, fallback: int, lo: int, hi: int, errors: Array) -> int:
	var v: Variant = cf.get_value("server", key, fallback)
	var n := fallback
	if v is int or (v is String and str(v).is_valid_int()):
		n = int(v)
	else:
		errors.append("%s must be a whole number. Using %d." % [key, fallback])
		return fallback
	if n < lo or n > hi:
		errors.append("%s must be between %d and %d. Using %d." % [key, lo, hi, fallback])
		return fallback
	return n
