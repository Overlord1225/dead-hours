extends RefCounted
## The rules a host or server owner sets: respawn, difficulty, keep inventory, PvP, the whitelist and how
## sharp the zombies' senses are. Pure logic.

## Permadeath is "respawn" off. It is where a server and a hosted game start; a solo game sets "respawn" from its
## difficulty. It is chosen when a world is created and never changes for that world.
const DEFAULTS := {"respawn": false, "difficulty": "normal", "keep_inventory": false, "pvp": false, "whitelist": false,
	"hordes": true, "refill": false,
	"sight": "normal", "hearing": "normal", "memory": "normal"}
## How much each difficulty multiplies the number of zombies and the damage of a bite. Hardcore is also always
## permadeath.
const DIFFICULTY := {
	"easy": {"zombies": 0.6, "bite": 0.6},
	"normal": {"zombies": 1.0, "bite": 1.0},
	"hardcore": {"zombies": 1.5, "bite": 1.5},
}
## How much each level multiplies the sight distance, the reach of a noise and the time spent searching.
const SENSE := {
	"sight": {"low": 0.7, "normal": 1.0, "high": 1.3},
	"hearing": {"low": 0.7, "normal": 1.0, "high": 1.3},
	"memory": {"low": 0.5, "normal": 1.0, "high": 2.0},
}
## The settings that are one of a few words; the rest are switches.
const CHOICES := {"difficulty": ["easy", "normal", "hardcore"], "sight": ["low", "normal", "high"],
	"hearing": ["low", "normal", "high"], "memory": ["low", "normal", "high"]}


## true or false for a switch written as a bool, "on"/"off" or "true"/"false"; null for anything else.
static func on_off(v: Variant) -> Variant:
	if v is bool:
		return v
	if v is String:
		match v.strip_edges().to_lower():
			"on", "true":
				return true
			"off", "false":
				return false
	return null


## A choice as written in a save, a config file or a command: lower case, and "hard", the old name, is "hardcore".
static func word(key: String, v: String) -> String:
	var w := v.strip_edges().to_lower()
	return "hardcore" if key == "difficulty" and w == "hard" else w


## Exactly the keys of DEFAULTS. A missing or invalid value becomes the default.
static func sanitize(raw: Dictionary) -> Dictionary:
	var out := DEFAULTS.duplicate()
	for key in DEFAULTS:
		var v: Variant = raw.get(key)
		if CHOICES.has(key):
			if v is String and CHOICES[key].has(word(key, v)):
				out[key] = word(key, v)
		else:
			var b: Variant = on_off(v)
			if b != null:
				out[key] = b
	if out["difficulty"] == "hardcore":
		out["respawn"] = false
	return out


## The rules a dedicated server starts with. A setting changed in game (`saved`) stays until the owner edits that
## setting in the file: `saved_file` is what the file said when the world was saved. Permadeath is the exception:
## the world keeps its own, whatever the file says.
static func merge(file: Dictionary, saved: Dictionary, saved_file: Dictionary) -> Dictionary:
	var out := file.duplicate()
	for key in DEFAULTS:
		if not (saved.has(key) and saved_file.has(key)):
			continue
		var was: Variant = saved_file[key]
		if was is String:
			was = word(key, was)
		if typeof(was) == typeof(file.get(key)) and was == file[key]:
			out[key] = saved[key]
	return keep_permadeath(out, saved)


## `chosen` with the permadeath setting of the saved world in it. A world without permadeath cannot be hardcore,
## so it keeps the saved difficulty then.
static func keep_permadeath(chosen: Dictionary, saved: Dictionary) -> Dictionary:
	var out := chosen.duplicate()
	var stored: Variant = on_off(saved.get("respawn"))
	if stored == null:
		return sanitize(out)
	out["respawn"] = stored
	if stored and word("difficulty", str(out.get("difficulty", ""))) == "hardcore":
		var was := word("difficulty", str(saved.get("difficulty", "")))
		out["difficulty"] = was if was != "hardcore" and CHOICES["difficulty"].has(was) else "normal"
	return sanitize(out)


## A sentence about one setting, for players.
static func text(key: String, rules: Dictionary) -> String:
	if CHOICES.has(key):
		var label := "Difficulty" if key == "difficulty" else "Zombie %s" % key
		return "%s is %s." % [label, rules[key]]
	var names := {"respawn": "Respawn", "keep_inventory": "Keep inventory", "pvp": "PvP", "whitelist": "The whitelist",
		"refill": "Loot refill"}
	if key == "respawn":
		return "Respawn is on: permadeath is off." if rules[key] else "Respawn is off: permadeath is on."
	if key == "hordes":
		return "Zombie hordes are %s." % ("on" if rules[key] else "off")
	return "%s is %s." % [names[key], "on" if rules[key] else "off"]
