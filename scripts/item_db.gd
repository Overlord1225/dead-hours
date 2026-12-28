extends Node
## Autoload "ItemDB": item, loot-table, recipe and cooking data. Plain dictionaries, editable without the editor.
## Item types: food, drink, medical, melee, firearm, ammo, tool, material, kit, clothing, seed, fuel.
## Optional keys: "spoil" (game hours until rotten), "raw" (eating it hurts), "treat" ("wound"/"fracture"),
## clothing: "slot" (head/torso/legs/feet), "warmth", "protect", "rain" (waterproof).

const ITEMS := {
	# --- food and drink
	"canned_beans": {"name": "Canned beans", "type": "food", "weight": 0.5, "stack": 6, "hunger": 35.0, "color": "#c98a2b"},
	"crackers": {"name": "Crackers", "type": "food", "weight": 0.2, "stack": 6, "hunger": 18.0, "color": "#d8b46a"},
	"bread": {"name": "Bread", "type": "food", "weight": 0.4, "stack": 3, "hunger": 25.0, "spoil": 96.0, "color": "#c9a063"},
	"raw_chicken": {"name": "Raw chicken", "type": "food", "weight": 0.6, "stack": 3, "hunger": 12.0, "spoil": 24.0, "raw": true, "color": "#e8b4a0"},
	"cooked_chicken": {"name": "Cooked chicken", "type": "food", "weight": 0.5, "stack": 3, "hunger": 50.0, "spoil": 36.0, "color": "#b5651d"},
	"raw_potato": {"name": "Potato", "type": "food", "weight": 0.3, "stack": 6, "hunger": 6.0, "spoil": 120.0, "color": "#b58b4c"},
	"baked_potato": {"name": "Baked potato", "type": "food", "weight": 0.3, "stack": 4, "hunger": 30.0, "spoil": 72.0, "color": "#d9a441"},
	"warm_beans": {"name": "Warm beans", "type": "food", "weight": 0.5, "stack": 3, "hunger": 42.0, "thirst": 5.0, "spoil": 24.0, "color": "#a35a1b"},
	"water_bottle": {"name": "Water bottle", "type": "drink", "weight": 0.5, "stack": 4, "thirst": 40.0, "color": "#5aa9e6"},
	"soda": {"name": "Soda", "type": "drink", "weight": 0.4, "stack": 4, "thirst": 22.0, "hunger": 5.0, "color": "#c0392b"},
	# --- medical
	"bandage": {"name": "Bandage", "type": "medical", "weight": 0.1, "stack": 6, "heal": 3.0, "treat": "wound", "color": "#eeeeee"},
	"splint": {"name": "Splint", "type": "medical", "weight": 0.3, "stack": 3, "treat": "fracture", "color": "#c8b08a"},
	"antibiotics": {"name": "Antibiotics", "type": "medical", "weight": 0.1, "stack": 4, "cure_infection": true, "color": "#e9a8d0"},
	# --- materials and tools
	"cloth": {"name": "Cloth", "type": "material", "weight": 0.1, "stack": 10, "color": "#9aa0a6"},
	"plank": {"name": "Plank", "type": "material", "weight": 1.0, "stack": 6, "color": "#a47148"},
	"nails": {"name": "Nails", "type": "material", "weight": 0.02, "stack": 60, "color": "#777777"},
	"hammer": {"name": "Hammer", "type": "tool", "weight": 1.0, "stack": 1, "color": "#555555"},
	"fuel_can": {"name": "Fuel can", "type": "fuel", "weight": 3.0, "stack": 1, "color": "#c0392b"},
	"seed_potato": {"name": "Potato seeds", "type": "seed", "weight": 0.02, "stack": 10, "crop": "potato", "color": "#8a6d3b"},
	# --- weapons
	# class: blunt = short wide swing, blade/sword = longer narrower swing. arc = swing half-angle (rad).
	# cooldown = seconds between attacks, targets = zombies one swing can hit.
	# Ranged: spread = base cone half-angle (rad), move_spread = added while moving, recoil = added per shot.
	"pipe": {"name": "Lead pipe", "type": "melee", "class": "blunt", "weight": 1.5, "stack": 1, "damage": 28, "range": 1.7, "arc": 1.1, "cooldown": 0.55, "targets": 2, "noise": 5.0, "durability": 50, "color": "#7d8590"},
	"bat": {"name": "Baseball bat", "type": "melee", "class": "blunt", "weight": 2.0, "stack": 1, "damage": 35, "range": 1.8, "arc": 1.1, "cooldown": 0.65, "targets": 2, "noise": 6.0, "durability": 40, "color": "#b5834a"},
	"knife": {"name": "Knife", "type": "melee", "class": "blade", "weight": 0.5, "stack": 1, "damage": 20, "range": 1.6, "arc": 0.45, "cooldown": 0.35, "targets": 1, "noise": 3.0, "durability": 60, "color": "#c8c8d0"},
	"machete": {"name": "Machete", "type": "melee", "class": "blade", "weight": 1.0, "stack": 1, "damage": 38, "range": 2.1, "arc": 0.55, "cooldown": 0.55, "targets": 1, "noise": 4.0, "durability": 70, "color": "#9fb0a0"},
	"sword": {"name": "Sword", "type": "melee", "class": "sword", "weight": 1.5, "stack": 1, "damage": 50, "range": 2.5, "arc": 0.5, "cooldown": 0.6, "targets": 2, "noise": 4.0, "durability": 90, "color": "#d8dce8"},
	"pistol": {"name": "Pistol", "type": "firearm", "class": "pistol", "weight": 1.0, "stack": 1, "damage": 45, "range": 14.0, "cooldown": 0.4, "spread": 0.04, "move_spread": 0.10, "recoil": 0.05, "noise": 30.0, "ammo": "ammo_9mm", "durability": 100, "color": "#333344"},
	"rifle": {"name": "Hunting rifle", "type": "firearm", "class": "rifle", "weight": 3.5, "stack": 1, "damage": 80, "range": 24.0, "cooldown": 0.95, "spread": 0.015, "move_spread": 0.05, "recoil": 0.08, "noise": 45.0, "ammo": "ammo_rifle", "durability": 100, "color": "#5b4a38"},
	"shotgun": {"name": "Shotgun", "type": "firearm", "class": "shotgun", "weight": 3.0, "stack": 1, "damage": 22, "range": 9.0, "cooldown": 1.0, "spread": 0.30, "move_spread": 0.05, "recoil": 0.06, "pellets": 6, "noise": 40.0, "ammo": "ammo_shell", "durability": 80, "color": "#44382c"},
	"ammo_9mm": {"name": "9mm ammo", "type": "ammo", "weight": 0.03, "stack": 30, "color": "#d4af37"},
	"ammo_rifle": {"name": "Rifle rounds", "type": "ammo", "weight": 0.05, "stack": 20, "color": "#c9a227"},
	"ammo_shell": {"name": "Shotgun shells", "type": "ammo", "weight": 0.06, "stack": 20, "color": "#b03a2e"},
	# --- kits (placeable)
	"barricade_kit": {"name": "Barricade kit", "type": "kit", "weight": 2.0, "stack": 1, "action": "barricade", "color": "#8b5a2b"},
	"wall_kit": {"name": "Wall kit", "type": "kit", "weight": 3.0, "stack": 1, "action": "wall", "color": "#8b5a2b"},
	"rain_barrel_kit": {"name": "Rain barrel kit", "type": "kit", "weight": 3.0, "stack": 1, "action": "barrel", "color": "#3b6ea5"},
	"campfire_kit": {"name": "Campfire kit", "type": "kit", "weight": 2.0, "stack": 1, "action": "campfire", "color": "#d35400"},
	"generator": {"name": "Generator", "type": "kit", "weight": 8.0, "stack": 1, "action": "generator", "color": "#e67e22"},
	# --- clothing
	"tshirt": {"name": "T-shirt", "type": "clothing", "slot": "torso", "weight": 0.2, "stack": 1, "warmth": 0.12, "protect": 0.03, "color": "#d6d6d6"},
	"jacket": {"name": "Jacket", "type": "clothing", "slot": "torso", "weight": 0.9, "stack": 1, "warmth": 0.45, "protect": 0.2, "color": "#3d5a80"},
	"leather_jacket": {"name": "Leather jacket", "type": "clothing", "slot": "torso", "weight": 1.5, "stack": 1, "warmth": 0.4, "protect": 0.5, "color": "#3b2a20"},
	"raincoat": {"name": "Raincoat", "type": "clothing", "slot": "torso", "weight": 0.6, "stack": 1, "warmth": 0.25, "protect": 0.1, "rain": true, "color": "#e0b020"},
	"jeans": {"name": "Jeans", "type": "clothing", "slot": "legs", "weight": 0.6, "stack": 1, "warmth": 0.2, "protect": 0.2, "color": "#2f4a7a"},
	"cargo_pants": {"name": "Cargo pants", "type": "clothing", "slot": "legs", "weight": 0.7, "stack": 1, "warmth": 0.25, "protect": 0.25, "color": "#5a5a3a"},
	"sneakers": {"name": "Sneakers", "type": "clothing", "slot": "feet", "weight": 0.5, "stack": 1, "warmth": 0.1, "protect": 0.05, "color": "#eeeeee"},
	"boots": {"name": "Work boots", "type": "clothing", "slot": "feet", "weight": 1.0, "stack": 1, "warmth": 0.2, "protect": 0.3, "color": "#4a3320"},
	"beanie": {"name": "Beanie", "type": "clothing", "slot": "head", "weight": 0.1, "stack": 1, "warmth": 0.15, "protect": 0.0, "color": "#a83232"},
	"cap": {"name": "Cap", "type": "clothing", "slot": "head", "weight": 0.1, "stack": 1, "warmth": 0.05, "protect": 0.05, "color": "#2e6f40"},
}

