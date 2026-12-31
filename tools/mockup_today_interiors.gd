extends "res://tools/mockup_today.gd"
## Mock-up sheet 4: Filipino props, three arrangements of a room, a bahay kubo and an ancestral house.
## Usage: godot --path . --script res://tools/mockup_today_interiors.gd    (needs a window)

const BAMBOO := Color("#a8884e")
const NARRA := Color("#5e3a22")
const CAPIZ := Color("#cfd2c4")
const STONE := Color("#9a917f")


func build() -> void:
	begin("4. HOUSE INTERIORS", "Yellow names are new, green names are in the game today.")
	var vp := stage(Vector2i(2360, 420), 2.3, Vector3(0, 0.75, 0))
	var props := ["altar", "sack", "drum", "fan", "photos", "monobloc", "jalousie", "meal"]
	for i in 8:
		prop(spot(vp, i, 8, 0.0 if i in [0, 4, 6] else 0.3), props[i])
	strip(vp, [["Santo altar", "today a small shelf; new: flowers, candles", "new"], ["Rice sack", "holds rice", "new"], ["Water drum", "drum is in, dipper is new", "new"],
		["Electric fan", "already in", "have"], ["Family photos", "", "new"], ["Plastic chairs", "", "new"], ["Jalousie window", "", "new"], ["Left mid-meal", "note and blood", "new"]])
	heading("ONE SALA, THREE ARRANGEMENTS AND COLOURS. EVERY WALKWAY 1.1 M OR WIDER")
	var row: HBoxContainer = UI.hbox(20)
	page.add_child(row)
	for k in 3:
		vp = stage(Vector2i(773, 480), 5.6, Vector3(0, 0.6, 0), false, false)
		_sala(vp, k)
		strip(vp, [[["Lived in", "Looted", "Barricaded"][k], "", "new"]], row)
	heading("NEW HOUSE TYPES")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 20)
	page.add_child(grid)
	vp = stage(Vector2i(1170, 720), 11.5, Vector3(0, 2.4, 0))
	_kubo_out(vp)
	strip(vp, [["Bahay kubo, outside", "On stilts over an open silong", "new"]], grid)
	vp = stage(Vector2i(1170, 720), 7.6, Vector3(0, 0.5, 0), false, false)
	_kubo_in(vp)
	strip(vp, [["Bahay kubo, inside", "One room and a kitchen corner", "new"]], grid)
	vp = stage(Vector2i(1170, 720), 14.5, Vector3(0, 3.3, 0))
	_old_out(vp)
	strip(vp, [["Ancestral house, outside", "Stone below, wood and capiz windows above", "new"]], grid)
	vp = stage(Vector2i(1170, 720), 9.6, Vector3(0, 0.5, 0), false, false)
	_old_in(vp)
	strip(vp, [["Ancestral house, upper floor", "Sala, dining and one bedroom", "new"]], grid)
	await finish("4_interiors.png")


