extends "res://tools/mockup_today.gd"
## Mock-up sheet 5: windows, the sleep question, street lights, Filipino street details, belts and bags.
## Usage: godot --path . --script res://tools/mockup_today_small.gd    (needs a window)

const GLASS := Color("#8fb2ba")
const FRAME := Color("#d8d2c2")
const WALL := Color("#b5a789")


func build() -> void:
	begin("5. SMALL ADDITIONS", "All new unless the name is green.")
	heading("WINDOWS")
	var vp := stage(Vector2i(2360, 460), 3.0, Vector3(0, 1.1, 0))
	for i in 5:
		_window(spot(vp, i, 5, 0.35), i)
	strip(vp, [["Whole window", "hold USE to break it", "new"], ["Broken", "loud; glass can cut", "new"], ["Climb through", "slow, no sprint start", "new"],
		["Peek", "see that room from outside", "new"], ["Boarded", "pry like a door", "new"]])
	heading("SLEEPING, AND STREET LIGHTS AT NIGHT")
	var row: HBoxContainer = UI.hbox(20)
	page.add_child(row)
	_sleep(row)
	vp = stage(Vector2i(1170, 527), 13.0, Vector3(0, 1.4, 0), true, false)
	_night(vp)
	strip(vp, [["Street lights", "About one in three still works, until the power fails", "new"]], row)
	heading("FILIPINO STREET DETAILS")
	vp = stage(Vector2i(2360, 520), 4.3, Vector3(0, 1.5, 0))
	var things := ["banderitas", "hoop", "shed", "cart", "tarp", "water", "signs"]
	for i in things.size():
		_thing(spot(vp, i, things.size(), 0.35), things[i])
	strip(vp, [["Banderitas and parol", "over side streets", "new"], ["Street basketball hoop", "", "new"], ["Waiting shed", "", "new"], ["Fishball cart", "small loot", "new"],
		["Fiesta tarpaulin", "", "new"], ["Water station jugs", "", "new"], ["Street and warning signs", "", "new"]])
	heading("BELTS AND BAGS AS ITEMS (CARRY TODAY: 45)")
	vp = stage(Vector2i(2360, 330), 1.0, Vector3(0, 0.12, 0), false, false)
	for i in 6:
		_bag(spot(vp, i, 6, 0.5), i)
	strip(vp, [["Belt", "+2 carry, belt slot", "new"], ["Tool belt", "+4 carry, belt slot", "new"], ["Belt bag", "+3 carry, belt slot", "new"], ["Sling bag", "+6 carry, back slot", "new"],
		["School backpack", "+12 carry, back slot", "new"], ["Hiking pack", "+18 carry, back slot, rare", "new"]])
	await finish("5_small_additions.png")