## Loot tables per room type: [item id, weight, min count, max count].
const LOOT := {
	"kitchen": [["canned_beans", 10, 1, 3], ["crackers", 8, 1, 2], ["water_bottle", 8, 1, 2], ["soda", 6, 1, 2],
		["knife", 2, 1, 1], ["machete", 1, 1, 1], ["raw_chicken", 4, 1, 2], ["bread", 5, 1, 2], ["seed_potato", 2, 2, 4]],
	"bedroom": [["cloth", 8, 1, 3], ["bandage", 3, 1, 2], ["bat", 1, 1, 1], ["crackers", 3, 1, 1],
		["tshirt", 6, 1, 1], ["jeans", 5, 1, 1], ["jacket", 3, 1, 1], ["beanie", 3, 1, 1], ["sneakers", 3, 1, 1], ["boots", 2, 1, 1]],
	"bathroom": [["bandage", 6, 1, 3], ["antibiotics", 3, 1, 1], ["water_bottle", 3, 1, 1], ["cloth", 4, 1, 2], ["splint", 2, 1, 1]],
	"garage": [["plank", 8, 1, 3], ["nails", 8, 5, 20], ["hammer", 4, 1, 1], ["bat", 3, 1, 1], ["pistol", 1, 1, 1],
		["ammo_9mm", 2, 5, 15], ["pipe", 3, 1, 1], ["machete", 1, 1, 1], ["shotgun", 1, 1, 1], ["ammo_shell", 2, 3, 8], ["fuel_can", 5, 1, 1], ["generator", 1, 1, 1], ["boots", 2, 1, 1], ["cargo_pants", 2, 1, 1]],
	"living": [["crackers", 5, 1, 2], ["soda", 5, 1, 2], ["cloth", 5, 1, 3], ["bandage", 2, 1, 1],
		["cap", 2, 1, 1], ["tshirt", 3, 1, 1], ["raincoat", 1, 1, 1]],
	"store": [["canned_beans", 8, 1, 4], ["water_bottle", 8, 1, 3], ["soda", 6, 1, 3], ["bandage", 4, 1, 3],
		["antibiotics", 2, 1, 1], ["plank", 3, 1, 3], ["nails", 3, 5, 20], ["pistol", 1, 1, 1], ["ammo_9mm", 3, 5, 20], ["rifle", 1, 1, 1], ["ammo_rifle", 2, 3, 10], ["ammo_shell", 1, 3, 8], ["pipe", 2, 1, 1], ["sword", 1, 1, 1],
		["jacket", 2, 1, 1], ["raincoat", 2, 1, 1], ["leather_jacket", 1, 1, 1], ["splint", 2, 1, 1],
		["fuel_can", 2, 1, 1], ["seed_potato", 2, 2, 4], ["bread", 3, 1, 2], ["cargo_pants", 2, 1, 1]],
	"trunk": [["fuel_can", 4, 1, 1], ["cloth", 4, 1, 3], ["plank", 3, 1, 2], ["nails", 3, 5, 12],
		["canned_beans", 3, 1, 2], ["water_bottle", 3, 1, 2], ["bandage", 2, 1, 1]],
	"pharmacy": [["bandage", 12, 1, 4], ["antibiotics", 8, 1, 2], ["splint", 4, 1, 2], ["water_bottle", 5, 1, 2],
		["cloth", 3, 1, 2], ["soda", 2, 1, 1]],
	"hardware": [["plank", 10, 1, 4], ["nails", 10, 5, 25], ["hammer", 6, 1, 1], ["pipe", 4, 1, 1], ["fuel_can", 4, 1, 1],
		["generator", 1, 1, 1], ["barricade_kit", 2, 1, 1], ["wall_kit", 1, 1, 1], ["boots", 2, 1, 1], ["cargo_pants", 2, 1, 1]],
	"restaurant": [["raw_chicken", 6, 1, 3], ["raw_potato", 6, 1, 3], ["bread", 5, 1, 2], ["canned_beans", 6, 1, 3],
		["soda", 6, 1, 3], ["water_bottle", 5, 1, 2], ["knife", 3, 1, 1], ["crackers", 3, 1, 2]],
	"supermarket": [["canned_beans", 10, 1, 4], ["crackers", 8, 1, 3], ["bread", 5, 1, 2], ["water_bottle", 8, 1, 3],
		["soda", 8, 1, 3], ["raw_potato", 3, 1, 3], ["seed_potato", 2, 2, 4], ["bandage", 2, 1, 2], ["tshirt", 2, 1, 1], ["cloth", 2, 1, 2]],
	"classroom": [["cloth", 4, 1, 2], ["crackers", 3, 1, 2], ["bandage", 2, 1, 1], ["cap", 2, 1, 1], ["tshirt", 3, 1, 1],
		["bat", 1, 1, 1], ["water_bottle", 2, 1, 1]],
	"ward": [["bandage", 10, 1, 3], ["splint", 4, 1, 1], ["antibiotics", 5, 1, 1], ["cloth", 4, 1, 2], ["water_bottle", 3, 1, 1]],
	"warehouse": [["plank", 6, 1, 4], ["nails", 6, 5, 20], ["fuel_can", 4, 1, 1], ["cloth", 4, 1, 3], ["hammer", 2, 1, 1],
		["canned_beans", 3, 1, 3], ["water_bottle", 3, 1, 2], ["pipe", 2, 1, 1], ["boots", 2, 1, 1], ["cargo_pants", 2, 1, 1],
		["generator", 1, 1, 1], ["barricade_kit", 1, 1, 1]],
	"police": [["pistol", 3, 1, 1], ["ammo_9mm", 6, 5, 20], ["shotgun", 1, 1, 1], ["ammo_shell", 2, 3, 8], ["rifle", 1, 1, 1],
		["ammo_rifle", 1, 3, 8], ["bandage", 3, 1, 2], ["leather_jacket", 2, 1, 1], ["boots", 2, 1, 1], ["cap", 2, 1, 1],
		["water_bottle", 2, 1, 1], ["knife", 2, 1, 1]],
	"church": [["cloth", 4, 1, 2], ["bread", 3, 1, 2], ["water_bottle", 3, 1, 1], ["bandage", 2, 1, 1], ["crackers", 3, 1, 2], ["tshirt", 2, 1, 1]],
	"office": [["cloth", 3, 1, 2], ["crackers", 3, 1, 2], ["soda", 4, 1, 2], ["water_bottle", 3, 1, 2], ["bandage", 2, 1, 1],
		["cap", 2, 1, 1], ["jacket", 2, 1, 1]],
}

