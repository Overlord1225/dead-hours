extends RefCounted
## Professions and traits chosen at character creation.
## Trait "cost": positive traits cost points, negative traits give points. Total cost must be <= BUDGET.

const BUDGET := 2
const MAX_TRAITS := 3

const PROFESSIONS := {
	"carpenter": {"name": "Carpenter", "desc": "Handy with tools. Starts with a hammer and wood.",
		"skills": {"carpentry": 3, "strength": 1}, "items": [["hammer", 1], ["nails", 20], ["plank", 2]]},
	"nurse": {"name": "Nurse", "desc": "Knows first aid. Starts with medical supplies.",
		"skills": {"medicine": 3}, "items": [["bandage", 4], ["antibiotics", 1], ["splint", 1]]},
	"hunter": {"name": "Hunter", "desc": "A good shot. Starts with a pistol.",
		"skills": {"shooting": 3, "fitness": 1}, "items": [["pistol", 1], ["ammo_9mm", 15], ["boots", 1]]},
	"cook": {"name": "Cook", "desc": "Gets more from food. Starts with seeds and a knife.",
		"skills": {"cooking": 3, "farming": 1}, "items": [["knife", 1], ["canned_beans", 2], ["seed_potato", 3]]},
	"courier": {"name": "Courier", "desc": "Fit and quick. Starts dressed for the weather.",
		"skills": {"fitness": 3}, "items": [["jacket", 1], ["sneakers", 1], ["water_bottle", 1]]},
}

const TRAITS := {
	"light_eater": {"name": "Light eater", "cost": 2, "desc": "Hunger drains 30% slower"},
	"camel": {"name": "Camel", "cost": 2, "desc": "Thirst drains 30% slower"},
	"athletic": {"name": "Athletic", "cost": 3, "desc": "Move 8% faster"},
	"tough": {"name": "Tough", "cost": 3, "desc": "Take 15% less damage"},
	"strong_back": {"name": "Strong back", "cost": 2, "desc": "Carry 5 kg more"},
	"thick_skin": {"name": "Thick skin", "cost": 2, "desc": "Cold affects you less"},
	"clumsy": {"name": "Clumsy", "cost": -2, "desc": "Melee hits 15% weaker"},
	"frail": {"name": "Frail", "cost": -3, "desc": "Take 15% more damage"},
	"insomniac": {"name": "Insomniac", "cost": -2, "desc": "Tire 40% faster"},
	"big_eater": {"name": "Big eater", "cost": -2, "desc": "Hunger drains 40% faster"},
	"feels_cold": {"name": "Feels the cold", "cost": -2, "desc": "Cold affects you more"},
}


static func trait_cost(ids: Array) -> int:
	var total := 0
	for id in ids:
		total += int(TRAITS[id]["cost"])
	return total
