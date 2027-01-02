extends Node
## Autoload "ItemDB": item, loot-table, recipe and cooking data. Plain dictionaries, editable without the editor.
## Item types: food, drink, medical, melee, firearm, ammo, tool, material, kit, clothing, seed, fuel.
## Optional keys: "spoil" (game hours until rotten), "raw" (eating it hurts), "treat" ("wound"/"fracture"),
## clothing: "slot" (head/torso/legs/feet/belt/back), "warmth", "protect", "rain" (waterproof), "style" (how it
## is drawn, see character_data), "carry" (kg more carried while worn), "tear" (cloth it tears into),
## "layer" (a top worn over another: "mid" or "outer", see wear_slot).

const VehicleDB := preload("res://scripts/vehicle_db.gd")

var _key_info := {}  # key item id -> item data (keys are made up per vehicle)
const ITEMS := {
	# --- food and drink
	"canned_beans": {"name": "Canned beans", "type": "food", "weight": 0.5, "stack": 8, "hunger": 35.0, "color": "#c98a2b"},
	"crackers": {"name": "Crackers", "type": "food", "weight": 0.2, "stack": 8, "hunger": 18.0, "color": "#d8b46a"},
	"bread": {"name": "Bread", "type": "food", "weight": 0.4, "stack": 8, "hunger": 25.0, "spoil": 96.0, "color": "#c9a063"},
	"raw_chicken": {"name": "Raw chicken", "type": "food", "weight": 0.6, "stack": 8, "hunger": 12.0, "spoil": 24.0, "raw": true, "color": "#e8b4a0"},
	"cooked_chicken": {"name": "Cooked chicken", "type": "food", "weight": 0.5, "stack": 8, "hunger": 50.0, "spoil": 48.0, "color": "#b5651d"},
	"raw_potato": {"name": "Potato", "type": "food", "weight": 0.3, "stack": 8, "hunger": 6.0, "spoil": 120.0, "color": "#b58b4c"},
	"baked_potato": {"name": "Baked potato", "type": "food", "weight": 0.3, "stack": 8, "hunger": 30.0, "spoil": 72.0, "color": "#d9a441"},
	"warm_beans": {"name": "Warm beans", "type": "food", "weight": 0.5, "stack": 8, "hunger": 42.0, "thirst": 10.0, "spoil": 24.0, "color": "#a35a1b"},
	"water_bottle": {"name": "Water bottle", "type": "drink", "weight": 0.5, "stack": 9, "thirst": 40.0, "color": "#5aa9e6"},
	"soda": {"name": "Soda", "type": "drink", "weight": 0.4, "stack": 6, "thirst": 22.0, "hunger": 5.0, "color": "#c0392b"},
	"canned_sardines": {"name": "Canned sardines", "type": "food", "weight": 0.25, "stack": 8, "hunger": 28.0, "color": "#a8452f"},
	"canned_meat": {"name": "Canned meat", "type": "food", "weight": 0.4, "stack": 8, "hunger": 40.0, "color": "#3f5a8a"},
	"instant_noodles": {"name": "Instant noodles", "type": "food", "weight": 0.1, "stack": 10, "hunger": 22.0, "color": "#d98c2b"},
	"banana": {"name": "Banana", "type": "food", "weight": 0.15, "stack": 8, "hunger": 12.0, "color": "#d9b93b", "thirst": 5.0, "spoil": 72.0},
	"chocolate_bar": {"name": "Chocolate bar", "type": "food", "weight": 0.1, "stack": 10, "hunger": 14.0, "color": "#5a3322"},
	"raw_fish": {"name": "Raw fish", "type": "food", "weight": 0.5, "stack": 8, "hunger": 10.0, "color": "#8fa3ad", "spoil": 24.0, "raw": true},
	"cooked_fish": {"name": "Cooked fish", "type": "food", "weight": 0.4, "stack": 8, "hunger": 40.0, "color": "#a9713a", "spoil": 48.0},
	"juice_box": {"name": "Juice box", "type": "drink", "weight": 0.25, "stack": 9, "hunger": 4.0, "color": "#d9762b", "thirst": 25.0},
	"energy_drink": {"name": "Energy drink", "type": "drink", "weight": 0.35, "stack": 6, "thirst": 28.0, "color": "#3d8f5a"},
	# --- medical
	"bandage": {"name": "Bandage", "type": "medical", "weight": 0.1, "stack": 24, "treat": "wound", "color": "#eeeeee"},
	"splint": {"name": "Splint", "type": "medical", "weight": 0.3, "stack": 9, "treat": "fracture", "seconds": 6.0, "color": "#c8b08a"},
	"antibiotics": {"name": "Antibiotics", "type": "medical", "weight": 0.1, "stack": 8, "cure_infection": true, "cure_sick_too": true, "color": "#e9a8d0"},
	"rehydration_salts": {"name": "Rehydration salts", "type": "medical", "weight": 0.1, "stack": 10, "cure_sick": true, "thirst": 15.0, "color": "#9ad0e9"},
	"penicillin": {"name": "Penicillin", "type": "medical", "weight": 0.1, "stack": 8, "cure_infection": true, "cure_sick_too": true, "color": "#b9d6a0"},
	"stomach_pills": {"name": "Stomach pills", "type": "medical", "weight": 0.1, "stack": 10, "cure_sick": true, "color": "#d9c98a"},
	"trauma_kit": {"name": "Trauma kit", "type": "medical", "weight": 1.0, "stack": 4, "treat_all": true, "seconds": 15.0, "color": "#7a3b35"},
	# --- materials and tools
	"cloth": {"name": "Cloth", "type": "material", "weight": 0.1, "stack": 20, "color": "#9aa0a6"},
	"plank": {"name": "Plank", "type": "material", "weight": 1.0, "stack": 20, "color": "#a47148"},
	"nails": {"name": "Nails", "type": "material", "weight": 0.02, "stack": 80, "color": "#777777"},
	"hammer": {"name": "Hammer", "type": "tool", "weight": 1.0, "stack": 1, "color": "#555555"},
	"lockpick": {"name": "Lock pick", "type": "tool", "weight": 0.05, "stack": 5, "color": "#8c949c"},
	"matches": {"name": "Matches", "type": "tool", "weight": 0.05, "stack": 20, "color": "#d35400"},
	"fuel_can": {"name": "Fuel can (10 L)", "type": "fuel", "weight": 8.0, "stack": 1, "color": "#c0392b"},
	"fuel_can_empty": {"name": "Empty fuel can", "type": "fuel", "weight": 0.8, "stack": 1, "color": "#7a4a42"},
	"seed_potato": {"name": "Potato seeds", "type": "seed", "weight": 0.02, "stack": 20, "crop": "potato", "color": "#8a6d3b"},
	"duct_tape": {"name": "Duct tape", "type": "material", "weight": 0.2, "stack": 10, "color": "#8c9196"},
	"rope": {"name": "Rope", "type": "material", "weight": 0.8, "stack": 5, "color": "#a98a4a"},
	"scrap_metal": {"name": "Scrap metal", "type": "material", "weight": 0.5, "stack": 20, "color": "#6f7478"},
	"wire": {"name": "Wire", "type": "material", "weight": 0.1, "stack": 20, "color": "#a3802c"},
	"saw": {"name": "Saw", "type": "tool", "weight": 0.8, "stack": 1, "color": "#949b9e"},
	"screwdriver": {"name": "Screwdriver", "type": "tool", "weight": 0.2, "stack": 5, "color": "#b8862f"},
	# --- weapons
	# class: blunt = short wide swing, blade/sword = longer narrower swing. arc = swing half-angle (rad).
	# cooldown = seconds between attacks, targets = zombies one swing can hit.
	# Ranged: spread = base cone half-angle (rad), move_spread = added while moving, recoil = added per shot.
	"pipe": {"name": "Lead pipe", "type": "melee", "class": "blunt", "weight": 1.5, "stack": 1, "damage": 28, "range": 1.7, "arc": 1.1, "cooldown": 0.55, "targets": 2, "noise": 5.0, "stamina": 8, "durability": 100, "wear": 4, "color": "#7d8590"},
	"bat": {"name": "Baseball bat", "type": "melee", "class": "blunt", "weight": 2.0, "stack": 1, "damage": 35, "range": 1.8, "arc": 1.1, "cooldown": 0.65, "targets": 2, "noise": 6.0, "stamina": 10, "durability": 100, "wear": 3, "color": "#b5834a"},
	"crowbar": {"name": "Crowbar", "type": "melee", "class": "blunt", "weight": 1.8, "stack": 1, "damage": 29, "range": 1.7, "arc": 1.1, "cooldown": 0.6, "targets": 2, "noise": 5.0, "stamina": 8, "durability": 100, "wear": 4, "color": "#8a2f2f"},
	"shovel": {"name": "Shovel", "type": "melee", "class": "blunt", "weight": 2.2, "stack": 1, "damage": 25, "range": 2.0, "arc": 0.9, "cooldown": 0.75, "targets": 1, "noise": 5.0, "stamina": 10, "durability": 100, "wear": 3, "color": "#6e5b43"},
	"axe": {"name": "Axe", "type": "melee", "class": "blade", "weight": 2.2, "stack": 1, "damage": 44, "range": 1.9, "arc": 0.8, "cooldown": 0.75, "targets": 1, "noise": 6.0, "stamina": 10, "durability": 100, "wear": 4, "color": "#8a5a3a"},
	"knife": {"name": "Knife", "type": "melee", "class": "blade", "weight": 0.5, "stack": 1, "damage": 20, "range": 1.6, "arc": 0.45, "cooldown": 0.35, "targets": 1, "noise": 3.0, "stamina": 5, "durability": 100, "wear": 2, "color": "#c8c8d0"},
	"machete": {"name": "Machete", "type": "melee", "class": "blade", "weight": 1.0, "stack": 1, "damage": 38, "range": 2.1, "arc": 0.55, "cooldown": 0.55, "targets": 1, "noise": 4.0, "stamina": 7, "durability": 100, "wear": 3, "color": "#9fb0a0"},
	"sword": {"name": "Sword", "type": "melee", "class": "sword", "weight": 1.5, "stack": 1, "damage": 50, "range": 2.5, "arc": 0.5, "cooldown": 0.6, "targets": 2, "noise": 4.0, "stamina": 9, "durability": 100, "wear": 2, "color": "#d8dce8"},
	"pistol": {"name": "Pistol", "type": "firearm", "class": "pistol", "weight": 1.0, "stack": 1, "damage": 35, "range": 14.0, "cooldown": 0.4, "spread": 0.07, "move_spread": 0.16, "recoil": 0.09, "noise": 30.0, "ammo": "ammo_9mm", "mag": 12, "reload": 1.6, "settle_spread": 0.10, "settle": 0.9, "full_to": 5.0, "far_damage": 0.5, "durability": 100, "wear": 3, "color": "#333344"},
	"rifle": {"name": "Hunting rifle", "type": "firearm", "class": "rifle", "weight": 3.5, "stack": 1, "damage": 70, "range": 24.0, "cooldown": 0.95, "spread": 0.03, "move_spread": 0.09, "recoil": 0.14, "noise": 45.0, "ammo": "ammo_rifle", "mag": 5, "reload": 2.4, "settle_spread": 0.12, "settle": 1.4, "full_to": 12.0, "far_damage": 0.7, "durability": 100, "wear": 3, "color": "#5b4a38"},
	"shotgun": {"name": "Shotgun", "type": "firearm", "class": "shotgun", "weight": 3.0, "stack": 1, "damage": 18, "range": 9.0, "cooldown": 1.0, "spread": 0.34, "move_spread": 0.08, "recoil": 0.10, "pellets": 6, "noise": 40.0, "ammo": "ammo_shell", "mag": 6, "reload": 3.0, "settle_spread": 0.06, "settle": 0.7, "full_to": 3.0, "far_damage": 0.3, "durability": 100, "wear": 3, "color": "#44382c"},
	"revolver": {"name": "Revolver", "type": "firearm", "class": "pistol", "weight": 1.1, "stack": 1, "damage": 45, "range": 14.0, "cooldown": 0.7, "spread": 0.07, "move_spread": 0.16, "recoil": 0.12, "noise": 35.0, "ammo": "ammo_9mm", "mag": 6, "reload": 2.8, "settle_spread": 0.1, "settle": 0.9, "full_to": 5.0, "far_damage": 0.5, "durability": 100, "wear": 2, "color": "#4a4d52"},
	"carbine": {"name": "Carbine", "type": "firearm", "class": "rifle", "weight": 2.6, "stack": 1, "damage": 40, "range": 18.0, "cooldown": 0.5, "spread": 0.05, "move_spread": 0.11, "recoil": 0.08, "noise": 35.0, "ammo": "ammo_9mm", "mag": 15, "reload": 2.2, "settle_spread": 0.11, "settle": 1.1, "full_to": 8.0, "far_damage": 0.6, "durability": 100, "wear": 3, "color": "#3a3f38"},
	"sawed_off": {"name": "Sawed-off shotgun", "type": "firearm", "class": "shotgun", "weight": 2.0, "stack": 1, "damage": 18, "range": 6.0, "cooldown": 0.8, "spread": 0.5, "move_spread": 0.08, "recoil": 0.16, "pellets": 7, "noise": 40.0, "ammo": "ammo_shell", "mag": 2, "reload": 2.0, "settle_spread": 0.06, "settle": 0.5, "full_to": 2.5, "far_damage": 0.25, "durability": 100, "wear": 3, "color": "#5a4030"},
	"hatchet": {"name": "Hatchet", "type": "melee", "class": "blade", "weight": 1.0, "stack": 1, "damage": 30, "range": 1.6, "arc": 0.7, "cooldown": 0.55, "targets": 1, "noise": 4.0, "stamina": 7, "durability": 100, "wear": 3, "color": "#8a5a3a"},
	"frying_pan": {"name": "Frying pan", "type": "melee", "class": "blunt", "weight": 1.2, "stack": 1, "damage": 22, "range": 1.5, "arc": 1.0, "cooldown": 0.6, "targets": 1, "noise": 8.0, "stamina": 7, "durability": 100, "wear": 4, "color": "#3a3a3e"},
	"golf_club": {"name": "Golf club", "type": "melee", "class": "blunt", "weight": 0.6, "stack": 1, "damage": 24, "range": 2.0, "arc": 1.0, "cooldown": 0.55, "targets": 1, "noise": 4.0, "stamina": 7, "durability": 100, "wear": 6, "color": "#b4bac0"},
	"sledgehammer": {"name": "Sledgehammer", "type": "melee", "class": "blunt", "weight": 5.0, "stack": 1, "damage": 52, "range": 1.8, "arc": 1.1, "cooldown": 1.1, "targets": 2, "knockdown": 1.0, "noise": 8.0, "stamina": 10, "durability": 100, "wear": 2, "color": "#5d6166"},
	"nightstick": {"name": "Police baton", "type": "melee", "class": "blunt", "weight": 0.7, "stack": 1, "damage": 24, "range": 1.6, "arc": 1.0, "cooldown": 0.4, "targets": 1, "noise": 3.0, "stamina": 5, "durability": 100, "wear": 2, "color": "#27272a"},
	"pitchfork": {"name": "Pitchfork", "type": "melee", "class": "polearm", "weight": 2.0, "stack": 1, "damage": 28, "range": 2.8, "arc": 0.35, "cooldown": 0.85, "targets": 1, "noise": 4.0, "stamina": 9, "durability": 100, "wear": 3, "close": 1.3, "close_damage": 0.5, "color": "#74705f"},
	# --- Filipino weapons. close: nearer than this (m) it does close_damage of its damage. mag 0: fed from the bag. jam: share of pulls that fail.
	"arnis": {"name": "Fighting stick", "type": "melee", "class": "blunt", "stack": 1, "durability": 100, "weight": 0.6, "damage": 22, "range": 1.7, "arc": 1.0, "cooldown": 0.35, "targets": 1, "noise": 3.0, "stamina": 5, "wear": 3, "color": "#b9964f"},
	"balisong": {"name": "Butterfly knife", "type": "melee", "class": "blade", "stack": 1, "durability": 100, "weight": 0.2, "damage": 22, "range": 1.25, "arc": 0.45, "cooldown": 0.35, "targets": 1, "noise": 2.0, "stamina": 5, "wear": 2, "color": "#b8902f"},
	"bolo": {"name": "Cleaver", "type": "melee", "class": "blade", "stack": 1, "durability": 100, "weight": 1.0, "damage": 40, "range": 1.9, "arc": 0.6, "cooldown": 0.55, "targets": 1, "noise": 4.0, "stamina": 8, "wear": 4, "color": "#aeb6ba"},
	"sibat": {"name": "Spear", "type": "melee", "class": "polearm", "stack": 1, "durability": 100, "weight": 1.6, "damage": 34, "range": 3.0, "arc": 0.35, "cooldown": 0.8, "targets": 1, "noise": 3.0, "stamina": 8, "wear": 2, "close": 1.3, "close_damage": 0.5, "color": "#b9964f"},
	"kampilan": {"name": "Greatsword", "type": "melee", "class": "sword", "stack": 1, "durability": 100, "weight": 2.4, "damage": 68, "range": 2.4, "arc": 0.6, "cooldown": 0.75, "targets": 2, "noise": 4.0, "stamina": 16, "wear": 3, "rare": 0.2, "color": "#aeb6ba"},
	"tirador": {"name": "Slingshot", "type": "firearm", "class": "sling", "stack": 1, "durability": 100, "weight": 0.2, "damage": 14, "range": 9.0, "cooldown": 0.9, "spread": 0.06, "move_spread": 0.08, "recoil": 0.02, "noise": 2.0, "lure": 9.0, "ammo": "stone", "mag": 0, "settle_spread": 0.08, "settle": 0.9, "full_to": 4.0, "far_damage": 0.5, "wear": 3, "color": "#8a5f38"},
	"sumpit": {"name": "Blowgun", "type": "firearm", "class": "blowgun", "stack": 1, "durability": 100, "weight": 0.5, "damage": 10, "range": 8.0, "cooldown": 1.2, "spread": 0.04, "move_spread": 0.08, "recoil": 0.01, "noise": 1.0, "ammo": "dart", "mag": 0, "settle_spread": 0.08, "settle": 1.0, "full_to": 4.0, "far_damage": 0.6, "wear": 3, "color": "#b9964f"},
	"paltik": {"name": "Homemade pistol", "type": "firearm", "class": "pistol", "stack": 1, "durability": 100, "weight": 1.1, "damage": 32, "range": 11.0, "cooldown": 0.55, "spread": 0.10, "move_spread": 0.15, "recoil": 0.13, "noise": 30.0, "ammo": "ammo_9mm", "mag": 6, "reload": 2.6, "jam": 0.08, "settle_spread": 0.12, "settle": 1.0, "full_to": 4.0, "far_damage": 0.5, "wear": 3, "color": "#6b6259"},
	# --- more guns
	"heavy_pistol": {"name": "Heavy pistol", "type": "firearm", "class": "pistol", "stack": 1, "durability": 100, "weight": 1.6, "damage": 55, "range": 15.0, "cooldown": 0.8, "spread": 0.07, "move_spread": 0.18, "recoil": 0.16, "noise": 40.0, "ammo": "ammo_9mm", "mag": 7, "reload": 1.9, "settle_spread": 0.1, "settle": 1.1, "full_to": 6.0, "far_damage": 0.55, "wear": 3, "color": "#5d6166"},
	"compact_pistol": {"name": "Compact pistol", "type": "firearm", "class": "pistol", "stack": 1, "durability": 100, "weight": 0.6, "damage": 28, "range": 11.0, "cooldown": 0.3, "spread": 0.09, "move_spread": 0.12, "recoil": 0.07, "noise": 24.0, "ammo": "ammo_9mm", "mag": 8, "reload": 1.1, "settle_spread": 0.09, "settle": 0.6, "full_to": 4.0, "far_damage": 0.45, "wear": 3, "color": "#3f3f46"},
	"compact_smg": {"name": "Compact SMG", "type": "firearm", "class": "smg", "stack": 1, "durability": 100, "weight": 1.8, "damage": 20, "range": 10.0, "cooldown": 0.1, "spread": 0.13, "move_spread": 0.12, "recoil": 0.06, "noise": 32.0, "ammo": "ammo_9mm", "mag": 20, "reload": 1.6, "settle_spread": 0.08, "settle": 0.6, "full_to": 4.0, "far_damage": 0.45, "wear": 8, "color": "#27272a"},
	"tactical_smg": {"name": "Tactical SMG", "type": "firearm", "class": "smg", "stack": 1, "durability": 100, "weight": 2.7, "damage": 26, "range": 14.0, "cooldown": 0.12, "spread": 0.08, "move_spread": 0.12, "recoil": 0.05, "noise": 28.0, "ammo": "ammo_9mm", "mag": 30, "reload": 1.9, "settle_spread": 0.09, "settle": 0.9, "full_to": 6.0, "far_damage": 0.55, "wear": 8, "color": "#4c5138"},
	"vintage_smg": {"name": "Vintage SMG", "type": "firearm", "class": "smg", "stack": 1, "durability": 100, "weight": 3.8, "damage": 30, "range": 12.0, "cooldown": 0.2, "spread": 0.11, "move_spread": 0.16, "recoil": 0.05, "noise": 36.0, "ammo": "ammo_9mm", "mag": 32, "reload": 3.0, "settle_spread": 0.1, "settle": 1.0, "full_to": 5.0, "far_damage": 0.5, "jam": 0.02, "wear": 6, "color": "#6e5b43"},
	"assault_rifle": {"name": "Assault rifle", "type": "firearm", "class": "rifle", "stack": 1, "durability": 100, "weight": 3.4, "damage": 48, "range": 20.0, "cooldown": 0.18, "spread": 0.06, "move_spread": 0.13, "recoil": 0.06, "noise": 45.0, "ammo": "ammo_rifle", "mag": 30, "reload": 2.4, "settle_spread": 0.1, "settle": 1.1, "full_to": 10.0, "far_damage": 0.65, "wear": 8, "color": "#33343a"},
	"compact_rifle": {"name": "Compact assault rifle", "type": "firearm", "class": "rifle", "stack": 1, "durability": 100, "weight": 2.7, "damage": 40, "range": 16.0, "cooldown": 0.15, "spread": 0.08, "move_spread": 0.1, "recoil": 0.07, "noise": 44.0, "ammo": "ammo_rifle", "mag": 25, "reload": 1.9, "settle_spread": 0.09, "settle": 0.8, "full_to": 7.0, "far_damage": 0.55, "wear": 8, "color": "#44484e"},
	"military_rifle": {"name": "Military assault rifle", "type": "firearm", "class": "rifle", "stack": 1, "durability": 100, "weight": 3.6, "damage": 55, "range": 23.0, "cooldown": 0.14, "spread": 0.04, "move_spread": 0.12, "recoil": 0.05, "noise": 46.0, "ammo": "ammo_rifle", "mag": 30, "reload": 2.0, "settle_spread": 0.09, "settle": 1.0, "full_to": 12.0, "far_damage": 0.7, "wear": 10, "color": "#4a5240"},
	"improvised_rifle": {"name": "Improvised assault rifle", "type": "firearm", "class": "rifle", "stack": 1, "durability": 100, "weight": 4.0, "damage": 42, "range": 14.0, "cooldown": 0.25, "spread": 0.12, "move_spread": 0.16, "recoil": 0.09, "noise": 46.0, "ammo": "ammo_rifle", "mag": 12, "reload": 3.2, "settle_spread": 0.12, "settle": 1.3, "full_to": 6.0, "far_damage": 0.5, "jam": 0.09, "wear": 4, "color": "#74462d"},
	"marksman_rifle": {"name": "Marksman rifle", "type": "firearm", "class": "rifle", "stack": 1, "durability": 100, "weight": 4.2, "damage": 75, "range": 28.0, "cooldown": 0.6, "spread": 0.025, "move_spread": 0.14, "recoil": 0.11, "noise": 45.0, "ammo": "ammo_rifle", "mag": 10, "reload": 2.6, "settle_spread": 0.12, "settle": 1.6, "full_to": 16.0, "far_damage": 0.75, "wear": 3, "color": "#5a5340"},
	"bolt_rifle": {"name": "Bolt-action rifle", "type": "firearm", "class": "rifle", "stack": 1, "durability": 100, "weight": 4.4, "damage": 105, "range": 30.0, "cooldown": 1.5, "spread": 0.02, "move_spread": 0.15, "recoil": 0.16, "noise": 50.0, "ammo": "ammo_rifle", "mag": 4, "reload": 3.2, "settle_spread": 0.14, "settle": 1.8, "full_to": 18.0, "far_damage": 0.8, "wear": 3, "color": "#7a5434"},
	"double_shotgun": {"name": "Double-barrel shotgun", "type": "firearm", "class": "shotgun", "stack": 1, "durability": 100, "weight": 3.2, "damage": 20, "range": 9.0, "cooldown": 0.3, "spread": 0.28, "move_spread": 0.08, "recoil": 0.12, "noise": 44.0, "ammo": "ammo_shell", "mag": 2, "reload": 2.2, "settle_spread": 0.06, "settle": 0.6, "full_to": 3.0, "far_damage": 0.3, "pellets": 7, "wear": 3, "color": "#8a5a3a"},
	"pump_shotgun": {"name": "Pump-action shotgun", "type": "firearm", "class": "shotgun", "stack": 1, "durability": 100, "weight": 3.4, "damage": 18, "range": 10.0, "cooldown": 0.85, "spread": 0.3, "move_spread": 0.08, "recoil": 0.1, "noise": 40.0, "ammo": "ammo_shell", "mag": 8, "reload": 3.6, "settle_spread": 0.06, "settle": 0.7, "full_to": 3.0, "far_damage": 0.3, "pellets": 8, "wear": 3, "color": "#35363a"},
	"light_mg": {"name": "Light machine gun", "type": "firearm", "class": "mg", "stack": 1, "durability": 100, "weight": 8.0, "damage": 45, "range": 22.0, "cooldown": 0.11, "spread": 0.09, "move_spread": 0.22, "recoil": 0.05, "noise": 50.0, "ammo": "ammo_rifle", "mag": 60, "reload": 5.0, "settle_spread": 0.1, "settle": 1.6, "full_to": 10.0, "far_damage": 0.65, "wear": 10, "color": "#3a3f38"},
	"improvised_mg": {"name": "Improvised machine gun", "type": "firearm", "class": "mg", "stack": 1, "durability": 100, "weight": 6.5, "damage": 24, "range": 13.0, "cooldown": 0.14, "spread": 0.15, "move_spread": 0.2, "recoil": 0.05, "noise": 42.0, "ammo": "ammo_9mm", "mag": 40, "reload": 4.5, "settle_spread": 0.1, "settle": 1.4, "full_to": 5.0, "far_damage": 0.45, "jam": 0.07, "wear": 5, "color": "#7f7060"},
	"crossbow": {"name": "Crossbow", "type": "firearm", "class": "crossbow", "stack": 1, "durability": 100, "weight": 3.0, "damage": 80, "range": 16.0, "cooldown": 1.0, "spread": 0.03, "move_spread": 0.1, "recoil": 0.03, "noise": 2.0, "ammo": "bolt", "mag": 1, "reload": 2.2, "settle_spread": 0.08, "settle": 1.2, "full_to": 8.0, "far_damage": 0.65, "wear": 3, "color": "#7a5434"},
	"flare_gun": {"name": "Flare gun", "type": "firearm", "class": "flare", "stack": 1, "durability": 100, "weight": 0.8, "damage": 30, "range": 14.0, "cooldown": 1.0, "spread": 0.06, "move_spread": 0.12, "recoil": 0.08, "noise": 18.0, "ammo": "flare", "mag": 1, "reload": 1.8, "settle_spread": 0.09, "settle": 0.9, "full_to": 6.0, "far_damage": 0.6, "lure": 35.0, "wear": 2, "color": "#c0552b"},
	"bolt": {"name": "Crossbow bolt", "type": "ammo", "weight": 0.05, "stack": 40, "color": "#9a7a48"},
	"flare": {"name": "Flare cartridge", "type": "ammo", "weight": 0.08, "stack": 20, "color": "#c0392b"},
	"stone": {"name": "Stone", "type": "ammo", "weight": 0.05, "stack": 40, "color": "#77736a", "throwable": true},
	"dart": {"name": "Blowgun dart", "type": "ammo", "weight": 0.01, "stack": 40, "color": "#cbb98d"},
	# --- gun attachments: "fits" lists the gun classes. One of each per gun, see Combat.attached.
	"suppressor": {"name": "Homemade suppressor", "type": "attachment", "weight": 0.3, "stack": 1, "fits": ["pistol", "smg", "rifle"], "color": "#5d6166"},
	"scope": {"name": "Scope", "type": "attachment", "weight": 0.4, "stack": 1, "fits": ["rifle", "crossbow"], "color": "#27272a", "rare": 0.4},
	"ext_mag": {"name": "Extended magazine", "type": "attachment", "weight": 0.2, "stack": 1, "fits": ["pistol", "smg", "rifle"], "color": "#35363a", "rare": 0.5},
	"flashlight": {"name": "Gun flashlight", "type": "attachment", "weight": 0.2, "stack": 1, "fits": ["pistol", "smg", "rifle", "shotgun", "mg", "crossbow"], "color": "#4c5138"},
	"gun_sling": {"name": "Rifle sling", "type": "attachment", "weight": 0.2, "stack": 1, "fits": ["rifle", "shotgun", "mg", "crossbow"], "color": "#8a7449"},
	"ammo_9mm": {"name": "9mm ammo", "type": "ammo", "weight": 0.03, "stack": 60, "color": "#d4af37"},
	"ammo_rifle": {"name": "Rifle rounds", "type": "ammo", "weight": 0.05, "stack": 60, "color": "#c9a227"},
	"ammo_shell": {"name": "Shotgun shells", "type": "ammo", "weight": 0.06, "stack": 60, "color": "#b03a2e"},
	# --- kits (placeable)
	"barricade_kit": {"name": "Barricade kit", "type": "kit", "weight": 2.0, "stack": 1, "action": "barricade", "color": "#8b5a2b"},
	"wall_kit": {"name": "Wall kit", "type": "kit", "weight": 3.0, "stack": 1, "action": "wall", "color": "#8b5a2b"},
	"rain_barrel_kit": {"name": "Rain barrel kit", "type": "kit", "weight": 3.0, "stack": 1, "action": "barrel", "color": "#3b6ea5"},
	"campfire_kit": {"name": "Campfire kit", "type": "kit", "weight": 2.0, "stack": 1, "action": "campfire", "color": "#d35400"},
	"workbench_kit": {"name": "Workbench kit", "type": "kit", "weight": 12.0, "stack": 1, "action": "workbench", "color": "#8b5a2b"},
	"repair_kit": {"name": "Repair kit", "type": "tool", "weight": 0.8, "stack": 9, "color": "#4f6d7a"},
	"first_aid_kit": {"name": "First aid kit", "type": "medical", "weight": 0.6, "stack": 9, "treat_all": true, "seconds": 10.0, "color": "#d9534f"},
	"water_bottle_empty": {"name": "Empty bottle", "type": "material", "weight": 0.05, "stack": 9, "color": "#9fc4dd"},
	"dirty_tap_water": {"name": "Dirty tap water", "type": "drink", "weight": 0.5, "stack": 9, "thirst": 35.0, "dirty": true, "sick": 0.05, "color": "#8a8456"},
	"dirty_water": {"name": "Dirty water", "type": "drink", "weight": 0.5, "stack": 9, "thirst": 35.0, "dirty": true, "color": "#7a6a45"},
	"crate_kit": {"name": "Storage crate kit", "type": "kit", "weight": 4.0, "stack": 1, "action": "crate", "color": "#8b5a2b"},
	"locker_kit": {"name": "Locker kit", "type": "kit", "weight": 10.0, "stack": 1, "action": "locker", "color": "#6b7b8c"},
	"generator": {"name": "Generator", "type": "kit", "weight": 8.0, "stack": 1, "action": "generator", "color": "#e67e22"},
	# --- clothing
	"tshirt": {"name": "T-shirt", "type": "clothing", "slot": "torso", "weight": 0.2, "stack": 1, "warmth": 0.12, "protect": 0.03, "durability": 30, "color": "#d6d6d6", "style": "tshirt", "tear": 2},
	"jacket": {"name": "Jacket", "type": "clothing", "slot": "torso", "layer": "outer", "weight": 0.9, "stack": 1, "warmth": 0.45, "protect": 0.2, "durability": 60, "color": "#3d5a80", "style": "jacket", "tear": 4},
	"leather_jacket": {"name": "Leather jacket", "type": "clothing", "slot": "torso", "layer": "outer", "weight": 1.5, "stack": 1, "warmth": 0.4, "protect": 0.5, "durability": 100, "color": "#3b2a20", "style": "jacket"},
	"raincoat": {"name": "Raincoat", "type": "clothing", "slot": "torso", "layer": "outer", "weight": 0.6, "stack": 1, "warmth": 0.25, "protect": 0.1, "rain": true, "durability": 50, "color": "#e0b020", "style": "hoodie"},
	"jeans": {"name": "Jeans", "type": "clothing", "slot": "legs", "weight": 0.6, "stack": 1, "warmth": 0.2, "protect": 0.2, "durability": 60, "color": "#2f4a7a", "style": "jeans", "tear": 3},
	"cargo_pants": {"name": "Cargo pants", "type": "clothing", "slot": "legs", "weight": 0.7, "stack": 1, "warmth": 0.25, "protect": 0.25, "durability": 70, "color": "#5a5a3a", "style": "cargo", "tear": 3},
	"sneakers": {"name": "Sneakers", "type": "clothing", "slot": "feet", "weight": 0.5, "stack": 1, "warmth": 0.1, "protect": 0.05, "durability": 50, "color": "#eeeeee", "style": "sneakers"},
	"boots": {"name": "Work boots", "type": "clothing", "slot": "feet", "weight": 1.0, "stack": 1, "warmth": 0.2, "protect": 0.3, "durability": 90, "color": "#4a3320", "style": "boots"},
	"beanie": {"name": "Beanie", "type": "clothing", "slot": "head", "weight": 0.1, "stack": 1, "warmth": 0.15, "protect": 0.0, "durability": 30, "color": "#a83232", "style": "beanie", "tear": 1},
	"cap": {"name": "Cap", "type": "clothing", "slot": "head", "weight": 0.1, "stack": 1, "warmth": 0.05, "protect": 0.05, "durability": 30, "color": "#2e6f40", "style": "cap", "tear": 1},
	"salakot": {"name": "Salakot", "type": "clothing", "slot": "head", "weight": 0.3, "stack": 1, "warmth": 0.05, "protect": 0.05, "rain": true, "durability": 40, "color": "#b9964f", "style": "salakot"},
	"sando": {"name": "Sando", "type": "clothing", "slot": "torso", "weight": 0.15, "stack": 1, "warmth": 0.05, "protect": 0.01, "durability": 30, "color": "#d6d6d6", "style": "sando", "tear": 1},
	"basketball_jersey": {"name": "Basketball jersey", "type": "clothing", "slot": "torso", "weight": 0.2, "stack": 1, "warmth": 0.06, "protect": 0.02, "durability": 30, "color": "#c59b34", "style": "jersey", "tear": 2},
	"barong": {"name": "Barong", "type": "clothing", "slot": "torso", "weight": 0.25, "stack": 1, "warmth": 0.1, "protect": 0.03, "durability": 30, "color": "#e2d9bd", "style": "barong", "tear": 2},
	"duster": {"name": "Duster", "type": "clothing", "slot": "torso", "weight": 0.25, "stack": 1, "warmth": 0.08, "protect": 0.02, "durability": 30, "color": "#b05a78", "style": "duster", "tear": 2},
	"jersey_shorts": {"name": "Jersey shorts", "type": "clothing", "slot": "legs", "weight": 0.2, "stack": 1, "warmth": 0.05, "protect": 0.02, "durability": 30, "color": "#c59b34", "style": "jersey_shorts", "tear": 1},
	"school_skirt": {"name": "School skirt", "type": "clothing", "slot": "legs", "weight": 0.3, "stack": 1, "warmth": 0.08, "protect": 0.03, "durability": 40, "color": "#26345c", "style": "school_skirt", "tear": 2},
	"school_trousers": {"name": "School trousers", "type": "clothing", "slot": "legs", "weight": 0.5, "stack": 1, "warmth": 0.15, "protect": 0.1, "durability": 50, "color": "#a89674", "style": "school_trousers", "tear": 3},
	"hoodie": {"name": "Hoodie", "type": "clothing", "slot": "torso", "layer": "mid", "weight": 0.7, "stack": 1, "warmth": 0.35, "protect": 0.12, "tear": 4, "durability": 50, "color": "#55606b", "style": "hoodie"},
	"long_sleeve": {"name": "Long-sleeved shirt", "type": "clothing", "slot": "torso", "weight": 0.3, "stack": 1, "warmth": 0.2, "protect": 0.06, "tear": 3, "durability": 35, "color": "#7a8a6a", "style": "long_sleeve"},
	"work_vest": {"name": "Work vest", "type": "clothing", "slot": "torso", "layer": "mid", "weight": 0.4, "stack": 1, "warmth": 0.1, "protect": 0.1, "tear": 2, "durability": 50, "color": "#d97a34", "style": "vest"},
	"work_pants": {"name": "Work pants", "type": "clothing", "slot": "legs", "weight": 0.8, "stack": 1, "warmth": 0.22, "protect": 0.3, "tear": 3, "durability": 80, "color": "#4a4a52", "style": "work"},
	"shorts": {"name": "Shorts", "type": "clothing", "slot": "legs", "weight": 0.25, "stack": 1, "warmth": 0.05, "protect": 0.03, "tear": 1, "durability": 30, "color": "#7a6a4a", "style": "shorts"},
	"rubber_boots": {"name": "Rubber boots", "type": "clothing", "slot": "feet", "weight": 0.9, "stack": 1, "warmth": 0.15, "protect": 0.25, "durability": 70, "color": "#2f4a3a", "style": "rubber_boots"},
	"slippers": {"name": "Slippers", "type": "clothing", "slot": "feet", "weight": 0.2, "stack": 1, "warmth": 0.02, "protect": 0.0, "durability": 20, "color": "#3f6f9a", "style": "slippers"},
	# --- belts and bags: one in the belt slot, one in the back slot
	"belt": {"name": "Belt", "type": "clothing", "slot": "belt", "weight": 0.2, "stack": 1, "carry": 2.0, "durability": 60, "color": "#3b2a1e", "style": "belt"},
	"belt_bag": {"name": "Belt bag", "type": "clothing", "slot": "belt", "weight": 0.2, "stack": 1, "carry": 3.0, "durability": 40, "color": "#33404f", "style": "belt_bag"},
	"tool_belt": {"name": "Tool belt", "type": "clothing", "slot": "belt", "weight": 0.5, "stack": 1, "carry": 4.0, "durability": 70, "color": "#8a6a45", "style": "tool_belt"},
	"sling_bag": {"name": "Sling bag", "type": "clothing", "slot": "back", "weight": 0.4, "stack": 1, "carry": 6.0, "durability": 50, "color": "#8a6a45", "style": "sling"},
	"school_backpack": {"name": "School backpack", "type": "clothing", "slot": "back", "weight": 0.7, "stack": 1, "carry": 12.0, "durability": 60, "color": "#3f6b52", "style": "backpack"},
	"hiking_pack": {"name": "Hiking pack", "type": "clothing", "slot": "back", "weight": 1.4, "stack": 1, "carry": 18.0, "durability": 90, "color": "#a8563a", "style": "hiking"},
	"duffel_bag": {"name": "Duffel bag", "type": "clothing", "slot": "back", "weight": 0.9, "stack": 1, "carry": 15.0, "durability": 70, "color": "#46524a", "style": "sling"},
}