func prop(p: Node3D, id: String) -> void:
	match id:
		"altar":
			bx(p, Vector3(1.0, 1.9, 0.08), Vector3(0, 0.95, -0.35), Color("#b9ad95"))
			bx(p, Vector3(0.8, 0.05, 0.25), Vector3(0, 0.95, -0.2), NARRA)
			bx(p, Vector3(0.5, 0.55, 0.05), Vector3(0, 1.28, -0.29), Color("#7c2424"))
			cy(p, 0.09, 0.04, 0.3, Vector3(0, 1.13, -0.18), Color("#e6e3da"))
			ball(p, Vector3(0.045, 0.055, 0.045), Vector3(0, 1.32, -0.18), Color("#c9a27a"))
			cy(p, 0.06, 0.06, 0.012, Vector3(0, 1.38, -0.2), Color("#c9a227"), Vector3(PI * 0.5, 0, 0))
			for x in [-0.28, 0.28]:
				cy(p, 0.035, 0.035, 0.12, Vector3(x, 1.04, -0.18), Color("#a3332a"))
				ball(p, Vector3(0.015, 0.03, 0.015), Vector3(x, 1.13, -0.18), Color("#ffd873"))
				for k in 5:
					ball(p, Vector3.ONE * 0.03, Vector3(x * 0.6 + sin(k * 1.3) * 0.045, 1.06 + cos(k * 1.3) * 0.045, -0.13), Color("#efe8d2") if k % 2 == 0 else Color("#d9b23c"))
		"sack":
			for s in [[-0.2, 0.0, 0.0], [0.28, 0.1, 0.25]]:
				ball(p, Vector3(0.27, 0.36, 0.21), Vector3(s[0], 0.33, s[1]), Color("#cfc6ae"))
				cy(p, 0.07, 0.13, 0.1, Vector3(s[0], 0.72, s[1]), Color("#bdb396"))
				words(p, "BIGAS", Vector3(s[0], 0.36, s[1] + 0.225), 0.13, Color("#2e6f40"))
		"drum":
			piece(p, "drum", Vector3.ZERO)
			bx(p, Vector3(0.42, 0.01, 0.42), Vector3(0, 0.905, 0), Color("#6fb6d6"))
			dipper(p, Vector3(0.08, 0.96, 0.05))
		"fan":
			piece(p, "fan", Vector3.ZERO)
		"photos":
			bx(p, Vector3(1.1, 1.9, 0.08), Vector3(0, 0.95, -0.3), Color("#9db0a8"))
			photos(p, Vector3(0, 1.35, -0.25))
		"monobloc":
			monobloc(p, Vector3(-0.3, 0, 0), Color("#e8ebec"))
			monobloc(p, Vector3(0.32, 0, 0.1), Color("#3f7fbf"), -0.4)
		"jalousie":
			bx(p, Vector3(1.1, 1.9, 0.08), Vector3(0, 0.95, -0.3), Color("#c2a88a"))
			jalousie(p, Vector3(0, 1.2, -0.25), 0.8, 0.9)
		"meal":
			piece(p, "table", Vector3.ZERO).scale = Vector3(0.75, 1, 1)
			meal(p, Vector3(0, 0.765, 0))
			ball(p, Vector3(0.4, 0.004, 0.25), Vector3(0.35, 0.004, 0.65), Color("#4a0d0b"))


func dipper(p: Node3D, at: Vector3) -> void:
	cy(p, 0.065, 0.075, 0.09, at, Color("#c0392b"))
	bx(p, Vector3(0.16, 0.02, 0.03), at + Vector3(0.14, 0.035, 0), Color("#c0392b"))


func photos(p: Node3D, at: Vector3) -> void:
	for f in [[0.0, 0.12, 0.34, 0.26], [-0.3, 0.02, 0.18, 0.24], [0.3, 0.06, 0.2, 0.2], [0.05, -0.2, 0.24, 0.18]]:
		bx(p, Vector3(f[2], f[3], 0.03), at + Vector3(f[0], f[1], 0), Color("#b8902f"))
		bx(p, Vector3(f[2] - 0.05, f[3] - 0.05, 0.034), at + Vector3(f[0], f[1], 0), Color("#d8d2c2"))
		for k in 3 if f[2] > 0.3 else 1:
			var x: float = f[0] + (k - 1) * 0.08 if f[2] > 0.3 else f[0]
			ball(p, Vector3(0.022, 0.026, 0.006), at + Vector3(x, f[1] + 0.03, 0.018), Color("#a06b43"))
			ball(p, Vector3(0.035, 0.04, 0.005), at + Vector3(x, f[1] - 0.04, 0.018), [Color("#a83232"), Color("#2f4a7a"), Color("#2e6f40")][k])


func monobloc(p: Node3D, at: Vector3, color: Color, turn := 0.0) -> void:
	var c := Node3D.new()
	p.add_child(c)
	c.position = at
	c.rotation.y = turn
	bx(c, Vector3(0.44, 0.035, 0.42), Vector3(0, 0.42, 0), color)
	for x in [-0.19, 0.19]:
		for z in [-0.18, 0.18]:
			bx(c, Vector3(0.045, 0.42, 0.045), Vector3(x * 1.05, 0.21, z * 1.08), color.darkened(0.1))
		bx(c, Vector3(0.05, 0.03, 0.4), Vector3(x * 1.15, 0.63, 0.0), color)
		bx(c, Vector3(0.04, 0.2, 0.04), Vector3(x * 1.15, 0.53, 0.17), color)
	for k in 5:
		bx(c, Vector3(0.05, 0.42, 0.025), Vector3(-0.17 + k * 0.085, 0.64, -0.22), color)
	bx(c, Vector3(0.46, 0.06, 0.03), Vector3(0, 0.86, -0.225), color)


