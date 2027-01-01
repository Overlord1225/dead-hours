extends SceneTree
## Headless unit test for animations: which one a body shows, the jointed body, the blood setting, crawling zombies.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/anim_unit.gd

const Anim := preload("res://scripts/anim.gd")
const Combat := preload("res://scripts/combat.gd")

var fails := 0
var started := false


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	if not started:
		started = true
		_run()
	return false


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	_check_select()
	_check_poses()
	await _check_body()
	await _check_blood()
	await _check_crawler()
	print("anim done: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)


func _check_select() -> void:
	var s := func(d: Dictionary) -> String: return Anim.select(d)
	check("standing is idle", s.call({}) == "idle")
	check("moving walks, sprinting runs", s.call({"speed": 4.0}) == "walk" and s.call({"speed": 6.0, "running": true}) == "run")
	check("crouched sneaks, also standing", s.call({"crouching": true}) == "sneak" and s.call({"speed": 2.0, "crouching": true}) == "sneak")
	check("hurt limps", s.call({"speed": 3.0, "limping": true}) == "limp" and s.call({"speed": 6.0, "limping": true, "running": true}) == "limp")
	check("the stance holds the weapon", s.call({"stance": 1, "cls": "blunt"}) == "ready_blunt" and s.call({"stance": 2, "cls": "pistol"}) == "aim"
		and s.call({"stance": 2, "cls": "sling"}) == "drawn" and s.call({"stance": 1, "cls": "polearm"}) == "ready_thrust")
	check("a move beats the stance", s.call({"stance": 1, "cls": "blade", "clip": "blade"}) == "blade")
	check("what goes on beats the stance", s.call({"stance": 2, "held": "reload"}) == "reload")
	check("a zombie walks as one", s.call({"zombie": true}) == "zwalk")
	check("down is the fall, then getting up", s.call({"zombie": true, "downed": true, "clip": "lunge"}) == "fall"
		and s.call({"zombie": true, "rising": true}) == "getup")
	check("a crawler only crawls", s.call({"zombie": true, "crawler": true, "clip": "lunge", "downed": true}) == "crawl")
	check("death beats everything", s.call({"dead": true, "crawler": true, "downed": true, "clip": "eat", "held": "sleep"}) == "death")
	check("swing per weapon", Anim.act_clip(0, "blunt") == "blunt" and Anim.act_clip(0, "blade") == "blade"
		and Anim.act_clip(0, "sword") == "blade" and Anim.act_clip(0, "polearm") == "thrust" and Anim.act_clip(0, "") == "blade")
	check("shot, sling, stomp, shove", Anim.act_clip(1, "rifle") == "recoil" and Anim.act_clip(1, "sling") == "sling"
		and Anim.act_clip(2, "") == "stomp" and Anim.act_clip(3, "") == "shove")
	check("breaking in is a kick or a shoulder, whatever is held", Anim.act_clip(4, "blunt") == "kick" and Anim.act_clip(5, "") == "ram"
		and Anim.seconds("kick") < 0.85 and Anim.seconds("ram") < 0.85)


func _check_poses() -> void:
	for clip in ["getup", "zgetup"]:
		check("%s starts flat and ends on its feet" % clip, Anim.pose(clip, 0.0)["pitch"] < -1.5
			and is_zero_approx(Anim.pose(clip, 1.0).get("pitch", 0.0)) and is_zero_approx(Anim.pose(clip, 1.0).get("y", 0.0)))
	var missing: Array = []
	for clip in Anim.CLIPS:
		if Anim.seconds(clip) <= 0.0 or Anim.pose(clip if clip != "lunge" else "lunge", Anim.time_of(clip, 0.5), 0.3).is_empty():
			missing.append(clip)
	check("every clip has a pose and a length", missing.is_empty(), str(missing))
	for name in Anim.EMOTES + Anim.STATES:
		if name != "" and name != "climb":
			check("a pose for " + name, not Anim.pose(name, 0.5, 0.3).is_empty())
	check("emotes fit in four bits, states are few", Anim.EMOTES.size() <= 16 and Anim.STATES.size() <= 16)
	check("knees bend in a walk", Anim.moving("walk", 0.5, 1.0, 0.0)["kl"] > 0.3)
	check("a standing body does not stride", is_zero_approx(Anim.moving("walk", 0.25, 0.0, 0.0)["hl"] + 0.03 * 0.0))


func _check_body() -> void:
	var model = load("res://scripts/character_model.gd").new()
	var body := Node3D.new()
	root.add_child(body)
	body.add_child(model)
	model.setup(Color.RED, Color.BLUE)
	await frames(2)
	var meshes: int = model.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.is_visible_in_tree()).size()
	check("elbows and knees: ten meshes", meshes == 10, str(meshes))
	model.whole()
	meshes = model.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.is_visible_in_tree()).size()
	check("far away it is six again", meshes == 6, str(meshes))
	model._far = false
	model._set_joints()
	model.play("eat")
	await create_timer(0.5).timeout  # game time: 30 frames are too short for the arm without --fixed-fps
	check("eating takes the hand to the mouth", model._joints[1].rotation.x < -1.5 and model._arm_r.rotation.x < -1.0,
		"%s %s" % [model._joints[1].rotation.x, model._arm_r.rotation.x])
	check("a ring fills over the head", model._ring != null and model._ring.visible)
	for i in 30:
		body.position.x += 4.0 / 60.0
		await process_frame
	check("walking off stops it", not model.playing("eat") and not model._ring.visible)
	model.set_dead(true, true)
	await create_timer(3.0).timeout  # game time, not frames: without --fixed-fps frames are much shorter
	check("death lays the body down", model.rotation.x < -1.5, str(model.rotation.x))
	model.set_dead(false)
	await frames(30)
	check("and it stands again", absf(model.rotation.x) < 0.05 and absf(model.position.y) < 0.05)
	body.free()


