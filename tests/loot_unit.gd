extends SceneTree
## Headless unit test for loot rolls by building tag and for the container refill rules (data only).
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

	# Refill delays: "kind:table" beats "kind" beats the default.
	check("shelf in a store refills in 48 h", db.refill_hours("shelf", "store") == 48.0)
	check("shelf elsewhere uses the default 72 h", db.refill_hours("shelf", "garage") == 72.0)
	check("fridge refills in 120 h", db.refill_hours("fridge", "kitchen") == 120.0)
	check("hospital cabinet refills in 96 h", db.refill_hours("cabinet", "ward") == 96.0)
	check("unknown kind uses the default", db.refill_hours("crate", "x") == 72.0)

	# Refill rules.
	var st := {"items": [], "taken_at": 10.0, "kind": "shelf", "table": "store", "pos": [100.0, 100.0]}
	var far := [Vector2(500, 500)]
	check("not due before the delay", not db.refill_due(st, 10.0 + 47.9, far))
	check("due after the delay with nobody near", db.refill_due(st, 10.0 + 48.0, far))
	check("not due with a player within 60 m", not db.refill_due(st, 100.0, [Vector2(100, 150)]))
	check("due with a player just beyond 60 m", db.refill_due(st, 100.0, [Vector2(100, 161)]))
	check("due with no players at all", db.refill_due(st, 100.0, []))
	st["taken_at"] = -1.0
	check("not due when never looted", not db.refill_due(st, 1000.0, far))
	st["taken_at"] = 10.0
	st.erase("pos")
	check("not due without a position (trunks)", not db.refill_due(st, 1000.0, far))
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
	# Cost of one refill scan slice (world.gd looks at 300 containers every 5 s) with all of them due and 8 players.
	var states: Array = []
	for i in 300:
		states.append({"items": [], "taken_at": float(i % 50), "kind": "shelf", "table": "store", "pos": [float(i % 70) * 20.0, float(i / 70) * 20.0]})
	var crowd: Array = []
	for i in 8:
		crowd.append(Vector2(100.0 + i * 150.0, 300.0))
	var t0 := Time.get_ticks_usec()
	var due := 0
	for state in states:
		if db.refill_due(state, 500.0, crowd):
			due += 1
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("refill scan slice of 300 containers: %.2f ms, %d due" % [ms, due])
	check("a refill scan slice stays under 2 ms", ms < 2.0, "%.2f ms" % ms)
	print("loot unit done: ", fails, " failure(s)")
	quit(fails)
	return true
