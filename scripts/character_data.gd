extends RefCounted
## Character creation data: professions, appearance options and validation.
## Traits are gone. A profession gives level 1 in its own skill, its starting items (nothing else is given),
## a buff and a debuff.

const GENDERS := ["male", "female"]
const HAIR_STYLES := ["short", "long", "bob", "ponytail", "pigtails", "bun", "curly", "spiky", "buzz", "bald", "undercut", "mohawk",
	"afro", "braid"]
const HAIR_STYLE_LABELS := {"short": "Short", "long": "Long", "bob": "Bob", "ponytail": "Ponytail",
	"pigtails": "Pigtails", "bun": "Bun", "curly": "Curly", "spiky": "Spiky", "buzz": "Buzz cut", "bald": "Bald", "undercut": "Undercut",
	"mohawk": "Mohawk", "afro": "Afro", "braid": "Braid"}
const BEARDS := ["none", "stubble", "moustache", "goatee", "beard"]
const BEARD_LABELS := {"none": "No facial hair", "stubble": "Stubble", "moustache": "Moustache", "goatee": "Goatee",
	"beard": "Full beard"}
const HAIR_COLORS := ["#1b1410", "#3a2616", "#6b4423", "#a8793a", "#d8b45c", "#8c8c8c", "#a8321c", "#2a3f6b",
	"#d9d4cb", "#b8602a", "#5b2a1a", "#c4628a", "#5a3a7a", "#2f6b5a"]
const TOP_STYLES := ["tshirt", "long_sleeve", "tank", "jacket", "hoodie", "polo", "uniform", "vest"]
const TOP_STYLE_LABELS := {"tshirt": "T-shirt", "long_sleeve": "Long sleeves", "tank": "Tank top",
	"jacket": "Jacket", "hoodie": "Hoodie", "polo": "Polo shirt", "uniform": "Uniform shirt", "vest": "Work vest"}
const LEG_STYLES := ["trousers", "jeans", "cargo", "shorts", "joggers", "work", "capri"]
const LEG_STYLE_LABELS := {"trousers": "Trousers", "jeans": "Jeans", "cargo": "Cargo pants", "shorts": "Shorts",
	"joggers": "Joggers", "work": "Work pants", "capri": "Three-quarter pants"}
const SHOE_STYLES := ["sneakers", "shoes", "boots", "slippers", "high_tops", "rubber_boots", "sandals"]
const SHOE_STYLE_LABELS := {"sneakers": "Sneakers", "shoes": "Shoes", "boots": "Boots", "slippers": "Slippers",
	"high_tops": "High-tops", "rubber_boots": "Rubber boots", "sandals": "Sandals"}
const SHOE_COLORS := ["#211f1f", "#4a3320", "#8a6a48", "#eeeeee", "#7a7a82", "#2f4a7a", "#a83232", "#2e6f40"]
const SKIN_TONES := ["#f1d0b4", "#e0b48e", "#c68e63", "#a06b43", "#7a4a2c", "#5a3520"]
const TOP_COLORS := ["#4a78c2", "#c24a4a", "#4ac27a", "#e0b020", "#8e5ac2", "#d6d6d6", "#3a3a3a", "#e07a2a",
	"#2e6f40", "#7a2e3a", "#2a3f6b", "#d88aa0"]
const LEG_COLORS := ["#35384f", "#2f4a7a", "#5a5a3a", "#3a3a3a", "#6b4a2e", "#7a7a82", "#1c1c24", "#4a2a2a",
	"#a89674", "#5a7fa8"]
## Whole sets of clothes, named after the jobs. Picking one sets these keys; nothing else changes.
const OUTFITS := {
	"unemployed": {"name": "Around the house", "top_style": "tank", "top": "#d6d6d6", "legs_style": "shorts",
		"legs": "#35384f", "shoes": "slippers", "shoe_color": "#2f4a7a"},
	"security_guard": {"name": "Security guard", "top_style": "uniform", "top": "#2a3f6b", "legs_style": "trousers",
		"legs": "#1c1c24", "shoes": "boots", "shoe_color": "#211f1f"},
	"athlete": {"name": "Athlete", "top_style": "polo", "top": "#c24a4a", "legs_style": "joggers",
		"legs": "#1c1c24", "shoes": "high_tops", "shoe_color": "#eeeeee"},
	"burglar": {"name": "Burglar", "top_style": "hoodie", "top": "#3a3a3a", "legs_style": "joggers",
		"legs": "#1c1c24", "shoes": "sneakers", "shoe_color": "#211f1f"},
	"park_ranger": {"name": "Park ranger", "top_style": "uniform", "top": "#2e6f40", "legs_style": "cargo",
		"legs": "#a89674", "shoes": "boots", "shoe_color": "#4a3320"},
	"carpenter": {"name": "Carpenter", "top_style": "vest", "top": "#e07a2a", "legs_style": "work",
		"legs": "#2f4a7a", "shoes": "boots", "shoe_color": "#8a6a48"},
}
const DEFAULT_TOP := "#4a78c2"
const DEFAULT_LEGS := "#35384f"
const DEFAULT_SHOES := "#211f1f"

