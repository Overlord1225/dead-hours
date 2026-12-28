extends RefCounted
## Character creation data: professions, appearance options and validation.
## Traits are gone. A profession gives level 1 in its own skill and a few starting items.

const GENDERS := ["male", "female"]
const HAIR_STYLES := ["short", "long", "buzz", "bun", "bald"]
const HAIR_STYLE_LABELS := {"short": "Short", "long": "Long", "buzz": "Buzz cut", "bun": "Bun", "bald": "Bald"}
const HAIR_COLORS := ["#1b1410", "#3a2616", "#6b4423", "#a8793a", "#d8b45c", "#8c8c8c", "#a8321c", "#2a3f6b"]
const SKIN_TONES := ["#f1d0b4", "#e0b48e", "#c68e63", "#a06b43", "#7a4a2c", "#5a3520"]
const TOP_COLORS := ["#4a78c2", "#c24a4a", "#4ac27a", "#e0b020", "#8e5ac2", "#d6d6d6", "#3a3a3a", "#e07a2a"]
const LEG_COLORS := ["#35384f", "#2f4a7a", "#5a5a3a", "#3a3a3a", "#6b4a2e", "#7a7a82", "#1c1c24", "#4a2a2a"]
const DEFAULT_TOP := "#4a78c2"
const DEFAULT_LEGS := "#35384f"

## "skill": the skill that starts at level 1. Unemployed picks one (see "pick" below).
const PROFESSIONS := {
	"unemployed": {"name": "Unemployed", "skill": "", "pick": true,
		"desc": "No specialty. Choose which skill starts at level 1.",
		"items": [["canned_beans", 1], ["water_bottle", 1]]},
	"security_guard": {"name": "Security guard", "skill": "combat",
		"desc": "Trained to fight. Starts with a baseball bat.",
		"items": [["bat", 1], ["boots", 1], ["bandage", 1]]},
	"athlete": {"name": "Athlete", "skill": "fitness",
		"desc": "Fit and quick. Starts with sneakers and water.",
		"items": [["sneakers", 1], ["water_bottle", 2]]},
	"burglar": {"name": "Burglar", "skill": "stealth",
		"desc": "Quiet and light-fingered. Starts with a knife.",
		"items": [["knife", 1], ["cloth", 2], ["beanie", 1]]},
	"park_ranger": {"name": "Park ranger", "skill": "survival",
		"desc": "Knows the wild. Starts with food, seeds and first aid.",
		"items": [["canned_beans", 2], ["seed_potato", 3], ["bandage", 2], ["boots", 1]]},
	"carpenter": {"name": "Carpenter", "skill": "crafting",
		"desc": "Handy with tools. Starts with a hammer and wood.",
		"items": [["hammer", 1], ["nails", 20], ["plank", 2]]},
}


static func defaults() -> Dictionary:
	return {"gender": "male", "hair_style": "short", "hair_color": HAIR_COLORS[1], "skin": SKIN_TONES[1],
		"top": DEFAULT_TOP, "legs": DEFAULT_LEGS, "profession": "unemployed", "pick": "survival"}


## Returns a complete, valid look/profession dictionary. Unknown or malformed values fall back to defaults,
## so data from a save or from another device can never break the character.
static func sanitize(d: Dictionary) -> Dictionary:
	var out := defaults()
	if GENDERS.has(str(d.get("gender", ""))):
		out["gender"] = str(d["gender"])
	if HAIR_STYLES.has(str(d.get("hair_style", ""))):
		out["hair_style"] = str(d["hair_style"])
	for key in ["hair_color", "skin", "top", "legs"]:
		var c := str(d.get(key, ""))
		if c.length() == 7 and c.begins_with("#") and Color.html_is_valid(c):
			out[key] = c.to_lower()
	if PROFESSIONS.has(str(d.get("profession", ""))):
		out["profession"] = str(d["profession"])
	var pick := str(d.get("pick", ""))
	if preload("res://scripts/skills.gd").NAMES.has(pick):
		out["pick"] = pick
	return out


## Skill that starts at level 1 for this character.
static func starting_skill(d: Dictionary) -> String:
	var p: Dictionary = PROFESSIONS[d["profession"]]
	return str(d["pick"]) if p.get("pick", false) else str(p["skill"])
