extends SceneTree
## Headless client for the death rules test (tests/run_rules.ps1).
## Args after "--": <role A|B> <port>. A is the admin and drives every step with /say cues. B acts on them.

var role := "A"
var port := 9143
var net
var fails := 0
var booted := false
var heard: Array = []  # [speaker, text]
var notices: Array = []
var rejections: Array = []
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
	port = int(args[1])
	net = root.get_node("/root/Net")
	net.rejected.connect(func(reason): rejections.append(reason))
	net.player_uid = "rules-test-" + role
	net.player_name = "Client" + role
	await process_frame
	if await _join():
		if role == "A":
			await _admin()
		else:
			await _follower()
	else:
		check("joined", false)
	print("---- client ", role, " done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)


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
			var kept: bool = not me.dead and me.created and me.skills.lvl("combat") == 3 and me.health == 100.0
			check("alive with the same skills", kept, "dead %s combat %d" % [me.dead, me.skills.lvl("combat")])
			check("no character screen", not me.hud._create.visible)
			check("the three basic items and no more", bag == ["bandage x1", "water_bottle x1", "crackers x1"], str(bag))
			await sleep(1.0)
			if kept:
				chat.send("kept")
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
		"die_stay":
			me.invulnerable = false
			me._die()
			check("revived where it stands", await wait(func(): return not me.dead and me.health == 100.0, 20.0))