## "skill": the skill that starts at level 1. Unemployed has none: it is the challenge start.
## "mods": multipliers that last for the character's life, on top of skill effects (see mod()).
##   xp, stamina_drain, melee_damage, rest_drain, hunger_drain, thirst_drain, notice (how far zombies
##   notice you), carry, build_hp (walls and barricades), material_cost (crafting), run_speed, ranged_damage,
##   max_health, max_stamina, random_heal.
## "buff" and "debuff" are what the character and skills screens say about them.
const PROFESSIONS := {
	"unemployed": {"name": "Unemployed", "skill": "",
		"desc": "The challenge start: no skills at all. A water bottle and a knife.",
		"buff": "Heals a little now and then, and a wound may stop bleeding",
		"debuff": "All skills gain XP 50% slower",
		"mods": {"xp": 0.5, "random_heal": 2.0},  # random_heal is read as on or off
		"items": [["water_bottle", 1], ["knife", 1]]},
	"security_guard": {"name": "Security guard", "skill": "combat",
		"desc": "Trained to shoot. Starts with a loaded pistol, boots and a bandage.",
		"buff": "Guns do 20% more damage",
		"debuff": "Rest drains 25% faster",
		"mods": {"ranged_damage": 1.2, "rest_drain": 1.25},
		"items": [["pistol", 1, 12], ["boots", 1], ["bandage", 1]]},  # a third value: rounds loaded
	"athlete": {"name": "Athlete", "skill": "fitness",
		"desc": "Fit and quick. Starts with a baseball bat and water.",
		"buff": "15% more stamina, and it drains 25% slower",
		"debuff": "Food drains 20% faster",
		"mods": {"stamina_drain": 0.75, "hunger_drain": 1.2, "max_stamina": 1.15},
		"items": [["bat", 1], ["water_bottle", 2]]},
	"burglar": {"name": "Burglar", "skill": "stealth",
		"desc": "Quiet and light-fingered. Starts with a crowbar.",
		"buff": "Moves 10% faster, and zombies must be 20% closer to notice you",
		"debuff": "Carries 15% less weight",
		"mods": {"notice": 0.8, "carry": 0.85, "run_speed": 1.1},
		"items": [["crowbar", 1], ["cloth", 2], ["beanie", 1]]},
	"park_ranger": {"name": "Park ranger", "skill": "survival",
		"desc": "Knows the wild. Starts with an axe and a first aid kit.",
		"buff": "Food and water drain 15% slower",
		"debuff": "Your walls and barricades are 15% weaker",
		"mods": {"hunger_drain": 0.85, "thirst_drain": 0.85, "build_hp": 0.85},
		"items": [["axe", 1], ["first_aid_kit", 1]]},
	"carpenter": {"name": "Carpenter", "skill": "crafting",
		"desc": "Handy with tools. Starts with a hammer and wood.",
		"buff": "15% more health, and building and crafting cost 25% fewer materials",
		"debuff": "Runs 10% slower",
		"mods": {"material_cost": 0.75, "run_speed": 0.9, "max_health": 1.15},
		"items": [["hammer", 1], ["nails", 20], ["plank", 2]]},
}


## The profession's multiplier for `key`; 1.0 when it has none (or there is no such profession).
static func mod(profession: String, key: String) -> float:
	return float(PROFESSIONS.get(profession, {}).get("mods", {}).get(key, 1.0))


## "+ buff" and "- debuff" lines for the character and skills screens.
static func perks_text(profession: String) -> String:
	var p: Dictionary = PROFESSIONS[profession]
	return "+ %s\n- %s" % [p["buff"], p["debuff"]]


static func defaults() -> Dictionary:
	return {"gender": "male", "hair_style": "short", "hair_color": HAIR_COLORS[1], "skin": SKIN_TONES[1],
		"top": DEFAULT_TOP, "legs": DEFAULT_LEGS, "top_style": "tshirt", "legs_style": "trousers",
		"shoes": "sneakers", "shoe_color": DEFAULT_SHOES, "beard": "none", "profession": "unemployed"}


## The outfit a look is wearing, "" for a mix of the player's own.
static func outfit_of(d: Dictionary) -> String:
	for id in OUTFITS:
		var same := true
		for key in OUTFITS[id]:
			if key != "name" and str(d.get(key, "")) != OUTFITS[id][key]:
				same = false
		if same:
			return id
	return ""


## Returns a complete, valid look/profession dictionary. Unknown or malformed values fall back to defaults,
## so data from a save or from another device can never break the character.
static func sanitize(d: Dictionary) -> Dictionary:
	var out := defaults()
	if GENDERS.has(str(d.get("gender", ""))):
		out["gender"] = str(d["gender"])
	for pair in [["hair_style", HAIR_STYLES], ["top_style", TOP_STYLES], ["legs_style", LEG_STYLES], ["shoes", SHOE_STYLES],
			["beard", BEARDS]]:
		if pair[1].has(str(d.get(pair[0], ""))):
			out[pair[0]] = str(d[pair[0]])
	for key in ["hair_color", "skin", "top", "legs", "shoe_color"]:
		var c := str(d.get(key, ""))
		if c.length() == 7 and c.begins_with("#") and Color.html_is_valid(c):
			out[key] = c.to_lower()
	if PROFESSIONS.has(str(d.get("profession", ""))):
		out["profession"] = str(d["profession"])
	return out


## Skill that starts at level 1 for this character, "" for none.
static func starting_skill(d: Dictionary) -> String:
	return str(PROFESSIONS[d["profession"]]["skill"])
