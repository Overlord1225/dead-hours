extends SceneTree
## Headless client for the dedicated-server test (tests/run_server.ps1).
## Args after "--": <role A|B> <port>. Role A joins first and sees B come and go; B joins later.
## Each client queries the server (info + ping) before joining and again once players are in.

const QueryProbe := preload("res://scripts/query_probe.gd")

var role := "A"
var port := 9123
var net
var probe
var fails := 0
var step := 0
var sf := 0
var booted := false
var info := {}
var got_info := false
var saw_other := false
var car
var car_start := Vector3.ZERO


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
	got_info = false


func ask() -> void:
	got_info = false
	probe.probe("127.0.0.1", port)


func _boot() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else "A"
	port = int(args[1]) if args.size() > 1 else 9123
	net = root.get_node("/root/Net")
	net.player_uid = "srv-test-" + role
	net.player_name = "Client" + role
	probe = QueryProbe.new()
	root.add_child(probe)
	probe.result.connect(func(_k, i): info = i; got_info = true)
	net.connected.connect(func():
		print("connected (version accepted)")
		change_scene_to_file("res://scenes/world.tscn"))
	ask()
	sf = now()


func goto(n: int) -> void:
	step = n
	sf = now()
	got_info = false


func _seats() -> Array:
	return current_scene.vehicle_state[car.id]["seats"] if car else []


func _players() -> Array:
	return get_nodes_in_group("players")


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_boot()
		return false
	var world = current_scene
	match step:
		0:  # query before joining
			if got_info or now() - sf > 6000:
				check("query answered", got_info and not info.is_empty())
				check("query: server name", info.get("name") == "Test Server", str(info))
				check("query: map and capacity", info.get("map") == "town" and info.get("max_players") == 4, str(info))
				check("query: version matches", info.get("version") == net.GAME_VERSION and info.get("protocol") == net.PROTOCOL)
				check("query: ping measured", int(info.get("ping", -1)) >= 0 and int(info.get("ping", 9999)) < 2000, str(info.get("ping")))
				check("query: nobody on the server yet" if role == "A" else "query: first client already counted",
					info.get("players") == (0 if role == "A" else 1), str(info.get("players")))
				print("join() = ", net.join("127.0.0.1", port))
				advance()
		1:  # in the world
			var ok: bool = world != null and world.name == "World" and world._world_ready and get_first_node_in_group("local_player") != null
			if ok:
				check("joined the dedicated server and got the world", not world.multiplayer.is_server())
				var p = get_first_node_in_group("local_player")
				p.create_character({"profession": "security_guard"})
				p.invulnerable = true
				check("created character look set", p.look_hair == "short" and p.profession == "security_guard")
				check("server has no player of its own", world.entities.get_node_or_null("1") == null)
				advance()
			elif now() - sf > 40000:
				check("joined the dedicated server and got the world", false, "timeout")
				quit(1)
		2:  # wait for the other client (A waits for B, B sees A at once)
			if _players().size() >= 2:
				saw_other = true
				check("sees the other client", true)
				ask()
				advance()
			elif now() - sf > 45000:
				check("sees the other client", false, "timeout")
				quit(1)
		3:
			if got_info or now() - sf > 6000:
				check("query: two players counted", info.get("players") == 2, str(info))
				goto(6)
		6:  # both stand next to the same car
			var cars := get_nodes_in_group("vehicles")
			cars.sort_custom(func(a, b): return a.id < b.id)
			check("a vehicle exists", not cars.is_empty())
			car = cars[0] if not cars.is_empty() else null
			if car == null:
				quit(1)
				return false
			var p = get_first_node_in_group("local_player")
			p.position = car.position + Vector3(2.5, 0, 0)
			car_start = car.position
			goto(7)
		7:  # A takes the driver seat, then B takes a passenger seat (the host needs a moment to see our positions)
			var p = get_first_node_in_group("local_player")
			if role == "A" and now() - sf > 1500:
				p.inv.add("key:%s:%s" % [car.type, car.id], 1)  # vehicles need their key
				car.interact(p)
				goto(8)
			elif role == "B" and now() - sf > 1500 and int(_seats()[0]) != 0:
				p.inv.add("key:%s:%s" % [car.type, car.id], 1)
				car.interact(p)
				goto(8)
			elif now() - sf > 20000:
				check("both reached the car", false, "timeout")
				quit(1)
		8:
			var p = get_first_node_in_group("local_player")
			if role == "A":
				if p.driving != null and int(_seats()[1]) != 0:
					check("A drives and a passenger is seated", int(_seats()[0]) == int(world.multiplayer.get_unique_id()))
					goto(9)
			elif p.riding != null:
				check("B rides in seat 1", p.seat_idx == 1 and p.in_car)
				goto(9)
			if step == 8 and now() - sf > 15000:
				check("seats filled", false, "timeout driving=%s riding=%s" % [p.driving, p.riding])
				quit(1)
		9:  # A drives until B has left, B watches the car move
			var p = get_first_node_in_group("local_player")
			if role == "A":
				if p.controls:
					p.controls.move_vector = Vector2(0, -1)
				if int(_seats()[1]) == 0 or now() - sf > 14000:
					if p.controls:
						p.controls.move_vector = Vector2.ZERO
					check("A drove the car away", car.position.distance_to(car_start) > 6.0, "moved=%.1f" % car.position.distance_to(car_start))
					goto(10)
			else:
				if car.position.distance_to(car_start) > 6.0:
					check("B sees the car move", true)
					check("B stays in its seat while the car moves", p.position.distance_to(car.seat_world_pos(1)) < 1.0, "off=%.2f" % p.position.distance_to(car.seat_world_pos(1)))
					p.exit_vehicle()
					check("B got out", p.riding == null and not p.in_car)
					goto(10)
				elif now() - sf > 14000:
					check("B sees the car move", false, "timeout")
					quit(1)
		10:
			var p = get_first_node_in_group("local_player")
			if role == "A":
				if p.driving != null and int(_seats()[1]) == 0 and now() - sf > 800:
					p.exit_vehicle()
					goto(11)
				elif now() - sf > 10000:
					check("A exits", false, "timeout driving=%s flipped=%s hp=%.1f seats=%s" % [p.driving, car.flipped, car.hp, str(_seats())])
					quit(1)
			elif now() - sf > 2500:
				check("seat freed after B got out", int(_seats()[1]) == 0)
				print("---- client B done: ", fails, " failure(s) ----")
				quit(1 if fails > 0 else 0)
		11:
			if _seats().count(0) == _seats().size() and now() - sf > 500:
				check("the car is empty and parked after both left", car.driver == 0)
				goto(4)
			elif now() - sf > 8000:
				check("the car is empty and parked after both left", false, str(_seats()))
				goto(4)
		4:  # A: wait for B to leave, then the count drops
			if _players().size() <= 1:
				check("other client's player removed after it left", true)
				ask()
				advance()
			elif now() - sf > 40000:
				check("other client's player removed after it left", false, "timeout")
				advance()
		5:
			if got_info or now() - sf > 6000:
				check("query: count drops to one", info.get("players") == 1, str(info))
				print("---- client A done: ", fails, " failure(s) ----")
				quit(1 if fails > 0 else 0)
	return false
