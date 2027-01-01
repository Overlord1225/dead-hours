extends RefCounted
## Character creation data: professions, appearance options and validation.
## Traits are gone. A profession gives level 1 in its own skill, its starting items (nothing else is given),
## a buff and a debuff.

const GENDERS := ["male", "female"]
const HAIR_STYLES := ["short", "long", "bob", "ponytail", "pigtails", "bun", "curly", "spiky", "buzz", "bald", "undercut", "mohawk",
	"afro", "braid",
	# new ones go at the end: the order of the ones before is what saved looks and the arrows know
	"side_part", "center_part", "slick", "crew", "mullet", "top_knot",
	"pixie", "shoulder", "bangs", "high_pony", "twin_braids", "twin_buns"]
const HAIR_STYLE_LABELS := {"short": "Short", "long": "Long", "bob": "Bob", "ponytail": "Ponytail",
	"pigtails": "Pigtails", "bun": "Bun", "curly": "Curly", "spiky": "Spiky", "buzz": "Buzz cut", "bald": "Bald", "undercut": "Undercut",
	"mohawk": "Mohawk", "afro": "Afro", "braid": "Braid",
	"side_part": "Side part", "center_part": "Curtains", "slick": "Slicked back", "crew": "Crew cut", "mullet": "Mullet",
	"top_knot": "Top knot", "pixie": "Pixie cut", "shoulder": "Shoulder length", "bangs": "Long with bangs",
	"high_pony": "High ponytail", "twin_braids": "Twin braids", "twin_buns": "Twin buns"}
const BEARDS := ["none", "stubble", "moustache", "goatee", "beard"]
const BEARD_LABELS := {"none": "No facial hair", "stubble": "Stubble", "moustache": "Moustache", "goatee": "Goatee",
	"beard": "Full beard"}
const HAIR_COLORS := ["#1b1410", "#5a3219", "#6b4423", "#a8793a", "#d8b45c", "#8c8c8c", "#a8321c", "#2a3f6b",
	"#d9d4cb", "#b8602a", "#5b2a1a", "#c4628a", "#5a3a7a", "#2f6b5a"]
const TOP_STYLES := ["tshirt", "long_sleeve", "tank", "jacket", "hoodie", "polo", "uniform", "vest",
	"sando", "barong", "jersey", "duster"]
const TOP_STYLE_LABELS := {"tshirt": "T-shirt", "long_sleeve": "Long sleeves", "tank": "Tank top",
	"jacket": "Jacket", "hoodie": "Hoodie", "polo": "Polo shirt", "uniform": "Uniform shirt", "vest": "Work vest",
	"sando": "Sando", "barong": "Barong", "jersey": "Basketball jersey", "duster": "Duster"}
const LEG_STYLES := ["trousers", "jeans", "cargo", "shorts", "joggers", "work", "capri",
	"jersey_shorts", "school_skirt", "school_trousers"]
const LEG_STYLE_LABELS := {"trousers": "Trousers", "jeans": "Jeans", "cargo": "Cargo pants", "shorts": "Shorts",
	"joggers": "Joggers", "work": "Work pants", "capri": "Three-quarter pants",
	"jersey_shorts": "Jersey shorts", "school_skirt": "School skirt", "school_trousers": "School trousers"}
# Body type and what is worn besides top, bottoms and shoes. Belts, bags and the weapon on the back come only
# from items carried, the rest can be chosen in the creator or worn.
const BUILDS := ["slim", "average", "heavy"]
const HATS := ["none", "salakot", "cap", "beanie",
	"cap_back", "bandana", "bucket", "buri", "hard_hat", "helmet"]  # new ones at the end
const HAT_LABELS := {"none": "No hat", "salakot": "Salakot", "cap": "Cap", "beanie": "Beanie",
	"cap_back": "Backward cap", "bandana": "Bandana", "bucket": "Bucket hat", "buri": "Buri hat",
	"hard_hat": "Hard hat", "helmet": "Motor helmet"}