const LOOT_TABLES := preload("res://scripts/loot_tables.gd")
const LOOT := LOOT_TABLES.LOOT
const TAG_LOOT := LOOT_TABLES.TAG_LOOT

## Recipes. "tool" is required in the inventory but not consumed ("" = none).
## Optional "skill": {skill name: minimum level}. "xp": skill that gains xp when crafted.
## "seconds": time to make one; a recipe without it takes the length of the "craft" move.
const RECIPES := [
	{"out": "sibat", "count": 1, "ins": {"plank": 2, "cloth": 1, "knife": 1}, "tool": "", "xp": "crafting", "seconds": 20.0},
	{"out": "sumpit", "count": 1, "ins": {"plank": 2, "cloth": 1}, "tool": "knife", "skill": {"crafting": 1}, "xp": "crafting", "seconds": 20.0},
	{"out": "dart", "seconds": 3.0, "count": 5, "ins": {"nails": 5, "cloth": 1}, "tool": "", "xp": "crafting"},
	{"out": "suppressor", "count": 1, "ins": {"water_bottle_empty": 1, "cloth": 3, "nails": 4}, "tool": "hammer", "skill": {"crafting": 2}, "xp": "crafting", "station": "workbench", "seconds": 8.0},
	{"out": "bolt", "seconds": 3.0, "count": 4, "ins": {"plank": 1, "nails": 4}, "tool": "knife", "xp": "crafting"},
	{"out": "crossbow", "count": 1, "ins": {"plank": 4, "wire": 3, "rope": 1, "nails": 4}, "tool": "saw", "skill": {"crafting": 2}, "xp": "crafting", "station": "workbench", "seconds": 20.0},
	{"out": "improvised_rifle", "count": 1, "ins": {"pipe": 2, "scrap_metal": 8, "duct_tape": 2, "wire": 3, "plank": 2}, "tool": "hammer", "skill": {"crafting": 3}, "xp": "crafting", "station": "workbench", "seconds": 20.0},
	{"out": "improvised_mg", "count": 1, "ins": {"pipe": 3, "scrap_metal": 12, "duct_tape": 3, "wire": 5, "plank": 3}, "tool": "screwdriver", "skill": {"crafting": 4}, "xp": "crafting", "station": "workbench", "seconds": 20.0},
	{"out": "gun_sling", "count": 1, "ins": {"cloth": 4}, "tool": "", "xp": "crafting", "seconds": 8.0},
	{"out": "bandage", "seconds": 3.0, "count": 1, "ins": {"cloth": 2}, "tool": ""},
	{"out": "splint", "count": 1, "ins": {"plank": 1, "cloth": 2}, "tool": "", "seconds": 8.0},
	{"out": "campfire_kit", "seconds": 15.0, "count": 1, "ins": {"plank": 2, "cloth": 2}, "tool": ""},
	{"out": "barricade_kit", "seconds": 15.0, "count": 1, "ins": {"plank": 3, "nails": 6}, "tool": "hammer", "xp": "crafting"},
	{"out": "first_aid_kit", "seconds": 15.0, "count": 1, "ins": {"bandage": 3, "cloth": 2, "water_bottle": 1}, "tool": "", "skill": {"survival": 1}, "xp": "survival"},
	{"out": "workbench_kit", "seconds": 15.0, "count": 1, "ins": {"plank": 8, "nails": 12}, "tool": "hammer", "xp": "crafting"},
	{"out": "wall_kit", "seconds": 15.0, "count": 1, "ins": {"plank": 4, "nails": 8}, "tool": "hammer", "skill": {"crafting": 1}, "xp": "crafting", "station": "workbench"},
	{"out": "rain_barrel_kit", "seconds": 15.0, "count": 1, "ins": {"plank": 3, "nails": 4}, "tool": "hammer", "xp": "crafting", "station": "workbench"},
	{"out": "crate_kit", "seconds": 15.0, "count": 1, "ins": {"plank": 6, "nails": 8}, "tool": "hammer", "xp": "crafting", "station": "workbench"},
	{"out": "locker_kit", "seconds": 15.0, "count": 1, "ins": {"plank": 10, "nails": 16}, "tool": "hammer", "skill": {"crafting": 2}, "xp": "crafting", "station": "workbench"},
	{"out": "repair_kit", "count": 1, "ins": {"cloth": 2, "nails": 6, "plank": 1}, "tool": "", "xp": "crafting", "station": "workbench", "seconds": 8.0},
	{"out": "repair_kit", "count": 1, "ins": {"duct_tape": 2, "scrap_metal": 1}, "tool": "screwdriver", "xp": "crafting", "seconds": 8.0},
	{"out": "nails", "seconds": 3.0, "count": 10, "ins": {"scrap_metal": 1}, "tool": "hammer", "xp": "crafting"},
	{"out": "lockpick", "seconds": 8.0, "count": 1, "ins": {"wire": 2}, "tool": "", "xp": "crafting"},
	{"out": "sling_bag", "count": 1, "ins": {"rope": 1, "cloth": 3}, "tool": "", "xp": "crafting", "seconds": 8.0},
	{"out": "crate_kit", "seconds": 15.0, "count": 1, "ins": {"plank": 4, "nails": 6}, "tool": "saw", "xp": "crafting", "station": "workbench"},
]

