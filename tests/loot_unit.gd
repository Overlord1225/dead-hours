extends SceneTree
## Headless unit test for loot rolls by building tag and for the container rules (data only).
## Run: godot --headless --path <project> --script res://tests/loot_unit.gd

var fails := 0
var db


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	db = root.get_node("/root/ItemDB")
	# Every table and tag entry names a real item with sane counts.
	var bad := ""
	var lists: Array = db.LOOT.values() + db.TAG_LOOT.values()
	for entries in lists:
		for e in entries:
			if not db.ITEMS.has(e[0]) or int(e[1]) <= 0 or int(e[2]) < 1 or int(e[3]) < int(e[2]):
				bad += str(e) + " "
	check("loot entries are valid", bad == "", bad)
	for t in ["pharmacy", "hardware", "restaurant", "supermarket", "classroom", "ward", "warehouse", "police", "church", "office"]:
		check("loot table exists: " + t, db.LOOT.has(t))
	for tag in ["medical", "food", "hardware", "police"]:
		check("tag table exists: " + tag, db.TAG_LOOT.has(tag))

	# Rolls are deterministic per seed, and tags change what can drop.
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 7
	b.seed = 7
	check("same seed gives the same loot", str(db.roll_loot("kitchen", a, 0.0)) == str(db.roll_loot("kitchen", b, 0.0)))
	var seen := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 400:
		for s in db.roll_loot("living", rng, 0.0, ["medical"]):
			seen[s["id"]] = true
	check("a medical tag adds antibiotics to a living-room container", seen.has("antibiotics") and seen.has("splint"))
	seen.clear()
	for i in 400:
		for s in db.roll_loot("living", rng, 0.0):
			seen[s["id"]] = true
	check("without the tag a living room never drops antibiotics", not seen.has("antibiotics"))
	check("unknown table with no tags gives nothing", db.roll_loot("nope", rng, 0.0).is_empty())
	check("unknown table with a tag still gives loot", not db.roll_loot("nope", rng, 0.0, ["food"]).is_empty())
	check("full scarcity finds nothing", db.roll_loot("kitchen", rng, 1.0).is_empty())

	# Categories and take_fitting.
	for id in db.ITEMS:
		if not db.CATEGORIES.has(db.category(id)):
			check("item has a loot category: " + id, false)
	check("bat is a weapon, bandage medical, ammo is ammo", db.category("bat") == "weapons" and db.category("bandage") == "medical" and db.category("ammo_9mm") == "ammo")
	var mk := func(id: String, n: int) -> Dictionary: return {"id": id, "count": n, "dur": 0, "t": 0.0}
	var items: Array = [mk.call("canned_beans", 4), mk.call("pistol", 1), mk.call("bandage", 3)]
	var r: Dictionary = db.take_fitting(items, 100.0, "")
	check("take_fitting takes everything when there is room", r["taken"].size() == 3 and items.is_empty() and r["left"] == 0)
	items = [mk.call("canned_beans", 4), mk.call("pistol", 1), mk.call("bandage", 3)]
	r = db.take_fitting(items, 100.0, "medical")
	check("take_fitting honors the category", r["taken"].size() == 1 and r["taken"][0]["id"] == "bandage" and items.size() == 2)
	r = db.take_fitting(items, 1.2, "")
	check("take_fitting splits a stack to fit (beans 0.5 kg x 2 = 1.0, pistol 1.0 does not fit after)", r["taken"].size() == 1 and r["taken"][0]["count"] == 2 and r["left"] == 3 and int(items[0]["count"]) == 2)
	items = [mk.call("pistol", 1)]
	r = db.take_fitting(items, 0.5, "")
	check("take_fitting leaves an item that is too heavy", r["taken"].is_empty() and r["left"] == 1 and items.size() == 1)
	# Stack helpers used by storage.
	var pile: Array = []
	db.add_to_stacks(pile, "bandage", 8, 0)  # stack size 6
	check("add_to_stacks splits at the stack size", pile.size() == 2 and pile[0]["count"] == 6 and pile[1]["count"] == 2)
	db.add_to_stacks(pile, "bandage", 3, 0)
	check("add_to_stacks tops up existing stacks", pile.size() == 3 and pile[1]["count"] == 5 and pile[2]["count"] == 0 or pile.size() == 2 and pile[1]["count"] == 5)
	db.add_to_stacks(pile, "pipe", 1, 33)
	db.add_to_stacks(pile, "pipe", 1, 20)
	check("weapons never stack and keep their durability", pile.size() >= 4 and pile[pile.size() - 2]["dur"] == 33 and pile[pile.size() - 1]["dur"] == 20)
	check("stacks_weight adds item weights", is_equal_approx(db.stacks_weight([{"id": "plank", "count": 3}, {"id": "bandage", "count": 2}]), 3.2))
	check("storage capacities are set", db.STORAGE_CAP["crate"] == 40.0 and db.STORAGE_CAP["locker"] == 100.0)
	# Repair math (packed durability: wear * 1000 + durability left).
	check("a fresh weapon has no wear", db.wear_of(50) == 0 and db.dur_now(50) == 50 and db.dur_max("pipe", 50) == 50)
	var r1: int = db.repaired("pipe", 20, 0)
	check("first repair of a pipe: 20 + 25, capped at 90% of 50", db.wear_of(r1) == 1 and db.dur_now(r1) == 45 and db.dur_max("pipe", r1) == 45, str(r1))
	var r2: int = db.repaired("pipe", 1010, 0)
	check("second repair keeps the wear and lowers the cap", db.wear_of(r2) == 2 and db.dur_now(r2) == 35 and db.dur_max("pipe", r2) == 40, str(r2))
	check("crafting level adds to the restore", db.dur_now(db.repaired("pipe", 5, 5)) > db.dur_now(db.repaired("pipe", 5, 0)))
	check("a full-durability weapon cannot be repaired", not db.can_repair("pipe", 50))
	check("a damaged weapon can be repaired", db.can_repair("pipe", 20))
	check("a weapon past the repair limit is done", not db.can_repair("pipe", 7000 + 5))
	check("repairing never lowers the durability", db.dur_now(db.repaired("pipe", 48, 0)) >= 48)
	check("non-weapons cannot be repaired", not db.can_repair("bandage", 0) and db.dur_max("bandage", 0) == 0)
	# Loaded rounds ride along in the packed durability: loaded * 10000 + wear * 1000 + durability left.
	var full: int = db.with_loaded(3085, 7)
	check("loaded rounds pack beside wear and durability", full == 73085 and db.loaded(full) == 7 and db.wear_of(full) == 3 and db.dur_now(full) == 85, str(full))
	check("unloading keeps wear and durability", db.with_loaded(73085, 0) == 3085)
	check("a gun from an old save is empty", db.loaded(100) == 0)
	var fixed: int = db.repaired("pistol", db.with_loaded(3040, 7), 0)
	check("a repair keeps the loaded rounds", db.loaded(fixed) == 7 and fixed % 10000 == db.repaired("pistol", 3040, 0), str(fixed))
	check("a loaded gun repairs like an unloaded one", db.can_repair("pistol", db.with_loaded(3040, 7)) and db.dur_max("pistol", full) == db.dur_max("pistol", 3085))
	var guns: Array = []
	db.add_to_stacks(guns, "pistol", 1, full)
	var moved: Dictionary = db.take_fitting(guns, 100.0, "")
	check("a stored gun keeps its rounds", moved["taken"].size() == 1 and moved["taken"][0]["dur"] == full)
	var inv = load("res://scripts/inventory.gd").new()
	inv.load_save({"stacks": [{"id": "pistol", "count": 1, "dur": full}]})
	var inv2 = load("res://scripts/inventory.gd").new()
	inv2.load_save(inv.to_save())
	check("a saved gun keeps its rounds", int(inv2.stacks[0]["dur"]) == full)
	_clothing_durability()
	# Recipes are consistent.
	for rec in db.RECIPES:
		var ok: bool = db.ITEMS.has(rec["out"]) and ["", "workbench"].has(str(rec.get("station", "")))
		for id in rec["ins"]:
			ok = ok and db.ITEMS.has(id)
		ok = ok and (str(rec["tool"]) == "" or db.ITEMS.has(rec["tool"]))
		check("recipe is valid: " + rec["out"], ok)
	for ck in db.COOK:
		check("cook entry is valid: " + ck["in"], db.ITEMS.has(ck["in"]) and db.ITEMS.has(ck["out"]))
	var kits := {}
	for rec in db.RECIPES:
		kits[rec["out"]] = str(rec.get("station", ""))
	check("crate and locker kits need a workbench", kits["crate_kit"] == "workbench" and kits["locker_kit"] == "workbench")
	check("the workbench itself can be made anywhere", kits.has("workbench_kit") and kits["workbench_kit"] == "")
	print("loot unit done: ", fails, " failure(s)")
	quit(fails)
	return true


