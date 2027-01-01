extends SceneTree
## Screenshots of batch 4 in the real game: a lock being turned, picked and bashed, the lock pick, and the rim on
## zombies in reach. Saves build/screenshots/breakin_*.png.
## Usage: godot --path . --script res://tools/breakin_shots.gd    (needs a window)

const BreakIn := preload("res://scripts/break_in.gd")
const PORT := 8941
const SIZE := Vector2i(1600, 720)

var out := ""
var world: Node
var p: Node


func _initialize() -> void:
	_run()


func frames(n: int) -> void:
	for i in n:
		await process_frame
		if world != null:
			world._spawn_timer = 1e9
			root.get_node("/root/GameState").time = 12.0
			root.get_node("/root/GameState").weather = "clear"


func settle() -> void:
	await frames(5)
	for i in 3000:
		if world._wanted.is_empty() and not world.loading:
			break
		await frames(1)
	await frames(60)


func shot(name: String) -> void:
	await frames(20)
	var path := out.path_join("breakin_%s.png" % name)
	var err := root.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])


func zombie(id: String, at: Vector3) -> Node:
	var z = load("res://scripts/zombie.gd").new()
	z.name = id
	z.position = at
	world.entities.add_child(z)
	z.set_physics_process(false)
	z.add_to_group("zombies")
	return z


func _run() -> void:
	await process_frame
	out = ProjectSettings.globalize_path("res://build/screenshots")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(SIZE)
	root.get_node("/root/SaveSystem").dir = "user://screenshot_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	BreakIn.forced = BreakIn.OPEN
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	if net.host(PORT, 1, true) != OK:
		quit(1)
		return
	change_scene_to_file("res://scenes/world.tscn")
	for i in 4000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	world = current_scene
	p.create_character({"profession": "carpenter", "gender": "male", "hair_style": "short"})
	p.invulnerable = true
	await settle()
	for z in get_nodes_in_group("zombies"):
		z.free()

	var door: Node = null
	var inside := Vector3.ZERO
	var outside := Vector3.ZERO
	for d in get_nodes_in_group("doors"):
		if d.id.contains("_r") or d.global_position.y > 0.5:
			continue
		var n: Vector3 = d.global_transform.basis.z
		var a: Vector3 = d.global_position + n * 1.0
		var b: Vector3 = d.global_position - n * 1.0
		if world.is_indoors(a) != world.is_indoors(b):
			door = d
			inside = a if world.is_indoors(a) else b
			outside = b if world.is_indoors(a) else a
			break

	p.position = inside
	p.rotation.y = atan2(door.global_position.x - inside.x, door.global_position.z - inside.z)
	await settle()
	await shot("inside_prompt")
	world.request_lock(door.id, true)
	await frames(10)
	await shot("inside_locked")
	p.position = outside
	p.rotation.y = atan2(door.global_position.x - outside.x, door.global_position.z - outside.z)
	p.inv.clear()
	p.inv.add("lockpick", 3)
	await settle()
	await shot("outside_pick")
	door.interact(p)
	await frames(60)
	await shot("picking")
	p._stop_break()
	p.hud.toggle_panel(true)
	await shot("bag_pick")
	p.hud.toggle_panel(false)

	# a dropped pick, close
	p.position = outside + (outside - door.global_position).normalized() * 6.0
	world.request_drop("lockpick", 1, 0, p.position + Vector3(0.7, 0.0, 0.7))
	await frames(60)
	var close := Camera3D.new()
	close.projection = Camera3D.PROJECTION_ORTHOGONAL
	close.size = 3.0
	close.far = 600.0
	world.add_child(close)
	close.rotation = p.cam.rotation
	close.position = p.position + close.basis.z * 200.0
	close.current = true
	world._env.fog_enabled = false
	await shot("pick_ground")
	world._env.fog_enabled = true
	close.queue_free()
	p.cam.current = true

	# one zombie in reach of a bat, one out of it
	p.inv.clear()
	p.inv.add("bat", 1)
	p.inv.equipped = p.inv.stacks[0]
	await settle()
	var near := zombie("Near", p.position + Vector3(1.4, 0.0, 0.0))
	var far := zombie("Far", p.position + Vector3(-3.5, 0.0, 0.0))
	await frames(40)
	print("outlined near=%s far=%s" % [near._model.outlined, far._model.outlined])
	await shot("outline")
	var near_cam := Camera3D.new()
	near_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	near_cam.size = 5.0
	near_cam.far = 600.0
	world.add_child(near_cam)
	near_cam.rotation = p.cam.rotation
	near_cam.position = p.position + Vector3(0, 0.8, 0) + near_cam.basis.z * 200.0
	near_cam.current = true
	world._env.fog_enabled = false
	await shot("outline_close")
	quit(0)