func jalousie(p: Node3D, at: Vector3, w: float, h: float, yaw := 0.0) -> void:
	var j := Node3D.new()
	p.add_child(j)
	j.position = at
	j.rotation.y = yaw
	bx(j, Vector3(w + 0.1, h + 0.1, 0.04), Vector3.ZERO, Color("#6b4a30"))
	bx(j, Vector3(w, h, 0.045), Vector3.ZERO, Color("#1d2a30"))
	var n := int(h / 0.11)
	for k in n:
		bx(j, Vector3(w, 0.1, 0.012), Vector3(0, -h * 0.5 + (k + 0.5) * h / n, 0.04), Color("#a9c6cc"), Vector3(-0.6, 0, 0))


func meal(p: Node3D, at: Vector3) -> void:
	for x in [-0.3, 0.25]:
		cy(p, 0.11, 0.13, 0.02, at + Vector3(x, 0.01, 0.1), Color("#e6e3da"))
		ball(p, Vector3(0.06, 0.03, 0.06), at + Vector3(x, 0.03, 0.1), Color("#efe9da"))
	cy(p, 0.12, 0.13, 0.11, at + Vector3(0, 0.055, -0.15), Color("#8d9498"))
	cy(p, 0.035, 0.035, 0.1, at + Vector3(0.42, 0.05, -0.1), Color("#9fc3d6"))
	bx(p, Vector3(0.14, 0.004, 0.18), at + Vector3(0.03, 0.004, 0.2), Color("#f2efe6"), Vector3(0, 0.3, 0))
	for k in 4:
		bx(p, Vector3(0.09, 0.005, 0.008), at + Vector3(0.03, 0.006, 0.15 + k * 0.03), Color("#333333"), Vector3(0, 0.3, 0))


## A room of w by d metres with its north and west walls whole and the others cut down, as the game shows it.
func room(vp: Node, w: float, d: float, wall: Color, tiles: Color, step: float, planks := false) -> void:
	bx(vp, Vector3(w + 0.4, 0.1, d + 0.4), Vector3(0, -0.06, 0), wall.darkened(0.4))
	for i in int(ceil(w / step)):
		for j in (1 if planks else int(ceil(d / step))):
			var size := Vector3(step - 0.015, 0.02, d if planks else step - 0.015)
			bx(vp, size, Vector3(-w * 0.5 + (i + 0.5) * step, 0, 0.0 if planks else -d * 0.5 + (j + 0.5) * step),
				tiles if (i + j) % 2 == 0 else tiles.darkened(0.12))
	bx(vp, Vector3(w + 0.3, 2.4, 0.15), Vector3(0, 1.2, -d * 0.5 - 0.075), wall)
	bx(vp, Vector3(0.15, 2.4, d + 0.15), Vector3(-w * 0.5 - 0.075, 1.2, 0), wall.darkened(0.08))
	bx(vp, Vector3(w + 0.3, 0.45, 0.15), Vector3(0, 0.22, d * 0.5 + 0.075), wall.darkened(0.15))
	bx(vp, Vector3(0.15, 0.45, d + 0.15), Vector3(w * 0.5 + 0.075, 0.22, 0), wall.darkened(0.15))