## Cooking at a campfire or powered stove: input item becomes output item.
const COOK := [
	{"in": "raw_chicken", "out": "cooked_chicken"},
	{"in": "raw_potato", "out": "baked_potato"},
	{"in": "raw_fish", "out": "cooked_fish"},
	{"in": "canned_beans", "out": "warm_beans"},
	{"in": "dirty_water", "out": "water_bottle"},
	{"in": "dirty_tap_water", "out": "water_bottle"},
]

## How near (metres) a workbench must be to count as the "workbench" station.
const STATION_RANGE := 3.0

## Repair of weapons and clothing (anything with "durability"). Such an item's "dur" is packed as loaded * 10000 + wear * 1000 + durability left (loaded: the
## rounds in a gun's magazine, always 0 for the others), so it all travels unchanged through drops, containers and saves. Each repair adds
## one wear and lowers the most it can ever be repaired to by 10% of the new item's durability (down to 30%).
const WEAR_STEP := 1000
const LOAD_STEP := 10000
const MODS_STEP := 1000000  # a gun's attachments (Combat bits) sit above its rounds
const MAX_WEAR := 7
const REPAIR_BASE := 25
const REPAIR_PER_LEVEL := 8

## Player storage: carrying capacity in kg of each placeable container (the bag holds 25).
const STORAGE_CAP := {"crate": 40.0, "locker": 100.0}
## Loot bag (made when a character dies): only its owner can open it for this many game hours, then anyone
## can for this many more, then it despawns.
const LOOT_BAG_OWNER_HOURS := 72.0
const LOOT_BAG_OPEN_HOURS := 72.0


