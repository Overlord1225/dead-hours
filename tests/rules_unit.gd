extends SceneTree
## Headless test of the rules of sleep, healing, pause, the shared spawn point, beds and the dropped backpack,
## in the real game. Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/rules_unit.gd

var fails := 0
var w
var p


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func reload(data: Dictionary) -> void:
	w._load_save(JSON.parse_string(JSON.stringify(data)))


## Health after one second of survival from 50, with food, water and rest as given.
func after(food: float, water: float, rest: float) -> float:
	p.health = 50.0
	p.hunger = food
	p.thirst = water
	p.fatigue = rest
	p._tick_wounds_and_survival(1.0)
	return p.health


func _run() -> void:
	await process_frame
	root.size = Vector2i(1200, 540)
	root.get_node("/root/SaveSystem").dir = "user://rules_test_saves"  # never touch real saves
	var gs = root.get_node("/root/GameState")
	gs.map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(8957, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 900:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready and not current_scene.loading:
			break
	w = current_scene
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	w._spawn_timer = 1.0e9
	await frames(20)
	for z in get_nodes_in_group("zombies"):
		z.free()
	var uid: String = net.player_uid

	# ---- the pause menu
	p.hud.toggle_pause(true)
	check("the pause menu does not stop a solo world", p.hud.is_pause_open() and not paused)
	p.hud.toggle_pause(false)

	# ---- healing
	p.set_physics_process(false)
	p.wounds = [{"part": "torso", "type": "bite", "treated": false, "age": 0.0, "heal": 0.0}]
	check("health comes back while bleeding, the bleeding still counts", is_equal_approx(after(80, 80, 80), 50.0 - 0.125 + 0.12),
		str(p.health))
	p.wounds.clear()
	p.infected = true
	p.infection_t = 0.0
	p.sick = 30.0
	check("and while infected and sick", is_equal_approx(after(80, 80, 80), 50.0 - 0.02 - 0.05 + 0.12), str(p.health))
	p.clear_infection()
	p.sick = 0.0
	check("not without food", is_equal_approx(after(0, 80, 80), 49.7), str(p.health))
	check("not without water", is_equal_approx(after(80, 0, 80), 49.4), str(p.health))
	check("not without rest", is_equal_approx(after(80, 80, 0), 49.9), str(p.health))

	# ---- a rest on a bed
	p.fatigue = 0.0
	p.set_physics_process(true)
	p.rest()
	var top := 0.0
	for i in 900:
		await frames(1)
		top = maxf(top, p.fatigue)
	check("one rest goes from empty to full, then ends", top == 100.0 and p._resting <= 0.0, "%f %f" % [top, p._resting])
	p.set_physics_process(false)

	# ---- sleep
	gs.day = 3
	gs.time = 23.0
	p.hunger = 10.0
	p.thirst = 10.0
	p.fatigue = 20.0
	p.set_physics_process(true)
	p.sleep()
	await frames(30)
	check("sleep starts on an empty stomach and takes a while", p.asleep and p.fatigue > 20.0 and p.fatigue < 100.0, str(p.fatigue))
	await frames(900)
	check("sleep gives back rest and the sleeper gets up", not p.asleep and p.fatigue > 99.0, "%s %f" % [p.asleep, p.fatigue])
	check("sleep costs no food or water", p.hunger > 7.0 and p.thirst > 5.0, "%f %f" % [p.hunger, p.thirst])
	check("sleep does not skip time", gs.day == 3 and gs.time >= 23.0 and gs.time < 23.9, "day %d %f" % [gs.day, gs.time])
	p.hud.show_sleep()
	await process_frame
	await process_frame
	var buttons: Array = p.hud._sleep_ask.find_children("*", "Button", true, false)
	var card: Control = p.hud._sleep_ask.find_children("*", "PanelContainer", true, false)[0]
	var inner: Rect2 = card.get_global_rect().grow(-16.0)
	check("the sleep card's buttons fit inside it", buttons.size() == 2 and buttons.all(func(b): return inner.encloses(b.get_global_rect())),
		"%s in %s" % [buttons.map(func(b): return b.get_global_rect()), card.get_global_rect()])
	check("the card is on the screen", p.hud._root.get_global_rect().encloses(card.get_global_rect()), str(card.get_global_rect()))
	p.hud.hide_sleep()

	# ---- one spawn point for everyone
	var at: Vector3 = w.start_of(uid)
	check("everyone starts at the same spot", w.start_of("another") == at and w.start_of("a third") == at)
	check("and wakes there without a bed", w.respawn_point("another")["pos"] == at)
	var data: Dictionary = w._save_data()
	reload(data)
	check("the save keeps the spawn point", w.start_of("a newcomer").distance_to(at) < 0.01)
	data.erase("spawn")
	data["starts"] = {"someone": [1.0, 0.0, 2.0], uid: [3.0, 0.0, 4.0]}
	reload(data)
	check("an older save takes the host's first start for all", w.start_of("someone") == Vector3(3, 0, 4), str(w.start_of("someone")))

	# ---- the bed
	w.container_meta["bed_t"] = {"kind": "bed", "pos": Vector2(p.position.x - 1.0, p.position.z), "floor": 0}
	w.request_claim_bed.rpc_id(1, "bed_t")
	var stood: Vector3 = p.position
	var r: Dictionary = w.respawn_point(uid)
	check("one wakes where one stood to use the bed", r["bed"] and r["pos"].distance_to(Vector3(stood.x, 0, stood.z)) < 0.01,
		"%s, stood %s" % [r, stood])
	reload(w._save_data())
	check("the save keeps that spot", w.respawn_point(uid)["pos"] == r["pos"])
	w.beds[uid] = {"id": "bed_old", "x": 10.0, "z": 12.0, "floor": 0}
	check("an older bed wakes on the bed itself, never past a wall", w.respawn_point(uid)["pos"] == Vector3(10, 0, 12))
	w.beds.erase(uid)

	# ---- the backpack
	p.inv.clear()
	for id in ["canned_beans", "crackers", "soda", "bandage", "cloth", "plank", "nails", "splint", "pipe"]:
		p.inv.add(id, 1)
	p.inv.equipped = p.inv.stacks.back()
	w.death_rng.seed = 3
	w.request_death.rpc_id(1, p.position, p.to_save())
	await frames(3)
	var bid: int = w.my_bag
	check("dying drops a bag where one stood", bid > 0 and w.built[bid]["pos"].distance_to(p.position) < 0.5)
	var meshes: Array = w._built_nodes[bid].find_children("*", "MeshInstance3D", false, false) if bid > 0 else []
	check("it looks like a backpack, not a box", meshes.size() >= 5, str(meshes.size()))

	for s in root.get_node("/root/Sfx").get_children():
		s.stop()
	await create_timer(0.3).timeout
	print("---- rules done: %d failure(s) ----" % fails)
	quit(fails)
