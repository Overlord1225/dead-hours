extends RefCounted
## Dedicated server settings, read from an ini-style file (see SERVER.md).

const Rules := preload("res://scripts/server_rules.gd")
const PASSWORD_MAX := 32
const FATAL_TEXT := "The config file is not valid and it sets a password or whitelist. Fix the file: the server will not start open to everyone."
const MAPS := ["suburb", "city", "ulap", "playtest"]  # maps this build can run. More arrive with the handcrafted maps.
## The removed Town map stays in the project for the tests, which set this variable to run servers on it.
const TEST_ENV := "DEAD_HOURS_TEST_MAPS"
const DEFAULT_TEXT := """; Dead Hours dedicated server. Edit, then restart the server.
[server]
name="A Dead Hours server"
description=""
map="suburb"
; UDP. Players connect here. The info/ping query listens on this port + 1, so open both.
port=8910
max_players=8
; Device ids of admins, comma separated. The server command /players lists the ids of connected players.
admins=""
; Folder for the world save and server.log. Relative paths are relative to where the server starts.
save_dir="server_data"
; The settings below can be changed in game by an admin. A change stays until you edit that line here.
; "off" (permadeath): a dead player is gone for good. "on" turns permadeath off: dead players come back.
; Chosen when the world is created: a saved world keeps its setting, whatever this line says.
respawn="off"
; "easy", "normal" or "hardcore": how many zombies there are and how hard they bite. Hardcore is always permadeath.
difficulty="normal"
; "low", "normal" or "high": how far zombies see and hear, and how long they search for a lost player.
sight="normal"
hearing="normal"
memory="normal"
; "on": players keep their things when they die. "off": their things drop where they fall.
keep_inventory="off"
; "on": players can hurt each other.
pvp="off"
; "on": every two to three days a horde of 15 to 30 zombies crosses near the players.
hordes="on"
; "on": emptied containers fill up again, never near a player. This undermines the self-sustainability (farming
; and so on) planned for later. It cannot be changed in game.
refill="off"
; Players must type this to join. Empty means no password.
password=""
; "on": only players on the whitelist can join.
whitelist="off"
"""


static func defaults() -> Dictionary:
	var out := {"name": "A Dead Hours server", "description": "", "map": "suburb", "port": 8910,
		"max_players": 8, "admins": [], "save_dir": "server_data", "password": ""}
	out.merge(Rules.DEFAULTS)
	return out


## Parses config text. Returns {config: Dictionary, errors: Array[String], fatal: String}. Bad values fall back to
## the default and add an error; nothing here ever throws, so a typo cannot stop the server booting. The one
## exception is `fatal`: the file cannot be read and it asks for a closed server, which must not start open.
## No error text ever holds the password. "warnings" are settings that work but that the owner should know about.
static func parse(text: String) -> Dictionary:
	var out := defaults()
	var errors: Array = []
	var warnings: Array = []
	var cf := ConfigFile.new()
	var err := cf.parse(_quote_bare(text))
	if err != OK:
		errors.append("Config file is not valid (parse error %d). Using defaults." % err)
		return {"config": out, "errors": errors, "warnings": warnings, "fatal": FATAL_TEXT if _asks_closed(text) else ""}
	out["name"] = _clean(str(cf.get_value("server", "name", out["name"])), 40, out["name"])
	out["description"] = _clean(str(cf.get_value("server", "description", "")), 120, "")
	var map := str(cf.get_value("server", "map", out["map"])).strip_edges().to_lower()
	if MAPS.has(map) or map == "town" and OS.has_environment(TEST_ENV):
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
	for key in ["respawn", "keep_inventory", "pvp", "whitelist", "hordes", "refill"]:
		var v: Variant = cf.get_value("server", key, out[key])
		var b: Variant = Rules.on_off(v)
		if b == null:
			if key == "whitelist":
				out[key] = true  # whatever was meant, do not open the server
			errors.append('%s must be "on" or "off". Using "%s".' % [key, "on" if out[key] else "off"])
		else:
			out[key] = b
	for key in Rules.CHOICES:
		var word := Rules.word(key, str(cf.get_value("server", key, out[key])))
		var words: Array = Rules.CHOICES[key]
		if words.has(word):
			out[key] = word
		else:
			errors.append("%s must be %s or %s. Using %s." % [key, ", ".join(words.slice(0, -1)), words[-1], out[key]])
	if out["difficulty"] == "hardcore" and out["respawn"]:
		out["respawn"] = false
		warnings.append('difficulty "hardcore" is always permadeath. respawn="on" is ignored.')
	elif out["respawn"]:
		warnings.append('Permadeath is OFF (respawn="on"): dead players come back. Set respawn="off" before a world is created to turn it on; a saved world cannot change.')
	out["password"] = _clean(str(cf.get_value("server", "password", "")), PASSWORD_MAX, "")
	# A password or whitelist under a mistyped section name would be ignored, leaving the server open.
	var fatal := ""
	for section in cf.get_sections():
		if section == "server":
			continue
		for key in ["password", "whitelist"]:
			if cf.has_section_key(section, key) and not ["", "off", "false"].has(str(cf.get_value(section, key)).strip_edges().to_lower()):
				fatal = "A password or whitelist is set outside the [server] section. Fix the file: the server will not start open to everyone."
	return {"config": out, "errors": errors, "warnings": warnings, "fatal": fatal}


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


## Puts quotes round bare values of the newer settings: Godot rejects the whole file on pvp=on, and reads
## password=0123 as the number 123.
static func _quote_bare(text: String) -> String:
	var re := RegEx.create_from_string('(?m)^([ \\t]*(respawn|difficulty|sight|hearing|memory|keep_inventory|pvp|whitelist|hordes|refill|password)[ \\t]*=[ \\t]*)([^"\\s][^\\r\\n]*?)[ \\t\\r]*$')
	var out := ""
	var from := 0
	for m in re.search_all(text):
		var value := m.get_string(3)
		if m.get_string(2) != "password":  # a password may hold a ";"
			value = value.get_slice(";", 0).strip_edges()
		out += text.substr(from, m.get_start() - from) + '%s"%s"' % [m.get_string(1), value.c_escape()]
		from = m.get_end()
	return out + text.substr(from)


## Whether some line of an unreadable file sets a password or switches the whitelist on.
static func _asks_closed(text: String) -> bool:
	var re := RegEx.create_from_string("(?mi)^[ \\t]*(password|whitelist)[ \\t]*=([^\\r\\n]*)")
	for m in re.search_all(text):
		var value := m.get_string(2).strip_edges()
		if m.get_string(1).to_lower() == "whitelist":
			value = value.get_slice(";", 0).strip_edges()
		if not ["", '""', "off", '"off"', "false", '"false"'].has(value.to_lower()):
			return true
	return false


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
