extends RefCounted
## What a death costs the things in the bag. The host applies it, once per death. First some are lost, then
## the weapons and clothes that are left are damaged. Nothing is ever added, except the rounds that were
## already loaded in a gun the damage destroys.

const MAX_LOST := 5  # different stacks that lose something
const MAX_UNITS := 3  # units each of them loses at most


## `bag` has the shape of inventory.to_save() and is not changed. Returns {"bag": the same shape,
## "lost": [{"id", "count"}], "broken": [id], "damaged": int}.
static func apply(bag: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var raw: Variant = bag.get("stacks")
	var old: Array = raw if raw is Array else []
	var stacks: Array = []
	var by_index := {}  # index in the old bag -> the stack here, for what was held and worn
	for i in old.size():
		var s: Variant = old[i]
		if not (s is Dictionary) or ItemDB.info(str(s.get("id", ""))).is_empty() or int(s.get("count", 0)) <= 0:
			continue
		var id := str(s["id"])
		var clean := {"id": id, "count": int(s["count"]), "dur": ItemDB.valid_dur(id, int(s.get("dur", 0))), "t": float(s.get("t", 0.0))}
		stacks.append(clean)
		by_index[i] = clean

	var lost := {}  # id -> units
	var pool := stacks.duplicate()
	for i in mini(rng.randi_range(0, MAX_LOST), pool.size()):
		var s: Dictionary = pool.pop_at(rng.randi_range(0, pool.size() - 1))  # every stack alike, whatever its size
		var units := mini(rng.randi_range(1, MAX_UNITS), int(s["count"]))
		s["count"] = int(s["count"]) - units
		lost[s["id"]] = int(lost.get(s["id"], 0)) + units

	var kept: Array = []
	var broken: Array = []
	var spilled: Array = []  # [ammo id, rounds] out of guns that broke
	var damaged := 0
	for s in stacks:
		if int(s["count"]) <= 0:
			continue
		var info: Dictionary = ItemDB.info(s["id"])
		var full := int(info.get("durability", 0))
		if full > 0:
			var cost := (full * 3 + 9) / 10  # 30% of a new one, rounded up
			if cost >= ItemDB.dur_now(int(s["dur"])):
				broken.append(s["id"])
				var rounds := ItemDB.loaded(int(s["dur"]))
				if rounds > 0 and info.has("ammo"):
					spilled.append([str(info["ammo"]), rounds])
				continue
			s["dur"] = int(s["dur"]) - cost  # wear and loaded rounds sit above and stay
			damaged += 1
		kept.append(s)
	for a in spilled:
		ItemDB.add_to_stacks(kept, a[0], a[1], 0)

	var place := func(index: Variant) -> int:  # where an item of the old bag is now, -1 when it is gone
		var s: Variant = by_index.get(int(index))
		if s != null:
			for i in kept.size():
				if is_same(kept[i], s):
					return i
		return -1
	var worn := {}
	var old_worn: Variant = bag.get("worn")
	if old_worn is Dictionary:
		for slot in old_worn:
			var at: int = place.call(old_worn[slot])
			if at >= 0:
				worn[str(slot)] = at
	var list: Array = []
	for id in lost:
		list.append({"id": id, "count": lost[id]})
	return {"bag": {"stacks": kept, "equipped": place.call(bag.get("equipped", -1)), "worn": worn},
		"lost": list, "broken": broken, "damaged": damaged}
