extends StaticBody3D
## Player-built object: wall, barrel (rain collector), campfire, crop, generator, crate, locker, workbench (a crafting station). Also the loot bag a dead player leaves.
## State lives in world.gd's `built` dictionary (bid -> {type, pos, rot, hp, extra}); this node is the
## visual and the interaction. Zombies bash everything but crops and loot bags via the "bash_id" meta.

const GROW_HOURS := 48.0
const Opening := preload("res://scripts/opening.gd")
const Fx := preload("res://scripts/fx.gd")
const Outline := preload("res://scripts/outline.gd")
const PlayerColors := preload("res://scripts/player_colors.gd")

var bid := 0
var type := "wall"
var rot := 0.0

var _size := Vector3.ONE
var _smoke := 0.0  # s to the next puff of a running generator
var _plant: MeshInstance3D
var _plant_mat: StandardMaterial3D


func _world() -> Node:
	return get_tree().current_scene


func _extra() -> Dictionary:
	return _world().built.get(bid, {}).get("extra", {})


func _progress() -> float:
	var g0: float = float(_extra().get("g0", 0.0))
	return clampf((GameState.abs_hours() - g0) / GROW_HOURS, 0.0, 1.0)


func _ready() -> void:
	rotation.y = rot
	var size := Vector3(1, 1, 1)
	var color := Color.WHITE
	match type:
		"wall":
			size = Vector3(3.0, 2.0, 0.3)
			color = Color(0.6, 0.42, 0.24)
		"barrel":
			size = Vector3(0.8, 1.0, 0.8)
			color = Color(0.25, 0.45, 0.7)
		"generator":
			size = Vector3(1.1, 0.8, 0.7)
			color = Color(0.9, 0.5, 0.15)
		"campfire":
			size = Vector3(0.7, 0.3, 0.7)
			color = Color(0.25, 0.2, 0.18)
		"crop":
			size = Vector3(0.5, 0.6, 0.5)
			color = Color(0.2, 0.55, 0.2)
		"crate":
			size = Vector3(0.9, 0.7, 0.7)
			color = Color(0.55, 0.38, 0.2)
		"locker":
			size = Vector3(0.7, 1.9, 0.5)
			color = Color(0.4, 0.48, 0.56)
		"workbench":
			size = Vector3(1.6, 0.9, 0.8)
			color = Color(0.5, 0.36, 0.2)
		"lootbag":
			size = Vector3(0.7, 0.45, 0.5)
			color = Color(0.3, 0.22, 0.15)

	_size = size
	if type in ["barrel", "generator", "campfire", "crate", "locker", "workbench"]:
		add_to_group("openables")
	if type != "crop":
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position.y = size.y * 0.5
		add_child(col)
	if type == "wall":
		add_to_group("barriers")
	if type != "crop" and type != "lootbag":
		set_meta("bash_id", "b:%d" % bid)

	var mesh := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	match type:
		"barrel":
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.4
			cyl.bottom_radius = 0.4
			cyl.height = size.y
			cyl.radial_segments = 8
			mesh.mesh = cyl
		"crop":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.3
			cone.height = size.y
			cone.radial_segments = 6
			mesh.mesh = cone
			_plant = mesh
			_plant_mat = mat
		_:
			var box := BoxMesh.new()
			box.size = size
			mesh.mesh = box
	mesh.position.y = size.y * 0.5
	mesh.material_override = mat
	if type == "lootbag":
		mesh.free()
		_backpack(color)
		var whose := int(_extra().get("color", -1))  # the player who dropped it (world.gd)
		if whose >= 0 and whose < PlayerColors.COLORS.size():
			Outline.add(self, PlayerColors.COLORS[whose], 0.035)
	else:
		add_child(mesh)

	match type:
		"barrel", "generator", "crate", "locker", "lootbag":
			add_to_group("interactables")
		"workbench":
			add_to_group("interactables")
			add_to_group("station_workbench")
		"campfire":
			add_to_group("interactables")
			add_to_group("fires")
			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.6, 0.25)
			light.omni_range = 7.0
			light.light_energy = 1.6
			light.position.y = 0.8
			add_child(light)
			var flame := MeshInstance3D.new()
			var fm := CylinderMesh.new()
			fm.top_radius = 0.0
			fm.bottom_radius = 0.25
			fm.height = 0.6
			fm.radial_segments = 5
			flame.mesh = fm
			var fmat := StandardMaterial3D.new()
			fmat.albedo_color = Color(1.0, 0.5, 0.1)
			fmat.emission_enabled = true
			fmat.emission = Color(1.0, 0.45, 0.1)
			flame.material_override = fmat
			flame.position.y = 0.5
			add_child(flame)
		"crop":
			add_to_group("interactables")


