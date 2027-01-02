extends RefCounted
## Loot tables, building-tag tables. Plain data with no autoload references, so map
## validation (map_data.gd) can read it. ItemDB exposes the same constants (ItemDB.LOOT and so on).

## Tables whose weights are this many times finer than the rest, so that a gun can be very rare (see ItemDB.roll_loot).
const SCALE := {"police": 10, "garage": 10, "store": 10, "warehouse": 10}

## [fewest, most] picks a container rolls, and of the places that are clearly better to search. Car trunks and street
## carts are not in a building and stay at [2, 4].
const PICKS := [3, 6]
const BETTER_PICKS := {"police": [4, 8], "pharmacy": [4, 8], "ward": [4, 8], "warehouse": [4, 8], "hardware": [4, 8],
	"store": [4, 8], "supermarket": [4, 8], "trunk": [2, 4], "cart": [2, 4]}

## Loot tables per room type: [item id, weight, min count, max count].
const LOOT := {
	"kitchen": [["bolo", 2, 1, 1], ["balisong", 1, 1, 1], ["canned_beans", 10, 1, 3], ["crackers", 8, 1, 2], ["water_bottle", 8, 1, 2], ["soda", 6, 1, 2],
		["knife", 2, 1, 1], ["machete", 1, 1, 1], ["raw_chicken", 4, 1, 2], ["bread", 5, 1, 2], ["seed_potato", 2, 2, 4],
		["canned_sardines", 3, 1, 2], ["canned_meat", 2, 1, 1], ["instant_noodles", 3, 1, 3], ["banana", 2, 1, 3], ["juice_box", 2, 1, 2], ["frying_pan", 1, 1, 1], ["kettle", 3, 1, 1]],
	"bedroom": [["arnis", 2, 1, 1], ["tirador", 3, 1, 1], ["balisong", 1, 1, 1], ["cloth", 8, 1, 3], ["bandage", 6, 1, 2], ["bat", 1, 1, 1], ["lockpick", 1, 1, 1], ["crackers", 3, 1, 1],
		["tshirt", 6, 1, 1], ["jeans", 5, 1, 1], ["jacket", 3, 1, 1], ["beanie", 3, 1, 1], ["sneakers", 3, 1, 1], ["boots", 2, 1, 1], ["sando", 3, 1, 1], ["basketball_jersey", 2, 1, 1], ["jersey_shorts", 2, 1, 1], ["duster", 2, 1, 1], ["barong", 1, 1, 1], ["school_skirt", 1, 1, 1], ["school_trousers", 1, 1, 1], ["belt", 2, 1, 1], ["belt_bag", 1, 1, 1], ["sling_bag", 1, 1, 1], ["school_backpack", 1, 1, 1],
		["hoodie", 2, 1, 1], ["long_sleeve", 4, 1, 1], ["shorts", 3, 1, 1], ["slippers", 3, 1, 1], ["duffel_bag", 1, 1, 1], ["chocolate_bar", 1, 1, 2], ["golf_club", 1, 1, 1]],
	"bathroom": [["bandage", 12, 1, 3], ["antibiotics", 6, 1, 1], ["rehydration_salts", 3, 1, 2], ["water_bottle", 3, 1, 1], ["cloth", 4, 1, 2], ["splint", 2, 1, 1],
		["stomach_pills", 2, 1, 2], ["slippers", 1, 1, 1]],
	"garage": [["stone", 30, 2, 6], ["flashlight", 20, 1, 1], ["ext_mag", 10, 1, 1], ["gun_sling", 10, 1, 1], ["bolo", 30, 1, 1], ["arnis", 20, 1, 1], ["paltik", 9, 1, 1], ["plank", 80, 1, 3], ["nails", 80, 5, 20], ["hammer", 40, 1, 1], ["lockpick", 20, 1, 2], ["bat", 30, 1, 1], ["pistol", 7, 1, 1],
		["ammo_9mm", 30, 5, 15], ["pipe", 30, 1, 1], ["crowbar", 20, 1, 1], ["shovel", 30, 1, 1], ["matches", 40, 1, 4], ["machete", 10, 1, 1], ["shotgun", 7, 1, 1], ["ammo_shell", 30, 3, 8], ["fuel_can_empty", 50, 1, 1], ["generator", 10, 1, 1], ["boots", 20, 1, 1], ["cargo_pants", 20, 1, 1], ["tool_belt", 20, 1, 1], ["salakot", 20, 1, 1], ["hiking_pack", 10, 1, 1],
		["duct_tape", 30, 1, 2], ["wire", 20, 1, 3], ["scrap_metal", 40, 1, 3], ["screwdriver", 20, 1, 1], ["saw", 10, 1, 1], ["rope", 10, 1, 1], ["hatchet", 10, 1, 1], ["sledgehammer", 10, 1, 1], ["golf_club", 10, 1, 1], ["work_pants", 10, 1, 1], ["sawed_off", 7, 1, 1], ["axe", 10, 1, 1], ["fuel_can", 10, 1, 1],
		["compact_smg", 2, 1, 1], ["improvised_rifle", 2, 1, 1], ["double_shotgun", 3, 1, 1], ["flare_gun", 3, 1, 1], ["flare", 20, 1, 3]],
	"living": [["arnis", 2, 1, 1], ["tirador", 1, 1, 1], ["kampilan", 2, 1, 1], ["crackers", 5, 1, 2], ["soda", 5, 1, 2], ["cloth", 5, 1, 3], ["bandage", 4, 1, 1],
		["cap", 2, 1, 1], ["tshirt", 3, 1, 1], ["raincoat", 1, 1, 1], ["belt_bag", 1, 1, 1], ["sando", 1, 1, 1],
		["chocolate_bar", 1, 1, 2], ["golf_club", 1, 1, 1], ["slippers", 1, 1, 1], ["hoodie", 1, 1, 1], ["kettle", 1, 1, 1]],
	"store": [["scope", 10, 1, 1], ["canned_beans", 160, 1, 4], ["water_bottle", 160, 1, 3], ["soda", 120, 1, 3], ["bandage", 80, 1, 3],
		["antibiotics", 40, 1, 1], ["plank", 30, 1, 3], ["nails", 30, 5, 20], ["pistol", 6, 1, 1], ["ammo_9mm", 30, 5, 20], ["rifle", 5, 1, 1], ["ammo_rifle", 20, 3, 10], ["ammo_shell", 10, 3, 8], ["pipe", 20, 1, 1], ["sword", 10, 1, 1],
		["jacket", 20, 1, 1], ["raincoat", 20, 1, 1], ["leather_jacket", 10, 1, 1], ["splint", 20, 1, 1],
		["fuel_can_empty", 20, 1, 1], ["seed_potato", 20, 2, 4], ["bread", 60, 1, 2], ["cargo_pants", 20, 1, 1], ["belt", 20, 1, 1], ["belt_bag", 20, 1, 1], ["sling_bag", 20, 1, 1], ["hiking_pack", 10, 1, 1], ["barong", 10, 1, 1], ["sando", 20, 1, 1], ["basketball_jersey", 10, 1, 1], ["jersey_shorts", 10, 1, 1],
		["canned_sardines", 60, 1, 3], ["canned_meat", 40, 1, 2], ["instant_noodles", 60, 1, 4], ["chocolate_bar", 60, 1, 3], ["juice_box", 40, 1, 3], ["energy_drink", 40, 1, 2], ["duct_tape", 20, 1, 2], ["golf_club", 10, 1, 1], ["revolver", 5, 1, 1], ["slippers", 10, 1, 1],
		["heavy_pistol", 2, 1, 1], ["compact_pistol", 2, 1, 1], ["vintage_smg", 1, 1, 1], ["bolt_rifle", 1, 1, 1], ["double_shotgun", 2, 1, 1], ["pump_shotgun", 1, 1, 1], ["crossbow", 3, 1, 1], ["flare_gun", 3, 1, 1], ["flare", 20, 1, 3], ["bolt", 20, 2, 6], ["kettle", 30, 1, 1]],
	"cart": [["crackers", 4, 1, 1], ["soda", 4, 1, 1], ["water_bottle", 3, 1, 1], ["bread", 2, 1, 1], ["cloth", 2, 1, 1], ["matches", 1, 1, 2],
		["banana", 2, 1, 2], ["chocolate_bar", 2, 1, 2], ["juice_box", 1, 1, 1], ["instant_noodles", 2, 1, 2], ["canned_sardines", 2, 1, 2], ["sando", 1, 1, 1], ["slippers", 1, 1, 1]],
	"trunk": [["stone", 2, 2, 5], ["fuel_can", 1, 1, 1], ["shovel", 1, 1, 1], ["matches", 3, 1, 3], ["fuel_can_empty", 4, 1, 1], ["cloth", 4, 1, 3], ["plank", 3, 1, 2], ["nails", 3, 5, 12],
		["canned_beans", 3, 1, 2], ["water_bottle", 3, 1, 2], ["bandage", 4, 1, 1],
		["duct_tape", 2, 1, 1], ["rope", 2, 1, 1], ["screwdriver", 1, 1, 1], ["golf_club", 1, 1, 1], ["duffel_bag", 1, 1, 1], ["energy_drink", 1, 1, 1], ["canned_sardines", 1, 1, 2]],
	"pharmacy": [["bandage", 48, 1, 4], ["antibiotics", 32, 1, 2], ["rehydration_salts", 16, 1, 3], ["splint", 8, 1, 2], ["water_bottle", 5, 1, 2],
		["cloth", 3, 1, 2], ["soda", 2, 1, 1],
		["stomach_pills", 10, 1, 3], ["penicillin", 4, 1, 1], ["trauma_kit", 2, 1, 1]],
	"hardware": [["stone", 3, 3, 10], ["flashlight", 3, 1, 1], ["bolo", 4, 1, 1], ["plank", 20, 1, 4], ["nails", 20, 5, 25], ["hammer", 12, 1, 1], ["lockpick", 4, 1, 2], ["pipe", 4, 1, 1], ["crowbar", 3, 1, 1], ["shovel", 3, 1, 1], ["matches", 8, 1, 4], ["fuel_can_empty", 5, 1, 1],
		["generator", 2, 1, 1], ["barricade_kit", 4, 1, 1], ["wall_kit", 2, 1, 1], ["boots", 2, 1, 1], ["cargo_pants", 2, 1, 1], ["tool_belt", 3, 1, 1],
		["duct_tape", 8, 1, 3], ["wire", 8, 1, 4], ["scrap_metal", 10, 1, 4], ["screwdriver", 6, 1, 1], ["saw", 6, 1, 1], ["rope", 6, 1, 2], ["hatchet", 2, 1, 1], ["sledgehammer", 1, 1, 1], ["work_pants", 2, 1, 1], ["rubber_boots", 2, 1, 1], ["work_vest", 2, 1, 1], ["pitchfork", 1, 1, 1], ["axe", 1, 1, 1], ["kettle", 5, 1, 1]],
	"restaurant": [["raw_chicken", 6, 1, 3], ["raw_potato", 6, 1, 3], ["bread", 5, 1, 2], ["canned_beans", 6, 1, 3],
		["soda", 6, 1, 3], ["water_bottle", 5, 1, 2], ["knife", 3, 1, 1], ["crackers", 3, 1, 2],
		["raw_fish", 4, 1, 3], ["frying_pan", 2, 1, 1], ["banana", 2, 1, 3]],
	"supermarket": [["canned_beans", 20, 1, 4], ["crackers", 16, 1, 3], ["bread", 10, 1, 2], ["water_bottle", 16, 1, 3],
		["soda", 16, 1, 3], ["raw_potato", 6, 1, 3], ["seed_potato", 2, 2, 4], ["bandage", 4, 1, 2], ["tshirt", 2, 1, 1], ["cloth", 2, 1, 2],
		["canned_sardines", 8, 1, 4], ["canned_meat", 6, 1, 3], ["instant_noodles", 10, 1, 5], ["banana", 6, 1, 4], ["chocolate_bar", 6, 1, 3], ["juice_box", 6, 1, 3], ["energy_drink", 4, 1, 2], ["raw_fish", 4, 1, 2]],
	"classroom": [["stone", 2, 2, 5], ["arnis", 3, 1, 1], ["tirador", 2, 1, 1], ["cloth", 4, 1, 2], ["crackers", 3, 1, 2], ["bandage", 4, 1, 1], ["cap", 2, 1, 1], ["tshirt", 3, 1, 1],
		["bat", 1, 1, 1], ["water_bottle", 2, 1, 1], ["school_backpack", 3, 1, 1], ["school_skirt", 2, 1, 1], ["school_trousers", 2, 1, 1], ["basketball_jersey", 1, 1, 1],
		["juice_box", 2, 1, 2], ["hoodie", 1, 1, 1], ["banana", 1, 1, 2]],
	"ward": [["bandage", 40, 1, 3], ["splint", 8, 1, 1], ["antibiotics", 20, 1, 1], ["rehydration_salts", 10, 1, 2], ["cloth", 4, 1, 2], ["water_bottle", 3, 1, 1],
		["stomach_pills", 6, 1, 2], ["penicillin", 4, 1, 1], ["trauma_kit", 2, 1, 1]],
	"warehouse": [["stone", 20, 3, 8], ["flashlight", 10, 1, 1], ["bolo", 20, 1, 1], ["plank", 120, 1, 4], ["nails", 120, 5, 20], ["fuel_can_empty", 30, 1, 1], ["cloth", 80, 1, 3], ["hammer", 40, 1, 1],
		["canned_beans", 30, 1, 3], ["water_bottle", 30, 1, 2], ["pipe", 20, 1, 1], ["crowbar", 20, 1, 1], ["shovel", 20, 1, 1], ["matches", 60, 1, 4], ["boots", 20, 1, 1], ["cargo_pants", 20, 1, 1],
		["generator", 20, 1, 1], ["barricade_kit", 20, 1, 1], ["tool_belt", 20, 1, 1],
		["duct_tape", 60, 1, 3], ["wire", 40, 1, 3], ["scrap_metal", 80, 1, 4], ["screwdriver", 40, 1, 1], ["saw", 20, 1, 1], ["rope", 60, 1, 2], ["sledgehammer", 10, 1, 1], ["work_vest", 20, 1, 1], ["work_pants", 20, 1, 1], ["rubber_boots", 20, 1, 1], ["duffel_bag", 10, 1, 1], ["fuel_can", 10, 1, 1],
		["vintage_smg", 1, 1, 1], ["assault_rifle", 1, 1, 1], ["military_rifle", 1, 1, 1], ["marksman_rifle", 1, 1, 1], ["light_mg", 1, 1, 1], ["crossbow", 3, 1, 1], ["flare_gun", 2, 1, 1], ["flare", 10, 1, 3], ["bolt", 10, 2, 6]],
	"police": [["lockpick", 30, 1, 3], ["scope", 40, 1, 1], ["ext_mag", 40, 1, 1], ["gun_sling", 40, 1, 1], ["paltik", 15, 1, 1], ["balisong", 20, 1, 1], ["pistol", 30, 1, 1], ["ammo_9mm", 120, 5, 20], ["shotgun", 12, 1, 1], ["ammo_shell", 40, 3, 8], ["rifle", 12, 1, 1],
		["ammo_rifle", 20, 3, 8], ["bandage", 60, 1, 2], ["leather_jacket", 20, 1, 1], ["boots", 20, 1, 1], ["cap", 20, 1, 1],
		["water_bottle", 20, 1, 1], ["knife", 20, 1, 1],
		["nightstick", 30, 1, 1], ["revolver", 15, 1, 1], ["carbine", 12, 1, 1], ["work_vest", 20, 1, 1], ["trauma_kit", 10, 1, 1],
		["heavy_pistol", 8, 1, 1], ["compact_pistol", 8, 1, 1], ["compact_smg", 6, 1, 1], ["tactical_smg", 4, 1, 1], ["assault_rifle", 3, 1, 1], ["compact_rifle", 3, 1, 1], ["military_rifle", 1, 1, 1], ["marksman_rifle", 2, 1, 1], ["bolt_rifle", 3, 1, 1], ["pump_shotgun", 9, 1, 1], ["light_mg", 1, 1, 1], ["flare", 30, 1, 3]],
	"church": [["cloth", 4, 1, 2], ["bread", 3, 1, 2], ["water_bottle", 3, 1, 1], ["bandage", 4, 1, 1], ["crackers", 3, 1, 2], ["tshirt", 2, 1, 1],
		["long_sleeve", 1, 1, 1], ["canned_sardines", 1, 1, 2]],
	"office": [["kampilan", 1, 1, 1], ["cloth", 3, 1, 2], ["crackers", 3, 1, 2], ["soda", 4, 1, 2], ["water_bottle", 3, 1, 2], ["bandage", 4, 1, 1],
		["cap", 2, 1, 1], ["jacket", 2, 1, 1], ["sling_bag", 1, 1, 1], ["barong", 2, 1, 1], ["belt", 1, 1, 1],
		["energy_drink", 2, 1, 2], ["chocolate_bar", 2, 1, 2], ["long_sleeve", 1, 1, 1]],
	# What a dead zombie had on it (loot_extras.gd): by what it wore, "body" for the rest. Ammunition is rare.
	"body": [["matches", 4, 1, 3], ["cloth", 4, 1, 1], ["crackers", 3, 1, 1], ["bandage", 4, 1, 1], ["water_bottle", 2, 1, 1], ["soda", 2, 1, 1], ["stone", 1, 1, 3], ["ammo_9mm", 1, 1, 3]],
	"body_vendor": [["bread", 4, 1, 1], ["crackers", 4, 1, 2], ["soda", 4, 1, 1], ["matches", 2, 1, 3]],
	"body_driver": [["matches", 4, 1, 4], ["soda", 2, 1, 1], ["nails", 2, 2, 6], ["water_bottle", 2, 1, 1]],
	"body_student": [["crackers", 4, 1, 1], ["water_bottle", 3, 1, 1], ["bandage", 2, 1, 1], ["stone", 2, 1, 4]],
	"body_nurse": [["bandage", 12, 1, 2], ["rehydration_salts", 3, 1, 1], ["antibiotics", 2, 1, 1]],
	"body_police": [["ammo_9mm", 3, 2, 6], ["bandage", 6, 1, 1], ["matches", 3, 1, 2], ["ammo_shell", 1, 1, 3]],
}

