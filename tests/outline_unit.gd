extends SceneTree
## Headless test of player outlines (a thin line only while something hides the player from the camera), the name and
## health over a head, and the rim on zombies in reach. Run: godot --headless --fixed-fps 60 --path <project>
## --script res://tests/outline_unit.gd

var fails := 0
var world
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


func _end() -> void:
	print("---- outline done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)


func _open(at: Vector3) -> bool:
	return [0.3, 1.0, 1.7].all(func(h): return not world.camera_hides(at + Vector3(0, h, 0)))


func _run() -> void:
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://outline_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "town"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18994, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 3000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready and not current_scene.loading:
			break
	check("the town loads", p != null)
	if p == null:
		_end()
		return
	world = current_scene
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	p.cam_yaw = 0.0
	world._spawn_timer = 1.0e9
	await frames(60)
	for z in get_nodes_in_group("zombies"):
		z.free()

	# The camera looks from +z: the far side of a building is hidden, well before its near side is not.
	var behind := Vector3.INF
	var clear := Vector3.INF
	var home: Vector3 = p.position
	for roof in get_nodes_in_group("roofs"):
		var r: Rect2 = world._footprint(roof)
		var b := Vector3(r.get_center().x, 0.0, r.position.y - 0.8)
		var c := Vector3(r.get_center().x, 0.0, r.end.y + 2.5)
		p.position = b
		await frames(20)
		if world.building_at(b).has_area() or _open(b):
			continue
		p.position = c
		await frames(20)
		if world.building_at(c).has_area() or not _open(c):
			continue
		behind = b
		clear = c
		break
	check("a hidden and an open spot are found", behind != Vector3.INF, str(home))
	if behind == Vector3.INF:
		_end()
		return

	p.position = clear
	await frames(30)
	var torso: MeshInstance3D = p._model._torso
	check("in sight: no outline", p._model.friend_shape == 0 and torso.material_overlay == null,
			"%d %s" % [p._model.friend_shape, torso.material_overlay])

	p.position = behind
	await frames(30)
	var line: Material = torso.material_overlay
	check("hidden: the thin line", p._model.friend_shape == 1 and line is ShaderMaterial and line.next_pass is ShaderMaterial,
			"%d %s" % [p._model.friend_shape, line])
	check("never a filled body", not p._model._shaded and torso.material_override is StandardMaterial3D
			and torso.material_override.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
	p.position = clear
	await frames(30)
	check("the line goes again", p._model.friend_shape == 0 and torso.material_overlay == null)

	check("no circle over a head", p.get_children().all(func(n): return not n is Sprite3D))
	check("white name, health 100 under it", p._label.text == "%s\n100" % p.display_name and p._label.modulate == Color.WHITE,
			p._label.text)
	p.health = p.max_health * 0.5
	await frames(3)
	check("half health reads 50", p._label.text.ends_with("\n50"), p._label.text)

	# A zombie within reach of the fists is rimmed, one out of reach is not.
	var reach := float(p.weapon_stats()["range"])
	world._add_zombie(clear + Vector3(reach * 0.8, 0, 0))
	await frames(2)
	var z: Node3D = get_first_node_in_group("zombies")
	check("a zombie to test on", z != null)
	if z != null:
		z.set_physics_process(false)
		z.position = clear + Vector3(reach * 0.8, 0, 0)
		await frames(20)
		check("zombie in reach is outlined", z._model.outlined and z._model._torso.material_overlay != null,
				"%s %s" % [z.visible, z.position.distance_to(p.position)])
		z.position = clear + Vector3(reach + 3.0, 0, 0)
		await frames(20)
		check("out of reach it is not", not z._model.outlined)
	_end()
