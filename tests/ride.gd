extends SceneTree
## Two real players and more (see tests/run_ride.ps1): colours, friends seen through walls, riding together.
##   godot --headless --path <project> --script res://tests/ride.gd -- <host|A|B|C> <port> <hosted|server>
## A conducts: it runs the checks and asks the others to act through a Link node every process has.

const PlayerBadge := preload("res://scripts/player_badge.gd")
const GEOM := preload("res://scripts/building_geometry.gd")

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
	link = Link.new()
	link.name = "RideLink"
	link.test = self
	root.add_child(link)
	if role == "host":
		root.get_node("/root/SaveSystem").dir = "user://ride_test_saves"  # never touch real saves
		net.host(port, 4, true)  # solo: local address only and no LAN broadcast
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
		"bye":
			create_timer(1.0).timeout.connect(_end)
	return true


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
	for who in _others():
		await on(who, "bye")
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