func info(id: String) -> Dictionary:
	if ITEMS.has(id):
		return ITEMS[id]
	if id.begins_with("key:"):
		if not _key_info.has(id):
			_key_info[id] = VehicleDB.key_info(id)
		return _key_info[id]
	return {}


## The tops, innermost first: one of each may be worn at once.
const TOP_LAYERS := ["torso", "mid", "outer"]


## The place in Inventory.worn this piece of clothing goes, "" for what is not worn.
func wear_slot(id: String) -> String:
	var inf := info(id)
	return str(inf.get("layer", inf.get("slot", "")))


func item_name(id: String) -> String:
	return str(info(id).get("name", id))


## True if it can be held to fight with: a weapon, or a thing to hit with and throw.
func is_weapon(id: String) -> bool:
	var inf := info(id)
	return str(inf.get("type", "")) in ["melee", "firearm"] or bool(inf.get("throwable", false))


## Durability left in a packed "dur" value (see WEAR_STEP).
func dur_now(v: int) -> int:
	return v % WEAR_STEP


func wear_of(v: int) -> int:
	return (v % LOAD_STEP) / WEAR_STEP


## Rounds in the magazine.
func loaded(v: int) -> int:
	return (v % MODS_STEP) / LOAD_STEP


## The attachments on a gun, as Combat bits.
func mods_of(v: int) -> int:
	return v / MODS_STEP


