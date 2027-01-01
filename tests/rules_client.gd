extends SceneTree
## Headless client for the death rules test (tests/run_rules.ps1).
## Args after "--": <role A|B> <port>. A is the admin and drives every step with /say cues. B acts on them.

var role := "A"
var port := 9143
const PASSWORD := "open sesame"  # the server's, see run_rules.ps1
var net
var fails := 0
var booted := false
var heard: Array = []  # [speaker, text]
var notices: Array = []
var rejections: Array = []
var sweeping := false
var world
var chat
var me


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_run()
	return false


func sleep(seconds: float) -> void:
	await create_timer(seconds).timeout


## Waits until cond() is true; false after the timeout.
func wait(cond: Callable, seconds: float = 8.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


func heard_text(text: String) -> bool:
	return heard.any(func(m): return m[1] == text)


func other() -> Node:
	for p in get_nodes_in_group("players"):
		if p != me:
			return p
	return null


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	root.size = Vector2i(1600, 720)  # a headless window is too small for the touch buttons
	port = int(args[1])
	net = root.get_node("/root/Net")
	net.rejected.connect(func(reason): rejections.append(reason))
	net.player_uid = "rules-test-" + role
	net.player_name = "Client" + role
	net.password_needed.connect(func(wrong): rejections.append("password " + ("wrong" if wrong else "missing")))
	await process_frame
	if args.size() > 2:  # the second server, with a whitelist
		net.join_password = PASSWORD
		if role == "A":
			await _whitelist_admin()
		else:
			await _whitelist_guest()
		print("---- client ", role, " done: ", fails, " failure(s) ----")
		quit(1 if fails > 0 else 0)
		return
	if role == "B":
		await _password_checks()
	net.join_password = PASSWORD
	if await _join():
		if role == "A":
			await _admin()
		else:
			await _follower()
	else:
		check("joined", false)
	print("---- client ", role, " done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)


func _whitelist_admin() -> void:
	if not await _join():
		check("an unlisted admin gets in", false, str(rejections))
		return
	var added := false
	for i in 40:  # until B has tried once
		chat.send("/whitelist add ClientB")
		added = await wait(func(): return noticed("Added ClientB to the whitelist."), 1.5)
		if added:
			break
	check("adds a player who was turned away", added, str(notices))
	check("who then gets in", await wait(func(): return other() != null, 40.0))
	await sleep(1.0)
	chat.send("/whitelist remove ClientB")
	check("removes the player", await wait(func(): return noticed("Removed ClientB.")), str(notices))
	await sleep(2.0)
	check("who stays in the game", other() != null)
	cue("rejoin")
	check("and leaves", await wait(func(): return other() == null, 30.0))
	await sleep(8.0)  # B is refused meanwhile


func _whitelist_guest() -> void:
	check("an unlisted player is refused and told how to get in", not await _join() and str(rejections).contains("/whitelist add"), str(rejections))
	var back := false
	for i in 20:
		await sleep(2.0)
		if await _join():
			back = true
			break
	check("joins once listed", back)
	if not back:
		return
	check("told to rejoin", await wait(func(): return heard_text("cue:rejoin"), 60.0))
	world.leave_game()
	await wait(func(): return current_scene != null and current_scene.name != "World")
	await sleep(2.0)
	check("refused again once removed", not await _join() and str(rejections).contains("/whitelist add"), str(rejections))


func _password_checks() -> void:
	check("no password, no entry", not await _join() and rejections == ["password missing"], str(rejections))
	await sleep(1.0)
	net.join_password = "open says me"
	check("a wrong password is refused", not await _join() and rejections == ["password wrong"], str(rejections))
	await sleep(1.0)


## Joins and waits for the world. A character screen is confirmed only when it shows.
func _join() -> bool:
	var on_connected := func():
		if current_scene == null or current_scene.scene_file_path != "res://scenes/menu.tscn":  # else the menu does it
			change_scene_to_file("res://scenes/world.tscn")
	if not net.connected.is_connected(on_connected):
		net.connected.connect(on_connected)
	rejections.clear()
	net.join("127.0.0.1", port)
	await wait(func():
		return not rejections.is_empty() or (current_scene != null and current_scene.name == "World" and current_scene._world_ready
			and get_first_node_in_group("local_player") != null), 40.0)
	var ok := rejections.is_empty() and await wait(func():
		return (current_scene != null and current_scene.name == "World" and current_scene._world_ready
			and get_first_node_in_group("local_player") != null), 40.0)
	if not ok:
		return false
	world = current_scene
	me = get_first_node_in_group("local_player")
	if not me.created:
		me.create_character({"profession": "security_guard"})
	me.invulnerable = true
	chat = world.get_node("Chat")
	chat.message.connect(func(speaker, _peer, text): heard.append([speaker, text]))
	chat.notice.connect(func(text): notices.append(text))
	return true


func cue(name: String) -> void:
	chat.send("/say cue:" + name)


func _admin() -> void:
	check("sees the other client", await wait(func(): return other() != null, 60.0))
	await sleep(1.0)

	cue("die_and_leave")
	check("B dies and leaves", await wait(func(): return other() == null, 30.0))
	check("B left a loot bag", world.built.values().any(func(b): return b["type"] == "lootbag"))
	check("B is back and alive", await wait(func(): return other() != null and not other().dead, 40.0))
	check("B says it kept its character", await wait(func(): return heard_text("kept"), 20.0), str(heard))

	cue("leave_now")
	check("B leaves in the middle of things", await wait(func(): return other() == null, 30.0))
	check("and is back with them", await wait(func(): return heard_text("same"), 40.0), str(heard))

	chat.send("/keepinventory on")
	check("keep inventory is on", await wait(func(): return net.rules["keep_inventory"]))
	var bags := _lootbags()
	cue("die_keeping")
	check("B dies and leaves again", await wait(func(): return other() == null, 30.0))
	check("no new loot bag with keep inventory on", _lootbags() == bags, "%d then %d" % [bags, _lootbags()])
	check("B is back with its things", await wait(func(): return heard_text("kept things"), 40.0), str(heard))

	chat.send("/respawn off")
	check("respawn is off", await wait(func(): return not net.rules["respawn"]))
	cue("die_out")
	check("B dies and is gone", await wait(func(): return other() == null, 30.0))
	await sleep(8.0)  # B is refused meanwhile
	check("B stays out, A stays in", other() == null and world.name == "World")
	chat.send("/revive ClientB")
	check("B is revived", await wait(func(): return noticed("Revived ClientB.")), str(notices))
	check("B comes back with its skills", await wait(func(): return heard_text("revived"), 60.0), str(heard))
	cue("die_stay")
	check("B dies and stays connected", await wait(func(): return other() != null and other().dead, 20.0))
	await sleep(1.0)
	chat.send("/revive ClientB")
	check("B is brought back without rejoining", await wait(func(): return other() != null and not other().dead, 20.0))
	await sleep(1.0)

	chat.send("/respawn on")
	await wait(func(): return net.rules["respawn"])
	chat.send("/keepinventory off")
	await wait(func(): return not net.rules["keep_inventory"])
	await _pvp()

	cue("done")
	await sleep(1.0)


func noticed(text: String) -> bool:
	return notices.any(func(n): return str(n).contains(text))


func _lootbags() -> int:
	return world.built.values().filter(func(b): return b["type"] == "lootbag").size()


## Eight different stacks: the death penalty takes at most five, so something is always left.
func _fill_bag() -> void:
	me.inv.clear()
	for id in ["pipe", "crackers", "soda", "bandage", "cloth", "plank", "nails", "splint"]:
		me.inv.add(id, 1)


func _bag() -> Array:
	return me.inv.stacks.map(func(s): return "%s x%d (%d)" % [s["id"], s["count"], s["dur"]])


## Puts A `apart` metres west of B, facing it.
func _face(apart: float) -> void:
	me.position = other().position + Vector3(-apart, 0, 0)
	me.aim_dir = Vector3(1, 0, 0)
	await sleep(1.0)


func _swing() -> void:
	me._use_weapon(Vector3(1, 0, 0))
	await sleep(1.0)


## Kills zombies as they appear: a bite would look like damage from a player.
func _sweep() -> void:
	sweeping = true
	while sweeping:
		for z in get_nodes_in_group("zombies"):
			z.strike.rpc_id(1, 10000, 0.0)
		await sleep(0.2)


func _pvp() -> void:
	_sweep()
	cue("pvp_place")
	check("B stands on open ground", await wait(func(): return heard_text("placed"), 30.0), str(heard))
	await _face(1.5)
	me.inv.clear()
	me.inv.add("machete", 1)
	me.inv.equipped = me.inv.stacks[0]
	var victim := str(other().name).to_int()
	var health: float = other().health
	var off: bool = not me._targets().has(other())
	await _swing()
	world.request_player_hit.rpc_id(1, victim, 50.0)
	other().take_damage.rpc_id(victim, 50.0, false)
	await sleep(1.0)
	check("PvP off: B is no target and cannot be hurt, also not by calls", off and other().health == health, "%s %.1f to %.1f" % [off, health, other().health])

	chat.send("/pvp on")
	check("PvP is on", await wait(func(): return net.rules["pvp"]))
	var xp := float(me.skills.xp["combat"])
	await _swing()
	check("a swing hurts B and teaches A nothing", other().health < health and float(me.skills.xp["combat"]) == xp, "%.1f to %.1f" % [health, other().health])
	cue("wounds")
	check("B has no wound", await wait(func(): return heard_text("unwounded"), 20.0), str(heard))

	me.inv.clear()
	me.inv.add("pistol", 1)
	me.inv.equipped = me.inv.stacks[0]
	me.inv.equipped["dur"] = root.get_node("/root/ItemDB").with_loaded(int(me.inv.equipped["dur"]), 12)
	health = other().health
	var button: Vector2 = me.controls._attack_pos()
	var towards := Vector3(1, 0, 0).rotated(Vector3.UP, -me.cam_yaw)
	var screen := Vector2(towards.x, towards.z)
	_touch(button, true)
	var locked := false
	for length in range(10, 90, 4):  # until the crosshair is on B
		_drag(button + screen * length)
		if await wait(func(): return me.locked == other(), 0.4):
			locked = true
			break
	check("a gun locks onto a player", locked, str(me.crosshair))
	check("and shoots", await wait(func(): return other().health < health, 8.0), "%.1f" % other().health)
	_touch(button, false)
	await sleep(1.0)

	me.inv.clear()
	me.inv.add("machete", 1)
	me.inv.equipped = me.inv.stacks[0]
	await _face(0.8)
	me._shove_cd = 0.0
	var next: String = me._next_action(Vector3(1, 0, 0))
	var at: Vector3 = other().position
	me._shove()
	await sleep(1.0)
	check("no shove against a player", next == "weapon" and other().position.distance_to(at) < 0.1, "%s %s to %s" % [next, at, other().position])

	var bags := _lootbags()
	cue("pvp_die")
	check("B is nearly dead", await wait(func(): return other().health < 19.0, 20.0), "%.1f" % other().health)  # it heals a little
	await _swing()
	check("a player can kill a player", await wait(func(): return other().dead, 10.0))
	check("and a loot bag is left", await wait(func(): return _lootbags() == bags + 1, 10.0), "%d then %d" % [bags, _lootbags()])
	check("B gets up again", await wait(func(): return not other().dead, 20.0))
	sweeping = false


func _touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = at
	e.pressed = down
	Input.parse_input_event(e)


func _drag(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position = at
	Input.parse_input_event(e)


func _follower() -> void:
	var next := 0
	var idle := Time.get_ticks_msec()
	while Time.get_ticks_msec() - idle < 90000:
		await process_frame
		if next >= heard.size():
			continue
		var m: Array = heard[next]
		next += 1
		if m[0] != "[SERVER]" or not str(m[1]).begins_with("cue:"):
			continue
		idle = Time.get_ticks_msec()
		var name := str(m[1]).substr(4)
		if name == "done":
			return
		await _on_cue(name)


func _on_cue(name: String) -> void:
	match name:
		"die_and_leave":
			me.skills.grant_level("combat", 3)
			_fill_bag()
			me.invulnerable = false
			me._die()
			await sleep(1.5)
			world.leave_game()
			check("back at the menu", await wait(func(): return current_scene != null and current_scene.name != "World"))
			await sleep(2.0)
			check("rejoined", await _join())
			var bag: Array = me.inv.stacks.map(func(s): return "%s x%d" % [s["id"], s["count"]])
			var kept: bool = not me.dead and me.created and me.skills.lvl("combat") == 3 and me.health == me.max_health
			check("alive with the same skills", kept, "dead %s combat %d" % [me.dead, me.skills.lvl("combat")])
			check("no character screen", not me.hud._create.visible)
			check("an empty bag stays empty", bag.is_empty(), str(bag))
			await sleep(1.0)
			if kept:
				chat.send("kept")
		"leave_now":  # no report is due: only what leaving sends can bring these back
			_fill_bag()
			me.position += Vector3(2.0, 0.0, 0.0)
			var things := _bag()
			var stood: Vector3 = me.position
			world.leave_game()
			check("back at the menu at once", await wait(func(): return current_scene != null and current_scene.name != "World"))
			await sleep(2.0)
			check("rejoined after leaving", await _join())
			var same: bool = _bag() == things and me.position.distance_to(stood) < 0.5
			check("the same place and the same things", same, "%s at %s, then %s at %s" % [things, stood, _bag(), me.position])
			await sleep(1.0)
			if same:
				chat.send("same")
		"die_keeping":
			_fill_bag()
			me.invulnerable = false
			me._die()
			check("the host says what the death cost", await wait(func(): return not me.hud._death_result.is_empty()))
			var left := _bag()
			check("the bag is what the host left of it", not left.is_empty() and me.hud._death_label.text.begins_with("You keep your things."), str(left))
			await sleep(1.5)
			world.leave_game()
			check("back at the menu again", await wait(func(): return current_scene != null and current_scene.name != "World"))
			await sleep(2.0)
			check("rejoined again", await _join())
			var now := _bag()
			check("the same bag after rejoining, no more and no less", not me.dead and now == left, "%s then %s" % [left, now])
			await sleep(1.0)
			if now == left:
				chat.send("kept things")
		"die_out":
			me.invulnerable = false
			me._die()
			check("no respawn button", await wait(func(): return not me.hud._respawn_btn.visible and me.hud._death_label.text.contains("/revive")))
			me.respawn()
			await sleep(1.5)
			check("Respawn does nothing", me.dead)
			world.leave_game()
			check("out to the menu", await wait(func(): return current_scene != null and current_scene.name != "World"))
			check("a rejoin is refused", not await _join() and not rejections.is_empty() and str(rejections.back()).contains("/revive"), str(rejections))
			var back := false
			for i in 20:
				await sleep(2.0)
				if await _join():
					back = true
					break
			check("rejoins once revived, with the same skills", back and not me.dead and me.skills.lvl("combat") >= 3)
			await sleep(1.0)
			chat.send("revived")
		"pvp_place":
			me.position = Vector3(floorf(me.position.x / 32.0) * 32.0 + 16.0, 0.0, floorf(me.position.z / 32.0) * 32.0 + 3.0)  # on a road
			me.health = 100.0
			me.wounds.clear()
			me.bleeding = false
			me.infected = false
			me.sick = 0.0
			await sleep(1.0)  # A clears the zombies away meanwhile
			me.wounds.clear()
			me.invulnerable = false
			await sleep(2.0)
			chat.send("placed")
		"wounds":
			if me.wounds.is_empty():
				chat.send("unwounded")
		"pvp_die":
			_fill_bag()
			me.health = 5.0
			check("killed by A", await wait(func(): return me.dead, 20.0))
			await sleep(2.0)
			me.respawn()
			await wait(func(): return not me.dead)
		"die_stay":
			me.invulnerable = false
			me._die()
			check("revived where it stands", await wait(func(): return not me.dead and me.health == me.max_health, 20.0))