func _sala(vp: Node, k: int) -> void:
	var p := Node3D.new()
	vp.add_child(p)
	room(p, 5.0, 4.4, [Color("#c9b98f"), Color("#9dbab4"), Color("#c99c86")][k], [Color("#a8503c"), Color("#c9c2ae"), Color("#7a5a3a")][k], [0.5, 0.6, 0.3][k], k == 2)
	match k:
		0:
			piece(p, "sofa", Vector3(-0.9, 0.02, -1.75), 0.0, 1)
			piece(p, "house_altar", Vector3(-0.9, 0, -1.78))
			piece(p, "tv", Vector3(-2.25, 0.02, 0.9), PI * 0.5)
			piece(p, "fan", Vector3(0.4, 0.02, -1.8))
			monobloc(p, Vector3(1.6, 0, -1.6), Color("#e8ebec"))
			photos(p, Vector3(1.4, 1.55, -2.18))
			jalousie(p, Vector3(-2.47, 1.4, -0.4), 1.0, 0.9, PI * 0.5)
		1:
			piece(p, "sofa", Vector3(-2.05, 0.02, -0.4), PI * 0.5, 0)
			piece(p, "wardrobe", Vector3(1.8, 0.02, -1.8))
			piece(p, "box", Vector3(0.1, 0.02, -1.6), 0.4)
			var chair := Node3D.new()
			p.add_child(chair)
			chair.position = Vector3(1.0, 0.2, 0.9)
			chair.rotation = Vector3(-PI * 0.5, 0.6, 0)
			monobloc(chair, Vector3.ZERO, Color("#3f7fbf"))
			for q in 9:
				bx(p, Vector3(0.2, 0.01, 0.26), Vector3(-0.6 + fmod(q * 0.73, 2.4), 0.02 + q * 0.001, -0.9 + fmod(q * 0.51, 2.0)), [Color("#d8d2c2"), Color("#7c2424"), Color("#5f6e7c")][q % 3], Vector3(0, q, 0))
			jalousie(p, Vector3(-0.9, 1.4, -2.17), 1.2, 0.9)
		2:
			piece(p, "wardrobe", Vector3(-1.3, 0.02, -1.8))
			for y in [0.7, 1.2, 1.7]:
				bx(p, Vector3(1.3, 0.16, 0.05), Vector3(0.9, y, -2.12), Color("#8a6a45"), Vector3(0, 0, 0.08 * (y - 1.2)))
			bx(p, Vector3(1.0, 1.0, 0.03), Vector3(0.9, 1.35, -2.17), Color("#1d2a30"))
			piece(p, "sofa", Vector3(-2.05, 0.02, 0.6), PI * 0.5, 2)
			piece(p, "table", Vector3(1.8, 0.02, -0.4), PI * 0.5)
			var sheet := Node3D.new()
			p.add_child(sheet)
			sheet.position = Vector3(1.8, 0.02, -0.4)
			bx(sheet, Vector3(0.15, 0.004, 0.2), Vector3(0, 0.765, 0), Color("#f2efe6"))
			ball(p, Vector3(0.45, 0.005, 0.28), Vector3(0.1, 0.018, 0.5), Color("#4a0d0b"))
			bx(p, Vector3(0.14, 0.006, 1.1), Vector3(0.4, 0.018, 1.2), Color("#4a0d0b"), Vector3(0, 0.35, 0))


func _kubo_out(vp: Node) -> void:
	var up := 2.0
	for x in [-2.8, 0.0, 2.8]:
		for z in [-2.3, 2.3]:
			cy(vp, 0.11, 0.1, up, Vector3(x, up * 0.5, z), NARRA)
	bx(vp, Vector3(6.2, 0.14, 5.2), Vector3(0, up, 0), BAMBOO.darkened(0.25))
	bx(vp, Vector3(5.8, 2.1, 4.8), Vector3(0, up + 1.1, 0), BAMBOO)
	for k in 20:  # woven walls
		bx(vp, Vector3(0.05, 2.1, 0.03), Vector3(-2.85 + k * 0.3, up + 1.1, 2.41), BAMBOO.darkened(0.22 if k % 2 == 0 else -0.1))
	for k in 16:
		bx(vp, Vector3(0.03, 2.1, 0.05), Vector3(2.91, up + 1.1, -2.3 + k * 0.3), BAMBOO.darkened(0.3 if k % 2 == 0 else 0.05))
	bx(vp, Vector3(0.95, 1.8, 0.06), Vector3(-1.6, up + 0.95, 2.43), Color("#2a2018"))
	for w in [[Vector3(1.1, up + 1.2, 2.42), 0.0], [Vector3(2.93, up + 1.2, 0.0), PI * 0.5]]:  # windows propped open
		var n := Node3D.new()
		vp.add_child(n)
		n.position = w[0]
		n.rotation.y = w[1]
		bx(n, Vector3(1.5, 0.9, 0.06), Vector3.ZERO, Color("#241c14"))
		bx(n, Vector3(1.6, 0.95, 0.05), Vector3(0, 0.3, 0.4), Color("#8f7440"), Vector3(-1.0, 0, 0))
		rod(n, Vector3(0.6, -0.4, 0.05), Vector3(0.6, 0.12, 0.7), 0.02, NARRA)
	var b := {"full": Rect2i(-3, -3, 6, 5), "kind": "house", "id": "kubo3", "look": "nipa_hut", "doors": []}
	var roof: Node3D = Exterior.roof(b, b["full"], up - 0.3)
	vp.add_child(roof)
	roof.position.z += 0.5
	for k in 8:  # the ladder
		bx(vp, Vector3(1.0, 0.07, 0.24), Vector3(-1.6, 0.25 * (k + 1), 2.7 + (7 - k) * 0.24), BAMBOO.darkened(0.1))
	for x in [-2.08, -1.12]:
		rod(vp, Vector3(x, 0.0, 4.6), Vector3(x, up, 2.6), 0.05, NARRA)
	piece(vp, "drum", Vector3(3.6, 0, 1.9))
	for k in 6:  # firewood under the floor
		cy(vp, 0.07, 0.07, 1.0, Vector3(1.4, 0.08 + (k / 3) * 0.14, 1.4 + (k % 3) * 0.16), NARRA, Vector3(0, 0, PI * 0.5))
	person(_at(vp, Vector3(0.6, 0, 4.0)), {})