func with_mods(v: int, mods: int) -> int:
	return mods * MODS_STEP + v % MODS_STEP


## Read a stored "dur": clothing saved by 0.9.0 and older has 0, which means new. Wear and loaded rounds stay.
func valid_dur(id: String, dur: int) -> int:
	var full := int(info(id).get("durability", 0))
	return dur + full if full > 0 and dur_now(dur) == 0 else dur


## The same packed "dur" with another number of rounds in the magazine.
func with_loaded(v: int, rounds: int) -> int:
	return mods_of(v) * MODS_STEP + rounds * LOAD_STEP + v % LOAD_STEP


## The most durability this item can have after the repairs it already had.
func dur_max(id: String, v: int) -> int:
	var full := int(info(id).get("durability", 0))
	return maxi(1, int(ceil(full * (1.0 - 0.1 * wear_of(v))))) if full > 0 else 0


## The packed "dur" after one repair at the given Crafting level.
func repaired(id: String, v: int, crafting: int) -> int:
	var full := int(info(id).get("durability", 0))
	var wear := wear_of(v) + 1
	var new_max := maxi(1, int(ceil(full * (1.0 - 0.1 * wear))))
	var now := dur_now(v)
	var after := maxi(now, mini(now + REPAIR_BASE + REPAIR_PER_LEVEL * crafting, new_max))
	return with_mods(with_loaded(wear * WEAR_STEP + after, loaded(v)), mods_of(v))


