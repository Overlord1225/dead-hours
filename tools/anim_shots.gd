extends SceneTree
## Runs the real game windowed on the lab map and saves pictures of the animations to build/screenshots/animations/.
## Usage: godot --path . --script res://tools/anim_shots.gd
## Needs a window. Saves go to user://screenshot_saves, never the real ones.

const SIZE := Vector2i(1600, 720)
const PORT := 8939
const SPOT := Vector3(30.0, 0.0, 14.0)  # open ground on the lab map
const EAST := Vector3(0.7, 0.0, -0.7)  # across the screen

var out := ""
var world: Node
var p
var started := false
var raining := false


func _process(_delta: float) -> bool:
	var state := root.get_node_or_null("/root/GameState")
	if state:
		state.time = 12.0
		state.weather = "rain" if raining else "clear"
		state.weather_until = 1e9
		if world:
			world._spawn_timer = 1e9
	if not started:
		started = true
		_run()
	return false


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await process_frame
	out = ProjectSettings.globalize_path("res://build/screenshots/animations")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(SIZE)
	root.get_node("/root/SaveSystem").dir = "user://screenshot_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	root.get_node("/root/GameState").weather = "clear"
	root.get_node("/root/GameState").weather_until = 1e9
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(PORT, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 1200:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	world = current_scene
	p.create_character({"profession": "carpenter", "gender": "male", "hair_style": "short"})
	p.invulnerable = true
	p.collision_mask = 0
	p.position = SPOT
	while world.loading:
		await process_frame
	await frames(120)
	p._cam_size = 4.2  # closer than the game goes, to see the joints
	await _movement()
	await _weapons()
	await _actions()
	await _zombies()
	await _effects()
	await _crowd()
	quit(0)


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out.path_join(name + ".png")
	img.save_png(path)
	print("wrote ", path)


## The middle of the screen, enlarged.
func crop() -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var size := Vector2i(img.get_width() * 0.26, img.get_height() * 0.72)
	var cut := img.get_region(Rect2i((img.get_size() - size) / 2 - Vector2i(0, size.y / 8), size))
	cut.resize(360, 360 * size.y / size.x)
	return cut


var tiles: Array[Image] = []


func keep() -> void:
	tiles.append(await crop())


func sheet(name: String, cols: int) -> void:
	var w := tiles[0].get_width()
	var h := tiles[0].get_height()
	var page := Image.create(w * cols, h * ceili(float(tiles.size()) / cols), false, tiles[0].get_format())
	for i in tiles.size():
		page.blit_rect(tiles[i], Rect2i(0, 0, w, h), Vector2i(i % cols * w, i / cols * h))
	page.save_png(out.path_join(name + ".png"))
	print("wrote ", out.path_join(name + ".png"))
	tiles.clear()


func zombie(at: Vector3, face := -1.0) -> Node3D:
	var z: Node3D = load("res://scenes/zombie.tscn").instantiate()
	z.name = "shot%d" % randi()
	z.position = at
	world.entities.add_child(z)
	z.set_physics_process(false)
	z.rotation.y = face
	return z


func clear() -> void:
	for z in get_nodes_in_group("zombies"):
		z.free()
	for c in get_nodes_in_group("corpses"):
		c.free()
	world.corpses.clear()
	world._corpse_nodes.clear()


func face(dir: Vector3) -> void:
	p.rotation.y = atan2(dir.x, dir.z)


func give(id: String) -> void:
	p.inv.clear()
	if id != "":
		p.inv.add(id, 1)
		p.inv.equipped = p.inv.stacks[0]


## Six pictures of `seconds` of walking or running east, the player going round in place on screen.
func gait(seconds: float, speed: float, crouch := false, limp := false, run := false) -> void:
	face(EAST)
	p.position = SPOT
	var gap := int(seconds * 60.0 / 6.0)
	for i in 40 + gap * 6:
		p.position += EAST * speed / 60.0
		p.crouching = crouch
		p.sprinting = run
		p.health = 20.0 if limp else 100.0
		if p.position.distance_to(SPOT) > 3.0:
			p.position = SPOT
		await process_frame
		if i >= 40 and (i - 40) % gap == 0:
			await keep()
	p.crouching = false
	p.sprinting = false
	p.health = 100.0


func _movement() -> void:
	p.set_physics_process(false)
	face(EAST)
	await frames(30)
	await keep()
	await frames(60)
	await keep()
	for i in 4:
		tiles.append(tiles[0])
	await gait(0.7, 4.0)
	await gait(0.6, 6.4, false, false, true)
	await gait(1.4, 2.4, true)
	await gait(0.9, 3.0, false, true)
	sheet("movement_idle_walk_run_sneak_limp", 6)
	face(EAST)
	p.position = SPOT
	await frames(30)
	p.dead = true
	for i in 6:
		await frames(20)
		await keep()
	sheet("movement_death", 6)
	p.dead = false
	for c in world.get_children():
		if c.get_script() == load("res://scripts/fx.gd"):
			c.free()
	await frames(20)


## Six pictures of a move, started by `start`.
func clip(seconds: float, start: Callable) -> void:
	await frames(30)
	start.call()
	var gap := maxi(1, int(seconds * 60.0 / 6.0))
	for i in 6:
		await frames(2 if i == 0 else gap)
		await keep()


func _weapons() -> void:
	face(EAST)
	p.position = SPOT
	for w in [["bat", 1], ["bolo", 1], ["sibat", 1], ["tirador", 2], ["pistol", 2]]:
		give(w[0])
		p.stance = w[1]
		await clip(load("res://scripts/anim.gd").seconds({"bat": "blunt", "bolo": "blade", "sibat": "thrust", "tirador": "sling", "pistol": "recoil"}[w[0]]),
			func(): p._show_move(0 if w[1] == 1 else 1))
		p.stance = 0
	sheet("weapons_bat_bolo_spear_sling_gun", 6)
	give("pistol")
	p.reloading = true
	for i in 6:
		await frames(20)
		await keep()
	p.reloading = false
	give("")
	await clip(0.7, func(): p._show_move(3))
	await clip(0.7, func(): p._show_move(2))
	sheet("weapons_reload_shove_stomp", 6)


func _actions() -> void:
	face((EAST + Vector3(0.7, 0, 0.7)).normalized())
	for what in ["eat", "drink", "craft", "bandage", "search", "door", "car"]:
		var secs: float = load("res://scripts/anim.gd").seconds(what)
		await clip(secs * 0.85, func(): p.show_emote(what))
		await frames(30)
	sheet("actions_eat_drink_craft_bandage_search_door_car", 6)
	face(EAST)
	for state in [["climb", 2.0], ["pry", 2.6]]:
		give("crowbar" if state[0] == "pry" else "")
		await frames(20)
		p._window_task = {"how": "climb" if state[0] == "climb" else "pry"}
		for i in 6:
			await frames(int(state[1] * 60.0 / 6.5))
			await keep()
		p._window_task = {}
	give("")
	sheet("actions_window_pry", 6)
	# Asleep on a bed.
	var bed: Node3D = null
	for n in get_nodes_in_group("interactables"):
		if n.get("kind") == "bed":
			bed = n
			break
	if bed == null:
		bed = load("res://scripts/container.gd").new()
		bed.kind = "bed"
		bed.id = "shot_bed"
		bed.position = SPOT + Vector3(1.6, 0, 0)
		world.add_child(bed)
	p.position = bed.global_position + bed.global_basis.x * 1.1
	p._resting = 1000.0
	await frames(60)
	await shot("actions_sleep")
	await keep()
	sheet("actions_sleep", 1)
	p._resting = 0.0
	if bed.id == "shot_bed":
		bed.free()
	p.position = SPOT


func _zombies() -> void:
	clear()
	p.position = SPOT - EAST * 2.0
	await frames(10)
	var z := zombie(SPOT, atan2(EAST.x, EAST.z))
	p.position = SPOT
	await frames(40)  # the camera gets there
	p.set_process(false)  # or it shows its body again every frame
	p._model.visible = false
	z.position = SPOT
	for i in 40 + 6 * 16:
		z.position += EAST * 2.2 / 60.0
		if z.position.distance_to(SPOT) > 1.5:
			z.position = SPOT
		await process_frame
		if i >= 40 and (i - 40) % 16 == 0:
			await keep()
	z.position = SPOT
	for move in ["lunge", "stagger"]:
		await clip(load("res://scripts/anim.gd").seconds(move), func(): z._show(move))
	await clip(1.3, func(): z.knock_down())
	await clip(1.2, func(): z.get_up())
	z.hp = 100
	z.lose_leg()
	await frames(40)
	for i in 6:
		for k in 18:
			z.position += EAST * 0.77 / 60.0
			await process_frame
		if z.position.distance_to(SPOT) > 1.0:
			z.position = SPOT
		await frames(1)
		await keep()
	sheet("zombies_walk_lunge_stagger_fall_getup_crawl", 6)
	clear()
	p.set_process(true)
	p._model.visible = true
	z = zombie(SPOT + EAST * 0.8, atan2(-EAST.x, -EAST.z))
	face(EAST)
	await clip(1.2, func():
		p.show_emote("grab")
		z._show("lunge"))
	sheet("zombies_grab_and_bite", 6)
	clear()


func _effects() -> void:
	var settings := root.get_node("/root/Settings")
	var was: int = settings.blood
	face(EAST)
	p.position = SPOT
	# A shot: flash, tracer, smoke and casing.
	give("pistol")
	p.stance = 2
	await frames(30)
	p._show_move(1)
	for i in 6:
		await frames(1 if i < 2 else 5)
		await keep()
	p.stance = 0
	# The same headshot and body hit at each blood setting.
	for level in 3:
		settings.blood = level
		clear()
		for c in world.get_children():
			if c.get_script() == load("res://scripts/fx.gd"):
				c.free()
		var z := zombie(SPOT + EAST * 1.2, atan2(-EAST.x, -EAST.z))
		await frames(20)
		p._headshot = false
		p._hit(z, 1, 0.0)
		await frames(5)
		await keep()
		p._headshot = true
		p._hit(z, 1, 0.0)
		await frames(8)
		await keep()
		await frames(50)
		await keep()
	sheet("effects_flash_and_blood_off_reduced_full", 6)
	settings.blood = was
	clear()
	# A wall hit.
	world.fx_impact(SPOT + EAST * 1.2 + Vector3(0, 1.2, 0), EAST)
	for i in 6:
		await frames(1 if i == 0 else 5)
		await keep()
	sheet("effects_impact", 6)
	raining = true
	await frames(90)
	await shot("effects_rain")
	raining = false
	give("")


## Many zombies near and far, to see that the far ones still look right and what they cost.
func _crowd() -> void:
	clear()
	p.position = SPOT
	for i in 40:
		zombie(SPOT + Vector3(cos(i * 0.7), 0, sin(i * 0.7)) * (2.0 + i * 0.35), i * 1.3)
	await frames(90)
	await shot("zombie_crowd")
	var t := Time.get_ticks_usec()
	await frames(60)
	print("crowd of 40: draw calls %d, frame %.1f ms" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		(Time.get_ticks_usec() - t) / 60000.0])
	clear()