const GLASSES := ["none", "glasses", "round", "shades", "aviator", "sport"]
const GLASSES_LABELS := {"none": "No glasses", "glasses": "Square glasses", "round": "Round glasses",
	"shades": "Shades", "aviator": "Aviators", "sport": "Sport visor"}
## The creator shows styles by side, the chosen gender's first: what is listed here is shown on that side only,
## everything else on both. Any look may still use any style.
const ONE_SIDE := {
	"male": {"hair_style": ["spiky", "mohawk", "side_part", "center_part", "slick", "crew", "mullet", "top_knot"],
		"beard": ["stubble", "moustache", "goatee", "beard"], "top_style": ["sando", "barong"],
		"legs_style": ["school_trousers"]},
	"female": {"hair_style": ["bob", "pigtails", "bun", "braid", "pixie", "shoulder", "bangs", "high_pony", "twin_braids",
			"twin_buns"], "top_style": ["duster"], "legs_style": ["capri", "school_skirt"]},
}
## What a hat looks like until it is given a colour of its own (see "hat_color").
const HAT_OWN := {"salakot": Color("#b9964f"), "cap": Color("#2e6f40"), "beanie": Color("#a83232"),
	"cap_back": Color("#2a3f6b"), "bandana": Color("#7a2e3a"), "bucket": Color("#5a5a3a"), "buri": Color("#c9ab66"),
	"hard_hat": Color("#e0b020"), "helmet": Color("#3a3a3a")}
## The choices around the colour wheel, from the top. Any #rrggbb stays valid in a saved look.
const HAIR_WHEEL := ["#1b1410", "#5a3219", "#6b4423", "#7c4f2a", "#8a5a30", "#9a6934", "#a8793a", "#c49a52",
	"#d8b45c", "#ecd79a", "#f4f1ea", "#d9d4cb", "#b4b4b4", "#8c8c8c", "#55524f", "#5b2a1a",
	"#7a1f14", "#a8321c", "#b8602a", "#d97a34", "#e0c83a", "#9ac24a", "#4fa05a", "#2f6b5a",
	"#3aa8a0", "#3f7ac4", "#2a3f6b", "#5a3a7a", "#8a4fc0", "#c4628a", "#e882b4", "#d93a3a"]
const CLOTH_WHEEL := ["#c24a4a", "#a83232", "#7a2e3a", "#b05a78", "#d88aa0", "#8e5ac2", "#2a3f6b", "#26345c",
	"#2f4a7a", "#4a78c2", "#5a7fa8", "#18998a", "#4ac27a", "#2e6f40", "#5a5a3a", "#b9964f",
	"#c59b34", "#e0b020", "#e07a2a", "#8a6a48", "#6b4a2e", "#4a3320", "#4a2a2a", "#a89674",
	"#e2d9bd", "#eeeeee", "#d6d6d6", "#7a7a82", "#3a3a3a", "#35384f", "#1c1c24", "#211f1f"]
const BELTS := ["none", "belt", "tool_belt", "belt_bag"]
const BACKS := ["none", "sling", "backpack", "hiking"]
const SLUNGS := ["none", "pipe", "bat", "crowbar", "shovel", "axe", "machete", "sword", "rifle", "shotgun", "golf_club", "sledgehammer", "pitchfork", "carbine",
	"assault_rifle", "compact_rifle", "military_rifle", "improvised_rifle", "marksman_rifle", "bolt_rifle", "double_shotgun", "pump_shotgun", "light_mg", "improvised_mg", "crossbow"]
## The keys a player replicates together as one string, in this order (see extra_of and extra_into).
## "towel" (the face towel, no longer worn) keeps its place, sent as "none": saves and other devices go by position.
const EXTRA_KEYS := ["build", "hat", "glasses", "towel", "belt", "back", "slung", "hat_color", "under", "under_style"]  # new ones at the end
const SHOE_STYLES := ["sneakers", "shoes", "boots", "slippers", "high_tops", "rubber_boots", "sandals"]
const SHOE_STYLE_LABELS := {"sneakers": "Sneakers", "shoes": "Shoes", "boots": "Boots", "slippers": "Slippers",
	"high_tops": "High-tops", "rubber_boots": "Rubber boots", "sandals": "Sandals"}