## Building tags (from the template) add these entries to the pool of every container in that building.
const TAG_LOOT := {
	"medical": [["bandage", 6, 1, 3], ["antibiotics", 3, 1, 1], ["splint", 2, 1, 1]],
	"food": [["canned_beans", 6, 1, 3], ["crackers", 4, 1, 2], ["water_bottle", 4, 1, 2]],
	"hardware": [["plank", 5, 1, 3], ["nails", 5, 5, 15], ["hammer", 2, 1, 1]],
	"police": [["pistol", 2, 1, 1], ["ammo_9mm", 3, 5, 12]],
}

## Game hours until a looted container refills. Key "kind:table" beats "kind" beats "default".
const REFILL_HOURS := {"default": 72.0, "fridge": 120.0, "shelf:store": 48.0, "cabinet:bathroom": 96.0}
## A container only refills when no player is closer than this (metres, on the ground plane).
const REFILL_CLEAR_RADIUS := 60.0

## Recipes. "tool" is required in the inventory but not consumed ("" = none).
## Optional "skill": {skill name: minimum level}. "xp": skill that gains xp when crafted.
const RECIPES := [
	{"out": "bandage", "count": 1, "ins": {"cloth": 2}, "tool": ""},
	{"out": "splint", "count": 1, "ins": {"plank": 1, "cloth": 2}, "tool": ""},
	{"out": "campfire_kit", "count": 1, "ins": {"plank": 2, "cloth": 2}, "tool": ""},
	{"out": "barricade_kit", "count": 1, "ins": {"plank": 3, "nails": 6}, "tool": "hammer", "xp": "crafting"},
	{"out": "wall_kit", "count": 1, "ins": {"plank": 4, "nails": 8}, "tool": "hammer", "skill": {"crafting": 1}, "xp": "crafting"},
	{"out": "rain_barrel_kit", "count": 1, "ins": {"plank": 3, "nails": 4}, "tool": "hammer", "xp": "crafting"},
]

