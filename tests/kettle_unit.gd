extends SceneTree
## Headless test of the kettle: filling at a tap, boiling, drinking, pouring, wear and where its water goes with it.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/kettle_unit.gd


var fails := 0
# Loaded after the first frame: these name autoloads, which do not exist while this script compiles.
var Kettle: GDScript
var Inventory: GDScript
var DeathPenalty: GDScript
var Playground: GDScript


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func _kettles(p) -> Array:
	return p.inv.stacks.filter(func(s): return s["id"] == Kettle.ID)


func _run() -> void:
	await process_frame
	Kettle = load("res://scripts/kettle.gd")
	Inventory = load("res://scripts/inventory.gd")
	DeathPenalty = load("res://scripts/death_penalty.gd")
	Playground = load("res://scripts/playground.gd")
	root.get_node("/root/SaveSystem").dir = "user://kettle_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "town"
	var idb = root.get_node("/root/ItemDB")
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18997, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	var p = null
	for i in 3000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready and not current_scene.loading:
			break
	check("the town loads", p != null)
	if p == null:
		quit(1)
		return
	var world = current_scene
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	p.inv.clear()
	p.inv.max_weight = 999.0
	p.inv.add("kettle", 2)
	p.inv.add("water_bottle_empty", 3)
	var ks := _kettles(p)
	check("two kettles are two stacks", ks.size() == 2 and ks[0]["count"] == 1 and Kettle.servings(ks[0]) == 0 and idb.dur_now(ks[0]["dur"]) == 30)
	var a: Dictionary = ks[0]
	var b: Dictionary = ks[1]
	var boil: Dictionary = idb.COOK.filter(func(c): return c.get("boil", false))[0]
	check("empty kettles cannot be boiled", p.cook_count(boil) == 0)

	# The tap
	p.thirst = 100.0
	p.use_tap()
	check("a tap fills a kettle with 3 servings and counts 3 uses", Kettle.servings(a) == 3 and not Kettle.boiled(a) and p.tap_uses == 3, "%d %d" % [Kettle.servings(a), p.tap_uses])
	p.tap_uses = 4
	p.use_tap()
	check("a nearly dry tap gives only what is left", Kettle.servings(b) == 2 and p.tap_uses == 6, str(Kettle.servings(b)))
	check("the card says how much and not boiled", Kettle.holds(a) == "3/3 servings of dirty tap water, not boiled", Kettle.holds(a))

	# Unboiled: drinking and pouring give dirty tap water
	p.thirst = 10.0
	p.sick = 0.0
	p.drink_kettle(b)
	p.finish_use()
	check("a drink is one serving of dirty tap water", Kettle.servings(b) == 1 and is_equal_approx(p.thirst, 10.0 + idb.ITEMS["dirty_tap_water"]["thirst"]), "%s %s" % [Kettle.servings(b), p.thirst])
	p.pour_kettle(b)
	check("unboiled pours as dirty tap water", p.inv.count_of("dirty_tap_water") == 1 and p.inv.count_of("water_bottle_empty") == 2 and Kettle.servings(b) == 0)

	# Boiling
	p.cook(boil)
	p.finish_use()
	check("all servings boil at once and it wears by one", Kettle.boiled(a) and Kettle.servings(a) == 3 and idb.dur_now(a["dur"]) == 29)
	check("nothing left to boil", p.cook_count(boil) == 0)
	p.thirst = 100.0
	p.tap_uses = 0
	p.use_tap()
	check("tap water is not poured onto boiled water", Kettle.boiled(a) and Kettle.servings(a) == 3 and Kettle.servings(b) == 3 and not Kettle.boiled(b))
	p.thirst = 10.0
	p.sick = 0.0
	p.drink_kettle(a)
	p.finish_use()
	check("boiled is plain clean water", is_equal_approx(p.thirst, 10.0 + idb.ITEMS["water_bottle"]["thirst"]) and p.sick == 0.0 and Kettle.servings(a) == 2)
	p.pour_kettle(a)
	check("boiled pours as a water bottle", p.inv.count_of("water_bottle") == 1 and Kettle.servings(a) == 1 and Kettle.boiled(a))
	var facts: String = p.hud._facts(a)
	check("the card shows servings, boiled and durability", facts.contains("1/3 servings of water bottle, boiled") and facts.contains("29/30 durability") and not facts.contains("suppressor"), facts)

	# Saves, containers, death, the ground
	var copy = Inventory.new()
	copy.load_save(JSON.parse_string(JSON.stringify(p.inv.to_save())))
	var held: Array = copy.stacks.filter(func(s): return s["id"] == Kettle.ID)
	check("a save keeps each kettle's water", held.size() == 2 and held[0]["dur"] == a["dur"] and held[1]["dur"] == b["dur"])
	var items: Array = []
	idb.add_to_stacks(items, Kettle.ID, 1, a["dur"])
	idb.add_to_stacks(items, Kettle.ID, 1, b["dur"])
	var taken: Dictionary = idb.take_fitting(items, 99.0, "")
	check("a container keeps two kettles apart", taken["taken"].size() == 2 and taken["taken"][0]["dur"] == a["dur"] and taken["taken"][1]["dur"] == b["dur"])
	var rng := RandomNumberGenerator.new()
	var kept_ok := true
	for i in 40:
		rng.seed = i
		for s in DeathPenalty.apply(p.inv.to_save(), rng)["bag"]["stacks"]:
			if s["id"] == Kettle.ID:
				kept_ok = kept_ok and idb.loaded(s["dur"]) > 0
	check("a death wears the kettle but keeps its water", kept_ok)
	var dur: int = a["dur"]
	p.drop_stack(a)
	var gid := -1
	for g in world.ground:
		if world.ground[g]["id"] == Kettle.ID:
			gid = g
	check("a dropped kettle keeps its water", gid >= 0 and world.ground[gid]["dur"] == dur)
	world.request_pickup.rpc_id(1, gid)
	await process_frame
	check("and gives it back when picked up", _kettles(p).any(func(s): return s["dur"] == dur))

	# Wear
	var k: Dictionary = _kettles(p)[0]
	var boils := 0
	p.inv.remove_ref(_kettles(p)[1], 1)
	k["dur"] = 30
	while _kettles(p).size() == 1 and boils < 100:
		Kettle.set_water(k, 3, false)
		p.cook(boil)
		p.finish_use()
		boils += 1
	check("it breaks on the 30th boil", boils == 30 and _kettles(p).is_empty(), str(boils))

	# Where it is found
	for table in ["kitchen", "living", "store", "hardware"]:
		check("loot table " + table, idb.LOOT[table].any(func(e): return e[0] == Kettle.ID))
	check("cabins and hunter huts carry the farm entry", idb.TAG_LOOT["farm"].any(func(e): return e[0] == Kettle.ID))
	check("the playtest crates have one", Playground.expand([["type:tool", 1]], idb).any(func(e): return e[0] == Kettle.ID))
	print("%d failed" % fails)
	quit(1 if fails > 0 else 0)
