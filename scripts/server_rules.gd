extends RefCounted
## The rules a host or server owner sets: respawn, difficulty, keep inventory, PvP, the whitelist and how
## sharp the zombies' senses are. Pure logic.

const DEFAULTS := {"respawn": true, "difficulty": "normal", "keep_inventory": false, "pvp": false, "whitelist": false,
	"sight": "normal", "hearing": "normal", "memory": "normal"}
## How much each difficulty multiplies the number of zombies and the damage of a bite.
const DIFFICULTY := {
	"easy": {"zombies": 0.6, "bite": 0.6},
	"normal": {"zombies": 1.0, "bite": 1.0},
	"hard": {"zombies": 1.5, "bite": 1.5},
}
## How much each level multiplies the sight distance, the reach of a noise and the time spent searching.
const SENSE := {
	"sight": {"low": 0.7, "normal": 1.0, "high": 1.3},
	"hearing": {"low": 0.7, "normal": 1.0, "high": 1.3},
	"memory": {"low": 0.5, "normal": 1.0, "high": 2.0},
}
## The settings that are one of a few words; the rest are switches.
const CHOICES := {"difficulty": ["easy", "normal", "hard"], "sight": ["low", "normal", "high"],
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


## Exactly the keys of DEFAULTS. A missing or invalid value becomes the default.
static func sanitize(raw: Dictionary) -> Dictionary:
	var out := DEFAULTS.duplicate()
	for key in DEFAULTS:
		var v: Variant = raw.get(key)
		if CHOICES.has(key):
			if v is String and CHOICES[key].has(v.strip_edges().to_lower()):
				out[key] = v.strip_edges().to_lower()
		else:
			var b: Variant = on_off(v)
			if b != null:
				out[key] = b
	return out


## The rules a dedicated server starts with. A setting changed in game (`saved`) stays until the owner edits that
## setting in the file: `saved_file` is what the file said when the world was saved.
static func merge(file: Dictionary, saved: Dictionary, saved_file: Dictionary) -> Dictionary:
	var out := file.duplicate()
	for key in DEFAULTS:
		if saved.has(key) and saved_file.has(key) and typeof(saved_file[key]) == typeof(file.get(key)) and saved_file[key] == file[key]:
			out[key] = saved[key]
	return sanitize(out)


## A sentence about one setting, for players.
static func text(key: String, rules: Dictionary) -> String:
	if CHOICES.has(key):
		var label := "Difficulty" if key == "difficulty" else "Zombie %s" % key
		return "%s is %s." % [label, rules[key]]
	var names := {"respawn": "Respawn", "keep_inventory": "Keep inventory", "pvp": "PvP", "whitelist": "The whitelist"}
	return "%s is %s." % [names[key], "on" if rules[key] else "off"]