## What a dead player leaves: a canvas pack standing on the ground, with its flap, front pocket, bedroll and
## straps, inside the same 0.7 x 0.45 x 0.5 box as the collision.
func _backpack(color: Color) -> void:
	var dark := color.darkened(0.35)
	var light := color.lightened(0.18)
	for part in [[Vector3(0.48, 0.42, 0.28), Vector3(0, 0.21, 0), color],  # the body of the pack
			[Vector3(0.52, 0.1, 0.34), Vector3(0, 0.44, 0.01), dark],  # flap
			[Vector3(0.34, 0.2, 0.09), Vector3(0, 0.14, 0.18), light],  # front pocket
			[Vector3(0.11, 0.2, 0.18), Vector3(-0.29, 0.13, 0), light],  # side pockets
			[Vector3(0.11, 0.2, 0.18), Vector3(0.29, 0.13, 0), light],
			[Vector3(0.07, 0.36, 0.05), Vector3(-0.13, 0.22, -0.17), dark],  # shoulder straps
			[Vector3(0.07, 0.36, 0.05), Vector3(0.13, 0.22, -0.17), dark],
			[Vector3(0.05, 0.22, 0.02), Vector3(0, 0.33, 0.185), Color(0.75, 0.68, 0.5)]]:  # buckle strap
		var box := BoxMesh.new()
		box.size = part[0]
		var m := MeshInstance3D.new()
		m.mesh = box
		m.position = part[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		m.material_override = mat
		add_child(m)
	var roll := CylinderMesh.new()
	roll.top_radius = 0.09
	roll.bottom_radius = 0.09
	roll.height = 0.56
	roll.radial_segments = 8
	var bedroll := MeshInstance3D.new()
	bedroll.mesh = roll
	bedroll.rotation.z = PI / 2.0
	bedroll.position = Vector3(0, 0.56, 0)
	var canvas := StandardMaterial3D.new()
	canvas.albedo_color = Color(0.36, 0.38, 0.24)
	bedroll.material_override = canvas
	add_child(bedroll)


func open_id() -> String:
	return "s_%d" % bid


func set_open(on: bool) -> void:
	Opening.set_on(self, on, type, _size)


func _process(delta: float) -> void:
	if type == "generator" and _extra().get("on", false):
		_smoke -= delta
		if _smoke <= 0.0:
			_smoke = 0.6
			Fx.puff(_world(), global_position + Vector3(-0.4, _size.y + 0.1, 0), Fx.SMOKE, 0.08, 1.2)
	if type == "crop" and _plant:
		var p := _progress()
		_plant.scale = Vector3.ONE * (0.3 + 0.7 * p)
		_plant_mat.albedo_color = Color(0.2, 0.55, 0.2).lerp(Color(0.75, 0.65, 0.2), p)


func prompt() -> String:
	var e := _extra()
	match type:
		"barrel":
			return "Collect rain water (%d ready)" % int(float(e.get("water", 0.0)))
		"campfire":
			return "Cook at the campfire"
		"crop":
			return "Harvest potatoes" if _progress() >= 1.0 else "Potatoes growing (%d%%)" % int(_progress() * 100.0)
		"generator":
			return "Generator: %s, fuel %d" % ["running" if e.get("on", false) else "off", int(float(e.get("fuel", 0.0)))]
		"workbench":
			return "Use the workbench"
		"crate":
			return "Open the crate"
		"locker":
			return "Open the locker"
		"lootbag":
			return "Open the backpack"
	return ""


func verb(player: Node) -> String:
	match type:
		"barrel":
			return "WATER"
		"campfire":
			return "COOK"
		"crop":
			return "HARVEST" if _progress() >= 1.0 else "GROWING"
		"generator":
			if player.inv.count_of("fuel_can") > 0 and float(_extra().get("fuel", 0.0)) <= 10.0:
				return "REFUEL"
			return "POWER"
		"workbench":
			return "CRAFT"
		"crate", "locker":
			return "STORE"
		"lootbag":
			return "LOOT"
	return "USE"


func interact(player: Node) -> void:
	var world := _world()
	if type in ["crate", "locker", "workbench", "campfire", "barrel", "generator"]:
		player.show_emote(Opening.motion(type))
	if type in ["workbench", "campfire"]:
		player.open_thing(open_id())
	elif type in ["barrel", "generator"]:
		player.open_thing(open_id(), 1.5)
	match type:
		"workbench":
			player.hud.show_craft()
		"crate", "locker", "lootbag":
			if type == "lootbag":
				player.show_emote("search")
			world.open_container.rpc_id(1, "s_%d" % bid, "")
		"barrel":
			world.request_barrel.rpc_id(1, bid)
		"campfire":
			player.hud.show_cook("campfire")
		"crop":
			if _progress() >= 1.0:
				player.skills.add_xp("survival", 15.0)
				world.request_harvest.rpc_id(1, bid, player.skills.lvl("survival") / 2)
			else:
				player.toast("Not ripe yet")
		"generator":
			var e := _extra()
			if player.inv.count_of("fuel_can") > 0 and float(e.get("fuel", 0.0)) <= 10.0:
				player.inv.remove("fuel_can", 1)
				player.inv.add("fuel_can_empty", 1)
				world.request_gen.rpc_id(1, bid, true)
				player.toast("Generator refueled")
			else:
				world.request_gen.rpc_id(1, bid, false)