func _window(p: Node3D, i: int) -> void:
	# a wall with a hole from 0.8 to 1.9 m
	bx(p, Vector3(2.5, 0.8, 0.2), Vector3(0, 0.4, 0), WALL)
	bx(p, Vector3(2.5, 0.5, 0.2), Vector3(0, 2.15, 0), WALL)
	for x in [-1.0, 1.0]:
		bx(p, Vector3(0.5, 1.1, 0.2), Vector3(x, 1.35, 0), WALL)
	for x in [-0.74, 0.74]:
		bx(p, Vector3(0.07, 1.1, 0.24), Vector3(x, 1.35, 0), FRAME)
	for y in [0.82, 1.88]:
		bx(p, Vector3(1.6, 0.07, 0.26), Vector3(0, y, 0), FRAME)
	bx(p, Vector3(1.45, 1.05, 0.02), Vector3(0, 1.35, -0.2 if i != 0 else -0.03), Color("#1a2024"))
	if i == 0 or i == 3:
		bx(p, Vector3(1.42, 1.02, 0.02), Vector3(0, 1.35, 0.02), GLASS, Vector3.ZERO, 0.75)
		bx(p, Vector3(0.05, 1.05, 0.05), Vector3(0, 1.35, 0.03), FRAME)
	elif i != 4:
		for s in [[-0.62, 0.95, 0.35], [-0.35, 0.9, 0.2], [0.55, 0.96, 0.4], [0.2, 0.88, 0.15], [-0.6, 1.72, 0.35], [0.62, 1.74, 0.3], [0.1, 1.8, 0.18]]:
			if i == 2 and s[1] < 1.2 and absf(s[0]) < 0.5:
				continue
			var t := PrismMesh.new()
			t.size = Vector3(0.24, s[2], 0.015)
			_add(p, t, Vector3(s[0], s[1], 0.02), GLASS, Vector3(0, 0, 0.0 if s[1] < 1.4 else PI))
		for k in 16:
			bx(p, Vector3(0.09, 0.01, 0.06), Vector3(-0.8 + fmod(k * 0.37, 1.6), 0.01, 0.25 + fmod(k * 0.23, 0.6)), GLASS, Vector3(0, k, 0))
	if i == 4:
		for y in [1.0, 1.35, 1.7]:
			bx(p, Vector3(1.75, 0.2, 0.05), Vector3(0, y, 0.15), Color("#8a6a45").darkened(0.1 * (y - 1.0)), Vector3(0, 0, 0.07 * (1.35 - y) * 3.0))
	if i == 2:
		var m := person(p, {"top": "#c24a4a", "legs_style": "jeans"})
		m.position = Vector3(0, 0.28, 0.2)
		m.rotation = Vector3(0.55, PI, 0)
		m._leg_r.rotation.x = -1.7
		m._leg_l.rotation.x = 0.3
		m._arm_l.rotation.x = -1.6
		m._arm_r.rotation.x = -1.6
	if i == 3:
		var m := person(p, {"top": "#c24a4a", "legs_style": "jeans"})
		m.position = Vector3(0.55, 0, 0.45)
		m.rotation.y = PI + 0.5
		m._arm_l.rotation.x = -1.7
		m._arm_r.rotation.x = -1.4


func _sleep(into: Container) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var s := Control.new()
	s.theme = UI.theme()
	s.size = vp.size
	vp.add_child(s)
	var back := TextureRect.new()
	back.texture = load("res://assets/ui/strip-suburb.webp")
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.size = Vector2(720.0 * back.texture.get_width() / back.texture.get_height(), 720)
	back.modulate = Color(0.45, 0.5, 0.75)
	s.add_child(back)
	s.add_child(UI.shade())
	var card: PanelContainer = UI.card(UI.PAN, 40)
	card.position = Vector2(370, 110)
	card.custom_minimum_size = Vector2(860, 500)
	s.add_child(card)
	var col: VBoxContainer = UI.vbox(16)
	card.add_child(col)
	var top: HBoxContainer = UI.hbox(20)
	col.add_child(top)
	top.add_child(UI.icon_rect(UI.icon("bed", 72), UI.BONE))
	top.add_child(UI.label("Sleep until morning?", 50, UI.TEXT, true))
	col.add_child(UI.label("Day 12, 21:40. You wake on day 13 at 06:00.", 32))
	for line in [["hp", "+60 health", UI.GOOD], ["food", "-25 food", UI.FOOD], ["water", "-25 water", UI.WATER]]:
		var r: HBoxContainer = UI.hbox(16)
		r.add_child(UI.icon_rect(UI.icon(line[0], 40), line[2]))
		r.add_child(UI.label(line[1], 32, line[2]))
		col.add_child(r)
	col.add_child(UI.label("Barricade first. Zombies can still break in.", 28, UI.HOT))
	var buttons: HBoxContainer = UI.hbox(20)
	col.add_child(buttons)
	buttons.add_child(UI.button("Not now", 370, 92))
	buttons.add_child(UI.button("Sleep", 370, 92, "Primary"))
	var one: VBoxContainer = UI.vbox(2)
	into.add_child(one)
	var pic := TextureRect.new()
	pic.texture = vp.get_texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.custom_minimum_size = Vector2(1170, 527)
	one.add_child(pic)
	var name_: Label = UI.label("Sleep question", 30, Color(NEW))
	name_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	one.add_child(name_)
	var small: Label = UI.label("Today sleep starts at once, and does not skip to morning", 25, UI.DIM)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	one.add_child(small)


