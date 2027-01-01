extends RefCounted
## The water in a kettle. A kettle is a durable item, so it never stacks and its "dur" goes everywhere with it (saves,
## drops, containers, death bags, the wire). What it holds sits in the packed fields a gun uses for other things (see
## ItemDB.WEAR_STEP): the servings where a gun keeps its rounds, and "boiled" where it keeps its attachments.

const ID := "kettle"
const SERVINGS := 3


static func servings(s: Dictionary) -> int:
	return ItemDB.loaded(int(s["dur"]))


static func boiled(s: Dictionary) -> bool:
	return ItemDB.mods_of(int(s["dur"])) != 0


## The bottled item its water is the same as.
static func water_id(s: Dictionary) -> String:
	return "water_bottle" if boiled(s) else "dirty_tap_water"


static func set_water(s: Dictionary, n: int, is_boiled: bool) -> void:
	s["dur"] = ItemDB.with_loaded(ItemDB.with_mods(int(s["dur"]), 1 if is_boiled and n > 0 else 0), n)


## The first kettle a tap can top up, or {}. Boiled water is left alone, so that tap water is never mixed into it.
static func to_fill(stacks: Array) -> Dictionary:
	for s in stacks:
		if s["id"] == ID and servings(s) < SERVINGS and not boiled(s):
			return s
	return {}


## The kettles with water that still needs boiling.
static func to_boil(stacks: Array) -> Array:
	return stacks.filter(func(s): return s["id"] == ID and servings(s) > 0 and not boiled(s))


## What the card says it holds.
static func holds(s: Dictionary) -> String:
	if servings(s) <= 0:
		return "empty"
	return "%d/%d servings of %s, %s" % [servings(s), SERVINGS, ItemDB.item_name(water_id(s)).to_lower(),
		"boiled" if boiled(s) else "not boiled"]