const SHOE_COLORS := ["#211f1f", "#4a3320", "#8a6a48", "#eeeeee", "#7a7a82", "#2f4a7a", "#a83232", "#2e6f40"]
const SKIN_TONES := ["#f7dcc4", "#f1d0b4", "#e9c19c", "#e0b48e", "#d4a277", "#c68e63", "#b47d53",
	"#a06b43", "#8d5a36", "#7a4a2c", "#6a4026", "#5a3520", "#48291a", "#3a2014"]  # light to dark
const TOP_COLORS := ["#4a78c2", "#c24a4a", "#4ac27a", "#e0b020", "#8e5ac2", "#d6d6d6", "#3a3a3a", "#e07a2a",
	"#2e6f40", "#7a2e3a", "#2a3f6b", "#d88aa0", "#e2d9bd", "#b05a78"]
const LEG_COLORS := ["#35384f", "#2f4a7a", "#5a5a3a", "#3a3a3a", "#6b4a2e", "#7a7a82", "#1c1c24", "#4a2a2a",
	"#a89674", "#5a7fa8", "#26345c", "#c59b34"]
const DEFAULT_SKIN := "#e0b48e"
const DEFAULT_TOP := "#4a78c2"
const DEFAULT_LEGS := "#35384f"
const DEFAULT_SHOES := "#211f1f"

## "skill": the skill that starts at level 1. Unemployed has none: it is the challenge start.
## "mods": multipliers that last for the character's life, on top of skill effects (see mod()).
##   xp, stamina_drain, melee_damage, rest_drain, hunger_drain, thirst_drain, notice (how far zombies
##   notice you), carry, build_hp (walls and barricades), material_cost (crafting), run_speed, ranged_damage,
##   max_health, max_stamina.
## "buff" and "debuff" are what the character and skills screens say about them.
const PROFESSIONS := {
	"unemployed": {"name": "Unemployed", "skill": "",
		"desc": "The challenge start: no skills at all. A water bottle and a knife.",
		"buff": "20% more health",
		"debuff": "All skills gain XP 25% slower",
		"mods": {"xp": 0.75, "max_health": 1.2},
		"items": [["water_bottle", 1], ["knife", 1]]},
	"security_guard": {"name": "Security guard", "skill": "combat",
		"desc": "Trained to shoot. Starts with a loaded pistol, boots and a bandage.",
		"buff": "Guns do 15% more damage",
		"debuff": "Rest drains 25% faster",
		"mods": {"ranged_damage": 1.15, "rest_drain": 1.25},
		"items": [["pistol", 1, 12], ["boots", 1], ["bandage", 1]]},  # a third value: rounds loaded
	"athlete": {"name": "Athlete", "skill": "fitness",
		"desc": "Fit and quick. Starts with a baseball bat and water.",
		"buff": "20% more stamina, and it drains 20% slower",
		"debuff": "Food drains 20% faster",
		"mods": {"stamina_drain": 0.8, "hunger_drain": 1.2, "max_stamina": 1.2},
		"items": [["bat", 1], ["water_bottle", 2]]},
	"burglar": {"name": "Burglar", "skill": "stealth",
		"desc": "Quiet and light-fingered. Starts with a crowbar and a lock pick.",
		"buff": "Moves 15% faster, and zombies must be 20% closer to notice you",
		"debuff": "Carries 15% less weight",
		"mods": {"notice": 0.8, "carry": 0.85, "run_speed": 1.15},
		"items": [["crowbar", 1], ["lockpick", 1], ["cloth", 2], ["beanie", 1]]},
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
		"items": [["hammer", 1], ["nails", 25], ["plank", 2]]},
}


## The profession's multiplier for `key`; 1.0 when it has none (or there is no such profession).
static func mod(profession: String, key: String) -> float:
	return float(PROFESSIONS.get(profession, {}).get("mods", {}).get(key, 1.0))


## "+ buff" and "- debuff" lines for the character and skills screens.
static func perks_text(profession: String) -> String:
	var p: Dictionary = PROFESSIONS[profession]
	return "+ %s\n- %s" % [p["buff"], p["debuff"]]


