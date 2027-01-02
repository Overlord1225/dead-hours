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
	for t in ["garage", "hardware", "warehouse"]:
		for id in ["crowbar", "shovel", "matches"]:
			check("%s can be found: %s" % [id, t], db.LOOT[t].any(func(e): return e[0] == id))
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
	check("bat and ammo are weapons, bandage medical, soda food and drink", db.category("bat") == "weapons" and db.category("bandage") == "medical"
		and db.category("ammo_9mm") == "weapons" and db.category("soda") == "food" and db.category("nails") == "materials")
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
	db.add_to_stacks(pile, "bandage", 26, 0)  # stack size 24
	check("add_to_stacks splits at the stack size", pile.size() == 2 and pile[0]["count"] == 24 and pile[1]["count"] == 2)
	db.add_to_stacks(pile, "bandage", 3, 0)
	check("add_to_stacks tops up existing stacks", pile.size() == 2 and pile[1]["count"] == 5)
	db.add_to_stacks(pile, "pipe", 1, 33)
	db.add_to_stacks(pile, "pipe", 1, 20)
	check("weapons never stack and keep their durability", pile.size() == 4 and pile[pile.size() - 2]["dur"] == 33 and pile[pile.size() - 1]["dur"] == 20)
	check("stacks_weight adds item weights", is_equal_approx(db.stacks_weight([{"id": "plank", "count": 3}, {"id": "bandage", "count": 2}]), 3.2))
	check("storage capacities are set", db.STORAGE_CAP["crate"] == 40.0 and db.STORAGE_CAP["locker"] == 100.0)
	# Repair math (packed durability: wear * 1000 + durability left).
	check("a fresh weapon has no wear", db.wear_of(100) == 0 and db.dur_now(100) == 100 and db.dur_max("pipe", 100) == 100)
	var r1: int = db.repaired("pipe", 20, 0)
	check("first repair of a pipe: 20 + 25, capped at 90% of 100", db.wear_of(r1) == 1 and db.dur_now(r1) == 45 and db.dur_max("pipe", r1) == 90, str(r1))
	var r2: int = db.repaired("pipe", 1010, 0)
	check("second repair keeps the wear and lowers the cap", db.wear_of(r2) == 2 and db.dur_now(r2) == 35 and db.dur_max("pipe", r2) == 80, str(r2))
	check("crafting level adds to the restore", db.dur_now(db.repaired("pipe", 5, 5)) > db.dur_now(db.repaired("pipe", 5, 0)))
	check("a full-durability weapon cannot be repaired", not db.can_repair("pipe", 100))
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
	_death_loss()
	_death_damage()
	_container_names()
	_medicine_cabinets()
	_furniture_storage()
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


## What the container screen and the search prompt call each kind.
func _container_names() -> void:
	var c = load("res://scripts/container.gd")
	var names := {"fridge": "Fridge", "cupboard": "Cupboard", "wardrobe": "Wardrobe", "cabinet": "Cabinet",
		"toolbox": "Tool chest", "shelf": "Shelf", "gondola": "Store shelf", "rack": "Warehouse rack", "cart": "Vendor cart",
		"crate": "Crate", "locker": "Locker", "lootbag": "Backpack", "body": "Body", "trunk": "Trunk", "": "Container", "nope": "Container"}
	var bad := ""
	for kind in names:
		if c.title_of(kind) != names[kind]:
			bad += "%s=%s " % [kind, c.title_of(kind)]
	check("containers have their names", bad == "", bad)
	var unnamed: Array = c.SIZES.keys().filter(func(k): return not k in c.FURNITURE and not k in ["bed", "stove", "sink", "pump"] and c.title_of(k) == "Container")
	check("every searchable furniture kind has a name", unnamed.is_empty(), str(unnamed))
	var w = load("res://scripts/world.gd").new()
	w.container_meta["c1"] = {"kind": "gondola"}
	w.built[3] = {"type": "lootbag"}
	var got: Array = ["c1", "s_3", "s_4", "body_2", "v1_trunk", "wreck_1_2", "gone"].map(func(id): return w.container_kind(id))
	check("the kind of a container is told from its id", got == ["gondola", "lootbag", "", "body", "trunk", "trunk", ""], str(got))
	w.free()