## Cooking at a campfire or powered stove: input item becomes output item.
const COOK := [
	{"in": "raw_chicken", "out": "cooked_chicken"},
	{"in": "raw_potato", "out": "baked_potato"},
	{"in": "canned_beans", "out": "warm_beans"},
]


func info(id: String) -> Dictionary:
	return ITEMS.get(id, {})


func item_name(id: String) -> String:
	return str(info(id).get("name", id))


func color_of(id: String) -> Color:
	return Color(str(info(id).get("color", "#ffffff")))


func make_stack(id: String, count: int) -> Dictionary:
	var inf := info(id)
	var durable: bool = inf.has("durability")
	return {"id": id, "count": 1 if durable else count, "dur": int(inf.get("durability", 0)), "t": 0.0}


## "fresh", "stale" or "rotten" for perishable stacks, "" for everything else.
func freshness(s: Dictionary) -> String:
	var spoil: float = float(info(s["id"]).get("spoil", 0.0))
	if spoil <= 0.0:
		return ""
	var age: float = GameState.abs_hours() - float(s.get("t", 0.0))
	if age > spoil:
		return "rotten"
	return "stale" if age > spoil * 0.7 else "fresh"


## Roll 1-3 stacks from a table plus the extra entries of the building's tags.
## scarcity (0..1) is the chance each roll finds nothing.
func roll_loot(table: String, rng: RandomNumberGenerator, scarcity: float, tags: Array = []) -> Array:
	var entries: Array = (LOOT.get(table, []) as Array).duplicate()
	for tag in tags:
		entries.append_array(TAG_LOOT.get(str(tag), []))
	var out: Array = []
	if entries.is_empty():
		return out
	var total := 0
	for e in entries:
		total += int(e[1])
	var rolls := rng.randi_range(1, 3)
	for i in rolls:
		if rng.randf() < scarcity:
			continue
		var pick := rng.randi_range(1, maxi(total, 1))
		var acc := 0
		for e in entries:
			acc += int(e[1])
			if pick <= acc:
				out.append(make_stack(str(e[0]), rng.randi_range(int(e[2]), int(e[3]))))
				break
	return out


