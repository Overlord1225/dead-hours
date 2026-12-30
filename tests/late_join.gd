extends SceneTree
## Late join test, one script for each process (see tests/run_late_join.ps1):
##   godot --headless --path <project> --script res://tests/late_join.gd -- <host|A|B> <port>
## Every process moves what it owns. A and B check that the copies of what others own move too, above all
## the nodes that were there before they joined. B joins last, so it also covers client to client.

const RUN_MS := 25000  # B's watch time after its world is up; the others stay longer
const NEED := 1.0  # m a copy must move to count as replicated

var role := ""
var port := 0
var booted := false
var net
var world
var player
var base := {}  # node name -> position this process moves it around
var seen := {}  # node name -> [min x, max x] of the copies
var up_at := 0
var fails := 0
var finished := false


func check(name: String, cond: bool, detail: String = "") -> void:
	if not cond:
		fails += 1
	print("PASS  " if cond else "FAIL  ", role, ": ", name, "" if cond else "  " + detail)


func _boot() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	net = root.get_node("/root/Net")
	net.player_uid = "late-" + role
	net.player_name = "Late" + role
	net.pending_load = {}
	if role == "host":
		root.get_node("/root/SaveSystem").dir = "user://late_join_test_saves"  # never touch real saves
		net.host(port, 4, true)  # solo: local address only and no LAN broadcast
		change_scene_to_file("res://scenes/world.tscn")
		return
	net.connected.connect(func(): change_scene_to_file("res://scenes/world.tscn"))
	net.join("127.0.0.1", port)


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_boot()
		return false
	if finished:
		return false
	var now := Time.get_ticks_msec()
	if player == null:
		player = get_first_node_in_group("local_player")
		if player != null:
			world = current_scene
			up_at = now
			player.create_character({"profession": "carpenter"})
			player.invulnerable = true
			if role == "host":
				_add_zombie()
			print("UP ", role)
		elif now > 60000:
			check("world loaded", false, "timeout")
			_end()
		return false
	if not is_instance_valid(player) or not player.is_inside_tree():
		if role != "host":
			check("still connected", false)
		_end()
		return false
	_move_mine(now)
	_watch()
	if role == "host":
		if now - up_at > 120000:
			_end()
	elif now - up_at > (RUN_MS if role == "B" else RUN_MS * 2):
		_report()
		_end()
	return false


func _add_zombie() -> void:
	var z = world.ZOMBIE_SCENE.instantiate()
	z.name = "Z900"
	z.set_meta("kind", "zombie")
	z.position = player.position + Vector3(6, 0, 0)
	world.entities.add_child(z, true)
	world._announce_entity(z, "zombie")


func _nodes() -> Array:
	var out: Array = world.entities.get_children()
	out.append_array(world._vehicle_nodes.values())
	return out


func _move_mine(now: int) -> void:
	for n in _nodes():
		if n.is_multiplayer_authority() and (n == player or role == "host"):
			if not base.has(n.name):
				base[n.name] = n.position
			n.position = base[n.name] + Vector3(sin(now * 0.001) * 1.5, 0, 0)


func _watch() -> void:
	for n in _nodes():
		if n.is_multiplayer_authority():
			continue
		var r: Array = seen.get(n.name, [n.position.x, n.position.x])
		seen[n.name] = [minf(r[0], n.position.x), maxf(r[1], n.position.x)]


func _span(name: StringName) -> float:
	return seen[name][1] - seen[name][0] if seen.has(name) else -1.0


func _report() -> void:
	var others := 0
	var cars := 0
	for name in seen:
		var s := str(name)
		if s.is_valid_int() and int(s) > 1:
			others += 1
			check("the other client's player moves here", _span(name) > NEED, "%s span=%.2f" % [s, _span(name)])
		elif s.begins_with("v_") and seen.has(&"1"):
			cars += 1
			check("vehicle %s moves here" % s, _span(name) > NEED, "span=%.2f" % _span(name))
	check("one other client seen", others == 1, "others=%d" % others)
	if seen.has(&"1"):  # a dedicated server has no host player, and this script does not run there
		check("host player moves here", _span(&"1") > NEED, "span=%.2f" % _span(&"1"))
		check("zombie from before the join moves here", _span(&"Z900") > NEED, "span=%.2f" % _span(&"Z900"))
		check("a vehicle was in range", cars > 0)


func _end() -> void:
	finished = true
	print("---- %s done: %d failure(s) ----" % [role, fails])
	quit(1 if fails > 0 else 0)
