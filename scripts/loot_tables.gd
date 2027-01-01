extends RefCounted
## Loot tables, building-tag tables. Plain data with no autoload references, so map
## validation (map_data.gd) can read it. ItemDB exposes the same constants (ItemDB.LOOT and so on).

## Loot tables per room type: [item id, weight, min count, max count].
const LOOT := {
	"kitchen": [["bolo", 2, 1, 1], ["balisong", 1, 1, 1], ["canned_beans", 10, 1, 3], ["crackers", 8, 1, 2], ["water_bottle", 8, 1, 2], ["soda", 6, 1, 2],
		["knife", 2, 1, 1], ["machete", 1, 1, 1], ["raw_chicken", 4, 1, 2], ["bread", 5, 1, 2], ["seed_potato", 2, 2, 4]],
	"bedroom": [["arnis", 2, 1, 1], ["tirador", 3, 1, 1], ["balisong", 1, 1, 1], ["cloth", 8, 1, 3], ["bandage", 3, 1, 2], ["bat", 1, 1, 1], ["lockpick", 1, 1, 1], ["crackers", 3, 1, 1],
		["tshirt", 6, 1, 1], ["jeans", 5, 1, 1], ["jacket", 3, 1, 1], ["beanie", 3, 1, 1], ["sneakers", 3, 1, 1], ["boots", 2, 1, 1], ["sando", 3, 1, 1], ["basketball_jersey", 2, 1, 1], ["jersey_shorts", 2, 1, 1], ["duster", 2, 1, 1], ["barong", 1, 1, 1], ["school_skirt", 1, 1, 1], ["school_trousers", 1, 1, 1], ["belt", 2, 1, 1], ["belt_bag", 1, 1, 1], ["sling_bag", 1, 1, 1], ["school_backpack", 1, 1, 1]],
	"bathroom": [["bandage", 6, 1, 3], ["antibiotics", 3, 1, 1], ["rehydration_salts", 3, 1, 2], ["water_bottle", 3, 1, 1], ["cloth", 4, 1, 2], ["splint", 2, 1, 1]],
	"garage": [["stone", 3, 2, 6], ["flashlight", 2, 1, 1], ["ext_mag", 1, 1, 1], ["gun_sling", 1, 1, 1], ["bolo", 3, 1, 1], ["arnis", 2, 1, 1], ["paltik", 1, 1, 1], ["plank", 8, 1, 3], ["nails", 8, 5, 20], ["hammer", 4, 1, 1], ["lockpick", 2, 1, 2], ["bat", 3, 1, 1], ["pistol", 1, 1, 1],
		["ammo_9mm", 3, 5, 15], ["pipe", 3, 1, 1], ["crowbar", 2, 1, 1], ["shovel", 3, 1, 1], ["matches", 4, 1, 4], ["machete", 1, 1, 1], ["shotgun", 1, 1, 1], ["ammo_shell", 3, 3, 8], ["fuel_can_empty", 5, 1, 1], ["generator", 1, 1, 1], ["boots", 2, 1, 1], ["cargo_pants", 2, 1, 1], ["tool_belt", 2, 1, 1], ["salakot", 2, 1, 1], ["hiking_pack", 1, 1, 1]],
	"living": [["arnis", 2, 1, 1], ["tirador", 1, 1, 1], ["kampilan", 2, 1, 1], ["crackers", 5, 1, 2], ["soda", 5, 1, 2], ["cloth", 5, 1, 3], ["bandage", 2, 1, 1],
		["cap", 2, 1, 1], ["tshirt", 3, 1, 1], ["raincoat", 1, 1, 1], ["belt_bag", 1, 1, 1], ["sando", 1, 1, 1]],
	"store": [["scope", 1, 1, 1], ["canned_beans", 8, 1, 4], ["water_bottle", 8, 1, 3], ["soda", 6, 1, 3], ["bandage", 4, 1, 3],
		["antibiotics", 2, 1, 1], ["plank", 3, 1, 3], ["nails", 3, 5, 20], ["pistol", 1, 1, 1], ["ammo_9mm", 3, 5, 20], ["rifle", 1, 1, 1], ["ammo_rifle", 2, 3, 10], ["ammo_shell", 1, 3, 8], ["pipe", 2, 1, 1], ["sword", 1, 1, 1],
		["jacket", 2, 1, 1], ["raincoat", 2, 1, 1], ["leather_jacket", 1, 1, 1], ["splint", 2, 1, 1],
		["fuel_can_empty", 2, 1, 1], ["seed_potato", 2, 2, 4], ["bread", 3, 1, 2], ["cargo_pants", 2, 1, 1], ["belt", 2, 1, 1], ["belt_bag", 2, 1, 1], ["sling_bag", 2, 1, 1], ["hiking_pack", 1, 1, 1], ["barong", 1, 1, 1], ["sando", 2, 1, 1], ["basketball_jersey", 1, 1, 1], ["jersey_shorts", 1, 1, 1]],
	"cart": [["crackers", 4, 1, 1], ["soda", 4, 1, 1], ["water_bottle", 3, 1, 1], ["bread", 2, 1, 1], ["cloth", 2, 1, 1], ["matches", 1, 1, 2]],
	"trunk": [["stone", 2, 2, 5], ["fuel_can", 1, 1, 1], ["shovel", 1, 1, 1], ["matches", 3, 1, 3], ["fuel_can_empty", 4, 1, 1], ["cloth", 4, 1, 3], ["plank", 3, 1, 2], ["nails", 3, 5, 12],
		["canned_beans", 3, 1, 2], ["water_bottle", 3, 1, 2], ["bandage", 2, 1, 1]],
	"pharmacy": [["bandage", 12, 1, 4], ["antibiotics", 8, 1, 2], ["rehydration_salts", 8, 1, 3], ["splint", 4, 1, 2], ["water_bottle", 5, 1, 2],
		["cloth", 3, 1, 2], ["soda", 2, 1, 1]],
	"hardware": [["stone", 3, 3, 10], ["flashlight", 3, 1, 1], ["bolo", 4, 1, 1], ["plank", 10, 1, 4], ["nails", 10, 5, 25], ["hammer", 6, 1, 1], ["lockpick", 2, 1, 2], ["pipe", 4, 1, 1], ["crowbar", 3, 1, 1], ["shovel", 3, 1, 1], ["matches", 4, 1, 4], ["fuel_can_empty", 5, 1, 1],
		["generator", 1, 1, 1], ["barricade_kit", 2, 1, 1], ["wall_kit", 1, 1, 1], ["boots", 2, 1, 1], ["cargo_pants", 2, 1, 1], ["tool_belt", 3, 1, 1]],
	"restaurant": [["raw_chicken", 6, 1, 3], ["raw_potato", 6, 1, 3], ["bread", 5, 1, 2], ["canned_beans", 6, 1, 3],
		["soda", 6, 1, 3], ["water_bottle", 5, 1, 2], ["knife", 3, 1, 1], ["crackers", 3, 1, 2]],
	"supermarket": [["canned_beans", 10, 1, 4], ["crackers", 8, 1, 3], ["bread", 5, 1, 2], ["water_bottle", 8, 1, 3],
		["soda", 8, 1, 3], ["raw_potato", 3, 1, 3], ["seed_potato", 2, 2, 4], ["bandage", 2, 1, 2], ["tshirt", 2, 1, 1], ["cloth", 2, 1, 2]],
	"classroom": [["stone", 2, 2, 5], ["arnis", 3, 1, 1], ["tirador", 2, 1, 1], ["cloth", 4, 1, 2], ["crackers", 3, 1, 2], ["bandage", 2, 1, 1], ["cap", 2, 1, 1], ["tshirt", 3, 1, 1],
		["bat", 1, 1, 1], ["water_bottle", 2, 1, 1], ["school_backpack", 3, 1, 1], ["school_skirt", 2, 1, 1], ["school_trousers", 2, 1, 1], ["basketball_jersey", 1, 1, 1]],
	"ward": [["bandage", 10, 1, 3], ["splint", 4, 1, 1], ["antibiotics", 5, 1, 1], ["rehydration_salts", 5, 1, 2], ["cloth", 4, 1, 2], ["water_bottle", 3, 1, 1]],
	"warehouse": [["stone", 2, 3, 8], ["flashlight", 1, 1, 1], ["bolo", 2, 1, 1], ["plank", 6, 1, 4], ["nails", 6, 5, 20], ["fuel_can_empty", 3, 1, 1], ["cloth", 4, 1, 3], ["hammer", 2, 1, 1],
		["canned_beans", 3, 1, 3], ["water_bottle", 3, 1, 2], ["pipe", 2, 1, 1], ["crowbar", 2, 1, 1], ["shovel", 2, 1, 1], ["matches", 3, 1, 4], ["boots", 2, 1, 1], ["cargo_pants", 2, 1, 1],
		["generator", 1, 1, 1], ["barricade_kit", 1, 1, 1], ["tool_belt", 2, 1, 1]],
	"police": [["lockpick", 3, 1, 3], ["scope", 2, 1, 1], ["ext_mag", 2, 1, 1], ["gun_sling", 2, 1, 1], ["paltik", 2, 1, 1], ["balisong", 2, 1, 1], ["pistol", 3, 1, 1], ["ammo_9mm", 6, 5, 20], ["shotgun", 1, 1, 1], ["ammo_shell", 2, 3, 8], ["rifle", 1, 1, 1],
		["ammo_rifle", 1, 3, 8], ["bandage", 3, 1, 2], ["leather_jacket", 2, 1, 1], ["boots", 2, 1, 1], ["cap", 2, 1, 1],
		["water_bottle", 2, 1, 1], ["knife", 2, 1, 1]],
	"church": [["cloth", 4, 1, 2], ["bread", 3, 1, 2], ["water_bottle", 3, 1, 1], ["bandage", 2, 1, 1], ["crackers", 3, 1, 2], ["tshirt", 2, 1, 1]],
	"office": [["kampilan", 1, 1, 1], ["cloth", 3, 1, 2], ["crackers", 3, 1, 2], ["soda", 4, 1, 2], ["water_bottle", 3, 1, 2], ["bandage", 2, 1, 1],
		["cap", 2, 1, 1], ["jacket", 2, 1, 1], ["sling_bag", 1, 1, 1], ["barong", 2, 1, 1], ["belt", 1, 1, 1]],
	# What a dead zombie had on it (loot_extras.gd): by what it wore, "body" for the rest. Ammunition is rare.
	"body": [["matches", 4, 1, 3], ["cloth", 4, 1, 1], ["crackers", 3, 1, 1], ["bandage", 2, 1, 1], ["water_bottle", 2, 1, 1], ["soda", 2, 1, 1], ["stone", 1, 1, 3], ["ammo_9mm", 1, 1, 3]],
	"body_vendor": [["bread", 4, 1, 1], ["crackers", 4, 1, 2], ["soda", 4, 1, 1], ["matches", 2, 1, 3]],
	"body_driver": [["matches", 4, 1, 4], ["soda", 2, 1, 1], ["nails", 2, 2, 6], ["water_bottle", 2, 1, 1]],
	"body_student": [["crackers", 4, 1, 1], ["water_bottle", 3, 1, 1], ["bandage", 1, 1, 1], ["stone", 2, 1, 4]],
	"body_nurse": [["bandage", 6, 1, 2], ["rehydration_salts", 3, 1, 1], ["antibiotics", 1, 1, 1]],
	"body_police": [["ammo_9mm", 3, 2, 6], ["bandage", 3, 1, 1], ["matches", 3, 1, 2], ["ammo_shell", 1, 1, 3]],
}

## Building tags (from the template) add these entries to the pool of every container in that building.
const TAG_LOOT := {
	"medical": [["bandage", 6, 1, 3], ["antibiotics", 3, 1, 1], ["rehydration_salts", 3, 1, 2], ["splint", 2, 1, 1]],
	"food": [["canned_beans", 6, 1, 3], ["crackers", 4, 1, 2], ["water_bottle", 4, 1, 2]],
	"hardware": [["plank", 5, 1, 3], ["nails", 5, 5, 15], ["hammer", 2, 1, 1]],
	"police": [["pistol", 2, 1, 1], ["ammo_9mm", 3, 5, 12]],
	"farm": [["bolo", 4, 1, 1], ["seed_potato", 6, 2, 5], ["shovel", 3, 1, 1], ["matches", 2, 1, 3], ["raw_potato", 3, 1, 3], ["plank", 3, 1, 2], ["hammer", 1, 1, 1], ["salakot", 3, 1, 1]],
}
