extends SceneTree
## Headless multiplayer test, client half. Start tests/mp_host.gd first, then run:
##   godot --headless --path <project> --script res://tests/mp_client.gd
## Or use tests/run_mp.ps1, which starts both. Joins 127.0.0.1 and drives the game through code.

var step := 0
var sf := 0  # ms timestamp when the current step began
var booted := false
var gs
var net
var world
var player
var fails := 0
var door
var container
var car
var start_pos := Vector3.ZERO
var inv_before := 0
var entered := false
var dir_idx := 0
var fallen: Node3D
const DIRS := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]


## Both sides print the seeded state of 20 doors; here they are worked out from the seed the host sent.
func _check_locks() -> void:
	var BreakIn = load("res://scripts/break_in.gd")
	var was: int = BreakIn.forced
	BreakIn.forced = -1
	var seen := ""
	var want := ""
	for i in 20:
		var id := "d_%d_0_0" % i
		var info: Dictionary = world.door_info(id)
		seen += str(BreakIn.BOARDED if info["barricade"] > 0 else (BreakIn.LOCKED if info["locked"] else BreakIn.OPEN))
		want += str(BreakIn.initial(gs.world_seed, id))
	BreakIn.forced = was
	print("LOCKS ", seen)
	check("locks come from the received seed", seen == want)


func now() -> int:
	return Time.get_ticks_msec()


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func advance() -> void:
	step += 1
	sf = now()
	entered = false


## Advance when cond holds (PASS) or after limit_ms (FAIL).
func until(cond: bool, limit_ms: int, name: String) -> bool:
	if cond:
		check(name, true)
		advance()
		return true
	if now() - sf > limit_ms:
		check(name, false, "timeout")
		advance()
		return true
	return false


func pause(ms: int) -> bool:
	if now() - sf > ms:
		advance()
		return true
	return false


