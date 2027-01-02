extends RefCounted
## Weight-limited inventory. Stacks are dictionaries: {"id": String, "count": int, "dur": int, "t": float}.
## "t" is the game-hour a perishable item was picked up. Dictionaries are shared by reference, so
## `equipped` (weapon in hand) and `worn` (slot -> clothing stack) point at the live stacks.

signal changed

var max_weight := 45.0
var stacks: Array = []
var equipped: Dictionary = {}
var worn: Dictionary = {}


func weight() -> float:
	var w := 0.0
	for s in stacks:
		w += float(ItemDB.info(s["id"]).get("weight", 0.1)) * int(s["count"])
	return w


func count_of(id: String) -> int:
	var n := 0
	for s in stacks:
		if s["id"] == id:
			n += int(s["count"])
	return n


func is_equipped(s: Dictionary) -> bool:
	return not equipped.is_empty() and is_same(equipped, s)


func is_worn(s: Dictionary) -> bool:
	for slot in worn:
		if is_same(worn[slot], s):
			return true
	return false


## Adds up to `count` items that fit by weight. Returns how many were added.
func add(id: String, count: int, dur: int = -1, t: float = 0.0) -> int:
	var inf := ItemDB.info(id)
	if inf.is_empty() or count <= 0:
		return 0
	var unit_w: float = inf.get("weight", 0.1)
	var fit := count
	if unit_w > 0.0:
		fit = mini(count, int(floor((max_weight - weight()) / unit_w + 0.0001)))
	if fit <= 0:
		return 0
	var max_stack: int = inf.get("stack", 1)
	var durable: bool = inf.has("durability")
	var born := 0.0
	if inf.has("spoil"):
		born = t if t > 0.0 else GameState.abs_hours()
	var left := fit
	if not durable:
		for s in stacks:
			if s["id"] == id and int(s["count"]) < max_stack and ItemDB.freshness(s) == ItemDB.freshness({"id": id, "t": born}):
				var n := mini(max_stack - int(s["count"]), left)
				s["count"] = int(s["count"]) + n
				s["t"] = ItemDB.older(float(s.get("t", 0.0)), born)
				left -= n
				if left == 0:
					break
	while left > 0:
		var n2 := mini(max_stack, left)
		var d: int = ItemDB.valid_dur(id, dur) if dur >= 0 else int(inf.get("durability", 0))
		stacks.append({"id": id, "count": n2, "dur": d, "t": born})
		left -= n2
	changed.emit()
	return fit


## Removes `count` of an item id across stacks. Returns false (and removes nothing) if not enough.
func remove(id: String, count: int) -> bool:
	if count_of(id) < count:
		return false
	var left := count
	for s in stacks.duplicate():
		if s["id"] != id:
			continue
		var n := mini(int(s["count"]), left)
		_take_from(s, n)
		left -= n
		if left == 0:
			break
	changed.emit()
	return true


func remove_ref(s: Dictionary, count: int) -> void:
	_take_from(s, count)
	changed.emit()


## Tops `stack` up from other stacks of the same item and freshness, dropping those that run out. Durable things
## never stack, and what is in hand or worn is left alone.
func restock(stack: Dictionary) -> void:
	var inf := ItemDB.info(stack["id"])
	if inf.has("durability") or not stacks.any(func(o): return is_same(o, stack)):
		return
	var room: int = int(inf.get("stack", 1)) - int(stack["count"])
	for i in range(stacks.size() - 1, -1, -1):
		if room <= 0:
			break
		var o: Dictionary = stacks[i]
		if is_same(o, stack) or is_equipped(o) or is_worn(o) or o["id"] != stack["id"] or int(o["dur"]) != int(stack["dur"]) \
				or ItemDB.freshness(o) != ItemDB.freshness(stack):
			continue
		var n := mini(room, int(o["count"]))
		stack["count"] = int(stack["count"]) + n
		stack["t"] = ItemDB.older(float(stack.get("t", 0.0)), float(o.get("t", 0.0)))
		o["count"] = int(o["count"]) - n
		room -= n
		if int(o["count"]) <= 0:
			stacks.remove_at(i)


func _take_from(s: Dictionary, count: int) -> void:
	s["count"] = int(s["count"]) - count
	if int(s["count"]) > 0:
		restock(s)
	else:
		if is_equipped(s):
			equipped = {}
		for slot in worn.keys():
			if is_same(worn[slot], s):
				worn.erase(slot)
		for i in stacks.size():
			if is_same(stacks[i], s):
				stacks.remove_at(i)
				break


func clear() -> void:
	stacks.clear()
	equipped = {}
	worn = {}
	changed.emit()


## JSON-safe snapshot.
func to_save() -> Dictionary:
	var eq := -1
	var worn_idx := {}
	var out: Array = []
	for i in stacks.size():
		var s: Dictionary = stacks[i]
		out.append({"id": s["id"], "count": int(s["count"]), "dur": int(s["dur"]), "t": float(s.get("t", 0.0))})
		if is_equipped(s):
			eq = i
		for slot in worn:
			if is_same(worn[slot], s):
				worn_idx[slot] = i
	return {"stacks": out, "equipped": eq, "worn": worn_idx}


func load_save(d: Dictionary) -> void:
	stacks.clear()
	equipped = {}
	worn = {}
	var kept := {}  # index in the save -> stack
	var saved: Array = d.get("stacks", [])
	for n in saved.size():
		var s: Dictionary = saved[n]
		if ItemDB.info(str(s["id"])).is_empty():
			continue
		stacks.append({"id": str(s["id"]), "count": int(s["count"]), "dur": ItemDB.valid_dur(str(s["id"]), int(s["dur"])), "t": float(s.get("t", 0.0))})
		kept[n] = stacks.back()
	var idx := int(d.get("equipped", -1))
	if kept.has(idx):
		equipped = kept[idx]
	var w: Dictionary = d.get("worn", {})
	for slot in w:
		var i := int(w[slot])
		if kept.has(i):
			# A save from before 0.28 has every top in "torso": a hoodie or a jacket moves to its own layer.
			var own: String = ItemDB.wear_slot(str(kept[i]["id"]))
			worn[own if str(slot) == "torso" and own != "" else str(slot)] = kept[i]
	changed.emit()