## True if a repair would add durability and the item is not past MAX_WEAR repairs.
func can_repair(id: String, v: int) -> bool:
	if not info(id).has("durability") or wear_of(v) >= MAX_WEAR:
		return false
	return dur_now(repaired(id, v, 0)) > dur_now(v)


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
	if float(s.get("t", 0.0)) <= 0.0:
		return "fresh"  # never carried yet: its time starts when someone takes it
	var age: float = GameState.abs_hours() - float(s.get("t", 0.0))
	if age > spoil:
		return "rotten"
	return "stale" if age > spoil * 0.7 else "fresh"


## A weapon found lying about is this worn at most; a crafted one starts whole.
const LOOT_MIN_CONDITION := 30


## Roll the table's picks (LOOT_TABLES.PICKS) from a table plus the extra entries of the building's tags.
## scarcity (0..1) is the chance each roll finds nothing.
func roll_loot(table: String, rng: RandomNumberGenerator, scarcity: float, tags: Array = []) -> Array:
	var entries: Array = (LOOT.get(table, []) as Array).duplicate()
	for tag in tags:
		entries.append_array(TAG_LOOT.get(str(tag), []))
	if table in LOOT_TABLES.NO_GUNS:  # the tags add after the table's own entries, so `own` below still holds
		entries = entries.filter(func(e): return info(str(e[0])).get("type", "") != "firearm")
	var out: Array = []
	if entries.is_empty():
		return out
	var scale := int(LOOT_TABLES.SCALE.get(table, 1))  # a finer table: the tags' weights are made finer with it
	var own := (LOOT.get(table, []) as Array).size()
	var weights: Array = []
	var total := 0
	for k in entries.size():
		weights.append(int(entries[k][1]) * (1 if k < own else scale))
		total += weights[k]
	var picks: Array = LOOT_TABLES.BETTER_PICKS.get(table, LOOT_TABLES.PICKS)
	var rolls := rng.randi_range(int(picks[0]), int(picks[1])) + (2 if "high_value" in tags else 0)
	for i in rolls:
		if rng.randf() < scarcity:
			continue
		var pick := rng.randi_range(1, maxi(total, 1))
		var acc := 0
		for k in entries.size():
			var e: Array = entries[k]
			acc += int(weights[k])
			if pick <= acc:
				var found := make_stack(str(e[0]), rng.randi_range(int(e[2]), int(e[3])))
				if info(found["id"]).get("type", "") in ["melee", "firearm"]:
					found["dur"] = rng.randi_range(LOOT_MIN_CONDITION, int(found["dur"]))
				if rng.randf() < float(info(found["id"]).get("rare", 1.0)):
					out.append(found)
				break
	return out


