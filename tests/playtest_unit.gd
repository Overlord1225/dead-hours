extends SceneTree
## Headless checks of the playtest changes: antibiotics, food and sleep, rough prying. Run with:
##   godot --headless --fixed-fps 60 --path <project> --script res://tests/playtest_unit.gd

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	_antibiotics()
	await _player()
	for s in root.get_node("/root/Sfx").get_children():
		s.stop()
	await create_timer(0.3).timeout
	print("---- playtest done: %d failure(s) ----" % fails)
	quit(fails)


func _antibiotics() -> void:
	var medicine = load("res://scripts/medicine.gd")
	var map_data = load("res://scripts/map_data.gd")
	for map_name in ["town", "suburb", "city"]:
		var map = map_data.load_map(map_name)
		var buildings := {}  # full -> whole building
		var containers := {}  # full -> its containers
		for c in map.data_chunks():
			var plan: Dictionary = map.plan(c)
			for b in plan["buildings"]:
				buildings[b["full"]] = b.get("whole", b)
			for ct in plan["containers"]:
				var b: Dictionary = medicine.building(map, Vector3(ct["pos"].x, 0.0, ct["pos"].y))
				if not b.is_empty():
					if not containers.has(b["full"]):
						containers[b["full"]] = []
					containers[b["full"]].append(ct)
		var homes := 0
		var stocked := 0
		var rooms := 0
		var missed: Array = []
		for full in buildings:
			var b: Dictionary = buildings[full]
			var sure: Array = medicine.sure(map, 12345, b)
			if b["kind"] in medicine.HOMES:
				homes += 1
				stocked += 1 if not sure.is_empty() else 0
				continue
			var wanted := {}  # room -> true once one of its containers is sure
			for ct in containers.get(full, []):
				if ct["table"] in medicine.TABLES:
					var key := [ct["table"], ct["floor"], medicine._room(b, ct["floor"], ct["pos"])]
					wanted[key] = wanted.get(key, false) or ct["id"] in sure
			rooms += wanted.size()
			for key in wanted:
				if not wanted[key]:
					missed.append([full, key])
		check("%s: every pharmacy and ward room has antibiotics" % map_name, missed.is_empty() and (rooms > 0 or map_name == "town"),
			"%d rooms, missed %s" % [rooms, missed.slice(0, 3)])
		var share := float(stocked) / maxi(1, homes)
		check("%s: about one home in five has antibiotics" % map_name, homes < 30 or share > 0.15 and share < 0.25,
			"%d of %d homes" % [stocked, homes])
		print("      %s: %d pharmacy and ward rooms, %d of %d homes (%.1f%%)" % [map_name, rooms, stocked, homes, share * 100.0])


func _player() -> void:
	var saves = root.get_node("/root/SaveSystem")
	saves.dir = "user://test_saves_playtest"  # never the player's own saves
	var gs = root.get_node("/root/GameState")
	gs.map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(8951, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	var p
	for i in 900:
		await process_frame
		p = get_first_node_in_group("local_player")
		if current_scene != null and current_scene.name == "World" and p != null:
			break
	p.create_character({"profession": "carpenter"})
	for i in 60:
		await physics_frame
	p.set_physics_process(false)
	check("a new survivor carries 45 kg", is_equal_approx(p.inv.max_weight, 45.0), str(p.inv.max_weight))
	check("walking is 4 m/s", is_equal_approx(p._move_speed(), 4.0 * p._mod("run_speed")), str(p._move_speed()))
	p.sprinting = true
	check("running is 6.4 m/s", is_equal_approx(p._move_speed(), 6.4 * p._mod("run_speed")), str(p._move_speed()))
	p.sprinting = false
	p.crouching = true
	check("sneaking is 2.4 m/s", is_equal_approx(p._move_speed(), 2.4 * p._mod("run_speed")), str(p._move_speed()))
	p.crouching = false

	for c in ["canned_beans", "crackers", "warm_beans", "cooked_chicken", "water_bottle", "raw_potato", "first_aid_kit"]:
		p.inv.add(c, 1)
		var stack: Dictionary = p.inv.stacks.filter(func(s): return s["id"] == c)[0]
		p.wounds = [{"part": "arms", "type": "laceration", "treated": false, "age": 0.0, "heal": 0.0}]
		p.health = 20.0
		p.sick = 0.0
		seed(1)
		p.use_stack(stack)
		check("%s gives no health" % c, p.health == 20.0, str(p.health))
	p.sick = 0.0
	p.inv.add("bandage", 1)
	p.wounds = [{"part": "arms", "type": "laceration", "treated": false, "age": 0.0, "heal": 0.0}]
	p.health = 20.0
	p.treat_wound(p.wounds[0])
	check("a bandage stops the bleeding and gives no health", p.health == 20.0 and p.wound_bleed(p.wounds[0]) == 0.0, str(p.health))
	p.wounds.clear()

	for c in [["by day in clear weather a rest gives no health", 12.0, "clear"], ["a rest at night gives no health", 23.0, "clear"],
			["a rest in daytime rain gives no health", 12.0, "rain"]]:
		gs.time = c[1]
		gs.weather = c[2]
		p.health = 20.0
		p.hunger = 80.0
		p.thirst = 80.0
		p.rest()
		p._resting = 0.02
		p.set_physics_process(true)
		for i in 5:
			await physics_frame
		p.set_physics_process(false)
		check(c[0], p.health < 21.0 and p.hunger > 70.0, "health %.1f food %.1f water %.1f" % [p.health, p.hunger, p.thirst])
	gs.time = 23.0
	p.health = 20.0
	p.hunger = 80.0
	p.thirst = 80.0
	p.fatigue = 10.0
	p.asleep = true
	p.woke()
	check("a night slept through restores rest and no health, for food and water", p.health == 20.0 and p.fatigue == 100.0 and p.hunger == 55.0 and p.thirst == 55.0, "%.1f %.1f %.1f" % [p.health, p.hunger, p.thirst])
	p.health = 20.0
	p.hunger = 10.0
	p.rest()
	p._slept()
	check("too hungry to sleep well", p.health == 20.0 and p.hunger == 10.0)

	var rules = load("res://scripts/break_in.gd")
	p.health = 100.0
	p.wounds.clear()
	p._hurt_prying()
	check("a slip costs 5 health and scratches an arm", is_equal_approx(p.health, 95.0) and p.wounds[0]["type"] == "scratch")
	check("rough prying: 10% hurt, 25% planks lost", rules.ROUGH_HURT == 0.1 and rules.ROUGH_LOSE == 0.25)

	var hud = p.hud
	p.inv.add("canned_beans", 1)
	hud.toggle_panel(true)
	for i in 3:
		await process_frame
	check("no item card until one is tapped", not hud._action.visible)
	var picked := {"stack": p.inv.stacks[0]}
	hud._select(picked)
	for i in 3:
		await process_frame
	check("a tapped item gets its card", hud._action.visible and hud._action.size.y < 240.0, str(hud._action.size))
	hud._select({"stack": p.inv.stacks[0]})
	for i in 3:
		await process_frame
	check("a second tap puts it away", not hud._action.visible)
	hud.toggle_panel(false)

	hud.minimap.open()
	var at: Vector2 = hud.minimap._big_view.centre
	check("the big map opens close, on the player", hud.minimap._big_view.ppm >= 2.0 and at.distance_to(Vector2(p.position.x, p.position.z)) < 0.1,
		"%s %s" % [hud.minimap._big_view.ppm, at])
	hud.minimap.close()
