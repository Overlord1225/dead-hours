extends StaticBody3D
## Player-built object: wall, barrel (rain collector), campfire, crop, generator, crate, locker, workbench (a crafting station). Also the loot bag a dead player leaves.
## State lives in world.gd's `built` dictionary (bid -> {type, pos, rot, hp, extra}); this node is the
## visual and the interaction. Zombies bash walls, barrels and generators via the "bash_id" meta.

const GROW_HOURS := 48.0

var bid := 0
var type := "wall"
var rot := 0.0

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

	if type != "crop":
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position.y = size.y * 0.5
		add_child(col)
	if type == "wall":
		add_to_group("barriers")
	if type == "wall" or type == "barrel" or type == "generator":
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


func _process(_delta: float) -> void:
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
			return "Open the loot bag"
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
	match type:
		"workbench":
			player.hud.show_craft()
		"crate", "locker", "lootbag":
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
