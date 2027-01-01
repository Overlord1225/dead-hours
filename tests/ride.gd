extends SceneTree
## Two real players and more (see tests/run_ride.ps1): colours, friends seen through walls, riding together.
##   godot --headless --path <project> --script res://tests/ride.gd -- <host|A|B|C> <port> <hosted|server>
## A conducts: it runs the checks and asks the others to act through a Link node every process has.

const PlayerBadge := preload("res://scripts/player_badge.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const VehicleDB := preload("res://scripts/vehicle_db.gd")

var role := ""
var port := 0
var hosted := true
var net
var world
var player
var link: Node
var peers := {}  # role -> peer id, known to the conductor
var booted := false
var fails := 0
var finished := false
var quit_at := 0


## Carries what the conductor asks for to another process, and the answer back.
class Link extends Node:
	var test: SceneTree
	var answers := {}  # seq -> value
	var seq := 0

	@rpc("any_peer", "reliable")
	func ask(n: int, what: String, args: Array) -> void:
		var from := multiplayer.get_remote_sender_id()
		var value: Variant = await test.act(what, args)
		answer.rpc_id(from, n, value)

	@rpc("any_peer", "reliable")
	func answer(n: int, value: Variant) -> void:
		answers[n] = value


func check(name: String, cond: bool, detail: String = "") -> void:
	if not cond:
		fails += 1
	print("PASS  " if cond else "FAIL  ", role, ": ", name, "" if cond else "  " + detail)


func _boot() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	hosted = args[2] == "hosted"
	net = root.get_node("/root/Net")
	net.player_uid = "ride-" + role
	net.player_name = "Late" + role
	net.pending_load = {}
	root.get_node("/root/GameState").map_name = "ulap"  # the town and the villa have no motorcycle
	link = Link.new()
	link.name = "RideLink"
	link.test = self
	root.add_child(link)
	if role == "host":
		root.get_node("/root/SaveSystem").dir = "user://ride_test_saves"  # never touch real saves
		net.host(port, 4, true)  # solo: local address only and no LAN broadcast
		net.solo = false  # but a game with company: a friend who dies can respawn
		change_scene_to_file("res://scenes/world.tscn")
		return
	net.connected.connect(func(): change_scene_to_file("res://scenes/world.tscn"))
	net.join("127.0.0.1", port)


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		quit_at = Time.get_ticks_msec() + 400000
		_boot()
		return false
	if finished:
		return false
	if Time.get_ticks_msec() > quit_at:
		check("finished in time", false)
		_end()
		return false
	if player == null:
		player = get_first_node_in_group("local_player")
		if player != null:
			world = current_scene
			player.create_character({"profession": "carpenter"})
			player.invulnerable = true
			print("UP ", role)
			if role == "A":
				_conduct()
	elif not is_instance_valid(player) or not player.is_inside_tree():
		_end()  # the game we were in is over
	return false


func _end() -> void:
	finished = true
	print("---- %s done: %d failure(s) ----" % [role, fails])
	quit(1 if fails > 0 else 0)


# ---------------------------------------------------------------- talking between the processes

## Does `what` in the process of `who`, and returns what it answers (null after `seconds`).
func on(who: String, what: String, args: Array = [], seconds: float = 10.0) -> Variant:
	if who == role:
		return await act(what, args)
	link.seq += 1
	var n: int = link.seq
	link.ask.rpc_id(peers[who], n, what, args)
	if not await until(func(): return link.answers.has(n), seconds):
		print("NOTE  no answer from ", who, " to ", what)
		return null
	return link.answers[n]


func until(cond: Callable, seconds: float = 8.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


func sleep(seconds: float) -> void:
	await create_timer(seconds).timeout


## The player node of `who` as this process has it.
func body(who: String) -> Node:
	var id: int = 1 if who == "host" else (player.name.to_int() if who == role else int(peers.get(who, 0)))
	return world.entities.get_node_or_null(str(id))


## What the conductor can ask of a process.
func act(what: String, args: Array) -> Variant:
	await process_frame
	match what:
		"say":
			world.get_node("Chat").send(args[0])
		"move":
			player.set_physics_process(true)
			player.position = args[0]
		"float":  # held up in the air, where the world would put them back on the ground
			player.set_physics_process(false)
			player.position = args[0]
		"pvp":  # the host by itself, a server's admin by command
			if role == "host":
				world.set_rule("pvp", args[0])
			else:
				world.get_node("Chat").send("/pvp on" if args[0] else "/pvp off")
		"near":  # beside a vehicle, on foot
			player.set_physics_process(true)
			player.position = args[0]
		"enter":
			world.request_enter.rpc_id(1, args[0], true)
		"exit":
			player.exit_vehicle()
		"drive":  # the driver's peer starts moving the car: 30 m east at about 10 m/s
			if player.driving == null:
				return false
			_roll_on(player.driving)
		"flip":  # as vehicle.gd drive() reports a roll-over
			var car: Node3D = player.driving
			world.request_flip.rpc_id(1, car.id, car.position, car.rotation.y, car.fuel, car.hp)
		"wall":  # a thin wall between the car and where a roll-over used to put everyone
			var car: Node3D = world._vehicle_nodes[args[0]]
			var wall := StaticBody3D.new()
			wall.name = "RideWall"
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.2, 2.0, 3.0)
			col.shape = box
			wall.add_child(col)
			world.add_child(wall)
			wall.global_position = car.position + car.global_basis.x * ((car.stats["size"] as Vector3).x * 0.5 + 0.8) + Vector3(0, 1.0, 0)
			wall.global_rotation.y = car.rotation.y
		"sight":  # nothing solid between the vehicle and oneself
			var car: Node3D = world._vehicle_nodes[args[0]]
			var ray := PhysicsRayQueryParameters3D.create(car.position + Vector3(0, 0.8, 0), player.position + Vector3(0, 0.8, 0))
			ray.exclude = get_nodes_in_group("players").map(func(p): return p.get_rid()) + [car.get_rid()]
			return player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
		"unwall":
			world.get_node("RideWall").free()
		"right":
			world.request_right.rpc_id(1, args[0])
		"me":
			return {"in_car": player.in_car, "driving": str(player.driving.id) if player.driving else "",
				"riding": str(player.riding.id) if player.riding else "", "health": player.health, "dead": player.dead,
				"at": player.position, "free": _on_free_ground()}
		"car":  # a vehicle as this process has it, and how far the body of peer `args[1]` is from it
			var car: Node3D = world._vehicle_nodes.get(args[0])
			if car == null:
				return {}
			var who: Node3D = world.entities.get_node_or_null(str(args[1]))
			return {"seats": world.vehicle_state[args[0]]["seats"].duplicate(), "at": car.position,
				"apart": Vector2(who.position.x - car.position.x, who.position.z - car.position.z).length() if who else -1.0}
		"hurt":  # health can be lost again, from full
			player.health = 100.0
			player.wounds.clear()
			player.invulnerable = false
		"safe":
			player.invulnerable = true
			player.health = 100.0
			player.wounds.clear()
		"crash":  # as vehicle.gd drive() and player.gd _drive() do on a hit
			player.take_crash(args[1])
			world.request_crash.rpc_id(1, args[0], args[1])
		"die":
			player.invulnerable = false
			player._die()
		"respawn":
			player.respawn()
		"kill":  # the process goes without a goodbye, as a crash or a dropped line does
			create_timer(0.3).timeout.connect(func(): OS.kill(OS.get_process_id()))
		"bye":
			create_timer(1.0).timeout.connect(_end)
	return true


func _roll_on(car: Node3D) -> void:
	var from: Vector3 = car.position
	var start := Time.get_ticks_msec()
	var done := 0.0
	while done < 30.0 and is_instance_valid(car) and player.driving == car:
		done = minf(30.0, (Time.get_ticks_msec() - start) * 0.01)
		car.position = from + Vector3(done, 0.0, 0.0)
		await process_frame


func _on_free_ground() -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.3
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = player.position + Vector3(0, 0.8, 0)
	# friends may stand together: what must be clear of is everything else
	query.exclude = get_nodes_in_group("players").map(func(p): return p.get_rid())
	return absf(player.position.y) < 0.1 and player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


# ---------------------------------------------------------------- the conductor

func _others() -> Array:
	var out: Array = ["B"]
	if hosted:
		out.append_array(["C", "host"])
	else:
		out.append("C")
	return out


func _find_peers() -> bool:
	for p in get_nodes_in_group("players"):
		var who: String = p.display_name.trim_prefix("Late")
		if p != player and who != "":
			peers[who] = p.name.to_int()
	return _others().all(func(who): return peers.has(who))


func _conduct() -> void:
	if not await until(_find_peers, 90.0):
		check("everyone is in the game", false, str(peers))
		_end()
		return
	peers["A"] = player.name.to_int()
	await sleep(3.0)
	var mate := "host" if hosted else "B"
	await _check_colours(mate)
	await _check_walls(mate)
	await _check_riding(mate)
	for who in _others():
		if body(who) != null:  # not one whose process was ended
			await on(who, "bye", [], 2.0)
	await sleep(0.5)
	_end()


func _check_colours(mate: String) -> void:
	var me: int = peers["A"]
	var him: int = peers[mate]
	check("colours differ", world.color_of(him) != world.color_of(me), "%s %s" % [world.color_of(him), world.color_of(me)])
	check("initial", PlayerBadge.initial(" lateA") == "L" and PlayerBadge.initial("") == "?")
	check("letter readable", PlayerBadge.letter_color(Color.WHITE).get_luminance() < 0.3
			and PlayerBadge.letter_color(Color("#1f4fd0")).get_luminance() > 0.7)
	await on(mate, "move", [player.position + Vector3(2, 0, 0)])
	await sleep(1.5)
	var friend := body(mate)
	check("badge over them", friend._badge.visible and friend._badge.modulate == world.color_of(him)
			and friend._badge_letter.text == "L", "%s %s" % [friend._badge.modulate, friend._badge_letter.text])
	check("outline on both", friend._model.team == world.color_of(him) and player._model.team == world.color_of(me),
			"%s %s" % [friend._model.team, player._model.team])
	var marks: Array = player.hud.minimap.marks().filter(func(m): return m[0] == "mate" and m[2] == "Late" + mate)
	check("map marker in colour", marks.size() == 1 and marks[0][3] == world.color_of(him), str(marks))
	await on(mate, "say", ["hi [b]x"])
	var panel = player.hud.chat_panel
	var line := "Late%s: hi [b]x" % mate
	check("chat line, markup left as typed", await until(func(): return panel.text().strip_edges().ends_with(line)), panel.text())
	var last: Node = panel._lines.get_child(panel._lines.get_child_count() - 1)
	check("chat name only is coloured", last.get_meta("runs", []) == [["Late" + mate, world.color_of(him)], [": hi [b]x", null]],
			str(last.get_meta("runs", [])))


## The middle of the ground floor room of the two buildings nearest `from`, nearest first.
func _rooms_near(from: Vector3) -> Array:
	var c := Vector2i((Vector2(from.x, from.z) / 32.0).floor())
	var found: Array = []  # [distance, point, building]
	for x in range(-3, 4):
		for z in range(-3, 4):
			for b in world.map.plan(c + Vector2i(x, z))["buildings"]:
				if b["rooms"].is_empty():
					continue
				var mid := Rect2(b["rooms"][0]["rect"]).get_center()
				var at := Vector3(mid.x, 0.0, mid.y)
				if found.all(func(f): return Rect2(f[2]) != Rect2(b["full"])):
					found.append([at.distance_to(from), at, b["full"]])
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found.slice(0, 2).map(func(f): return f[1])


func _check_walls(mate: String) -> void:
	var friend := body(mate)
	var shape := func() -> int: return friend._model.friend_shape
	# out in the open, both of them
	check("friend shape behind things", await until(func(): return friend.visible and shape.call() == 1), "%s %s" % [friend.visible, shape.call()])
	# two storeys over one's head: not drawn before, only their shape now
	await on(mate, "float", [player.position + Vector3(2, GEOM.STOREY * 2.0, 0)])
	await sleep(1.5)
	check("friend above still shows", friend.visible and shape.call() == 2, "%s %s y=%.1f" % [friend.visible, shape.call(), friend.position.y])
	# each in another building
	var rooms := _rooms_near(player.position)
	check("two buildings near", rooms.size() == 2, str(rooms))
	if rooms.size() < 2:
		return
	player.collision_mask = 0  # a room's middle may be taken by furniture
	player.position = rooms[0]
	await on(mate, "move", [rooms[1]])
	check("friend in another building is out of sight", await until(func(): return not world.can_see(friend.position)), str(friend.position))
	await sleep(0.5)
	check("friend still drawn", friend.visible)
	check("friend shape on", shape.call() == 2, str(shape.call()))
	check("only the shape is drawn", friend._model._torso.material_override.no_depth_test)
	check("no blue silhouette on a friend", not friend._model._shaded)
	await on("host" if hosted else role, "pvp", [true])
	check("pvp reaches everyone", await until(func(): return net.rules["pvp"]))
	await sleep(0.3)
	check("pvp: no shape", shape.call() == 0, str(shape.call()))
	check("pvp: not drawn out of sight", not friend.visible)
	check("pvp: the body is itself again", not friend._model._torso.material_override.no_depth_test)
	await on("host" if hosted else role, "pvp", [false])
	check("pvp off: shows again", await until(func(): return friend.visible and shape.call() == 2))
	player.position = rooms[1] + Vector3(1, 0, 0)
	check("in the same room: drawn as usual", await until(func(): return world.can_see(friend.position) and shape.call() == 1), str(shape.call()))
	player.collision_mask = 1


# ---------------------------------------------------------------- riding

## The nearest vehicle of the map, by `want(type)`, as its plan has it, {} if none is near.
func _find_vehicle(from: Vector3, want: Callable) -> Dictionary:
	var c := Vector2i((Vector2(from.x, from.z) / 32.0).floor())
	var best := {}
	var near := INF
	var last := 40
	var r := 0
	while r <= last:
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r or not world.map.in_bounds(c + Vector2i(x, z)):
					continue
				for v in world.map.plan(c + Vector2i(x, z))["vehicles"]:
					var d: float = (v["pos"] as Vector3).distance_to(from)
					if d < near and float(v.get("hp", 100.0)) > 0.0 and want.call(str(v["type"])):
						near = d
						best = v
						last = mini(last, r + 1)
		r += 1
	return best


## Where the vehicle stands now, and beside it, on the `side` (+1 or -1) of it.
func _beside(vid: String, side: float) -> Vector3:
	var car: Node3D = world._vehicle_nodes[vid]
	return car.position + car.global_basis.x * side * ((car.stats["size"] as Vector3).x * 0.5 + 0.8)


func _seats(who: String, vid: String) -> Array:
	var got: Variant = await on(who, "car", [vid, peers[who]])
	return got.get("seats", []) if got is Dictionary else []


## Waits until both A and `other` read `want` as the seats of `vid` (role names, "" for a free seat).
func _seats_are(other: String, vid: String, want: Array, seconds := 8.0) -> bool:
	var ids: Array = want.map(func(who): return 0 if who == "" else int(peers[who]))
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if await _seats("A", vid) == ids and await _seats(other, vid) == ids:
			return true
		await sleep(0.2)
	print("NOTE  seats of ", vid, ": here ", await _seats("A", vid), ", at ", other, " ", await _seats(other, vid), ", want ", ids)
	return false


func _board(who: String, vid: String, side: float) -> void:
	await on(who, "near", [_beside(vid, side)])
	await sleep(0.8)  # the host has to see them there
	await on(who, "enter", [vid])
	await sleep(0.6)


func _out(who: String) -> void:
	await on(who, "exit")
	await sleep(0.8)


func _check_out(kind: String, who: String, vid: String) -> void:
	var me: Dictionary = await on(who, "me")
	var car: Dictionary = await on(who, "car", [vid, peers[who]])
	check("%s: %s steps out onto free ground" % [kind, who], not me["in_car"] and me["free"] and car["apart"] < 4.0,
			"%s %s" % [me, car])


## Both aboard with `driver` at the wheel: 30 m of road, then both get out.
func _trip(kind: String, vid: String, driver: String, rider: String) -> void:
	var tag := "%s, %s drives" % [kind, driver]
	await _board(driver, vid, 1.0)
	await _board(rider, vid, -1.0)
	var want: Array = [driver, rider]
	want.resize((world.vehicle_state[vid]["seats"] as Array).size())
	want = want.map(func(w): return "" if w == null else w)
	check(tag + ": driver in seat 0, rider in seat 1, both see it", await _seats_are(rider if driver == "A" else driver, vid, want))
	var before: Dictionary = await on(driver, "car", [vid, peers[rider]])
	check(tag + ": the car can be driven", await on(driver, "drive") == true)
	var worst := {driver: 0.0, rider: 0.0}  # m from the car to the rider's body, while it moves
	var limit := Time.get_ticks_msec() + 2800
	while Time.get_ticks_msec() < limit:
		for who in [driver, rider]:
			var now: Dictionary = await on(who, "car", [vid, peers[rider]])
			worst[who] = maxf(worst[who], now["apart"])
	await sleep(1.5)
	for who in [driver, rider]:
		check(tag + ": the rider stays with the car on the way, as %s sees it" % who, worst[who] < 2.5, "%.2f m" % worst[who])
	for who in [driver, rider]:
		var car: Dictionary = await on(who, "car", [vid, peers[rider]])
		check(tag + ": %s sees it 30 m on" % who, car["at"].distance_to(before["at"]) > 27.0, "%.1f" % car["at"].distance_to(before["at"]))
		check(tag + ": %s sees the rider in it" % who, car["apart"] >= 0.0 and car["apart"] < 2.5, str(car["apart"]))
	await _out(rider)
	await _check_out(tag, rider, vid)
	await _out(driver)
	await _check_out(tag, driver, vid)
	want = want.map(func(_w): return "")
	check(tag + ": the seats are free again", await _seats_are(rider if driver == "A" else driver, vid, want))


## A list of seats: these in front, the rest free.
func _full(vid: String, front: Array) -> Array:
	var out: Array = front.duplicate()
	while out.size() < (world.vehicle_state[vid]["seats"] as Array).size():
		out.append("")
	return out


func _check_riding(mate: String) -> void:
	# who may be killed: never the host, and not the conductor
	var victim1 := "B" if hosted else "C"
	var victim2 := "C" if hosted else "B"
	var third := "B" if hosted else "C"
	var from: Vector3 = world.map.random_spawn()
	var found := {"car": _find_vehicle(from, func(t): return int(VehicleDB.stats(t)["seats"]) == 4),
		"motorcycle": _find_vehicle(from, func(t): return t == "motorcycle")}
	for kind in found:
		check("there is a %s in the town" % kind, not found[kind].is_empty())
		if found[kind].is_empty():
			continue
		var vid: String = found[kind]["id"]
		player.position = (found[kind]["pos"] as Vector3) + Vector3(3, 0, 0)
		if not await until(func(): return world._vehicle_nodes.has(vid), 20.0):
			check("%s in sight" % kind, false, vid)
			continue
		await sleep(1.0)
		await _trip(kind, vid, "A", mate)
		await _trip(kind, vid, mate, "A")

		if kind == "motorcycle":
			await _board("A", vid, 1.0)
			await _board(mate, vid, -1.0)
			await _board(third, vid, 1.0)
			var him: Dictionary = await on(third, "me")
			check("a third player is refused on a full motorcycle", not him["in_car"] and await _seats_are(mate, vid, ["A", mate]), str(him))
			await _out(mate)
			await _out("A")

		await _board("A", vid, 1.0)
		await _board(mate, vid, -1.0)
		var driver_hp := 0.0
		var rider_hp := 0.0
		for attempt in 3:  # a zombie may bite in the same moment
			await on("A", "hurt")
			await on(mate, "hurt")
			await on("A", "crash", [vid, 8.0])
			await sleep(0.4)
			driver_hp = (await on("A", "me"))["health"]
			rider_hp = (await on(mate, "me"))["health"]
			if rider_hp < 99.0 and rider_hp > driver_hp + 3.0:
				break
		check("%s: a crash hurts the rider, less than the driver" % kind, rider_hp < 99.0 and rider_hp > driver_hp + 3.0,
				"driver %.1f rider %.1f" % [driver_hp, rider_hp])
		await on("A", "safe")
		await on(mate, "safe")
		await _out(mate)
		await _out("A")

		# a rider who dies in the seat
		await _board("A", vid, 1.0)
		await _board(victim2, vid, -1.0)
		check("%s: %s aboard" % [kind, victim2], await _seats_are(victim2, vid, _full(vid, ["A", victim2])))
		await on(victim2, "die")
		check("%s: a rider who dies frees the seat" % kind, await _seats_are(mate, vid, _full(vid, ["A"])))
		check("%s: and is out of it" % kind, not (await on(victim2, "me"))["in_car"])
		await on(victim2, "respawn")
		await sleep(1.5)
		check("%s: and respawns" % kind, not (await on(victim2, "me"))["dead"])
		await on(victim2, "safe")
		await _out("A")

		if kind == "car":
			await _check_every_seat(vid, mate)

	if not found["car"].is_empty():
		await _check_dropped(found["car"]["id"], mate, victim1, victim2)


## As many aboard as there are seats and players, a crash and a roll-over.
func _check_every_seat(vid: String, mate: String) -> void:
	var crew: Array = ["A", mate, "B", "C"] if hosted else ["A", "B", "C"]  # the server game has three players
	for i in crew.size():
		await _board(crew[i], vid, 1.0 if i % 2 == 0 else -1.0)
	check("%d aboard, each in their own seat" % crew.size(), await _seats_are(mate, vid, _full(vid, crew)))
	var car: Node3D = world._vehicle_nodes[vid]
	for i in range(1, crew.size()):
		var me: Dictionary = await on(crew[i], "me")
		check("seat %d: %s rides it" % [i, crew[i]], me["riding"] == vid and me["at"].distance_to(car.seat_world_pos(i)) < 0.5,
				"%s %.2f" % [me["riding"], me["at"].distance_to(car.seat_world_pos(i))])
		await on(crew[i], "hurt")
	await on("A", "crash", [vid, 8.0])
	await sleep(1.0)
	for i in range(1, crew.size()):
		var hp: float = (await on(crew[i], "me"))["health"]
		check("seat %d: the crash hurts %s" % [i, crew[i]], hp < 99.0, "%.1f" % hp)
		await on(crew[i], "safe")
	for who in crew:
		await on(who, "wall", [vid])
	await sleep(0.3)
	await on("A", "flip")
	await sleep(1.5)
	check("a roll-over empties every seat", await _seats_are(mate, vid, _full(vid, [])))
	for who in crew:
		var me: Dictionary = await on(who, "me")
		check("%s is thrown clear onto free ground" % who, not me["in_car"] and me["free"], str(me))
		check("%s is not thrown through a wall" % who, await on(who, "sight", [vid]) == true, str(me["at"]))
		await on(who, "unwall")
		await on(who, "safe")
	await on("A", "near", [_beside(vid, -1.0)])
	await sleep(0.8)
	await on("A", "right", [vid])
	check("and it is righted", await until(func(): return not world.vehicle_state[vid]["flipped"]))


## Lines that drop while riding. Each victim's process is ended, so this comes last.
func _check_dropped(vid: String, mate: String, victim1: String, victim2: String) -> void:
	player.position = world._vehicle_pos(vid) + Vector3(3, 0, 0)
	if not await until(func(): return world._vehicle_nodes.has(vid), 20.0):
		check("car in sight again", false)
		return
	await sleep(1.0)
	# the driver goes: A rides
	await _board(victim1, vid, 1.0)
	await _board("A", vid, -1.0)
	check("%s drives, A rides" % victim1, await _seats_are(victim1, vid, _full(vid, [victim1, "A"])))
	await on(victim1, "drive")
	await sleep(4.5)
	var car: Node3D = world._vehicle_nodes[vid]
	var at: Vector3 = car.position
	await on(victim1, "kill")
	var gone := int(peers[victim1])
	check("the dropped driver's seat is freed", await until(func(): return int(world.vehicle_state[vid]["seats"][0]) == 0, 60.0))
	await sleep(1.0)
	car = world._vehicle_nodes.get(vid)
	check("the car stays where it was", car != null and car.position.distance_to(at) < 1.0,
			str(car.position.distance_to(at) if car else -1.0))
	check("the rider is still seated", player.riding == car and int(world.vehicle_state[vid]["seats"][1]) == int(peers["A"])
			and world.entities.get_node_or_null(str(gone)) == null)
	await _out("A")
	await _check_out("after the drop", "A", vid)
	check("and can get out", await _seats_are(mate, vid, _full(vid, [])))

	# the rider goes: A drives
	await _board("A", vid, 1.0)
	await _board(victim2, vid, -1.0)
	check("A drives, %s rides" % victim2, await _seats_are(victim2, vid, _full(vid, ["A", victim2])))
	await on(victim2, "kill")
	check("the dropped rider's seat is freed", await until(func(): return int(world.vehicle_state[vid]["seats"][1]) == 0, 60.0))
	var from: Vector3 = world._vehicle_nodes[vid].position
	await act("drive", [])
	await sleep(3.5)
	check("and the driver keeps driving", player.driving != null and player.driving.position.distance_to(from) > 27.0)
	await _out("A")
