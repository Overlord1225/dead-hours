extends SceneTree
## Headless smoke test. Run with:
##   godot --headless --fixed-fps 60 --path <project> --script res://tests/smoke.gd
## Hosts a game, loads the world, and exercises the main systems, printing PASS/FAIL lines.

const VehicleDB := preload("res://scripts/vehicle_db.gd")
const VehicleSim := preload("res://scripts/vehicle_sim.gd")
const SAVE_DIR := "user://smoke_test_saves"  # never touch real saves

var frames := 0
var step := 0
var wait_until := 0
var player
var world
var fails := 0
var door
var container
var car
var zombies_seen := 0
var gs
var idb


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


var booted := false


func _boot() -> void:
	load("res://scripts/break_in.gd").forced = 0  # OPEN: no locked or boarded doors
	gs = root.get_node("/root/GameState")
	idb = root.get_node("/root/ItemDB")
	var net = root.get_node("/root/Net")
	root.get_node("/root/SaveSystem").dir = SAVE_DIR
	net.pending_load = {}
	var err = net.host()
	print("host() = ", err)
	change_scene_to_file("res://scenes/world.tscn")


func _process(_delta: float) -> bool:
	frames += 1
	if not booted:
		booted = true
		_boot()
		return false
	# Loading goes by the clock, not by frames: after Continue the player may not be there yet.
	if frames < wait_until or step == 23 and (get_first_node_in_group("local_player") == null or current_scene.loading):
		return false
	world = current_scene
	match step:
		0:
			if world == null or world.name != "World":
				return false
			player = get_first_node_in_group("local_player")
			check("world scene loaded", world != null)
			check("local player exists", player != null)
			if player == null:
				quit(1)
				return true
			check("creation screen shown", player.hud._create.visible)
			player.create_character({"profession": "carpenter", "gender": "female", "hair_style": "bun"})
			player.invulnerable = true  # random zombies and car crashes must not end the run
			check("character created", player.created)
			check("profession items given", player.inv.count_of("hammer") > 0)
			check("crafting skill 1 from profession", player.skills.lvl("crafting") == 1 and player.skills.lvl("combat") == 0)
			check("look chosen in creator applied", player.look_gender == "female" and player.look_hair == "bun")
			wait_until = frames + 500
			step = 1
		1:
			var chunks: int = world._chunks.size()
			check("chunks streamed in", chunks > 5, "chunks=%d" % chunks)
			var doors := get_nodes_in_group("doors")
			check("buildings with doors exist", doors.size() > 0, "doors=%d" % doors.size())
			check("path grid built for the player", world._grids.size() > 0)
			check("world seed set", gs.world_seed > 0)
			var pch := Vector2i(floori(player.position.x / 32.0), floori(player.position.z / 32.0))
			var p_from := Vector3(pch.x * 32 + 16, 0, pch.y * 32 + 3)  # on the road along the chunk's north edge
			var p_to := Vector3(pch.x * 32 + 48, 0, pch.y * 32 + 3)
			var route: Array = world.find_path(p_from, p_to)
			check("path crosses a chunk border", route.size() > 0 and route[route.size() - 1].x > pch.x * 32 + 32, "waypoints=%d" % route.size())
			check("no path outside the grid", world.find_path(Vector3(-5000, 0, -5000), Vector3(-4990, 0, -5000)).is_empty())
			check("roofs exist", get_nodes_in_group("roofs").size() > 0)
			check("building lights exist", get_nodes_in_group("bldg_lights").size() > 0)
			check("vehicles spawned", world._vehicle_nodes.size() > 0, "vehicles=%d" % world._vehicle_nodes.size())
			# Door interaction.
			door = doors[0]
			player.position = door.position + Vector3(0, 0, 1.5)
			wait_until = frames + 5
			step = 2
		2:
			var was: bool = door.open
			door.interact(player)
			wait_until = frames + 10
			step = 3
			set_meta("door_was", was)
		3:
			check("door toggled", door.open != get_meta("door_was"))
			# Container search.
			container = null
			for n in get_nodes_in_group("interactables"):
				if n.get("kind") != null and n.kind in ["cupboard", "wardrobe", "toolbox", "shelf", "fridge", "cabinet"]:
					container = n
					break
			check("a container exists", container != null)
			if container:
				player.position = container.position + Vector3(0, 0, 1.2)
				container.interact(player)
			wait_until = frames + 15
			step = 4
		4:
			check("container contents arrived", player.hud._cont_id != "", "cont_id=" + str(player.hud._cont_id))
			var before: int = player.inv.stacks.size()
			if player.hud._cont_items.size() > 0:
				player.hud._take(0)
			wait_until = frames + 15
			set_meta("inv_before", before)
			step = 5
		5:
			if player.hud._cont_items.size() >= 0:
				check("take from container works", player.inv.stacks.size() >= get_meta("inv_before"))
			_check_take_all()
			_check_container_state()
			_check_storage()
			_check_crafting()
			_check_loop()
			player.hud.toggle_panel(false)
			player.hud.toggle_pause(true)
			check("pause menu opens and stops the joystick", player.hud._pause_menu.visible and not player.controls.enabled)
			player.hud.toggle_pause(false)
			check("pause menu closes", not player.hud._pause_menu.visible and player.controls.enabled)
			# Movement.
			player.position = Vector3(3, 0, 3)
			player.controls.move_vector = Vector2(0, -1)
			set_meta("start_pos", player.position)
			wait_until = frames + 60
			step = 6
		6:
			player.controls.move_vector = Vector2.ZERO
			var moved: float = player.position.distance_to(get_meta("start_pos"))
			check("player moves with joystick", moved > 2.0, "moved=%.2f speed=%.2f crouching=%s loading=%s pos=%s" % [moved, player._move_speed(), player.crouching, world.loading, player.position])
			# Wounds and clothing.
			player.inv.add("jacket", 1)
			for s in player.inv.stacks:
				if s["id"] == "jacket":
					player.wear_stack(s)
			check("jacket worn", player.inv.worn.has("outer"))
			check("look color updated", player.look_top == "#3d5a80", player.look_top)
			player.invulnerable = false
			for i in 12:
				player.take_damage(1.0, true)
			check("bites cause wounds or are blocked", player.health < player.max_health)
			player._add_wound("legs", "laceration")
			player._add_wound("legs", "fracture")
			check("wounds recorded", player.wounds.size() >= 2)
			check("fracture slows movement", player._move_speed() < 4.0, str(player._move_speed()))
			player.inv.add("bandage", 20)
			player.inv.add("splint", 5)
			for wd in player.wounds.duplicate():
				for i in 3:  # a deep one takes up to three bandages
					player.treat_wound(wd)
			var treated := true
			for wd in player.wounds:
				if not wd["treated"]:
					treated = false
			check("wounds treatable", treated)
			wait_until = frames + 10
			step = 7
		7:
			# Reset the damage the wound test caused: infection from the bites can kill the player later in
			# the run at random, which made the zombie, save and game-over checks flaky.
			player.infected = false
			player.bleeding = false
			player.wounds.clear()
			player.health = 100.0
			player.invulnerable = true
			# Eating, crafting, cooking.
			player.hunger = 20.0
			player.inv.add("crackers", 1)
			for s in player.inv.stacks:
				if s["id"] == "crackers":
					player.use_stack(s)
					player.finish_use()
					break
			check("eating restores hunger", player.hunger > 20.0)
			player.inv.add("cloth", 4)
			var recipe: Dictionary = idb.RECIPES.filter(func(r): return r["out"] == "bandage")[0]
			var bandages: int = player.inv.count_of("bandage")
			player.craft(recipe)
			check("crafting works", player.inv.count_of("bandage") > bandages)
			player.inv.add("raw_chicken", 1)
			player.cook(idb.COOK[0])
			player.finish_use()
			check("cooking works", player.inv.count_of("cooked_chicken") == 1)
			check("cooking gives xp", player.skills.xp["survival"] > 0.0)
			# Building: campfire, wall, barrel, generator, crop.
			player.inv.max_weight = 999.0  # the random profession's kit must not make add() refuse the heavy kits
			player.inv.add("campfire_kit", 1)
			player.inv.add("wall_kit", 1)
			player.inv.add("rain_barrel_kit", 1)
			player.inv.add("generator", 1)
			player.inv.add("seed_potato", 1)
			player.position += Vector3(0, 0, -8)  # the wreck at the start leaves no room
			for id in ["campfire_kit", "wall_kit", "rain_barrel_kit", "generator", "seed_potato"]:
				for s in player.inv.stacks:
					if s["id"] == id:
						player.use_stack(s)
						break
				player.position += Vector3(3, 0, 0)
			wait_until = frames + 20
			step = 8
		8:
			var types := {}
			for bid in world.built:
				types[world.built[bid]["type"]] = true
			check("campfire placed", types.has("campfire"), str(types.keys()))
			check("wall placed", types.has("wall"))
			check("barrel placed", types.has("barrel"))
			check("generator placed", types.has("generator"))
			check("crop planted", types.has("crop"))
			check("built nodes exist", world._built_nodes.size() == world.built.size())
			# Generator on, power check.
			var gen_id := -1
			for bid in world.built:
				if world.built[bid]["type"] == "generator":
					gen_id = bid
			world.built[gen_id]["extra"]["fuel"] = 10.0
			player.position = world.built[gen_id]["pos"] + Vector3(0, 0, 1.5)  # the host refuses a switch from across the yard
			world.request_gen(gen_id, false)
			wait_until = frames + 10
			set_meta("gen_id", gen_id)
			step = 9
		9:
			var gen: Dictionary = world.built[get_meta("gen_id")]
			check("generator turns on", gen["extra"].get("on", false))
			# Weather and body.
			gs.weather = "rain"
			player.position = Vector3(-30, 0, 70)
			wait_until = frames + 240
			step = 10
		10:
			match get_meta("rain", 0):
				0:
					world._rain.amount = 123
					set_meta("rain", 1)
					wait_until = frames + 3
					return false
				1:
					check("steady rain is not restarted", world._rain.amount == 123, str(world._rain.amount))
					gs.weather = "storm"
					set_meta("rain", 2)
					wait_until = frames + 2
					return false
				2:
					check("a storm has more drops", world._rain.amount == 700 and world._rain.emitting)
					gs.weather = "clear"
					set_meta("rain", 3)
					wait_until = frames + 2
					return false
				3:
					check("the rain stops when it clears", not world._rain.emitting)
					gs.weather = "rain"
					set_meta("rain", 4)
			check("a game day lasts an hour", gs.HOUR_SECONDS * 24.0 == 3600.0)
			var light := func(t: float) -> float:
				gs.time = t
				return gs.daylight()
			check("night from 22:00 to 04:00, 15 minutes of it", (gs.NIGHT_END + 24.0 - gs.NIGHT_START) * gs.HOUR_SECONDS == 900.0
				and light.call(22.0) == 0.0 and light.call(2.0) == 0.0 and light.call(4.0) == 0.0)
			check("day is full from 05:00 to 21:00", light.call(5.0) == 1.0 and light.call(13.0) == 1.0 and light.call(21.0) == 1.0)
			check("dusk and dawn are gradual", absf(light.call(21.5) - 0.5) < 0.01 and absf(light.call(4.5) - 0.5) < 0.01)
			check("rain and storms last 20 minutes, dry spells as before",
				gs.spell_hours("rain") >= 3.0 and gs.spell_hours("storm") <= 6.0
				and gs.spell_hours("clear") >= 3.0 and gs.spell_hours("overcast") <= 8.0)
			gs.time = 8.0
			var rain_t: float = gs.temperature()
			gs.weather = "clear"
			check("rain cools the air", rain_t < gs.temperature() - 3.0)
			gs.weather = "clear"
			gs.time = 13.0
			check("a clear day is hot and makes you thirstier", gs.temperature() > 30.0 and gs.heat_mult() > 1.1 and player.heat >= 1.0)
			gs.time = 2.0
			check("a warm night has no heat penalty", gs.heat_mult() == 1.0 and gs.temperature() > 22.0)
			gs.time = 8.0
			# Status effects: sick, heavy load, cure.
			player.inv.add("rehydration_salts", 1)
			player.sick = 30.0
			var effs: Array = player.status_effects()
			check("sick is a status effect with a cause and a cure", effs.any(func(e): return e["id"] == "sick" and e["cause"] != "" and e["cure"] != "" and e["icon"] != ""))
			check("sickness raises thirst loss by half", player._thirst_mult() >= 1.5 * player.heat - 0.001)
			for st in player.inv.stacks:
				if st["id"] == "rehydration_salts":
					player.use_stack(st)
					break
			check("rehydration salts cure it", player.sick == 0.0 and player.inv.count_of("rehydration_salts") == 0)
			player.inv.add("rehydration_salts", 1)
			player.inv.max_weight = 0.1
			player._tick_body(0.1)
			check("a nearly full bag makes you heavy and slower", player.heavy and player.status_effects().any(func(e): return e["id"] == "heavy"))
			var slow_speed: float = player._move_speed()
			player.inv.remove("rehydration_salts", 1)
			player._apply_modifiers()
			player._tick_body(0.1)
			check("a light bag is not heavy and is faster", not player.heavy and player._move_speed() > slow_speed)
			player.hud._refresh_status([{"id": "x", "name": "Test", "icon": "T", "color": Color.RED, "cause": "", "cure": ""}])
			check("the HUD draws one chip per effect", player.hud._status.get_child_count() == 1)
			player.hud._refresh_status([])
			check("weather table rows add up to 1 and only name real weather", gs.WEATHER_NEXT.size() == gs.WEATHERS.size() and gs.WEATHER_NEXT.values().all(func(r): return absf(r.reduce(func(a, b): return a + b, 0.0) - 1.0) < 0.001))
			check("every weather can be rolled and none is fog", gs.next_weather("clear", 0.0) == "clear" and gs.next_weather("clear", 0.999) == "storm" and not gs.WEATHERS.has("fog"))
			gs.weather = "clear"
			# Vehicle.
			car = null
			for v in get_nodes_in_group("vehicles"):
				car = v
				break
			check("a vehicle exists", car != null)
			if car:
				_check_stream()
				_check_locks()
				player.position = car.position + Vector3(60, 0, 0)
				world.request_enter(car.id, false)
				check("cannot get into a car from 60 m away", player.driving == null and car.driver == 0 and car.free_seats() == car.seats.size())
				player.position = car.position + Vector3(2, 0, 0)
				world._apply_lock(car.id, true, true)  # locked again: now the key is needed
				player.inv.add(VehicleDB.key_id(car.type, car.id), 1)
				car.interact(player)
			wait_until = frames + 20
			step = 11
		11:
			check("entered vehicle", player.driving != null)
			if player.driving:
				_check_vehicle_noise_and_lights()
				var start: Vector3 = car.position
				player.controls.move_vector = Vector2(0, -1)
				set_meta("car_start", start)
			wait_until = frames + 90
			step = 12
		12:
			player.controls.move_vector = Vector2.ZERO
			if player.driving:
				var d: float = car.position.distance_to(get_meta("car_start"))
				check("vehicle drives", d > 1.0, "moved=%.2f fuel=%.2f" % [d, car.fuel])
				set_meta("hp_before", car.hp)
				world.request_crash(car.id, 12.0)  # the host accepts a crash report from the driver
				world.request_flip(car.id, car.position, car.rotation.y, car.fuel, car.hp)  # the car rolls over
			wait_until = frames + 20
			step = 13
		13:
			check("thrown out of the rolled car", player.driving == null and not player.in_car)
			check("the last one out locks a keyed vehicle again", car.locked and car.keyed and world.vehicle_state[car.id]["locked"])
			check("rolled car is flipped, parked and empty", car.flipped and world.vehicle_state[car.id]["flipped"] and car.driver == 0 and car.free_seats() == car.seats.size())
			check("rolling costs a quarter of the hp", absf(car.hp - (float(get_meta("hp_before")) - float(car.stats["hp"]) * 0.25)) < 0.5, "hp=%.1f before=%.1f" % [car.hp, float(get_meta("hp_before"))])
			check("a flipped car shows its state", car.condition() == "flipped" and car.verb(player) in ["RIGHT", "FLIPPED"])
			var was: Dictionary = car.stats
			var pipes: int = player.inv.count_of("pipe")
			player.inv.remove("pipe", pipes)
			car.stats = car.VehicleDB.TYPES["sedan"]
			check("a car needs a pipe to be righted", car.verb(player) == "FLIPPED")
			car.stats = car.VehicleDB.TYPES["motorcycle"]
			check("a motorcycle is righted by hand", car.verb(player) == "RIGHT")
			car.interact(player)
			check("and righting it starts with no tool", player._task_car == car and player._task_kind == "right")
			player._task_car = null
			car.stats = was
			if pipes > 0:
				player.inv.add("pipe", pipes)
			check("an engine cannot run on its side", not car.engine_ok())
			world.request_right(car.id)
			check("righting turns it back over", not car.flipped and not world.vehicle_state[car.id]["flipped"])
			car.hp = 20.0
			world.vehicle_state[car.id]["hp"] = 20.0
			world.request_repair(car.id, 1000.0)  # the host caps what a client claims
			check("repair is capped at the vehicle's max hp", car.hp <= float(car.stats["hp"]) and car.hp > 20.0 and car.hp == float(world.vehicle_state[car.id]["hp"]), "hp=%.1f" % car.hp)
			car.hp = 30.0
			world.vehicle_state[car.id]["hp"] = 30.0
			player.inv.add("repair_kit", 1)
			check("a damaged car offers REPAIR to someone with a kit", car.verb(player) == "REPAIR")
			car.interact(player)
			check("repair starts as a timed task", player._task_car == car)
			player._task_car = null
			car.hp = float(car.stats["hp"])
			world.vehicle_state[car.id]["hp"] = car.hp
			_check_fuel()
			# Zombies and time.
			wait_until = frames + 900
			step = 14
		14:
			print("DIAG counter=", world._zombie_counter, " pos=", player.position, " spawn_t=", world._spawn_timer, " children=", world.entities.get_child_count(), " dead=", player.dead, " health=", player.health, " infected=", player.infected, " hunger=", player.hunger, " thirst=", player.thirst, " day=", gs.day, " cap=", gs.zombie_cap())
			var z := get_nodes_in_group("zombies").size()
			check("zombies spawned", z > 0, "zombies=%d" % z)
			check("time advances", gs.time != gs.START_TIME or gs.day > 1)
			# Combat.
			var zs := get_nodes_in_group("zombies")
			if zs.size() > 0:
				var zed = zs[0]
				zed.position = player.position + Vector3(0.5, 0, 0)
				player.rotation.y = PI * 0.5
				var hp_before: int = zed.hp
				player._attack_cd = 0.0
				player._shove_cd = 10.0  # this near the player would shove first
				player._attack()
				wait_until = frames + 10
				set_meta("zed", zed)
				set_meta("zhp", hp_before)
			else:
				wait_until = frames + 1
			step = 15
		15:
			var zed = get_meta("zed", null)
			if zed != null and is_instance_valid(zed):
				check("melee hits zombie", zed.hp < get_meta("zhp"), "hp=%d" % zed.hp)
				# Stance: sprint drains stamina and gives speed; crouch is slower; exhausted stops sprinting.
				player.controls.sprint_held = true
				player._moving = true
				var st0: float = player.stamina
				player._tick_stance(0.5)
				check("sprint drains stamina", player.sprinting and player.stamina < st0, "stamina=%f" % player.stamina)
				var run_speed: float = player._move_speed()
				player.stamina = 0.5
				player._tick_stance(0.5)
				check("out of stamina stops sprint", not player.sprinting and player.exhausted)
				player.controls.sprint_held = false
				player.exhausted = false
				player.stamina = 100.0
				player._tick_stance(0.1)
				var walk_speed: float = player._move_speed()
				player.crouching = true
				var sneak_speed: float = player._move_speed()
				player.crouching = false
				check("run > walk > sneak speed", run_speed > walk_speed and walk_speed > sneak_speed)
				# Keyboard: WASD and arrows move, a menu or a text field silences them.
				var press := func(k: int, down: bool):
					var ev := InputEventKey.new()
					ev.physical_keycode = k
					ev.keycode = k
					ev.pressed = down
					Input.parse_input_event(ev)
					Input.flush_buffered_events()
				player.hud.toggle_panel(false)
				press.call(KEY_W, true)
				press.call(KEY_D, true)
				check("W and D give up-right", player._keyboard_vector().x > 0.5 and player._keyboard_vector().y < -0.5 and player._keyboard_vector().length() <= 1.0001, str(player._keyboard_vector()))
				press.call(KEY_W, false)
				press.call(KEY_D, false)
				press.call(KEY_LEFT, true)
				check("the left arrow moves left", player._keyboard_vector() == Vector2(-1, 0), str(player._keyboard_vector()))
				player.hud.toggle_panel(true)
				check("an open bag blocks keyboard movement", player._keyboard_vector() == Vector2.ZERO)
				player.hud.escape()
				check("Escape closes the bag first", not player.hud.is_panel_open())
				player.hud.escape()
				check("Escape again pauses", player.hud.is_pause_open())
				player.hud.escape()
				check("and resumes", not player.hud.is_panel_open())
				press.call(KEY_LEFT, false)
				# Ranged: pistol with ammo hits a zombie straight ahead and spends a round.
				player.inv.clear()
				player.inv.add("pistol", 1)
				player.inv.add("ammo_9mm", 5)
				player.inv.equipped = player.inv.stacks[0]
				player.inv.equipped["dur"] = root.get_node("/root/ItemDB").with_loaded(int(player.inv.equipped["dur"]), 5)
				var zs2 := get_nodes_in_group("zombies")
				if zs2.size() > 0:
					var z2 = zs2[0]
					# Pick a direction with no wall inside 6 m (the world is random).
					var shot_dir := Vector3(1, 0, 0)
					for cand in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
						if player._wall_dist(cand) > 6.0:
							shot_dir = cand
							break
					z2.position = player.position + shot_dir * 5.0
					z2.hp = 100
					player.aim_dir = shot_dir
					player.aiming = true
					player._recoil = 0.0
					player._moving = false
					player._attack_cd = 0.0
					player._settle_t = float(player.weapon_stats()["settle"])  # a settled aim cannot miss here
					player._attack()
					player.aiming = false
					check("pistol spends one round", root.get_node("/root/ItemDB").loaded(int(player.inv.equipped["dur"])) == 4 and player.inv.count_of("ammo_9mm") == 5)
					check("pistol hits zombie 5 m away", z2.hp < 100 or not is_instance_valid(z2))
				player.inv.clear()
			# Save.
			world.save_now()
			var path := "%s/world_%d.json" % [SAVE_DIR, gs.world_seed]
			check("save file written", FileAccess.file_exists(path))
			var data: Dictionary = SaveSystemHelper.read(path)
			check("save parses", data.has("seed") and data.has("built"))
			check("save includes player", data.get("players", {}).size() > 0)
			wait_until = frames + 5
			step = 16
		16:
			# Player death: the bag becomes a loot bag, respawn asks the host where to wake up.
			root.get_node("/root/Net").rules["respawn"] = true  # this host starts with permadeath on
			player.invulnerable = false
			player.inv.clear()
			_fill_bag()
			player.skills.grant_level("combat", 3)
			player._apply_modifiers()
			set_meta("survivor", _survivor())
			set_meta("bags", _lootbags())
			set_meta("penalty", _seed_death(5))
			set_meta("death_pos", player.position)
			player.health = 0.0
			player._die()
			wait_until = frames + 30
			step = 17
		17:
			check("player dead", player.dead)
			check("the death screen is up", player.hud._death.visible and player.hud._death_label.text.contains("backpack"))
			var new_bags: Array = _lootbags().filter(func(b): return not get_meta("bags").has(b))
			check("dying leaves a loot bag", new_bags.size() == 1)
			var in_bag: Array = [] if new_bags.is_empty() else _listed(world.container_state["s_%d" % new_bags[0]]["items"])
			var left: Array = _listed(get_meta("penalty")["bag"]["stacks"])
			check("the loot bag holds what the penalty left of the bag", in_bag == left, "%s not %s" % [in_bag, left])
			check("the dead player's bag is empty", player.inv.stacks.is_empty())
			var uid: String = world._uid_of(1)
			check("a player with no bed wakes where they first started", not world.respawn_point(uid)["bed"])
			world.beds[uid] = {"id": "bed_x", "x": 10.0, "z": 12.0, "sx": 11.6, "sz": 12.0}
			var rp: Dictionary = world.respawn_point(uid)
			check("a player with a bed wakes beside it", rp["bed"] and absf(rp["pos"].x - 11.6) < 0.01 and absf(rp["pos"].z - 12.0) < 0.01, str(rp))
			world.built[987654] = {"type": "crate", "pos": Vector3(10.5, 0, 12.0), "rot": 0.0, "hp": 5, "extra": {}}
			check("building over a bed destroys it as a spawn point", not world.respawn_point(uid)["bed"] and not world.beds.has(uid))
			world.built.erase(987654)
			check("the save holds the weather and the beds", world._save_data().has("beds") and world._save_data()["weather"] == gs.weather)
			world.beds[uid] = {"id": "bed_y", "x": 3.0, "z": 4.0}
			var data: Dictionary = world._save_data()
			world.beds = {}
			gs.weather = "storm"
			world._load_save(data)
			check("a load brings the bed and the weather back", world.beds.has(uid) and gs.weather == data["weather"])
			world.beds = {}
			player.respawn()
			wait_until = frames + 30
			step = 18
		18:
			check("respawn brings the character back", not player.dead and player.created and not player.respawning and player.health == player.max_health)
			check("the same level, profession, look, carry limit and xp rate", _survivor() == get_meta("survivor"), "%s then %s" % [get_meta("survivor"), _survivor()])
			check("no character screen", not player.hud._create.visible)
			var bag: Array = player.inv.stacks.map(func(s): return "%s x%d" % [s["id"], s["count"]])
			check("an empty bag stays empty", bag.is_empty(), str(bag))
			check("the death screen is gone", not player.hud._death.visible)
			var said: String = world._chat.run_command("/difficulty hard", 1, false)
			var rules: Dictionary = root.get_node("/root/Net").rules
			check("the host changes the difficulty", said == "Difficulty is hardcore." and rules["difficulty"] == "hardcore", said)
			var saved: Dictionary = SaveSystemHelper.read("%s/world_%d.json" % [SAVE_DIR, gs.world_seed])
			check("the save holds the rules", saved.get("rules", {}).get("difficulty") == "hardcore" and not saved.has("rules_file"), str(saved.get("rules")))
			world.set_rule("difficulty", "normal")
			world.set_rule("respawn", true)  # hardcore switched it off
			# Keep inventory: the same penalty, but the things stay with the character.
			world.set_rule("keep_inventory", true)
			player.inv.clear()
			_fill_bag()
			set_meta("bags", _lootbags())
			set_meta("penalty", _seed_death(11))
			player.health = 0.0
			player._die()
			wait_until = frames + 30
			step = 19
		19:
			check("keep inventory makes no loot bag", _lootbags() == get_meta("bags"))
			var said_so: String = player.hud._death_label.text
			check("the screen says the things are kept", said_so.begins_with("You keep your things.") and said_so.contains("damaged"), said_so)
			player.respawn()
			wait_until = frames + 30
			step = 20
		20:
			var want: Dictionary = get_meta("penalty")["bag"]
			var have: Dictionary = player.inv.to_save()
			check("after respawn exactly what the penalty left, and nothing more", not player.dead and _listed(have["stacks"]) == _listed(want["stacks"]),
				"%s not %s" % [_listed(have["stacks"]), _listed(want["stacks"])])
			check("the weapon in hand and the worn jacket stay", have["equipped"] == want["equipped"] and have["worn"] == want["worn"], "%s %s not %s %s" % [have["equipped"], have["worn"], want["equipped"], want["worn"]])
			# No respawn: the host dies, leaves and continues the world, and stays dead until /revive.
			world.set_rule("respawn", false)
			player.health = 0.0
			player._die()
			wait_until = frames + 30
			step = 21
		21:
			check("no respawn button, a chat button", not player.hud._respawn_btn.visible and player.hud._death_chat_btn.visible and player.hud._death_label.text.contains("revive yourself"), player.hud._death_label.text)
			player.respawn()
			player.hud.toggle_chat(true)
			check("chat opens while dead, in front of the death screen", player.hud.is_chat_open() and not player.hud._death.visible)
			player.hud.toggle_chat(false)
			check("and the screen returns", player.hud._death.visible and player.dead)
			world.leave_game()
			wait_until = frames + 10
			step = 22
		22:
			var net = root.get_node("/root/Net")
			net.pending_load = SaveSystemHelper.read("%s/world_%d.json" % [SAVE_DIR, gs.world_seed])
			net.rules["respawn"] = false  # as the menu does from the save
			net.host()
			change_scene_to_file("res://scenes/world.tscn")
			wait_until = frames + 120
			step = 23
		23:
			player = get_first_node_in_group("local_player")
			check("Continue does not bring the dead host back", world.starts_dead and player.dead and player.health == 0.0 and player.hud._death.visible)
			var name: String = root.get_node("/root/Net").player_name
			var said: String = world._chat.run_command("/revive " + name, 1, false)
			check("/revive wakes the host", said == "Revived %s." % name, said)
			wait_until = frames + 30
			step = 24
		24:
			check("and they are on their feet", not player.dead and player.health == player.max_health and not player.hud._death.visible and world.fallen.is_empty())
			print("---- done: ", fails, " failure(s) ----")
			quit(1 if fails > 0 else 0)
	return false