func _lamp(p: Node, at: Vector3, on: bool) -> void:
	cy(p, 0.09, 0.07, 4.6, at + Vector3(0, 2.3, 0), Color("#8f8f88"))
	rod(p, at + Vector3(0, 4.5, 0), at + Vector3(0, 4.8, 1.1), 0.04, Color("#8f8f88"))
	var head := bx(p, Vector3(0.24, 0.1, 0.5), at + Vector3(0, 4.8, 1.25), Color("#ffe9a8") if on else Color("#4b4b48"))
	if not on:
		return
	head.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var l := OmniLight3D.new()
	l.position = at + Vector3(0, 3.4, 1.3)
	l.omni_range = 6.5
	l.light_energy = 2.6
	l.light_color = Color(1.0, 0.82, 0.5)
	p.add_child(l)


func _night(vp: Node) -> void:
	# small slabs: an omni light needs no fine mesh, and the road reads better with joints
	bx(vp, Vector3(60, 0.02, 60), Vector3(0, -0.03, 0), Color("#4d5238"))
	bx(vp, Vector3(60, 0.02, 7), Vector3(0, -0.01, 0), Color("#7a7872"))
	for z in [-4.1, 4.1]:
		bx(vp, Vector3(60, 0.12, 1.2), Vector3(0, 0.05, z), Color("#96948b"))
	for x in 20:
		bx(vp, Vector3(0.06, 0.004, 7), Vector3(-30 + x * 3, 0.002, 0), Color("#55534e"))
	_lamp(vp, Vector3(-3.5, 0, -4.2), true)
	_lamp(vp, Vector3(5.5, 0, -4.2), false)
	_lamp(vp, Vector3(-12.5, 0, -4.2), false)
	for i in 3:
		var b := {"full": Rect2i(-12 + i * 9, -13, 7, 7), "kind": "house", "id": "n%d" % i, "look": ["bungalow", "rowhouse_econ", "duplex"][i], "doors": []}
		bx(vp, Vector3(6.9, 2.6, 6.9), Vector3(-8.5 + i * 9, 1.3, -9.5), [Color("#b5a789"), Color("#8fa6a4"), Color("#a88672")][i])
		vp.add_child(Exterior.roof(b, b["full"], 0.0))
	person(_turned(vp, Vector3(-3.2, 0, -1.6), 1.2), {})
	for z in [[-1.4, 0.6, 2.4], [4.6, -1.0, -1.4], [5.6, 0.8, -1.2]]:
		zombie(_turned(vp, Vector3(z[0], 0, z[1]), z[2]), {})


