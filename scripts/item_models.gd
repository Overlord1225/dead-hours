extends "res://scripts/weapon_models.gd"
## Things lying on the ground that are not weapons or attachments (weapon_models.gd has those). Each is one mesh with
## vertex colours under the same grime, built once. They stand on y = 0, a little over life size so that the camera
## can tell them apart, and their paint is dulled and stained like the rest of the town.

static var _item_meshes := {}


static func build_item(id: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = item_mesh(id)
	node.material_override = material()
	return node


static func item_mesh(id: String) -> ArrayMesh:
	var key := "key" if id.begins_with("key:") else id
	if not _item_meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_item(st, key)
		_item_meshes[key] = st.commit()
	return _item_meshes[key]


## A tin, a bottle's label and so on: a short cylinder standing at `at`, its foot at at.y.
static func _can(st: SurfaceTool, r: float, high: float, at: Vector3, label: Color) -> void:
	_cy(st, r, r, high, at + Vector3(0, high * 0.5, 0), STEEL.darkened(0.15))
	_cy(st, r * 1.04, r * 1.04, high * 0.55, at + Vector3(0, high * 0.48, 0), label)


static func _bottle(st: SurfaceTool, body: Color, cap: Color) -> void:
	_cy(st, 0.075, 0.075, 0.26, Vector3(0, 0.13, 0), body)
	_cy(st, 0.075, 0.03, 0.07, Vector3(0, 0.295, 0), body.lightened(0.1))
	_cy(st, 0.03, 0.03, 0.04, Vector3(0, 0.35, 0), cap)


## A box with a darker lid and a stripe: cartons, medicine and hardware.
static func _carton(st: SurfaceTool, size: Vector3, color: Color, stripe: Color) -> void:
	_bx(st, size, Vector3(0, size.y * 0.5, 0), color)
	_bx(st, Vector3(size.x + 0.006, size.y * 0.3, size.z + 0.006), Vector3(0, size.y * 0.5, 0), stripe)


static func _sack(st: SurfaceTool, color: Color) -> void:
	_cy(st, 0.14, 0.1, 0.18, Vector3(0, 0.09, 0), color)
	_cy(st, 0.04, 0.07, 0.07, Vector3(0, 0.21, 0), color.darkened(0.2))


static func _planks(st: SurfaceTool, count: int, long: float) -> void:
	for i in count:
		_bx(st, Vector3(long, 0.035, 0.1), Vector3(0.015 * (i % 2), 0.02 + 0.037 * (i / 3), 0.11 * (i % 3 - 1)),
			WOOD.lightened(0.12 if i % 2 == 0 else 0.0), Vector3(0, 0.05 * (i % 3 - 1), 0))


static func _item(st: SurfaceTool, id: String) -> void:
	var along := Vector3(PI * 0.5, 0, 0)
	var info: Dictionary = (Engine.get_main_loop() as SceneTree).root.get_node("ItemDB").info(id)
	var tint := Color(str(info.get("color", "#8a8a8a"))).lerp(Color("#4d453a"), 0.25)  # faded and dirty
	match id:
		"canned_beans", "warm_beans":
			_can(st, 0.09, 0.17, Vector3.ZERO, tint)
		"soda":
			_can(st, 0.07, 0.24, Vector3.ZERO, tint)
		"water_bottle":
			_bottle(st, Color("#6d93a8"), Color("#3f5f8a"))
		"dirty_tap_water":  # a red cap, from a tap
			_bottle(st, Color("#8a8456"), Color("#a3472f"))
		"dirty_water":
			_bottle(st, Color("#7a6a45"), Color("#4a4438"))
		"kettle":
			_cy(st, 0.13, 0.1, 0.17, Vector3(0, 0.085, 0), tint)
			_cy(st, 0.1, 0.055, 0.04, Vector3(0, 0.19, 0), tint.lightened(0.15))
			_ball(st, 0.025, Vector3(0, 0.225, 0), BLACK)
			_rod(st, Vector3(0.1, 0.06, 0), Vector3(0.22, 0.19, 0), 0.024, tint.darkened(0.1))
			_rod(st, Vector3(-0.09, 0.17, 0), Vector3(-0.08, 0.29, 0), 0.016, BLACK)
			_rod(st, Vector3(-0.08, 0.29, 0), Vector3(0.08, 0.29, 0), 0.022, BLACK)
			_rod(st, Vector3(0.08, 0.29, 0), Vector3(0.09, 0.17, 0), 0.016, BLACK)
		"water_bottle_empty":
			_cy(st, 0.07, 0.07, 0.28, Vector3(0, 0.07, 0), Color("#a9bcc4"), along)
			_cy(st, 0.028, 0.028, 0.05, Vector3(0, 0.07, 0.165), Color("#3f5f8a"), along)
		"crackers":
			_carton(st, Vector3(0.24, 0.09, 0.15), tint, Color("#8c3f36"))
		"bread":
			for i in 3:
				_ball(st, 0.09, Vector3(-0.11 + 0.11 * i, 0.07, 0), tint.lightened(0.05 * i))
		"raw_chicken", "cooked_chicken":
			_ball(st, 0.11, Vector3(0, 0.09, 0), tint)
			for x in [-1.0, 1.0]:
				_rod(st, Vector3(0.06, 0.08, 0.05 * x), Vector3(0.18, 0.05, 0.09 * x), 0.028, tint.darkened(0.1))
				_ball(st, 0.026, Vector3(0.19, 0.05, 0.095 * x), Color("#cfc6b2"))
		"raw_potato", "baked_potato":
			_ball(st, 0.085, Vector3(0, 0.068, 0), tint)
			_ball(st, 0.06, Vector3(0.09, 0.048, 0.04), tint.darkened(0.15))
		"canned_sardines":
			_bx(st, Vector3(0.22, 0.06, 0.13), Vector3(0, 0.03, 0), STEEL.darkened(0.15))
			_bx(st, Vector3(0.17, 0.01, 0.1), Vector3(0, 0.063, 0), tint)
		"canned_meat":
			_bx(st, Vector3(0.16, 0.13, 0.12), Vector3(0, 0.065, 0), STEEL.darkened(0.15))
			_bx(st, Vector3(0.166, 0.08, 0.126), Vector3(0, 0.062, 0), tint)
		"energy_drink":
			_can(st, 0.055, 0.27, Vector3.ZERO, tint)
		"instant_noodles":
			_bx(st, Vector3(0.19, 0.06, 0.16), Vector3(0, 0.03, 0), tint)
			_bx(st, Vector3(0.1, 0.008, 0.1), Vector3(0, 0.064, 0), Color("#d9c98a"))
		"juice_box":
			_carton(st, Vector3(0.11, 0.2, 0.08), tint, Color("#d3ccbb"))
			_rod(st, Vector3(0.025, 0.2, 0), Vector3(0.055, 0.27, 0), 0.008, Color("#d3ccbb"))
		"banana":
			for z in [-0.045, 0.045]:
				_rod(st, Vector3(-0.12, 0.05, z), Vector3(0.0, 0.03, z * 1.4), 0.028, tint)
				_rod(st, Vector3(0.0, 0.03, z * 1.4), Vector3(0.12, 0.05, z), 0.026, tint.darkened(0.1))
			_ball(st, 0.02, Vector3(-0.13, 0.055, 0), Color("#4a3a22"))
		"chocolate_bar":
			_bx(st, Vector3(0.24, 0.03, 0.1), Vector3(0, 0.015, 0), tint)
			_bx(st, Vector3(0.1, 0.034, 0.104), Vector3(-0.04, 0.017, 0), Color("#8c3f36"))
		"raw_fish", "cooked_fish":
			_ball(st, 0.075, Vector3(-0.04, 0.058, 0), tint)
			_ball(st, 0.062, Vector3(0.04, 0.05, 0), tint.darkened(0.08))
			_rod(st, Vector3(0.08, 0.045, 0), Vector3(0.15, 0.04, 0), 0.018, tint.darkened(0.15))
			_bx(st, Vector3(0.05, 0.012, 0.11), Vector3(0.17, 0.04, 0), tint.darkened(0.25))
			_ball(st, 0.014, Vector3(-0.085, 0.09, 0.04), BLACK)
		"penicillin":
			_cy(st, 0.045, 0.045, 0.14, Vector3(0, 0.07, 0), Color("#a9bcc4"))
			_cy(st, 0.048, 0.048, 0.05, Vector3(0, 0.065, 0), tint)
			_cy(st, 0.035, 0.035, 0.03, Vector3(0, 0.155, 0), IRON)
		"stomach_pills":
			_carton(st, Vector3(0.18, 0.05, 0.12), Color("#d3ccbb"), tint)
		"trauma_kit":
			_carton(st, Vector3(0.36, 0.18, 0.24), tint, Color("#3a3f38"))
			_rod(st, Vector3(-0.08, 0.21, 0), Vector3(0.08, 0.21, 0), 0.015, BLACK)
			_bx(st, Vector3(0.09, 0.008, 0.09), Vector3(0, 0.184, 0), Color("#d3ccbb"))
		"duct_tape":
			_coil(st, 0.085, 0.028, 1, tint)
		"rope":
			_coil(st, 0.15, 0.022, 3, tint)
		"wire":
			_coil(st, 0.11, 0.007, 3, tint)
		"scrap_metal":
			_bx(st, Vector3(0.28, 0.012, 0.18), Vector3(0, 0.01, 0), tint, Vector3(0, 0.3, 0))
			_bx(st, Vector3(0.2, 0.012, 0.12), Vector3(0.04, 0.035, 0.02), RUST, Vector3(0.1, -0.5, 0.15))
			_rod(st, Vector3(-0.16, 0.06, -0.06), Vector3(0.12, 0.04, 0.09), 0.014, IRON)
		"saw":
			_bx(st, Vector3(0.42, 0.008, 0.11), Vector3(0.04, 0.012, 0), STEEL)
			_bx(st, Vector3(0.12, 0.03, 0.15), Vector3(-0.22, 0.018, 0), WOOD)
			for i in 10:
				_point(st, 0.035, 0.018, 0.008, Vector3(-0.13 + 0.038 * i, 0.012, -0.062), IRON)
		"screwdriver":
			_rod(st, Vector3(-0.14, 0.025, 0), Vector3(-0.02, 0.025, 0), 0.025, tint)
			_rod(st, Vector3(-0.02, 0.025, 0), Vector3(0.15, 0.025, 0), 0.008, STEEL)
		"bandage":
			_cy(st, 0.07, 0.07, 0.1, Vector3(0, 0.07, 0), Color("#c9c3b2"), along)
			_cy(st, 0.025, 0.025, 0.104, Vector3(0, 0.07, 0), Color("#8f897c"), along)
			_bx(st, Vector3(0.14, 0.008, 0.095), Vector3(0.08, 0.006, 0), Color("#b9b3a2"))
		"splint":
			for z in [-0.05, 0.05]:
				_bx(st, Vector3(0.4, 0.025, 0.045), Vector3(0, 0.025, z), WOOD.lightened(0.25))
			for x in [-0.12, 0.12]:
				_bx(st, Vector3(0.04, 0.04, 0.16), Vector3(x, 0.026, 0), Color("#c9c3b2"))
		"antibiotics":
			_cy(st, 0.055, 0.055, 0.13, Vector3(0, 0.065, 0), Color("#8a5a2e"))
			_cy(st, 0.058, 0.058, 0.045, Vector3(0, 0.06, 0), Color("#d3ccbb"))
			_cy(st, 0.045, 0.045, 0.03, Vector3(0, 0.145, 0), Color("#d3ccbb"))
		"rehydration_salts":
			for i in 3:
				_bx(st, Vector3(0.12, 0.015, 0.16), Vector3(0.03 * i - 0.03, 0.01 + 0.015 * i, 0.02 * i), tint.lightened(0.08 * i),
					Vector3(0, 0.25 * i, 0))
		"first_aid_kit":
			_carton(st, Vector3(0.32, 0.14, 0.22), Color("#8f3b35"), Color("#6f2c28"))
			_bx(st, Vector3(0.11, 0.008, 0.035), Vector3(0, 0.144, 0), Color("#d3ccbb"))
			_bx(st, Vector3(0.035, 0.008, 0.11), Vector3(0, 0.145, 0), Color("#d3ccbb"))
		"cloth":
			_bx(st, Vector3(0.26, 0.04, 0.2), Vector3(0, 0.02, 0), tint)
			_bx(st, Vector3(0.2, 0.035, 0.17), Vector3(0.02, 0.056, 0.01), tint.darkened(0.18), Vector3(0, 0.3, 0))
		"plank":
			_planks(st, 2, 0.75)
		"nails":  # loose ones, heads and points to be seen
			for i in 5:
				var z := -0.075 + 0.037 * i
				var lean := 0.014 * (i % 3 - 1)
				var head := -0.1 if i % 2 == 0 else 0.1
				var tip := Vector3(-head, 0.01, z + lean)
				_rod(st, Vector3(head, 0.01, z - lean), tip, 0.007, STEEL)
				_rod(st, Vector3(head, 0.01, z - lean), Vector3(head * 1.1, 0.01, z - lean * 1.2), 0.018, IRON)
		"lockpick":  # a hooked pick, a raked one and the bent tension wrench
			var steel := IRON.lightened(0.35)
			for z in [-0.06, 0.005]:
				_bx(st, Vector3(0.09, 0.014, 0.022), Vector3(-0.08, 0.01, z), Color("#4a3f30"))
				_rod(st, Vector3(-0.035, 0.01, z), Vector3(0.1, 0.01, z), 0.006, steel)
			_rod(st, Vector3(0.1, 0.01, -0.06), Vector3(0.12, 0.01, -0.09), 0.006, steel)
			for i in 3:
				_rod(st, Vector3(0.1 + 0.016 * i, 0.01, 0.005), Vector3(0.108 + 0.016 * i, 0.01, -0.018), 0.005, steel)
				_rod(st, Vector3(0.108 + 0.016 * i, 0.01, -0.018), Vector3(0.116 + 0.016 * i, 0.01, 0.005), 0.005, steel)
			_rod(st, Vector3(-0.11, 0.01, 0.07), Vector3(0.09, 0.01, 0.07), 0.008, IRON)
			_rod(st, Vector3(0.09, 0.01, 0.07), Vector3(0.09, 0.01, 0.03), 0.008, IRON)
		"hammer":
			_rod(st, Vector3(-0.18, 0.025, 0), Vector3(0.14, 0.025, 0), 0.022, WOOD)
			_bx(st, Vector3(0.055, 0.055, 0.17), Vector3(0.16, 0.03, 0), IRON)
		"matches":
			_carton(st, Vector3(0.14, 0.05, 0.09), Color("#a35a2a"), Color("#46352a"))
			_rod(st, Vector3(0.09, 0.008, -0.05), Vector3(0.14, 0.008, 0.06), 0.006, WOOD.lightened(0.3))
		"fuel_can", "fuel_can_empty":
			var red := Color("#93362c") if id == "fuel_can" else Color("#6d4a43")
			_bx(st, Vector3(0.28, 0.3, 0.16), Vector3(0, 0.15, 0), red)
			_bx(st, Vector3(0.14, 0.035, 0.05), Vector3(-0.03, 0.335, 0), red.darkened(0.25))
			_rod(st, Vector3(0.08, 0.3, 0), Vector3(0.17, 0.4, 0), 0.025, BLACK)
			_bx(st, Vector3(0.2, 0.012, 0.17), Vector3(0, 0.15, 0), red.darkened(0.3), Vector3(0, 0, 0.75))
		"seed_potato":
			_sack(st, Color("#8c7a55"))
			_ball(st, 0.035, Vector3(0.15, 0.028, 0.05), Color("#9a7a48"))
		"repair_kit":
			_carton(st, Vector3(0.3, 0.12, 0.16), Color("#4a6270"), Color("#35464f"))
			_rod(st, Vector3(-0.08, 0.15, 0), Vector3(0.08, 0.15, 0), 0.012, BLACK)
		"ammo_9mm", "ammo_rifle", "ammo_shell":
			var brass := BRASS if id != "ammo_shell" else Color("#8f342b")
			_carton(st, Vector3(0.17, 0.08, 0.11), Color("#5a5340"), brass)
			for i in 3:
				if id == "ammo_rifle":  # long and pointed, stood up beside the box
					var at := Vector3(0.12, 0.0, -0.04 + 0.04 * i)
					_cy(st, 0.016, 0.016, 0.09, at + Vector3(0, 0.045, 0), brass)
					_cy(st, 0.012, 0.0, 0.045, at + Vector3(0, 0.112, 0), Color("#a8622e"))
				else:
					_cy(st, 0.013, 0.013, 0.045, Vector3(0.12, 0.014, -0.04 + 0.04 * i), brass, Vector3(0, 0, PI * 0.5))
		"bolt":  # three bolts lying side by side
			for x in [-0.03, 0.0, 0.03]:
				_rod(st, Vector3(-0.13, 0.008, x), Vector3(0.11, 0.008, x), 0.006, WOOD)
				_bx(st, Vector3(0.035, 0.008, 0.016), Vector3(0.125, 0.008, x), Color("#949b9e"))
				_bx(st, Vector3(0.04, 0.018, 0.004), Vector3(-0.11, 0.012, x), RAG)
		"flare":  # two road flares: long red sticks with a black cap and a white tip
			for x in [-0.028, 0.028]:
				_cy(st, 0.018, 0.018, 0.24, Vector3(0, 0.02, x), Color("#a8382c"), Vector3(0, 0, PI * 0.5))
				_cy(st, 0.022, 0.022, 0.05, Vector3(0.14, 0.02, x), BLACK, Vector3(0, 0, PI * 0.5))
				_cy(st, 0.012, 0.012, 0.025, Vector3(-0.132, 0.02, x), Color("#d3ccbb"), Vector3(0, 0, PI * 0.5))
		"barricade_kit", "wall_kit":
			_planks(st, 6 if id == "wall_kit" else 3, 0.55)
			for x in [-0.18, 0.18]:
				_bx(st, Vector3(0.04, 0.09, 0.36), Vector3(x, 0.05, 0), DARK)
		"campfire_kit":
			for i in 4:
				var v := Vector2.from_angle(PI * i / 4.0) * 0.16
				_rod(st, Vector3(-v.x, 0.03 + 0.018 * i, -v.y), Vector3(v.x, 0.03 + 0.018 * i, v.y), 0.028, WOOD.darkened(0.1 * i))
			_cy(st, 0.07, 0.04, 0.06, Vector3(0, 0.11, 0), RAG.lightened(0.15))
		"rain_barrel_kit":
			_cy(st, 0.18, 0.18, 0.34, Vector3(0, 0.17, 0), Color("#3f5f7a"))
			for y in [0.06, 0.28]:
				_cy(st, 0.188, 0.188, 0.025, Vector3(0, y, 0), RUST)
		"workbench_kit":
			_bx(st, Vector3(0.55, 0.05, 0.3), Vector3(0, 0.22, 0), WOOD)
			for x in [-0.23, 0.23]:
				_bx(st, Vector3(0.05, 0.2, 0.26), Vector3(x, 0.1, 0), DARK)
			_bx(st, Vector3(0.09, 0.06, 0.07), Vector3(0.17, 0.275, 0.06), IRON)
		"crate_kit":
			_bx(st, Vector3(0.4, 0.3, 0.32), Vector3(0, 0.15, 0), WOOD)
			for y in [0.04, 0.26]:
				_bx(st, Vector3(0.42, 0.045, 0.34), Vector3(0, y, 0), DARK)
		"locker_kit":
			_bx(st, Vector3(0.6, 0.16, 0.3), Vector3(0, 0.08, 0), Color("#58646f"))
			for x in [-0.2, -0.14, -0.08]:
				_bx(st, Vector3(0.025, 0.008, 0.16), Vector3(x, 0.164, 0), BLACK)
			_bx(st, Vector3(0.03, 0.03, 0.08), Vector3(0.18, 0.17, 0), STEEL)
		"generator":
			_bx(st, Vector3(0.4, 0.2, 0.28), Vector3(0, 0.15, 0), Color("#a8601f"))
			_cy(st, 0.08, 0.08, 0.3, Vector3(0, 0.29, 0), BLACK, Vector3(0, 0, PI * 0.5))
			for x in [-0.23, 0.23]:
				for z in [-0.15, 0.15]:
					_rod(st, Vector3(x, 0, z), Vector3(x, 0.34, z), 0.018, IRON)
		"stone":  # a little heap, paler than the road so that it is seen on it, with a dark one or two
			var heap := [[0.0, 0.0, 0.085, 0], [0.15, 0.03, 0.065, 1], [-0.12, 0.09, 0.06, 2], [0.04, -0.13, 0.055, 2], [0.02, 0.13, 0.05, 0],
				[-0.14, -0.06, 0.045, 1]]
			for h: Array in heap:
				_ball(st, h[2], Vector3(h[0], h[2] * 0.8, h[1]), [Color("#b7ae9a"), Color("#6a645a"), Color("#d0c8b4")][h[3]])
			_ball(st, 0.05, Vector3(0.01, 0.15, 0.01), Color("#a89f8c"))
		"dart":
			_shape(st, id)
		"key":
			_cy(st, 0.07, 0.07, 0.018, Vector3(-0.07, 0.012, 0), BRASS)
			_cy(st, 0.028, 0.028, 0.022, Vector3(-0.07, 0.012, 0), DARK)
			_bx(st, Vector3(0.16, 0.018, 0.028), Vector3(0.06, 0.012, 0), BRASS)
			for x in [0.09, 0.125]:
				_bx(st, Vector3(0.022, 0.018, 0.035), Vector3(x, 0.012, 0.028), BRASS)
		_:
			if info.get("type", "") == "clothing":
				_clothing(st, id, info, tint)
			else:
				_carton(st, Vector3(0.22, 0.14, 0.18), tint, tint.darkened(0.3))


## What tells one top from another, on the folded cloth.
static func _top_details(st: SurfaceTool, id: String, style: String, tint: Color) -> void:
	var dark := tint.darkened(0.4)
	var pale := Color("#d3ccbb")
	match id:
		"tshirt":  # a faded print
			_bx(st, Vector3(0.12, 0.008, 0.09), Vector3(0, 0.043, -0.01), Color("#7a4a42"))
		"sando":  # two thin straps
			for x in [-0.08, 0.08]:
				_bx(st, Vector3(0.045, 0.035, 0.09), Vector3(x, 0.02, -0.21), tint)
		"basketball_jersey":  # the number and the trim
			_bx(st, Vector3(0.03, 0.008, 0.12), Vector3(-0.045, 0.043, 0.01), dark)
			_bx(st, Vector3(0.07, 0.008, 0.12), Vector3(0.035, 0.043, 0.01), dark)
			_bx(st, Vector3(0.282, 0.042, 0.035), Vector3(0, 0.021, 0.13), Color("#3f5a8a"))
		"jacket":  # a zip and two pockets
			_bx(st, Vector3(0.016, 0.01, 0.3), Vector3(0, 0.043, 0.01), pale)
			for x in [-0.08, 0.08]:
				_bx(st, Vector3(0.07, 0.01, 0.02), Vector3(x, 0.043, 0.08), dark)
		"leather_jacket":  # wide lapels, a zip off the middle and a belted hem
			for x in [-1.0, 1.0]:
				_bx(st, Vector3(0.055, 0.012, 0.14), Vector3(0.05 * x, 0.044, -0.09), tint.lightened(0.25), Vector3(0, 0.45 * x, 0))
			_bx(st, Vector3(0.012, 0.01, 0.17), Vector3(0.03, 0.043, 0.06), Color("#949b9e"), Vector3(0, 0.35, 0))
			_bx(st, Vector3(0.285, 0.044, 0.03), Vector3(0, 0.022, 0.155), Color("#1e1a17"))
		"raincoat":  # a hood and press studs
			_ball(st, 0.08, Vector3(0, 0.052, -0.22), tint.darkened(0.1))
			for i in 4:
				_ball(st, 0.014, Vector3(0, 0.045, -0.08 + 0.07 * i), dark)
		"hoodie":  # the hood, its cords and the pouch pocket
			_ball(st, 0.085, Vector3(0, 0.056, -0.21), tint.darkened(0.15))
			for x in [-0.025, 0.025]:
				_bx(st, Vector3(0.008, 0.008, 0.08), Vector3(x, 0.044, -0.08), pale)
			_bx(st, Vector3(0.17, 0.01, 0.08), Vector3(0, 0.043, 0.09), dark)
		"long_sleeve":  # a button band
			for i in 5:
				_ball(st, 0.01, Vector3(0, 0.042, -0.09 + 0.055 * i), pale)
			for x in [-0.045, 0.045]:
				_bx(st, Vector3(0.07, 0.012, 0.03), Vector3(x, 0.044, -0.13), tint.lightened(0.25), Vector3(0, x * -8.0, 0))
		"barong":  # the embroidery down the front
			for x in [-0.035, 0.035]:
				for i in 7:
					_ball(st, 0.011, Vector3(x, 0.042, -0.1 + 0.035 * i), Color("#8a7a55"))
		"duster":  # a wide skirt and flowers
			_bx(st, Vector3(0.36, 0.035, 0.14), Vector3(0, 0.018, 0.22), tint)
			for at: Vector2 in [Vector2(-0.08, -0.02), Vector2(0.06, 0.05), Vector2(-0.04, 0.13), Vector2(0.1, 0.22), Vector2(-0.12, 0.23)]:
				_ball(st, 0.018, Vector3(at.x, 0.04, at.y), Color("#d9c98a"))
		"work_vest":  # reflective bands and an open front
			_bx(st, Vector3(0.05, 0.012, 0.34), Vector3(0, 0.043, 0), Color("#3a342c"))
			for z in [0.04, 0.11]:
				_bx(st, Vector3(0.284, 0.044, 0.03), Vector3(0, 0.022, z), Color("#d9d6c8"))


## Rings of `r` lying on one another: tape, rope and wire.
static func _coil(st: SurfaceTool, r: float, thick: float, turns: int, color: Color) -> void:
	for t in turns:
		var y := thick * (1.0 + 1.6 * t)
		var in_by := r - 0.012 * t
		for i in 10:
			var a := TAU * i / 10.0
			var b := TAU * (i + 1) / 10.0
			_rod(st, Vector3(cos(a) * in_by, y, sin(a) * in_by), Vector3(cos(b) * in_by, y, sin(b) * in_by), thick, color.darkened(0.08 * t))


## Clothes lie as they fell: flat and folded, shoes in pairs, belts coiled, bags slumped.
static func _clothing(st: SurfaceTool, id: String, info: Dictionary, tint: Color) -> void:
	var style := str(info.get("style", ""))
	match str(info.get("slot", "")):
		"torso":
			_bx(st, Vector3(0.28, 0.04, 0.34), Vector3(0, 0.02, 0), tint)
			var long: float = 0.22 if style in ["jacket", "hoodie", "barong", "long_sleeve"] else 0.09
			for x in [-1.0, 1.0]:
				if style not in ["sando", "jersey"]:
					_bx(st, Vector3(0.09, 0.035, long), Vector3(0.17 * x, 0.019, -0.12 + long * 0.5), tint.darkened(0.15),
						Vector3(0, -0.4 * x, 0))
			_bx(st, Vector3(0.1, 0.008, 0.06), Vector3(0, 0.043, -0.15), tint.darkened(0.4))  # the neck
			_top_details(st, id, style, tint)
		"legs":
			var long := 0.2 if style in ["jersey_shorts", "school_skirt", "shorts"] else 0.44
			_bx(st, Vector3(0.24, 0.045, 0.09), Vector3(0, 0.023, -long * 0.5), tint.darkened(0.2))
			if style == "school_skirt":
				_cy(st, 0.17, 0.12, 0.04, Vector3(0, 0.02, 0.01), tint)
			else:
				for x in [-0.063, 0.063]:
					_bx(st, Vector3(0.1, 0.035, long), Vector3(x * (1.0 + long), 0.018, 0.02), tint, Vector3(0, x * 1.2, 0))
					var leg: float = x * (1.0 + long)
					match style:
						"cargo":  # a pocket on each thigh
							_bx(st, Vector3(0.07, 0.02, 0.09), Vector3(leg * 1.5, 0.042, 0.0), tint.darkened(0.25))
						"work":  # knee patches
							_bx(st, Vector3(0.105, 0.012, 0.08), Vector3(leg * 1.2, 0.04, 0.05), Color("#2c2b2a"))
						"jeans":  # turned-up cuffs
							_bx(st, Vector3(0.11, 0.012, 0.045), Vector3(leg * 1.7, 0.04, 0.02 + long * 0.45), tint.lightened(0.35))
						"school_trousers":  # a sharp crease
							_bx(st, Vector3(0.012, 0.008, long * 0.9), Vector3(leg * 1.15, 0.038, 0.02), tint.lightened(0.3), Vector3(0, x * 1.2, 0))
						"jersey_shorts":  # a side stripe
							_bx(st, Vector3(0.022, 0.012, long), Vector3(leg * 1.7, 0.039, 0.02), Color("#d3ccbb"), Vector3(0, x * 1.2, 0))
		"feet":
			for x in [-0.08, 0.08]:
				if style == "slippers":  # a flat sole and a strap over it
					_bx(st, Vector3(0.11, 0.03, 0.26), Vector3(x, 0.015, x * 0.4), tint)
					for side in [-1.0, 1.0]:
						_rod(st, Vector3(x + 0.05 * side, 0.032, x * 0.4), Vector3(x, 0.05, x * 0.4 + 0.07), 0.01, DARK)
					continue
				var high := 0.17 if style == "boots" else (0.22 if style == "rubber_boots" else 0.08)
				_bx(st, Vector3(0.11, 0.03, 0.26), Vector3(x, 0.015, x * 0.4), DARK)
				_bx(st, Vector3(0.105, 0.06, 0.25), Vector3(x, 0.06, x * 0.4), tint)
				_bx(st, Vector3(0.1, high, 0.11), Vector3(x, 0.03 + high * 0.5, x * 0.4 - 0.06), tint.darkened(0.15))
		"head":
			if style == "salakot":
				_cy(st, 0.24, 0.02, 0.13, Vector3(0, 0.065, 0), tint)
			else:
				_ball(st, 0.11, Vector3(0, 0.088, 0), tint)
				if style == "cap":
					_bx(st, Vector3(0.13, 0.015, 0.12), Vector3(0, 0.04, 0.13), tint.darkened(0.25))
		"belt":
			for i in 12:
				var a := TAU * i / 12.0
				var b := TAU * (i + 1) / 12.0
				_rod(st, Vector3(cos(a) * 0.14, 0.022, sin(a) * 0.11), Vector3(cos(b) * 0.14, 0.022, sin(b) * 0.11), 0.018, tint)
			_bx(st, Vector3(0.06, 0.04, 0.05), Vector3(0.14, 0.022, 0), BRASS)
			if style != "belt":
				_bx(st, Vector3(0.17, 0.08, 0.09), Vector3(0, 0.045, 0.12), tint.darkened(0.15))
		_:  # bags on the back
			var big: float = clampf(float(info.get("carry", 8.0)) / 14.0, 0.6, 1.3)
			if id == "duffel_bag":  # a long roll with two handles
				_cy(st, 0.11, 0.11, 0.44, Vector3(0, 0.11, 0), tint, Vector3(0, 0, PI * 0.5))
				for x in [-0.23, 0.23]:
					_cy(st, 0.112, 0.112, 0.02, Vector3(x, 0.11, 0), tint.darkened(0.3), Vector3(0, 0, PI * 0.5))
				for x in [-0.08, 0.08]:
					_rod(st, Vector3(x, 0.21, -0.05), Vector3(x * 0.5, 0.27, 0), 0.014, DARK)
					_rod(st, Vector3(x * 0.5, 0.27, 0), Vector3(x, 0.21, 0.05), 0.014, DARK)
				return
			if id == "hiking_pack":  # a bedroll strapped on the end
				_cy(st, 0.07, 0.07, 0.36, Vector3(0, 0.09, 0.27), Color("#6a6a4a"), Vector3(0, 0, PI * 0.5))
			elif id == "sling_bag":  # one strap from corner to corner
				_rod(st, Vector3(-0.1, 0.11, -0.1), Vector3(0.26, 0.015, 0.2), 0.02, DARK)
			_bx(st, Vector3(0.28, 0.16, 0.34) * big, Vector3(0, 0.08 * big, 0), tint)
			_bx(st, Vector3(0.2, 0.06, 0.18) * big, Vector3(0, 0.17 * big, 0.04 * big), tint.darkened(0.2))
			for x in [-0.09, 0.09]:
				_rod(st, Vector3(x, 0.03, -0.17) * big, Vector3(x * 1.8, 0.01, -0.3) * big, 0.018, DARK)