func _at(vp: Node, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	vp.add_child(n)
	n.position = pos
	n.rotation.y = YAW
	return n


func _kubo_in(vp: Node) -> void:
	var p := Node3D.new()
	vp.add_child(p)
	room(p, 6.0, 5.0, BAMBOO, BAMBOO.lightened(0.15), 0.15, true)
	for k in 20:
		bx(p, Vector3(0.05, 2.4, 0.02), Vector3(-2.85 + k * 0.3, 1.2, -2.49), BAMBOO.darkened(0.25))
	for k in 16:
		bx(p, Vector3(0.02, 2.4, 0.05), Vector3(-2.99, 1.2, -2.3 + k * 0.3), BAMBOO.darkened(0.3))
	bx(p, Vector3(1.4, 0.8, 0.04), Vector3(0.2, 1.4, -2.47), Color("#cfe0e2"))
	# papag with a mat and a pillow
	for x in [-2.85, -1.35]:
		for z in [-2.2, -0.4]:
			bx(p, Vector3(0.08, 0.4, 0.08), Vector3(x, 0.2, z), NARRA)
	bx(p, Vector3(1.6, 0.06, 2.0), Vector3(-2.1, 0.43, -1.35), BAMBOO.darkened(0.2))
	for k in 6:
		bx(p, Vector3(0.22, 0.02, 1.8), Vector3(-2.7 + k * 0.22, 0.47, -1.35), [Color("#b0503c"), Color("#d9b23c"), Color("#3f7f6a")][k % 3])
	bx(p, Vector3(0.7, 0.12, 0.35), Vector3(-2.1, 0.54, -2.05), Color("#e6e3da"))
	# low table with food, on a mat
	bx(p, Vector3(2.0, 0.015, 1.6), Vector3(0.6, 0.02, 0.6), Color("#c9b070"))
	cy(p, 0.5, 0.5, 0.05, Vector3(0.6, 0.32, 0.6), NARRA, Vector3.ZERO, 12)
	cy(p, 0.08, 0.08, 0.3, Vector3(0.6, 0.15, 0.6), NARRA)
	meal(p, Vector3(0.6, 0.345, 0.6))
	# clay stove and pots
	bx(p, Vector3(1.5, 0.7, 0.6), Vector3(2.15, 0.35, -2.1), NARRA)
	for x in [1.75, 2.45]:
		cy(p, 0.16, 0.2, 0.18, Vector3(x, 0.79, -2.1), Color("#7a4a35"))
		ball(p, Vector3(0.19, 0.15, 0.19), Vector3(x, 0.98, -2.1), Color("#3a2a24"))
	piece(p, "drum", Vector3(2.6, 0.01, -1.3))
	dipper(p, Vector3(2.65, 0.96, -1.25))
	prop(_flat(p, Vector3(-1.0, 0.0, -2.1)), "sack")
	# hammock
	var last := Vector3(-2.9, 1.5, 2.2)
	for i in range(1, 11):
		var t := i / 10.0
		var q := Vector3(lerpf(-2.9, -0.6, t), 1.5 - 1.0 * sin(t * PI), 2.2)
		var part := bx(p, Vector3(last.distance_to(q) + 0.02, 0.03, 0.12 + 0.5 * sin(t * PI)), (last + q) * 0.5, Color("#3f7fbf") if i % 2 == 0 else Color("#e6e3da"))
		part.rotation.z = atan2(q.y - last.y, q.x - last.x)
		last = q
	cy(p, 0.06, 0.06, 1.7, Vector3(-0.55, 0.85, 2.2), NARRA)


func _flat(p: Node, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	p.add_child(n)
	n.position = pos
	return n


func _capiz(p: Node, at: Vector3, w: float, h: float, yaw := 0.0) -> void:
	var n := Node3D.new()
	p.add_child(n)
	n.position = at
	n.rotation.y = yaw
	bx(n, Vector3(w + 0.12, h + 0.12, 0.05), Vector3.ZERO, NARRA)
	var nx := int(round(w / 0.24))
	var ny := int(round(h / 0.24))
	for i in nx:
		for j in ny:
			bx(n, Vector3(w / nx - 0.03, h / ny - 0.03, 0.06), Vector3(-w * 0.5 + (i + 0.5) * w / nx, -h * 0.5 + (j + 0.5) * h / ny, 0.005), CAPIZ if (i * 3 + j) % 7 != 0 else CAPIZ.darkened(0.25))


func _old_out(vp: Node) -> void:
	bx(vp, Vector3(8.8, 2.8, 6.8), Vector3(0, 1.4, 0), STONE)
	for r in 6:  # stone courses
		for k in 10:
			if (r + k) % 2 == 0:
				bx(vp, Vector3(0.8, 0.42, 0.02), Vector3(-4.0 + k * 0.88, 0.24 + r * 0.46, 3.41), STONE.darkened(0.13))
				if k < 8:
					bx(vp, Vector3(0.02, 0.42, 0.8), Vector3(4.41, 0.24 + r * 0.46, -3.0 + k * 0.86), STONE.darkened(0.22))
	bx(vp, Vector3(9.4, 0.18, 7.4), Vector3(0, 2.85, 0), NARRA.darkened(0.2))
	bx(vp, Vector3(9.2, 2.5, 7.2), Vector3(0, 4.15, 0), Color("#7a5236"))
	for i in 3:
		_capiz(vp, Vector3(-3.0 + i * 3.0, 4.35, 3.63), 2.4, 1.2)
		for k in 9:  # the small balusters under the window
			bx(vp, Vector3(0.07, 0.42, 0.05), Vector3(-4.1 + i * 3.0 + k * 0.275, 3.35, 3.63), Color("#d8cba8"))
	for i in 2:
		_capiz(vp, Vector3(4.63, 4.35, -1.7 + i * 3.4), 2.6, 1.2, PI * 0.5)
	cy(vp, 0.95, 0.95, 0.06, Vector3(0, 1.65, 3.42), NARRA.darkened(0.3), Vector3(PI * 0.5, 0, 0), 16)
	bx(vp, Vector3(1.9, 1.65, 0.07), Vector3(0, 0.83, 3.42), NARRA.darkened(0.3))
	for x in [-0.45, 0.45]:
		bx(vp, Vector3(0.8, 1.9, 0.1), Vector3(x, 0.95, 3.43), NARRA)
	for x in [-3.0, 3.0]:
		bx(vp, Vector3(1.1, 1.2, 0.05), Vector3(x, 1.5, 3.42), Color("#1d2a30"))
		for k in 6:
			bx(vp, Vector3(0.04, 1.2, 0.08), Vector3(x - 0.5 + k * 0.2, 1.5, 3.45), Color("#2c2c30"))
	var b := {"full": Rect2i(-5, -4, 9, 7), "kind": "house", "id": "old7", "look": "bungalow", "doors": []}
	b["look"] = "nipa_hut"  # a hip roof; recoloured to red tiles below
	var roof: MeshInstance3D = Exterior.roof(b, b["full"], 3.0)
	roof.material_override = StandardMaterial3D.new()
	roof.material_override.albedo_color = Color("#9a4a34")
	roof.scale = Vector3(1.04, 1.0, 1.04)
	vp.add_child(roof)
	roof.position += Vector3(0.5, 0, 0.5)
	person(_at(vp, Vector3(2.0, 0, 5.2)), {})


func _old_in(vp: Node) -> void:
	var p := Node3D.new()
	vp.add_child(p)
	room(p, 9.0, 7.0, Color("#8a6446"), Color("#6b452c"), 0.3, true)
	for i in 3:
		_capiz(p, Vector3(-3.0 + i * 3.0, 1.45, -3.47), 2.2, 1.2)
	_capiz(p, Vector3(-4.47, 1.45, 1.6), 2.4, 1.2, PI * 0.5)
	# bedroom wall, cut down, with a doorway
	bx(p, Vector3(0.12, 0.45, 2.3), Vector3(1.6, 0.22, -2.35), Color("#7a563a"))
	bx(p, Vector3(1.6, 0.45, 0.12), Vector3(3.7, 0.22, -0.2), Color("#7a563a"))
	bx(p, Vector3(0.12, 0.45, 0.2), Vector3(1.6, 0.22, -0.2), Color("#7a563a"))
	# four-poster bed
	piece(p, "bed", Vector3(3.6, 0.01, -2.4), 0.0, 1)
	for x in [3.0, 4.2]:
		for z in [-3.4, -1.45]:
			cy(p, 0.04, 0.03, 1.9, Vector3(x, 0.95, z), NARRA)
	for z in [-3.4, -1.45]:
		bx(p, Vector3(1.25, 0.05, 0.05), Vector3(3.6, 1.88, z), NARRA)
	for x in [3.0, 4.2]:
		bx(p, Vector3(0.05, 0.05, 2.0), Vector3(x, 1.88, -2.42), NARRA)
	piece(p, "wardrobe", Vector3(2.2, 0.01, -3.1))
	# sala: long bench, two armchairs, rug, altar, tall clock
	piece(p, "rug", Vector3(-2.6, 0.0, -1.3), 0.0, 0).scale = Vector3(1.4, 1, 1.4)
	piece(p, "bench", Vector3(-2.6, 0.01, -2.9))
	for x in [-4.0, -1.2]:
		var turn := PI * 0.5 if x < -2 else -PI * 0.5
		var c := _flat(p, Vector3(x, 0, -1.4))
		c.rotation.y = turn
		bx(c, Vector3(0.6, 0.06, 0.6), Vector3(0, 0.4, 0), Color("#c9b070"))
		bx(c, Vector3(0.6, 0.65, 0.06), Vector3(0, 0.7, -0.3), Color("#c9b070"), Vector3(-0.25, 0, 0))
		for s in [-0.32, 0.32]:
			bx(c, Vector3(0.07, 0.06, 0.75), Vector3(s, 0.62, 0), NARRA)
			bx(c, Vector3(0.06, 0.6, 0.06), Vector3(s, 0.3, 0.28), NARRA)
			bx(c, Vector3(0.06, 0.6, 0.06), Vector3(s, 0.3, -0.28), NARRA)
	piece(p, "altar", Vector3(0.4, 0.01, -3.1)).scale = Vector3(0.8, 1, 0.8)
	bx(p, Vector3(0.45, 2.0, 0.35), Vector3(-4.2, 1.0, -0.2), NARRA)
	cy(p, 0.15, 0.15, 0.03, Vector3(-4.01, 1.7, -0.2), Color("#e6e3da"), Vector3(0, 0, PI * 0.5), 12)
	# long dining table with six chairs
	piece(p, "table", Vector3(-1.4, 0.01, 1.8)).scale = Vector3(1.9, 1.02, 1.3)
	for x in [-0.8, 0.0, 0.8]:
		piece(p, "chair", Vector3(-1.4 + x, 0.01, 1.0), 0.0)
		piece(p, "chair", Vector3(-1.4 + x, 0.01, 2.6), PI)
	meal(p, Vector3(-1.4, 0.79, 1.8))
	piece(p, "cabinet", Vector3(-4.1, 0.01, 2.9), PI * 0.5)
	# the stairs down
	bx(p, Vector3(1.4, 0.03, 2.8), Vector3(3.7, 0.0, 1.9), Color("#1a1512"))
	for k in 7:
		bx(p, Vector3(1.4, 0.03, 0.34), Vector3(3.7, 0.015, 0.7 + k * 0.4), NARRA.lightened(0.18 - k * 0.04))
	for k in 8:
		bx(p, Vector3(0.05, 0.8, 0.05), Vector3(2.95, 0.4, 0.55 + k * 0.4), NARRA)
	bx(p, Vector3(0.08, 0.06, 2.9), Vector3(2.95, 0.82, 1.95), NARRA)