## Loot filter categories, in display order, and the item `type` values each one covers.
const CATEGORIES := ["weapons", "food", "medical", "materials", "clothing"]
const CATEGORY_LABELS := {"weapons": "Weapons", "food": "Food and drink", "medical": "Medical", "materials": "Materials",
	"clothing": "Clothes"}
const TYPE_CATEGORY := {"food": "food", "drink": "food", "medical": "medical", "melee": "weapons", "firearm": "weapons",
	"ammo": "weapons", "attachment": "weapons", "clothing": "clothing"}  # everything else is a material

func category(id: String) -> String:
	return str(TYPE_CATEGORY.get(str(info(id).get("type", "")), "materials"))


func stacks_weight(items: Array) -> float:
	var w := 0.0
	for s in items:
		w += float(info(str(s["id"])).get("weight", 0.1)) * int(s["count"])
	return w


## Adds `count` of an item to a list of stacks, topping up existing stacks first. Durable items (weapons,
## clothing) never stack. No weight check: the caller decides what fits.
func add_to_stacks(items: Array, id: String, count: int, dur: int, t: float = 0.0) -> void:
	var inf := info(id)
	var max_stack: int = int(inf.get("stack", 1))
	var durable: bool = inf.has("durability")
	var left := count
	if not durable:
		for s in items:
			if s["id"] == id and int(s["count"]) < max_stack and freshness(s) == freshness({"id": id, "t": t}):
				var n := mini(max_stack - int(s["count"]), left)
				s["count"] = int(s["count"]) + n
				s["t"] = older(float(s.get("t", 0.0)), t)
				left -= n
				if left == 0:
					return
	while left > 0:
		var n2 := 1 if durable else mini(max_stack, left)
		items.append({"id": id, "count": n2, "dur": dur if durable else 0, "t": t})
		left -= n2


## The earlier of two pick-up times, where 0 means "never carried".
func older(a: float, b: float) -> float:
	if a <= 0.0 or b <= 0.0:
		return maxf(a, b)
	return minf(a, b)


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