func _check_blood() -> void:
	var settings := root.get_node("/root/Settings")
	var path: String = settings.PATH
	var had := FileAccess.file_exists(path)
	var before := FileAccess.get_file_as_bytes(path) if had else PackedByteArray()
	var was: int = settings.blood
	var fresh = load("res://scripts/settings.gd").new()
	check("blood is reduced by default", fresh.blood == 1)
	settings.blood = 2
	settings.save_settings()
	fresh.load_settings()
	check("the blood setting is saved", fresh.blood == 2, str(fresh.blood))
	var Fx = load("res://scripts/fx.gd")
	var host := Node3D.new()
	root.add_child(host)
	var counts := []
	for level in 3:
		settings.blood = level
		Fx.hit(host, Vector3(0, 1.6, 0), Vector3.RIGHT, true, 0.0)
		var red := 0
		var bits := 0
		for f in host.get_children():
			if f._kind == "stain":
				red += 1
			if f._kind == "spray":
				bits += f._vel.size()
		counts.append([red, bits])
		for f in host.get_children():
			f.free()
	check("off leaves no stain", counts[0][0] == 0, str(counts))
	check("full throws more than reduced", counts[1][0] == 1 and counts[2][0] == 1 and counts[2][1] > counts[1][1] * 2, str(counts))
	host.free()
	fresh.free()
	settings.blood = was
	if had:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(before)
		f.close()
	else:
		DirAccess.remove_absolute(path)


func _zombie() -> Node3D:
	var z: Node3D = load("res://scenes/zombie.tscn").instantiate()
	z.name = "z%d" % randi()
	root.add_child(z)
	z.set_physics_process(false)
	return z


func _check_crawler() -> void:
	var was := Combat.leg_chance
	Combat.leg_chance = 0.12
	check("a light hit never takes a leg", not Combat.takes_leg(Combat.LEG_DAMAGE_MIN - 1, 0.0))
	check("a hard hit may", Combat.takes_leg(Combat.LEG_DAMAGE_MIN, 0.11) and not Combat.takes_leg(50, 0.12))
	Combat.leg_chance = 1.0
	var z := _zombie()
	await frames(2)
	z.strike(10, 0.0)
	check("fists leave the legs on", not z.crawler and z.hp == 90)
	z.strike(30, 1.0)
	check("a hard hit takes one: it crawls, not knocked down", z.crawler and not z.downed and z.hp == 60)
	z.knock_down()
	check("a crawler cannot be knocked down", not z.downed)
	await frames(5)
	check("the body shows it", z._model.crawler and not z._model._lowers[2].visible and z._model.rotation.x > 1.0,
		str(z._model.rotation.x))
	var synced: Array = z.get_node("Sync").replication_config.get_properties()
	check("it is replicated", synced.has(NodePath(".:crawler")) and synced.has(NodePath(".:moves")))
	z.free()
	z = _zombie()
	await frames(2)
	z.strike(200, 0.0)
	check("a killing blow just kills", z.hp <= 0 and not z.crawler)
	Combat.leg_chance = 0.0
	z = _zombie()
	await frames(2)
	z.strike(30, 1.0)
	check("else the knockdown is rolled as before", z.downed and not z.crawler)
	z.get_up()
	check("getting up takes a while", z._rise_t > 2.0)
	z.free()
	Combat.leg_chance = was