## Building tags (from the template) add these entries to the pool of every container in that building.
const TAG_LOOT := {
	"high_value": [["pistol", 4, 1, 1], ["revolver", 3, 1, 1], ["shotgun", 3, 1, 1], ["carbine", 2, 1, 1], ["tactical_smg", 1, 1, 1], ["ammo_9mm", 10, 8, 20],
		["ammo_shell", 5, 3, 8], ["ammo_rifle", 3, 3, 8], ["machete", 4, 1, 1], ["crowbar", 3, 1, 1], ["axe", 2, 1, 1],
		["antibiotics", 10, 1, 2], ["bandage", 10, 1, 3], ["splint", 4, 1, 1], ["penicillin", 5, 1, 1], ["trauma_kit", 5, 1, 1]],
	"medical": [["bandage", 12, 1, 3], ["antibiotics", 6, 1, 1], ["rehydration_salts", 3, 1, 2], ["splint", 2, 1, 1]],
	"food": [["canned_beans", 6, 1, 3], ["crackers", 4, 1, 2], ["water_bottle", 4, 1, 2]],
	"hardware": [["plank", 5, 1, 3], ["nails", 5, 5, 15], ["hammer", 2, 1, 1]],
	"police": [["pistol", 2, 1, 1], ["ammo_9mm", 3, 5, 12]],
	"farm": [["bolo", 4, 1, 1], ["seed_potato", 6, 2, 5], ["shovel", 3, 1, 1], ["matches", 2, 1, 3], ["raw_potato", 3, 1, 3], ["plank", 3, 1, 2], ["hammer", 1, 1, 1], ["salakot", 3, 1, 1],
		["hatchet", 2, 1, 1], ["pitchfork", 3, 1, 1], ["rubber_boots", 3, 1, 1], ["rope", 2, 1, 2], ["banana", 3, 2, 5], ["kettle", 3, 1, 1]],
}