## A world that only runs the container calls: no map, no chunks, a player who only has a bag.
const STUB_WORLD := """extends "res://scripts/world.gd"
var stub: Node
func _ready() -> void: pass
func _process(_delta: float) -> void: pass
func _physics_process(_delta: float) -> void: pass
func local_player() -> Node: return stub
"""
const STUB_PLAYER := """extends Node
class Hud:
	var cap := -1.0
	var title := ""
	func show_container(_cid, _contents, c := 0.0, kind := "", table := "") -> void:
		cap = c
		title = load("res://scripts/container.gd").title_of(kind, table)
class Skills:
	func lvl(_name) -> int: return 0
var inv = load("res://scripts/inventory.gd").new()
var hud := Hud.new()
var skills := Skills.new()
func toast(_text) -> void: pass
func open_thing(_id, _secs := 0.0) -> void: pass
"""
const STUB_MAP := """extends RefCounted
func chunk_of(_pos) -> Vector2i: return Vector2i.ZERO
func plan(_chunk) -> Dictionary: return {"buildings": []}
"""


func _script(source: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = source
	s.reload()
	return s


## Searchable furniture takes what a player stores in it, up to a crate's 40 kg.
func _furniture_storage() -> void:
	var c = load("res://scripts/container.gd")
	var w = _script(STUB_WORLD).new()
	var p = _script(STUB_PLAYER).new()
	w.stub = p
	w.map = _script(STUB_MAP).new()
	var entities := Node3D.new()
	entities.name = "Entities"
	w.add_child(entities)
	root.add_child(w)
	var meta := func(kind: String) -> Dictionary: return {"kind": kind, "table": "kitchen", "tags": [], "pos": Vector2.ZERO, "floor": 0}
	for kind in ["fridge", "cupboard", "wardrobe", "cabinet", "toolbox", "shelf", "gondola", "rack", "cart"]:
		w.container_meta[kind] = meta.call(kind)
		w.open_container(kind, "kitchen")
		check("%s holds 40 kg" % kind, w.container_state[kind].get("cap", 0.0) == 40.0 and p.hud.cap == 40.0, str(w.container_state[kind]))
	check("the furniture capacity is a crate's", c.FURNITURE_CAP == db.STORAGE_CAP["crate"])

	var items: Array = w.container_state["cupboard"]["items"]
	items.clear()
	w._empty_seen["cupboard"] = true
	w.store_in_container("cupboard", "plank", 6, 0)
	check("storing in a cupboard adds the stack", db.stacks_weight(items) == 6.0 and p.inv.count_of("plank") == 0, str(items))
	check("and it is not known empty any more", not w.is_known_empty("cupboard"))
	w.store_in_container("cupboard", "plank", 45, 0)
	check("over 40 kg the rest comes back", db.stacks_weight(items) == 40.0 and p.inv.count_of("plank") == 11, "%s %d" % [items, p.inv.count_of("plank")])
	var saved: Dictionary = w._norm_container(JSON.parse_string(JSON.stringify(w.container_state["cupboard"])))
	check("stored items and capacity survive a save", saved["cap"] == 40.0 and db.stacks_weight(saved["items"]) == 40.0, str(saved))

	# Searched in 0.26.0: no capacity saved. One with a position, one without (its chunk data tells the kind).
	w.container_state["old"] = w._norm_container({"items": [_stack("crackers", 2)], "pos": [1.0, 2.0], "kind": "wardrobe", "table": "living", "tags": []})
	w.container_meta["old"] = meta.call("wardrobe")
	w.open_container("old", "living")
	var old: Dictionary = w.container_state["old"]
	check("a 0.26.0 cupboard gets a capacity and keeps its items", old.get("cap", 0.0) == 40.0 and _count(old["items"], "crackers") == 2, str(old))
	w.container_state["bare"] = w._norm_container([_stack("crackers", 2)])
	w.container_meta["bare"] = meta.call("cupboard")
	w.open_container("bare", "kitchen")
	check("an oldest save too", w.container_state["bare"].get("cap", 0.0) == 40.0 and _count(w.container_state["bare"]["items"], "crackers") == 2)

	# A generated pool over the capacity stays; nothing more goes in.
	w.container_state["cupboard"]["items"] = [_stack("plank", 50)]
	w.open_container("cupboard", "kitchen")
	var had: int = p.inv.count_of("plank")
	w.store_in_container("cupboard", "plank", 1, 0)
	check("an over-full cupboard keeps its loot and takes no more",
		_count(w.container_state["cupboard"]["items"], "plank") == 50 and p.inv.count_of("plank") == had + 1)

	# Trunks, wrecks and bodies only give.
	w.corpses[7] = {"name": "Someone"}
	for cid in ["v1_trunk", "wreck_1_2", "body_7"]:
		w.open_container(cid, "trunk")
		var n: int = w.container_state[cid]["items"].size()
		var bag: int = p.inv.count_of("stone")
		w.store_in_container(cid, "stone", 1, 0)
		check("nothing can be stored in " + cid, not w.container_state[cid].has("cap") and w.container_state[cid]["items"].size() == n
			and p.inv.count_of("stone") == bag + 1, str(w.container_state[cid]))
	w.store_in_container("never_opened", "stone", 1, 0)
	check("storing into a container never opened makes none", not w.container_state.has("never_opened"))
	w.free()
	p.free()


## A cabinet is a medicine cabinet, by name and by its red cross, only where its loot is medical.
func _medicine_cabinets() -> void:
	var c = load("res://scripts/container.gd")
	var w = _script(STUB_WORLD).new()
	var p = _script(STUB_PLAYER).new()
	w.stub = p
	var entities := Node3D.new()
	entities.name = "Entities"
	w.add_child(entities)
	root.add_child(w)
	var was := current_scene
	current_scene = w
	var bad := ""
	for table in ["bathroom", "pharmacy", "ward", "church", "police", "office", "bedroom", "living", "store", "garage", "restaurant", ""]:
		var medical: bool = table in ["bathroom", "pharmacy", "ward"]
		var want := "Medicine cabinet" if medical else "Cabinet"
		var node = c.new()
		node.id = "cab_" + table
		node.kind = "cabinet"
		node.table = table
		w.add_child(node)
		w.container_meta[node.id] = {"kind": "cabinet", "table": table}
		w._show_container(node.id, [_stack("bandage", 1)], 40.0)
		var cross: bool = node.get_children().any(func(n): return n is MeshInstance3D and n.mesh == c.mesh_of("cabinet", 1))
		if p.hud.title != want or node.prompt() != "Search " + want.to_lower() or cross != medical:
			bad += "%s: %s / %s / cross %s; " % [table, p.hud.title, node.prompt(), cross]
	check("a cabinet is a medicine cabinet only with medical loot", bad == "", bad)
	var red := func(variant: int) -> bool: return c._parts("cabinet", variant).any(func(part): return part[6] == Color("#c0392b"))
	check("only the medicine cabinet has a red cross", red.call(1) and not red.call(0))
	current_scene = was
	w.free()
	p.free()


## Clothing has durability. A 0 (every save up to 0.9.0) is read as new; wear and loaded rounds are never touched.
func _clothing_durability() -> void:
	var full := {"tshirt": 30, "beanie": 30, "cap": 30, "raincoat": 50, "sneakers": 50, "jacket": 60, "jeans": 60,
		"salakot": 40, "sando": 30, "basketball_jersey": 30, "barong": 30, "duster": 30, "jersey_shorts": 30, "school_skirt": 40,
		"school_trousers": 50, "belt": 60, "belt_bag": 40, "tool_belt": 70, "sling_bag": 50, "school_backpack": 60, "hiking_pack": 90,
		"cargo_pants": 70, "boots": 90, "leather_jacket": 100, "hoodie": 50, "long_sleeve": 35, "work_vest": 50,
		"work_pants": 80, "shorts": 30, "rubber_boots": 70, "slippers": 20, "duffel_bag": 70}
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
	w.horde = load("res://scripts/horde.gd").new()  # _load_save sets its next date
	w._load_save({"seed": 1, "ground": ground})
	var got: Array = durs.call(w.ground.values())
	check("and ground items", got == want, str(got))
	w.horde.free()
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


func _stack(id: String, count: int, dur: int = 0) -> Dictionary:
	return {"id": id, "count": count, "dur": dur, "t": 0.0}


func _penalty(stacks: Array, seed_value: int, equipped := -1, worn := {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return load("res://scripts/death_penalty.gd").apply({"stacks": stacks, "equipped": equipped, "worn": worn}, rng)


func _count(stacks: Array, id: String) -> int:
	var n := 0
	for s in stacks:
		if s["id"] == id:
			n += int(s["count"])
	return n


## Which units die with the character, over many seeds.
func _death_loss() -> void:
	# No two stacks share an id, so every loss can be traced to its stack.
	var bag := [_stack("pipe", 1, 50), _stack("jacket", 1, 25), _stack("crackers", 6), _stack("water_bottle", 4),
		_stack("bandage", 2), _stack("canned_beans", 3), _stack("cloth", 8), _stack("nails", 40), _stack("plank", 5),
		_stack("soda", 2), _stack("splint", 1), _stack("hammer", 1)]
	var before := str(bag)
	var hit_counts := {}
	var units_of_six := {}
	var ever_hit := {}
	var wrong := ""
	for i in 2000:
		var r: Dictionary = _penalty(bag, i)
		var hit := 0
		var reported := {}
		for l in r["lost"]:
			reported[l["id"]] = int(l["count"])
		for s in bag:
			var gone: int = int(s["count"]) - _count(r["bag"]["stacks"], s["id"])
			# pipe and jacket can also break from the damage (never: 50 and 25 are above the cost)
			if gone != int(reported.get(s["id"], 0)):
				wrong += "seed %d %s " % [i, s["id"]]
			if gone > 0:
				hit += 1
				ever_hit[s["id"]] = true
				if s["id"] == "crackers":
					units_of_six[gone] = true
				if s["id"] == "bandage" and gone > 2:
					wrong += "seed %d took %d of 2 " % [i, gone]
				if int(s["count"]) == 1 and gone != 1:
					wrong += "seed %d single " % i
		hit_counts[hit] = int(hit_counts.get(hit, 0)) + 1
	check("lost matches what is missing", wrong == "", wrong.left(200))
	var shares := range(6).map(func(n): return int(hit_counts.get(n, 0)) / 2000.0)
	check("0 to 5 stacks are hit, each about as often", hit_counts.size() == 6 and shares.all(func(v): return v >= 0.12 and v <= 0.21), str(shares))
	check("a stack of 6 loses 1, 2 or 3", units_of_six.size() == 3 and units_of_six.has(1) and units_of_six.has(3), str(units_of_six.keys()))
	check("weapons, clothes and drinks can all be lost", ever_hit.has("pipe") and ever_hit.has("jacket") and ever_hit.has("water_bottle"))
	check("the input is not changed", str(bag) == before)
	var small := 0
	for i in 200:
		var r2: Dictionary = _penalty([_stack("crackers", 1), _stack("soda", 1)], i)
		small = maxi(small, r2["lost"].size())
	check("a bag of two loses at most two", small == 2, str(small))
	var empty: Dictionary = _penalty([], 3)
	check("an empty bag loses nothing", empty["lost"].is_empty() and empty["bag"]["stacks"].is_empty())
	check("the same seed gives the same result", str(_penalty(bag, 9)) == str(_penalty(bag, 9)))


## The damage to what was not lost.
func _death_damage() -> void:
	# A seed that loses nothing, so only the damage shows.
	var seed_value := 0
	while not _penalty([_stack("crackers", 1)], seed_value)["lost"].is_empty():
		seed_value += 1
	var r: Dictionary = _penalty([_stack("pipe", 1, 65), _stack("jacket", 1, 0), _stack("pipe", 1, 1015),
		_stack("pipe", 1, 3055), _stack("pistol", 1, 73085), _stack("pistol", 1, 70030), _stack("crackers", 2)], seed_value)
	# The seed above was for one stack, so look for one that loses nothing from this bag too.
	var stacks := [_stack("pipe", 1, 65), _stack("jacket", 1, 0), _stack("pipe", 1, 1015), _stack("pipe", 1, 3055),
		_stack("pistol", 1, 73085), _stack("pistol", 1, 70030), _stack("crackers", 2)]
	seed_value = 0
	while not _penalty(stacks, seed_value)["lost"].is_empty():
		seed_value += 1
	r = _penalty(stacks, seed_value)
	var durs: Array = r["bag"]["stacks"].map(func(s): return "%s %d" % [s["id"], s["dur"]])
	check("30% of a new item comes off: pipe 35, jacket 42, repairs and rounds stay",
		durs == ["pipe 35", "jacket 42", "pipe 3025", "pistol 73055", "crackers 0", "ammo_9mm 0"], str(durs))
	check("what reaches zero is gone", r["broken"] == ["pipe", "pistol"] and r["damaged"] == 4, "%s %d" % [r["broken"], r["damaged"]])
	check("a broken gun leaves its 7 rounds", _count(r["bag"]["stacks"], "ammo_9mm") == 7)
	# A gun that is lost takes its rounds with it.
	var seen_lost := false
	for i in 200:
		var g: Dictionary = _penalty([_stack("pistol", 1, 73085)], i)
		if g["lost"].size() == 1:
			seen_lost = g["bag"]["stacks"].is_empty()
			break
	check("a lost gun is gone with its rounds", seen_lost)
	# The hand and the worn clothes follow their items.
	var held := [_stack("crackers", 1), _stack("pipe", 1, 15), _stack("jacket", 1, 0), _stack("nonsense", 1), _stack("soda", 0), _stack("bat", 1, 40)]
	seed_value = 0
	while not _penalty(held, seed_value)["lost"].is_empty():
		seed_value += 1
	var h: Dictionary = _penalty(held, seed_value, 5, {"torso": 2})["bag"]
	check("equipped and worn still point at the same items", h["stacks"].size() == 3 and h["equipped"] == 2
		and h["stacks"][2]["id"] == "bat" and h["worn"] == {"torso": 1} and h["stacks"][1]["id"] == "jacket", str(h))
	var h2: Dictionary = _penalty(held, seed_value, 1, {"torso": 3})["bag"]
	check("and are cleared when their item is gone", h2["equipped"] == -1 and h2["worn"].is_empty(), str(h2))