## The styles of `values` (a list for `key`) that the side of `gender` shows, in the list's order.
static func styles_for(key: String, values: Array, gender: String) -> Array:
	var other: Array = ONE_SIDE["female" if gender == "male" else "male"].get(key, [])
	return values.filter(func(v): return not other.has(v))


## `values` in the order the editor's arrows go through them: the male-only styles together, then the shared ones, then
## the female-only ones together. Nothing is left out.
static func grouped(key: String, values: Array) -> Array:
	var male: Array = ONE_SIDE["male"].get(key, [])
	var female: Array = ONE_SIDE["female"].get(key, [])
	return values.filter(func(v): return male.has(v)) \
		+ values.filter(func(v): return not male.has(v) and not female.has(v)) \
		+ values.filter(func(v): return female.has(v))


static func defaults() -> Dictionary:
	return {"gender": "male", "hair_style": "short", "hair_color": HAIR_COLORS[1], "skin": DEFAULT_SKIN,
		"top": DEFAULT_TOP, "legs": DEFAULT_LEGS, "top_style": "tshirt", "legs_style": "trousers",
		"shoes": "sneakers", "shoe_color": DEFAULT_SHOES, "beard": "none", "beard_color": HAIR_COLORS[1], "profession": "unemployed",
		"build": "average", "hat": "none", "glasses": "none", "belt": "none", "back": "none", "slung": "none",
		"hat_color": "", "under": "", "under_style": ""}


## Returns a complete, valid look/profession dictionary. Unknown or malformed values fall back to defaults,
## so data from a save or from another device can never break the character.
static func sanitize(d: Dictionary) -> Dictionary:
	var out := defaults()
	if GENDERS.has(str(d.get("gender", ""))):
		out["gender"] = str(d["gender"])
	for pair in [["hair_style", HAIR_STYLES], ["top_style", TOP_STYLES], ["legs_style", LEG_STYLES], ["shoes", SHOE_STYLES],
			["beard", BEARDS], ["build", BUILDS], ["hat", HATS], ["glasses", GLASSES], ["belt", BELTS],
			["back", BACKS], ["slung", SLUNGS]]:
		if pair[1].has(str(d.get(pair[0], ""))):
			out[pair[0]] = str(d[pair[0]])
	for key in ["hair_color", "skin", "top", "legs", "shoe_color", "beard_color"]:
		var c := str(d.get(key, ""))
		if c.length() == 7 and c.begins_with("#") and Color.html_is_valid(c):
			out[key] = c.to_lower()
		elif key == "beard_color":
			out[key] = out["hair_color"]  # saved before facial hair had a colour of its own
	var hat := str(d.get("hat_color", ""))  # "" is the hat's own colour
	if hat.length() == 7 and hat.begins_with("#") and Color.html_is_valid(hat):
		out["hat_color"] = hat.to_lower()
	# The top worn under the one that shows, if any (player.gd).
	var under := str(d.get("under", ""))
	if under.length() == 7 and under.begins_with("#") and Color.html_is_valid(under) and TOP_STYLES.has(str(d.get("under_style", ""))):
		out["under"] = under.to_lower()
		out["under_style"] = str(d["under_style"])
	if PROFESSIONS.has(str(d.get("profession", ""))):
		out["profession"] = str(d["profession"])
	return out


static func extra_of(look: Dictionary) -> String:
	return ",".join(EXTRA_KEYS.map(func(k): return str(look.get(k, "none"))))


## Puts the values of an extra_of string into `look`. It comes from another device: sanitize afterwards.
static func extra_into(extra: String, look: Dictionary) -> Dictionary:
	var parts := extra.split(",")
	for i in mini(parts.size(), EXTRA_KEYS.size()):
		look[EXTRA_KEYS[i]] = parts[i]
	return look


## Skill that starts at level 1 for this character, "" for none.
static func starting_skill(d: Dictionary) -> String:
	return str(PROFESSIONS[d["profession"]]["skill"])