func _boot() -> void:
	load("res://scripts/break_in.gd").forced = 0  # OPEN: no locked or boarded doors
	gs = root.get_node("/root/GameState")
	net = root.get_node("/root/Net")
	net.player_uid = "mp-test-client"
	net.player_name = "MPClient"
	print("join() = ", net.join("127.0.0.1"))
	# Like the menu: only load the world once the connection is up.
	net.connected.connect(func():
		print("connected to host (version accepted)")
		change_scene_to_file("res://scenes/world.tscn"))
	sf = now()


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_boot()
		return false
	world = current_scene
	match step:
		0:
			var ok: bool = world != null and world.name == "World" and world._world_ready \
				and get_first_node_in_group("local_player") != null
			if until(ok, 30000, "client connected and received the world"):
				player = get_first_node_in_group("local_player")
				if player:
					check("client is not the server", not world.multiplayer.is_server())
					check("world seed received", gs.world_seed > 0)
					_check_locks()
					check("a late joiner gets the bodies", world.corpses.values().any(func(b): return b["name"] == "EarlyBody")
						and get_nodes_in_group("corpses").size() > 0)
					player.create_character({"profession": "security_guard", "gender": "female", "hair_style": "long", "skin": "#5a3520",
					"hair_color": "#1b1410", "beard": "goatee", "beard_color": "#a8321c"})
					player.invulnerable = true
					check("client character created", player.created)
		1:
			pause(3000)
		2:
			until(get_nodes_in_group("players").size() >= 2, 15000, "client sees host and itself")
		3:
			until(get_nodes_in_group("zombies").size() > 0, 25000, "zombies replicate to client")
		4:
			# A hit sent from here knocks the zombie down on the host, and that comes back to this copy. It is the one
			# the host adds after we joined, so the test knows its name.
			if not entered:
				fallen = world.entities.get_node_or_null("Z999")
				if fallen != null:
					entered = true
					fallen.strike.rpc_id(1, 0, 1.0)
			until(is_instance_valid(fallen) and fallen.downed, 8000, "a zombie knocked down by the client falls on the client too")
		5:
			# Walk in the first direction that is not blocked by a wall, tree or zombie.
			if not entered:
				entered = true
				start_pos = player.position
				player.controls.move_vector = DIRS[dir_idx]
			if pause(2000):
				player.controls.move_vector = Vector2.ZERO
				var moved: float = player.position.distance_to(start_pos)
				if moved <= 2.0 and dir_idx < DIRS.size() - 1:
					dir_idx += 1
					step = 5
				else:
					check("client moves with joystick", moved > 2.0, "moved=%.2f" % moved)
		6:
			if not entered:
				entered = true
				var doors := get_nodes_in_group("doors")
				doors.sort_custom(func(a, b): return a.id < b.id)
				door = doors[0] if doors.size() > 0 else null
				check("client sees doors", door != null)
				if door:
					player.position = door.position + Vector3(0, 0, 1.5)
					door.interact(player)
			if door == null or until(world.door_state.has(door.id), 8000, "client door toggle confirmed by host"):
				if door == null:
					advance()
		7:
			until(world.door_state.size() >= 2, 25000, "client sees the host's door toggle")
		8:
			if not entered:
				entered = true
				container = null
				for n in get_nodes_in_group("interactables"):
					if n.get("kind") != null and n.kind in ["cupboard", "wardrobe", "toolbox", "shelf", "fridge", "cabinet"]:
						container = n
						break
				if container:
					player.position = container.position + Vector3(0, 0, 1.2)
					container.interact(player)
			if container == null:
				check("a container exists", false)
				advance()
			elif until(player.hud._cont_id != "", 8000, "container contents reach client"):
				inv_before = player.inv.stacks.size()
				if player.hud._cont_items.size() > 0:
					player.hud._take(0)
		9:
			if not entered and now() - sf > 1500:  # the taken loot has arrived
				entered = true
				check("client takes loot from host container", player.inv.stacks.size() >= inv_before)
				player.inv.add("crate_kit", 1)  # in no loot table, so the host can tell it was stored
				for s in player.inv.stacks:
					if s["id"] == "crate_kit":
						player.hud._store(s)
						break
			if pause(3000):
				var stored: Array = player.hud._cont_items.filter(func(s): return s["id"] == "crate_kit")
				check("client stores into host furniture", player.hud._cont_cap == 40.0 and stored.size() == 1
					and int(stored[0]["count"]) == 1 and player.inv.count_of("crate_kit") == 0, str(player.hud._cont_items))
				player.hud.toggle_panel(false)
		10:
			if not entered:
				entered = true
				player.inv.add("campfire_kit", 1)
				for s in player.inv.stacks:
					if s["id"] == "campfire_kit":
						player.use_stack(s)
						break
			until(world.built.size() > 0, 8000, "client placed object broadcast back")
		11:
			if not entered:
				entered = true
				car = null
				for v in get_nodes_in_group("vehicles"):
					car = v
					break
				if car:
					player.position = car.position + Vector3(2, 0, 0)  # the host must see us close before it lets us in
			if car == null:
				check("a vehicle exists on client", false)
				advance()
			else:
				if now() - sf > 1200 and player.driving == null and not player.in_car:
					player.inv.add("key:%s:%s" % [car.type, car.id], 1)  # vehicles need their key
					car.interact(player)
				until(player.driving != null, 8000, "client enters car")
		12:
			# The pedals work only once the controls have turned to driving, a frame or more after getting in.
			if not entered and (player.controls.vehicle_mode or now() - sf > 5000):
				entered = true
				sf = now()
				start_pos = car.position if car else Vector3.ZERO
				player.controls.move_vector = Vector2(0, -1)
			if entered and pause(2500):
				player.controls.move_vector = Vector2.ZERO
				var d: float = car.position.distance_to(start_pos) if car else 0.0
				check("client drives car", d > 1.0, "moved=%.2f" % d)
				if player.driving:
					player.exit_vehicle()
		13:
			until(player.driving == null, 5000, "client exits car")
		14:
			if pause(4000):
				check("client still connected at end", world.multiplayer.has_multiplayer_peer())
				print("client quitting at ", Time.get_ticks_msec(), " ms")
				print("---- client done: ", fails, " failure(s) ----")
				get_multiplayer().multiplayer_peer.close()
		15:
			if pause(1000):
				quit(1 if fails > 0 else 0)
	return false