func _turned(vp: Node, at: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	vp.add_child(n)
	n.position = at
	n.rotation.y = yaw
	return n


func _thing(p: Node3D, id: String) -> void:
	var red := Color("#a83232")
	var yellow := Color("#d9b23c")
	var blue := Color("#2f5f9a")
	var green := Color("#2e6f40")
	var wood := Color("#8a6a45")
	match id:
		"banderitas":
			for x in [-1.1, 1.1]:
				cy(p, 0.05, 0.05, 2.7, Vector3(x, 1.35, 0), wood)
			for z in [0.0, 0.5]:
				for k in 9:
					var t := (k + 0.5) / 9.0
					var f := PrismMesh.new()
					f.size = Vector3(0.2, 0.24, 0.01)
					_add(p, f, Vector3(-1.1 + 2.2 * t, 2.5 - 0.35 * sin(t * PI), z), [red, yellow, blue, green][k % 4], Vector3(PI, 0, 0))
			for k in 5:  # the star lantern
				var a := TAU * k / 5.0
				var s := PrismMesh.new()
				s.size = Vector3(0.2, 0.28, 0.08)
				_add(p, s, Vector3(sin(a) * 0.2, 1.45 + cos(a) * 0.2, 0.3), [red, yellow][k % 2], Vector3(0, 0, -a))
			ball(p, Vector3(0.12, 0.12, 0.07), Vector3(0, 1.45, 0.3), Color("#efe8d2"))
			rod(p, Vector3(0, 1.75, 0.3), Vector3(0, 2.15, 0.3), 0.01, wood)
		"hoop":
			cy(p, 0.07, 0.06, 2.9, Vector3(0, 1.45, -0.4), wood)
			bx(p, Vector3(1.2, 0.8, 0.06), Vector3(0, 2.6, -0.2), Color("#d8d2c2"))
			bx(p, Vector3(0.45, 0.3, 0.07), Vector3(0, 2.5, -0.195), red)
			bx(p, Vector3(0.38, 0.23, 0.075), Vector3(0, 2.5, -0.192), Color("#d8d2c2"))
			for k in 10:
				var a := TAU * k / 10.0
				var b := TAU * (k + 1) / 10.0
				rod(p, Vector3(sin(a) * 0.23, 2.3, 0.1 + cos(a) * 0.23), Vector3(sin(b) * 0.23, 2.3, 0.1 + cos(b) * 0.23), 0.018, Color("#c9702f"))
				rod(p, Vector3(sin(a) * 0.23, 2.3, 0.1 + cos(a) * 0.23), Vector3(sin(b) * 0.13, 1.95, 0.1 + cos(b) * 0.13), 0.007, Color("#e6e3da"))
			ball(p, Vector3.ONE * 0.13, Vector3(0.45, 0.13, 0.4), Color("#c9702f"))
		"shed":
			for x in [-0.95, 0.95]:
				bx(p, Vector3(0.14, 2.1, 0.14), Vector3(x, 1.05, 0.4), Color("#c9c2ae"))
			bx(p, Vector3(2.05, 1.9, 0.1), Vector3(0, 0.95, -0.45), Color("#c9c2ae"))
			bx(p, Vector3(2.4, 0.1, 1.3), Vector3(0, 2.15, 0), green)
			bx(p, Vector3(1.7, 0.08, 0.38), Vector3(0, 0.45, -0.2), Color("#a39c88"))
			bx(p, Vector3(1.6, 0.4, 0.08), Vector3(0, 0.22, -0.2), Color("#8f8977"))
			bx(p, Vector3(2.4, 0.3, 0.05), Vector3(0, 2.32, 0.66), yellow)
			words(p, "WAITING SHED", Vector3(0, 2.32, 0.70), 0.27, Color("#171411"))
		"cart":
			bx(p, Vector3(1.3, 0.6, 0.7), Vector3(0, 0.65, 0), blue)
			bx(p, Vector3(1.4, 0.05, 0.8), Vector3(0, 0.97, 0), Color("#aeb6ba"))
			for x in [-0.5, 0.5]:
				cy(p, 0.24, 0.24, 0.06, Vector3(x, 0.24, 0.38), Color("#18191d"), Vector3(PI * 0.5, 0, 0), 12)
				for z in [-0.33, 0.33]:
					cy(p, 0.02, 0.02, 1.0, Vector3(x * 1.2, 1.47, z), wood)
			for k in 6:
				bx(p, Vector3(0.26, 0.05, 1.0), Vector3(-0.65 + k * 0.26, 2.0, 0), red if k % 2 == 0 else Color("#e6e3da"))
			cy(p, 0.24, 0.28, 0.1, Vector3(-0.25, 1.05, 0), Color("#3a3a3a"), Vector3.ZERO, 12)
			for k in 7:
				ball(p, Vector3.ONE * 0.045, Vector3(-0.25 + sin(k * 0.9) * 0.15, 1.11, cos(k * 0.9) * 0.15), Color("#d9a860"))
			for k in 3:
				cy(p, 0.05, 0.05, 0.2, Vector3(0.25 + k * 0.14, 1.1, 0.1), [red, Color("#7a4a30"), yellow][k])
			words(p, "FISHBALL", Vector3(0, 0.68, 0.36), 0.28, yellow)
		"tarp":
			for x in [-1.05, 1.05]:
				cy(p, 0.05, 0.05, 2.6, Vector3(x, 1.3, 0), wood)
			bx(p, Vector3(2.0, 1.3, 0.03), Vector3(0, 1.8, 0.04), yellow)
			bx(p, Vector3(2.0, 0.3, 0.035), Vector3(0, 2.3, 0.045), red)
			words(p, "HAPPY FIESTA", Vector3(0, 2.3, 0.07), 0.27, Color("#efe8d2"))
			words(p, "BARANGAY\nSAMPAGUITA", Vector3(0, 1.72, 0.07), 0.29, Color("#26345c"))
			bx(p, Vector3(0.5, 0.35, 0.04), Vector3(0.75, 1.25, 0.05), Color("#36352f"), Vector3(0, 0, 0.6))
		"water":
			for k in 7:
				var at := Vector3(-0.7 + (k % 4) * 0.42, 0.24 if k < 4 else 0.72, 0.1 if k < 4 else 0.1)
				if k >= 4:
					at.x += 0.21
				cy(p, 0.18, 0.18, 0.4, at, Color("#6fa9cf"), Vector3.ZERO, 10)
				cy(p, 0.06, 0.05, 0.1, at + Vector3(0, 0.25, 0), blue)
			bx(p, Vector3(1.6, 0.4, 0.05), Vector3(0, 1.75, -0.2), blue)
			words(p, "TUBIG 25", Vector3(0, 1.75, -0.16), 0.34, Color("#efe8d2"))
			for x in [-0.7, 0.7]:
				cy(p, 0.03, 0.03, 1.6, Vector3(x, 0.8, -0.2), Color("#8f8f88"))
		"signs":
			cy(p, 0.04, 0.04, 2.5, Vector3(-0.6, 1.25, 0), Color("#8f8f88"))
			bx(p, Vector3(1.0, 0.28, 0.04), Vector3(-0.6, 2.4, 0.05), green)
			words(p, "MABINI ST", Vector3(-0.6, 2.4, 0.08), 0.23, Color("#efe8d2"))
			cy(p, 0.04, 0.04, 1.9, Vector3(0.6, 0.95, 0), Color("#8f8f88"))
			bx(p, Vector3(1.05, 0.7, 0.04), Vector3(0.6, 1.75, 0.05), Color("#e6e3da"))
			words(p, "BAWAL\nTUMAWID", Vector3(0.6, 1.75, 0.08), 0.26, red)


func _bag(p: Node3D, i: int) -> void:
	var tan_ := Color("#8a6a45")
	match i:
		0, 1:
			for k in 12:
				var a := TAU * k / 12.0
				bx(p, Vector3(0.115, 0.05, 0.012), Vector3(sin(a) * 0.2, 0.06, cos(a) * 0.2), Color("#3b2a1e") if i == 0 else tan_, Vector3(0, a, 0))
			bx(p, Vector3(0.07, 0.065, 0.02), Vector3(0, 0.06, 0.205), Color("#b8902f"))
			if i == 1:
				for x in [-0.8, 0.8]:
					var h := Vector3(sin(x) * 0.225, 0.04, cos(x) * 0.225)
					bx(p, Vector3(0.12, 0.13, 0.05), h, tan_.darkened(0.25), Vector3(0, x, 0))
					cy(p, 0.012, 0.012, 0.16, h + Vector3(0, 0.09, 0), Color("#c0392b"))
		2:
			bx(p, Vector3(0.3, 0.15, 0.11), Vector3(0, 0.08, 0), Color("#33404f"))
			bx(p, Vector3(0.26, 0.012, 0.115), Vector3(0, 0.115, 0), Color("#aeb6ba"))
			for x in [-1.0, 1.0]:
				rod(p, Vector3(x * 0.15, 0.09, 0), Vector3(x * 0.3, 0.02, 0.05), 0.012, Color("#26272b"))
		3:
			bx(p, Vector3(0.36, 0.26, 0.12), Vector3(0, 0.13, 0), tan_)
			bx(p, Vector3(0.37, 0.12, 0.13), Vector3(0, 0.21, 0), tan_.darkened(0.2))
			var last := Vector3(-0.18, 0.24, 0)
			for k in range(1, 9):
				var t := k / 8.0
				var q := Vector3(-0.18 + 0.36 * t, 0.24 + 0.18 * sin(t * PI), 0)
				rod(p, last, q, 0.012, tan_.darkened(0.4))
				last = q
		4, 5:
			var big := 1.0 if i == 4 else 1.25
			var c := Color("#3f6b52") if i == 4 else Color("#a8563a")
			bx(p, Vector3(0.3, 0.38, 0.16) * big, Vector3(0, 0.19 * big - 0.05, 0), c)
			bx(p, Vector3(0.23, 0.17, 0.06) * big, Vector3(0, 0.12 * big - 0.05, 0.1 * big), c.darkened(0.15))
			bx(p, Vector3(0.31, 0.06, 0.17) * big, Vector3(0, 0.37 * big - 0.05, 0), c.darkened(0.3))
			if i == 5:
				cy(p, 0.06, 0.06, 0.42, Vector3(0, 0.49, 0), Color("#6d7a4a"), Vector3(0, 0, PI * 0.5))