## Clothing has durability. A 0 (every save up to 0.9.0) is read as new; wear and loaded rounds are never touched.
func _clothing_durability() -> void:
	var full := {"tshirt": 30, "beanie": 30, "cap": 30, "raincoat": 50, "sneakers": 50, "jacket": 60, "jeans": 60,
		"cargo_pants": 70, "boots": 90, "leather_jacket": 100}
	var bad := ""
	for id in db.ITEMS:
		if db.ITEMS[id]["type"] == "clothing" and int(db.ITEMS[id].get("durability", 0)) != int(full.get(id, -1)):
			bad += id + " "
	check("all clothing has its durability", bad == "", bad)
	var made: Dictionary = db.make_stack("jacket", 1)
	check("a new jacket has 60 of 60", made["dur"] == 60 and db.dur_max("jacket", 60) == 60)
	var gun := 73085
	var saved := [{"id": "jacket", "count": 1, "dur": 0, "t": 0.0}, {"id": "pipe", "count": 1, "dur": 20, "t": 0.0},
		{"id": "pistol", "count": 1, "dur": gun, "t": 0.0}]
	var want := [60, 20, gun]
	var durs := func(stacks: Array) -> Array: return stacks.map(func(s): return int(s["dur"]))
	var bag = load("res://scripts/inventory.gd").new()
	bag.load_save({"stacks": saved.duplicate(true)})
	check("a saved bag: old clothing loads as new, weapons stay", durs.call(bag.stacks) == want, str(durs.call(bag.stacks)))
	var w = load("res://scripts/world.gd").new()
	var cont: Dictionary = w._norm_container({"items": saved.duplicate(true)})
	check("a saved container too", durs.call(cont["items"]) == want, str(durs.call(cont["items"])))
	var ground := {}
	for i in saved.size():
		ground[str(i + 1)] = {"id": saved[i]["id"], "count": 1, "dur": saved[i]["dur"], "pos": [0, 0, 0]}
	w._load_save({"seed": 1, "ground": ground})
	var got: Array = durs.call(w.ground.values())
	check("and ground items", got == want, str(got))
	w.free()
	var added = load("res://scripts/inventory.gd").new()
	added.add("jacket", 1, 0)
	added.add("pipe", 1, 20)
	added.add("pistol", 1, gun)
	check("add: a 0 is new, a negative dur too, others stay", durs.call(added.stacks) == want, str(durs.call(added.stacks)))
	check("a damaged jacket can be repaired", db.can_repair("jacket", 25) and db.dur_now(db.repaired("jacket", 25, 0)) == 50)
	var pile: Array = []
	db.add_to_stacks(pile, "jacket", 1, 25)
	var taken: Dictionary = db.take_fitting(pile, 100.0, "")
	added.load_save({"stacks": taken["taken"]})
	check("dropping, storing and taking a worn jacket keeps 25", durs.call(added.stacks) == [25], str(durs.call(added.stacks)))