## Loot filter categories, in display order, and the item `type` values each one covers.
const CATEGORIES := ["food", "drink", "medical", "weapons", "tools", "materials", "clothing", "ammo"]
const CATEGORY_LABELS := {"food": "Food", "drink": "Drink", "medical": "Medical", "weapons": "Weapons",
	"tools": "Tools", "materials": "Materials", "clothing": "Clothing", "ammo": "Ammo"}
const TYPE_CATEGORY := {"food": "food", "drink": "drink", "medical": "medical", "melee": "weapons", "firearm": "weapons",
	"tool": "tools", "kit": "tools", "fuel": "tools", "material": "materials", "seed": "materials",
	"clothing": "clothing", "ammo": "ammo"}


func category(id: String) -> String:
	return str(TYPE_CATEGORY.get(str(info(id).get("type", "")), "materials"))


## Moves what fits in `free` kg out of `items` (stacks, edited in place) and returns
## {taken: Array of stacks, left: number of items that matched but did not fit}.
## `cat` limits it to one category, "" takes everything. A stack that only half fits is split.
func take_fitting(items: Array, free: float, cat: String) -> Dictionary:
	var taken: Array = []
	var left := 0
	for s in items.duplicate():
		if cat != "" and category(str(s["id"])) != cat:
			continue
		var n := int(s["count"])
		var unit: float = float(info(str(s["id"])).get("weight", 0.1))
		var fit := n if unit <= 0.0 else mini(n, int(floor(free / unit + 0.0001)))
		if fit <= 0:
			left += n
			continue
		free -= unit * fit
		taken.append({"id": s["id"], "count": fit, "dur": int(s.get("dur", 0)), "t": float(s.get("t", 0.0))})
		if fit == n:
			items.erase(s)
		else:
			s["count"] = n - fit
			left += n - fit
	return {"taken": taken, "left": left}


func refill_hours(kind: String, table: String) -> float:
	if REFILL_HOURS.has(kind + ":" + table):
		return float(REFILL_HOURS[kind + ":" + table])
	return float(REFILL_HOURS.get(kind, REFILL_HOURS["default"]))


## True when a container's state ({taken_at, pos, kind, table, ...}) is due a refill at game hour `now`:
## it was looted (taken_at >= 0), has a known position, the delay has passed, and no player (Vector2 on the
## ground plane) is within REFILL_CLEAR_RADIUS.
func refill_due(state: Dictionary, now: float, players: Array) -> bool:
	var taken: float = float(state.get("taken_at", -1.0))
	if taken < 0.0 or not state.has("pos"):
		return false
	if now - taken < refill_hours(str(state.get("kind", "")), str(state.get("table", ""))):
		return false
	var pos := Vector2(float(state["pos"][0]), float(state["pos"][1]))
	for q in players:
		if (q as Vector2).distance_to(pos) < REFILL_CLEAR_RADIUS:
			return false
	return true