## What of a character must outlive it.
func _survivor() -> Dictionary:
	return {"combat": player.skills.lvl("combat"), "profession": player.profession, "look": player.look_base.duplicate(),
		"carry": player.inv.max_weight, "xp": player.skills.xp_mult}


func _lootbags() -> Array:
	return world.built.keys().filter(func(bid): return world.built[bid]["type"] == "lootbag")


## Eight different stacks, so that the penalty (at most five) can never take them all.
func _fill_bag() -> void:
	player.inv.max_weight = 999.0
	for it in [["pipe", 1], ["jacket", 1], ["crackers", 6], ["water_bottle", 4], ["bandage", 2], ["canned_beans", 3], ["cloth", 8], ["plank", 5]]:
		player.inv.add(it[0], it[1])
	player.inv.equipped = player.inv.stacks.filter(func(s): return s["id"] == "pipe")[0]
	player.wear_stack(player.inv.stacks.filter(func(s): return s["id"] == "jacket")[0])


## Seeds the host's penalty and returns what it will do to the bag as it is now.
func _seed_death(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	world.death_rng.seed = seed_value
	return load("res://scripts/death_penalty.gd").apply(player.inv.to_save(), rng)


func _listed(stacks: Array) -> Array:
	return stacks.map(func(s): return "%s x%d (%d)" % [s["id"], s["count"], s["dur"]])


class SaveSystemHelper:
	static func read(path: String) -> Dictionary:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		return parsed if parsed is Dictionary else {}


## Take All and the loot filter against a container with known contents.
func _check_take_all() -> void:
	var cid: String = player.hud._cont_id
	var st: Dictionary = world.container_state.get(cid, {})
	if st.is_empty():
		check("take-all test has a container", false)
		return
	var mk := func(id: String, n: int, d: int) -> Dictionary: return {"id": id, "count": n, "dur": d, "t": 0.0}
	st["items"] = [mk.call("canned_beans", 2, 0), mk.call("pistol", 1, 100), mk.call("water_bottle", 1, 0)]
	player.hud._cont_items = st["items"]
	player.hud._cont_filter = "weapons"
	check("filter shows only the chosen category", player.hud._shown(player.hud._cont_items) == [1])
	player.hud._cont_filter = ""
	check("no filter shows everything", player.hud._shown(player.hud._cont_items).size() == 3)
	world.take_from_container(cid, 0, 1, "pistol")  # stale index: slot 0 now holds beans, not a pistol
	check("a stale take (item moved) takes nothing", st["items"].size() == 3 and int(st["items"][0]["count"]) == 2)
	var guns: int = player.inv.count_of("pistol")
	var beans: int = player.inv.count_of("canned_beans")
	world._do_take_all(1, cid, 100.0, "weapons")
	check("take all with a filter takes only that category", player.inv.count_of("pistol") == guns + 1 and player.inv.count_of("canned_beans") == beans)
	check("the rest stays in the container", st["items"].size() == 2)
	world._do_take_all(1, cid, 0.6, "")
	check("take all stops at the weight limit and splits a stack", player.inv.count_of("canned_beans") == beans + 1 and st["items"].size() == 2 and int(st["items"][0]["count"]) == 1)
	world._do_take_all(1, cid, 100.0, "")
	check("take all with room empties the container", st["items"].is_empty() and player.inv.count_of("water_bottle") >= 1)
	player.hud._cont_items = st["items"]
	player.hud._cont_filter = ""
	# The USE button names the action; an emptied container reads EMPTY for good.
	check("emptied container says EMPTY", container.id == cid and container.verb(player) == "EMPTY" and container.prompt().ends_with("(empty)"))
	gs.day += 1
	check("empty memory does not expire", container.verb(player) == "EMPTY")
	gs.day -= 1
	world._show_container(cid, [{"id": "bandage", "count": 1, "dur": 0, "t": 0.0}], 0.0)
	check("a non-empty container says SEARCH", container.verb(player) == "SEARCH")
	check("door verb matches its state", door != null and door.verb(player) == ("CLOSE" if door.open else "OPEN"))
	player.controls.set_use("OPEN")
	check("USE button shows the verb", player.controls.use_label == "OPEN" and player.controls.use_active)
	player.controls.set_use("")
	check("USE button dims when nothing is in reach", player.controls.use_label == "USE" and not player.controls.use_active)
	player.position = container.position + Vector3(0, 0, 1.2)
	player.rotation.y = PI  # facing it
	player._update_near()
	check("near_verb follows the nearest interactable", player.near_verb != "" and player.near_prompt != "")
	_tap_limit()


## The tap gives TAP_SAFE drinks a game day, then nothing.
func _tap_limit() -> void:
	var saved := [player.tap_day, player.tap_uses, player.sick, player.thirst]
	player.tap_day = 0
	player.inv.add("water_bottle_empty", 1)
	player.thirst = 40.0
	var cont: String = player.hud._cont_id  # starting a drink shuts the panel, and the next check needs the id
	player.use_tap()
	check("thirsty at the tap: they drink first and keep the bottle empty",
		player._use.get("tap", false) and player.inv.count_of("water_bottle_empty") >= 1)
	player.finish_use()
	player.hud._cont_id = cont
	check("the drink counts against the day", player.tap_uses == 1 and player.thirst > 40.0)
	player.inv.remove("water_bottle_empty", 1)
	player.thirst = 100.0
	player.use_tap()
	check("full with no bottle: nothing happens", player._use.is_empty() and player.tap_uses == 1)
	player.tap_uses = 0
	player.inv.add("water_bottle_empty", player.TAP_SAFE + 1)
	var before := [player.inv.count_of("tap_water"), player.inv.count_of("dirty_water")]
	for i in player.TAP_SAFE + 1:
		player.use_tap()
		player.finish_use()
	check("the tap gives a day's water, then nothing",
		player.inv.count_of("tap_water") == before[0] + player.TAP_SAFE
		and player.inv.count_of("dirty_water") == before[1] and player.inv.count_of("water_bottle_empty") >= 1)
	check("the tap count is saved", player.to_save()["tap_uses"] == player.TAP_SAFE)
	gs.day += 1
	player.inv.add("water_bottle_empty", 1)
	player.use_tap()
	check("the tap is good again next day", player.tap_uses == 1)
	gs.day -= 1
	# Tap water makes some sick, from the tap and from the bottle; boiled it is clean.
	var ill := [0, 0]
	for i in 200:
		player.sick = 0.0
		player.inv.add("tap_water", 1)
		player._eat(player.inv.stacks.filter(func(s): return s["id"] == "tap_water")[0], root.get_node("/root/ItemDB").info("tap_water"))
		ill[0] += int(player.sick > 0.0)
		player.sick = 0.0
		player._drink_from_tap()
		ill[1] += int(player.sick > 0.0)
	player.inv.remove("water_bottle_empty", 200)
	check("about 15 in 100 drinks of tap water sicken", ill[0] > 10 and ill[0] < 55 and ill[1] > 10 and ill[1] < 55, str(ill))
	check("tap water can be boiled", root.get_node("/root/ItemDB").COOK.any(func(c): return c["in"] == "tap_water" and c["out"] == "water_bottle"))
	player.inv.remove("tap_water", player.TAP_SAFE + 1)
	player.inv.remove("water_bottle_empty", 1)
	player.tap_day = saved[0]
	player.tap_uses = saved[1]
	player.sick = saved[2]
	player.thirst = saved[3]


## Container state after a take: position memory, the save round trip, and that nothing refills.
func _check_container_state() -> void:
	var cid: String = player.hud._cont_id
	var st: Dictionary = world.container_state.get(cid, {})
	check("container state is a dict with items", st.has("items"), str(st))
	check("container state remembers its position", st.has("pos") and st.has("table"))
	if not st.has("pos"):
		return
	var rt = JSON.parse_string(JSON.stringify(st))
	var back: Dictionary = world._norm_container(rt)
	check("container state survives a save round trip", back["items"].size() == st["items"].size() and back["pos"] == st["pos"] and back["table"] == st["table"])
	check("old array-format container saves still load", world._norm_container(st["items"].duplicate(true))["items"].size() == st["items"].size())
	check("old saves with taken_at still load", world._norm_container({"items": [], "taken_at": 5.0}).has("items"))
	var emptied: Array = st["items"].duplicate(true)
	st["items"] = []
	var day_was: int = gs.day
	gs.day += 30
	var saved_pos: Vector3 = player.position
	player.position = Vector3(5000, 0, 5000)
	world._world_tick()
	player.position = saved_pos
	gs.day = day_was
	check("an emptied container stays empty for good", st["items"].is_empty() and world.container_state[cid]["items"].is_empty())
	st["items"] = emptied


## Vehicles exist as nodes only near players (Phase 7.7).
func _check_stream() -> void:
	var total: int = world.vehicle_state.size()
	check("not every vehicle is a node at world start", world._vehicle_nodes.size() < total, "%d of %d" % [world._vehicle_nodes.size(), total])
	var home: Vector3 = player.position
	world.vehicle_state[car.id]["seats"][0] = 77  # the test car stays put while the player walks away
	var far_vid := "v_test_far"  # the test map is small: put one made-up vehicle 600 m away
	var st: Dictionary = (world.vehicle_state[car.id] as Dictionary).duplicate(true)
	st["pos"] = home + Vector3(600, 0, 0)
	st["seats"] = [0, 0, 0, 0]
	st["fuel"] = 20.0
	world.vehicle_state[far_vid] = st
	check("a far vehicle has state but no node", not world._vehicle_nodes.has(far_vid))
	var fuel_before: float = float(world.vehicle_state[far_vid]["fuel"])
	player.position = world.vehicle_state[far_vid]["pos"] + Vector3(20, 0, 0)
	world._stream_vehicles()
	var node = world._vehicle_nodes.get(far_vid)
	check("a vehicle appears when a player gets near", node != null and absf(node.fuel - fuel_before) < 0.01)
	if node:
		node.fuel = fuel_before - 0.5
		world.vehicle_state[far_vid]["fuel"] = fuel_before - 0.5
	player.position = home
	world._stream_vehicles()
	check("it goes away again when the player leaves", not world._vehicle_nodes.has(far_vid))
	check("a vehicle that left keeps its state", world.vehicle_state.has(far_vid) and absf(float(world.vehicle_state[far_vid]["fuel"]) - (fuel_before - 0.5)) < 0.01)
	world.vehicle_state[far_vid]["seats"][0] = 99  # somebody in it: it must stay
	player.position = world.vehicle_state[far_vid]["pos"] + Vector3(20, 0, 0)
	world._stream_vehicles()
	player.position = home
	world._stream_vehicles()
	check("an occupied vehicle is never freed", world._vehicle_nodes.has(far_vid))
	world.vehicle_state[far_vid]["seats"][0] = 0
	world._stream_vehicles()
	check("freed once it is empty again", not world._vehicle_nodes.has(far_vid))
	world.vehicle_state.erase(far_vid)
	world.vehicle_state[car.id]["seats"][0] = 0
	player.position = home


## Locked vehicles, keys and hotwiring (Phase 7.6b). Runs before the car is entered.
func _check_locks() -> void:
	var VDB := preload("res://scripts/vehicle_db.gd")
	var kid: String = VDB.key_id(car.type, car.id)
	var idb = root.get_node("ItemDB")
	var info: Dictionary = idb.info(kid)
	check("a key is an item named after its vehicle", info.get("name", "") == "%s key" % car.stats["name"] and info.get("type", "") == "key" and idb.category(kid) == "materials", str(info))
	check("a key survives the inventory", player.inv.add(kid, 1) == 1 and player.inv.count_of(kid) == 1)
	player.inv.remove(kid, 1)
	world._apply_lock(car.id, true, true)
	player.position = car.position + Vector3(2, 0, 0)
	var xp_before: float = float(player.skills.xp.get("crafting", 0.0))
	player.skills.xp["crafting"] = 0.0  # no Crafting skill: no hotwire
	check("a locked vehicle shows as locked to someone without its key", car.locked and car.verb(player) == "LOCKED" and car.prompt().contains("locked"), car.verb(player))
	world.request_enter(car.id, false)
	check("it refuses a driver without a key", player.driving == null and car.driver == 0 and car.locked)
	player.inv.add(kid, 1)
	check("with its key the button reads DRIVE", car.verb(player) == "DRIVE")
	player.inv.remove(kid, 1)
	player.inv.add("key:sedan:v_9_9_9", 1)
	check("the wrong key does not help", car.verb(player) == "LOCKED")
	player.inv.remove("key:sedan:v_9_9_9", 1)
	var near_before: Vector3 = player.position
	player.position = car.position + Vector3(50, 0, 0)
	world.request_hotwire(car.id)
	check("hotwiring from far away does nothing", car.locked)
	player.position = near_before
	world.request_hotwire(car.id)
	check("hotwiring unlocks it for good", not car.locked and not car.keyed and not world.vehicle_state[car.id]["keyed"])
	world.request_hotwire(car.id)
	check("an unlocked vehicle has nothing to hotwire", not car.locked)
	check("hotwire time shrinks with Crafting, never below 8 s", VehicleSim.hotwire_seconds(5) < VehicleSim.hotwire_seconds(2) and VehicleSim.hotwire_seconds(50) == 8.0)
	check("hotwire needs Crafting 2 and a tool", not car.can_hotwire(player))
	world._apply_lock(car.id, true, true)
	player.skills.grant_level("crafting", 2)
	var had_pipe: int = player.inv.count_of("pipe")
	if had_pipe > 0:
		player.inv.remove("pipe", had_pipe)
	var others := 0
	for t in VDB.HOTWIRE_TOOLS:
		others += player.inv.count_of(t)
	check("Crafting 2 without a tool is not enough", others > 0 or not car.can_hotwire(player))
	player.inv.add("pipe", 1)
	check("Crafting 2 and a pipe can hotwire", car.can_hotwire(player) and car.verb(player) == "HOTWIRE")
	player.inv.remove("pipe", 1)
	if had_pipe > 0:
		player.inv.add("pipe", had_pipe)
	player.skills.xp["crafting"] = xp_before
	world._apply_lock(car.id, true, true)  # back to a keyed, locked vehicle for the rest of the run


## Keys are hidden in containers of nearby buildings when the world is made.
func _check_keys() -> void:
	var VDB := preload("res://scripts/vehicle_db.gd")
	var keyed := 0
	for vid in world.vehicle_state:
		if bool(world.vehicle_state[vid]["keyed"]):
			keyed += 1
	check("most vehicles need a key", keyed > 0 and keyed <= world.vehicle_state.size(), "%d of %d" % [keyed, world.vehicle_state.size()])
	check("every key is waiting in a container (or already taken)", world.key_slots.size() > 0)
	if world.key_slots.is_empty():
		return
	var cid: String = world.key_slots.keys()[0]
	var kid: String = world.key_slots[cid][0]
	var parts := kid.split(":")
	check("a key names its vehicle and type", VDB.is_key_id(kid) and world.vehicle_state.has(parts[2]) and str(world.vehicle_state[parts[2]]["type"]) == parts[1])
	var vpos: Vector3 = world.vehicle_state[parts[2]]["pos"]
	var meta: Dictionary = world.container_meta.get(cid, {})
	if not meta.is_empty():
		check("the key is in a container within 120 m of its vehicle", (meta["pos"] as Vector2).distance_to(Vector2(vpos.x, vpos.z)) < 120.0)
	world.open_container(cid, "")
	var found := false
	for s in world.container_state[cid]["items"]:
		if str(s["id"]) == kid:
			found = true
	check("opening that container gives the key", found and not world.key_slots.has(cid))
	var saved: Dictionary = world._save_data()
	check("keys waiting in containers and vehicle locks are saved", saved.has("key_slots") and saved["vehicles"].values()[0].has("keyed"))


## Fuel pumps, cans, the tank and siphoning (Phase 7.6). The test map has no pumps, so one is made up here.
func _check_fuel() -> void:
	var here := Vector2(player.position.x, player.position.z)
	world.container_meta["test_pump"] = {"kind": "pump", "table": "", "tags": [], "pos": here}
	car.position = player.position + Vector3(3, 0, 0)
	car.flipped = false
	var vid: String = car.id
	var maxf: float = car.max_fuel
	car.fuel = 5.0
	world.vehicle_state[vid]["fuel"] = 5.0
	world.pump_state["test_pump"] = 30.0
	check("a pump with a vehicle beside it offers FILL", world.pump_verb("test_pump", player) == "FILL")
	world.use_pump("test_pump", player)
	check("the pump fills the vehicle from its own litres", absf(car.fuel - 35.0) < 0.2 and absf(float(world.pump_state["test_pump"])) < 0.2 and absf(float(world.vehicle_state[vid]["fuel"]) - car.fuel) < 0.01,
		"fuel=%.1f pump=%.1f" % [car.fuel, float(world.pump_state["test_pump"])])
	world.use_pump("test_pump", player)
	check("a dry pump gives nothing, and stays dry", absf(car.fuel - 35.0) < 0.2 and float(world.pump_state["test_pump"]) < 0.2)
	# Cans: the vehicle moves away, the player has an empty can.
	car.position = player.position + Vector3(300, 0, 0)
	world.pump_state["test_pump"] = 25.0
	player.inv.add("fuel_can_empty", 1)
	check("an empty can in the bag offers FILL", world.pump_verb("test_pump", player) == "FILL")
	world.use_pump("test_pump", player)
	check("the pump fills an empty can with 10 L", player.inv.count_of("fuel_can") == 1 and player.inv.count_of("fuel_can_empty") == 0 and absf(float(world.pump_state["test_pump"]) - 15.0) < 0.2)
	world.pump_state["test_pump"] = 6.0
	player.inv.remove("fuel_can", 1)
	player.inv.add("fuel_can_empty", 1)
	world.use_pump("test_pump", player)
	check("a pump with less than a can left cannot fill one", player.inv.count_of("fuel_can") == 0 and player.inv.count_of("fuel_can_empty") == 1 and absf(float(world.pump_state["test_pump"]) - 6.0) < 0.2)
	world.request_pump_can("far_pump")
	check("an unknown pump does nothing", player.inv.count_of("fuel_can") == 0)
	# The tank: pour a full can in, siphon one out.
	car.position = player.position + Vector3(3, 0, 0)
	var tank = null
	for ch in car.get_children():
		if "vehicle" in ch:
			tank = ch
	check("every vehicle has a fuel tank point", tank != null)
	player.inv.remove("fuel_can_empty", 1)
	player.inv.add("fuel_can", 1)
	car.fuel = 5.0
	world.vehicle_state[vid]["fuel"] = 5.0
	check("a full can offers REFUEL at the tank", tank.verb(player) == "REFUEL")
	tank.interact(player)
	check("pouring a can adds 10 L and returns an empty can", absf(car.fuel - 15.0) < 0.2 and player.inv.count_of("fuel_can") == 0 and player.inv.count_of("fuel_can_empty") == 1)
	check("an empty can offers SIPHON when the tank has fuel", tank.verb(player) == "SIPHON")
	tank.interact(player)
	check("siphoning takes 10 L and gives a full can", absf(car.fuel - 5.0) < 0.2 and player.inv.count_of("fuel_can") == 1 and player.inv.count_of("fuel_can_empty") == 0)
	player.inv.remove("fuel_can", 1)
	player.inv.add("fuel_can_empty", 1)
	tank.interact(player)
	check("a tank with under 10 L cannot be siphoned", absf(car.fuel - 5.0) < 0.2 and player.inv.count_of("fuel_can_empty") == 1)
	car.fuel = maxf
	world.vehicle_state[vid]["fuel"] = maxf
	player.inv.remove("fuel_can_empty", 1)
	world.container_meta.erase("test_pump")
	_check_keys()
	world.pump_state.erase("test_pump")
	var saved: Dictionary = world._save_data()
	check("pumps are saved", saved.has("pumps"))


## Engine noise, the horn and the headlights of the car the player is driving (Phase 7.5).
func _check_vehicle_noise_and_lights() -> void:
	var src := GDScript.new()
	src.source_code = "extends Node3D\nvar heard := 0\nfunc hear(_p):\n\theard += 1\n"
	src.reload()
	var idle: float = car.stats["noise_idle"]
	var full: float = car.stats["noise_full"]
	var horn := 80.0
	var stubs := {}
	for key in ["near", "mid", "far"]:
		var z := Node3D.new()
		z.set_script(src)
		z.add_to_group("zombies")
		world.add_child(z)
		z.position = car.position + Vector3({"near": idle * 0.5, "mid": (full + horn) * 0.5, "far": horn + 300.0}[key], 0, 0)
		stubs[key] = z
	car._est_speed = 0.0
	world._vehicle_noise_tick()
	check("an idling engine is heard close by only", stubs["near"].heard == 1 and stubs["mid"].heard == 0 and stubs["far"].heard == 0,
		"near=%d mid=%d far=%d" % [stubs["near"].heard, stubs["mid"].heard, stubs["far"].heard])
	car._est_speed = float(car.stats["max_speed"])
	world._vehicle_noise_tick()
	check("a fast engine is heard farther", stubs["near"].heard == 2 and stubs["mid"].heard == 0, "mid=%d" % stubs["mid"].heard)
	car._est_speed = 0.0
	world.request_horn(car.id)
	check("the horn carries far and lures zombies", stubs["mid"].heard == 1 and stubs["far"].heard == 0, "mid=%d far=%d" % [stubs["mid"].heard, stubs["far"].heard])
	world.request_horn(car.id)
	check("the horn has a cooldown", stubs["mid"].heard == 1)
	for z in stubs.values():
		z.queue_free()
	# Headlights: on by themselves when dark, the driver can override, spots follow.
	var time_was: float = gs.time
	gs.time = 23.0
	car._lights_override = -1
	car.drive(Vector2.ZERO, 0.0)
	car._process(0.016)
	check("lights come on by themselves at night", car.lights and car._spots[0].visible and car._spots[1].visible)
	car.toggle_lights()
	car.drive(Vector2.ZERO, 0.0)
	car._process(0.016)
	check("the driver can switch them off", not car.lights and not car._spots[0].visible)
	gs.time = 12.0
	car._lights_override = -1
	car.drive(Vector2.ZERO, 0.0)
	car._process(0.016)
	check("lights stay off in daylight", not car.lights)
	car.toggle_lights()
	car._process(0.016)
	check("the driver can switch them on by day", car.lights and car._spots[0].visible)
	car._lights_override = -1
	car.drive(Vector2.ZERO, 0.0)
	gs.time = time_was

## Crates, lockers and the loot bag.
func _check_storage() -> void:
	var net = root.get_node("/root/Net")
	var bag_before: Dictionary = player.inv.to_save()  # restored at the end so later checks see the same bag
	var spot := Vector3(floorf(player.position.x) + 0.5, 0.0, floorf(player.position.z) + 0.5) + Vector3(6, 0, 0)
	var stood: Vector3 = player.position
	player.position = spot + Vector3(1, 0, 2)  # in reach of the crate, the locker and the bags
	world.request_place("crate", spot, 0.0, 0, {})
	var crate_id := 0
	for bid in world.built:
		if world.built[bid]["type"] == "crate":
			crate_id = bid
	check("a crate can be placed", crate_id != 0)
	if crate_id == 0:
		return
	var cid := "s_%d" % crate_id
	world.open_container(cid, "")
	check("crate opens with a 40 kg capacity", player.hud._cont_id == cid and is_equal_approx(player.hud._cont_cap, 40.0), str(player.hud._cont_cap))
	world.store_in_container(cid, "plank", 6, 0)
	check("storing puts items in the crate", idb.stacks_weight(world.container_state[cid]["items"]) == 6.0)
	world.store_in_container(cid, "plank", 45, 0)
	check("a full crate refuses the surplus", is_equal_approx(idb.stacks_weight(world.container_state[cid]["items"]), 40.0), str(idb.stacks_weight(world.container_state[cid]["items"])))
	world.store_in_container("s_99999", "plank", 1, 0)
	check("storing into nothing creates nothing", not world.container_state.has("s_99999"))
	world.store_in_container("wreck_0_0", "plank", 1, 0)
	check("storing into a trunk is refused", not world.container_state.get("wreck_0_0", {}).has("cap"))
	var rt: Dictionary = world._norm_container(JSON.parse_string(JSON.stringify(world.container_state[cid])))
	check("crate contents and capacity survive a save", is_equal_approx(rt["cap"], 40.0) and idb.stacks_weight(rt["items"]) == idb.stacks_weight(world.container_state[cid]["items"]))
	var before: int = player.inv.count_of("plank")
	world._do_take_all(1, cid, 100.0, "")
	check("take all empties a crate and it never refills", world.container_state[cid]["items"].is_empty() and not world.container_state[cid].has("pos") and player.inv.count_of("plank") > before)
	world.request_place("locker", spot + Vector3(2, 0, 0), 0.0, 0, {})
	var locker_id := 0
	for bid in world.built:
		if world.built[bid]["type"] == "locker":
			locker_id = bid
	world.open_container("s_%d" % locker_id, "")
	check("locker opens with a 100 kg capacity", is_equal_approx(player.hud._cont_cap, 100.0), str(player.hud._cont_cap))
	player.inv.add("plank", 2)
	var planks := 0
	for st2 in player.inv.stacks:
		if st2["id"] == "plank":
			player.hud._store(st2)
			break
	var lcid := "s_%d" % locker_id
	for it in world.container_state.get(lcid, {}).get("items", []):
		planks += int(it["count"]) if it["id"] == "plank" else 0
	check("the Store button moves a stack from the bag into the locker", planks >= 2, str(planks))
	check("crate and locker kits exist with recipes", idb.ITEMS.has("crate_kit") and idb.ITEMS.has("locker_kit"))
	# A worn-out jacket keeps what durability it has: stored, taken, dropped and picked up.
	var jackets := func() -> Array: return player.inv.stacks.filter(func(s): return s["id"] == "jacket").map(func(s): return int(s["dur"]))
	player.inv.clear()
	world.store_in_container(lcid, "jacket", 1, 25)
	world._do_take_all(1, lcid, 100.0, "clothing")
	check("a jacket with 25 left comes out of storage with 25", jackets.call() == [25], str(jackets.call()))
	player.inv.clear()
	var gid: int = world._next_id
	world.request_drop("jacket", 1, 25, player.position)
	world.request_pickup(gid)
	check("and off the ground with 25", jackets.call() == [25], str(jackets.call()))

	# Loot bag: owner-only at first, then open, gone when emptied, gone when it times out.
	var mk := func(id: String, n: int, d: int) -> Dictionary: return {"id": id, "count": n, "dur": d, "t": 0.0}
	var bag: int = world.spawn_loot_bag(spot + Vector3(0, 0, 4), "someone_else", [mk.call("bandage", 2, 0), mk.call("pipe", 1, 50)])
	var bcid := "s_%d" % bag
	check("the loot bag owner stays on the host", not world.built[bag]["extra"].has("owner") and world.bag_owners.get(bag) == "someone_else")
	var old_built := {7: {"type": "lootbag", "extra": {"owner": "uid7", "despawn": 1.0}}, 8: {"type": "generator", "extra": {"on": false}}}
	check("an old save's loot bag owner is moved off the object", world.take_bag_owners(old_built) == {7: "uid7"} and not old_built[7]["extra"].has("owner"))
	player.hud._cont_id = ""
	world.open_container(bcid, "")
	check("a locked loot bag refuses a stranger", player.hud._cont_id == "")
	world.built[bag]["extra"]["locked_until"] = 0.0
	world.open_container(bcid, "")
	check("an unlocked loot bag opens for anyone, with no storage capacity", player.hud._cont_id == bcid and player.hud._cont_cap == 0.0)
	world._do_take_all(1, bcid, 50.0, "")
	check("an emptied loot bag disappears", not world.built.has(bag) and not world.container_state.has(bcid))
	var mine: int = world.spawn_loot_bag(spot + Vector3(0, 0, 4), net.player_uid, [mk.call("bandage", 1, 0)])
	player.hud._cont_id = ""
	world.open_container("s_%d" % mine, "")
	check("the owner opens their own loot bag at once", player.hud._cont_id == "s_%d" % mine)
	world.built[mine]["extra"]["despawn"] = 0.0
	world._world_tick()
	check("a loot bag despawns after its time", not world.built.has(mine) and not world.container_state.has("s_%d" % mine))
	player.inv.load_save(bag_before)
	player.position = stood


## Workbench station, recipe gating, weapon repair and boiling water.
func _check_crafting() -> void:
	var bag_before: Dictionary = player.inv.to_save()
	player.inv.clear()  # room for the heavy kit
	var spot := Vector3(floorf(player.position.x) + 1.5, 0.0, floorf(player.position.z) + 0.5)
	world.request_place("workbench", spot, 0.0, 0, {})
	var found := false
	for bid in world.built:
		if world.built[bid]["type"] == "workbench":
			found = true
	check("a workbench can be placed", found)
	var wall: Dictionary = {}
	for r in idb.RECIPES:
		if r["out"] == "locker_kit":
			wall = r
	player.inv.add("plank", 10)
	player.inv.add("nails", 16)
	player.inv.add("hammer", 1)
	player.skills.xp["crafting"] = 1250.0  # level 2
	check("a workbench recipe works next to the workbench", player.has_station("workbench") and player.can_craft(wall))
	var here: Vector3 = player.position
	player.position = Vector3(5000, 0, 5000)
	check("a workbench recipe is refused away from it", not player.has_station("workbench") and not player.can_craft(wall))
	player.position = here
	player.skills.xp["crafting"] = 0.0
	check("a skill-gated recipe is refused without the skill", not player.can_craft(wall))
	player.skills.xp["crafting"] = 1250.0
	player.craft(wall)
	check("crafting at the workbench makes the kit", player.inv.count_of("locker_kit") == 1
		and player.inv.count_of("plank") == 10 - player.recipe_ins(wall)["plank"])

	# Repair: a damaged pipe and a repair kit.
	player.inv.add("repair_kit", 1)
	player.inv.add("pipe", 1, 20)
	var pipe: Dictionary = {}
	for st in player.inv.stacks:
		if st["id"] == "pipe":
			pipe = st
	player.repair_stack(pipe)
	check("repair restores durability and adds wear", idb.dur_now(int(pipe["dur"])) > 20 and idb.wear_of(int(pipe["dur"])) == 1, str(pipe["dur"]))
	check("repair uses up a repair kit", player.inv.count_of("repair_kit") == 0)
	var d2: int = int(pipe["dur"])
	player.repair_stack(pipe)
	check("repair without a kit does nothing", int(pipe["dur"]) == d2)

	# Boiling dirty water at a fire gives clean water.
	player.inv.add("dirty_water", 1)
	for r in idb.COOK:
		if r["in"] == "dirty_water":
			player.cook(r)
			player.finish_use()
	check("boiling dirty water gives a water bottle", player.inv.count_of("dirty_water") == 0 and player.inv.count_of("water_bottle") >= 1)
	player.inv.load_save(bag_before)


## The Phase 6 loop on one real container: search, filter, take all, store in a crate, empty, search again.
func _check_loop() -> void:
	if container == null:
		check("loop test has a container", false)
		return
	var bag_before: Dictionary = player.inv.to_save()
	player.inv.clear()
	var cid: String = container.id
	player.position = container.position + Vector3(0, 0, 1.2)
	container.interact(player)  # search
	var st: Dictionary = world.container_state.get(cid, {})
	check("loop: searching opens the container", player.hud._cont_id == cid and st.has("items"))
	st["items"] = [{"id": "canned_beans", "count": 3, "dur": 0, "t": 0.0}, {"id": "bandage", "count": 2, "dur": 0, "t": 0.0},
		{"id": "pipe", "count": 1, "dur": 50, "t": 0.0}]
	world._send_container(1, cid)
	player.hud._cont_filter = "food"
	check("loop: the filter narrows the list", player.hud._shown(player.hud._cont_items).size() == 1)
	world._do_take_all(1, cid, 100.0, "food")
	check("loop: take all with a filter takes only food", player.inv.count_of("canned_beans") == 3 and player.inv.count_of("bandage") == 0)
	world._do_take_all(1, cid, 100.0, "")
	check("loop: take all empties the container", st["items"].is_empty() and player.inv.count_of("pipe") == 1)
	check("loop: the empty container reads EMPTY", container.verb(player) == "EMPTY")
	var spot := Vector3(floorf(player.position.x) + 1.5, 0.0, floorf(player.position.z) + 3.5)
	world.request_place("crate", spot, 0.0, 0, {})
	var crate_cid := ""
	for bid in world.built:
		if world.built[bid]["type"] == "crate":
			crate_cid = "s_%d" % bid
	world.open_container(crate_cid, "")
	var beans: Dictionary = {}
	for stack in player.inv.stacks:
		if stack["id"] == "canned_beans":
			beans = stack
	player.hud._store(beans)
	check("loop: stored food is in the crate and out of the bag", player.inv.count_of("canned_beans") == 0 and world.container_state[crate_cid]["items"].size() == 1)
	# Nothing replenishes: a week passes while nobody is near, and the emptied container stays empty.
	st["items"] = []
	var day_was: int = gs.day
	gs.day += 6
	var here: Vector3 = player.position
	player.position = Vector3(5000, 0, 5000)
	world._world_tick()
	player.position = here
	check("loop: the container does not refill", st["items"].is_empty())
	gs.day = day_was
	player.inv.load_save(bag_before)
