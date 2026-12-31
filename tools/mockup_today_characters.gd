extends "res://tools/mockup_today.gd"
## Mock-up sheet 3: body types, Filipino clothes, accessories and zombie locals beside today's model.
## Usage: godot --path . --script res://tools/mockup_today_characters.gd    (needs a window)

const GIRL := {"gender": "female", "hair_style": "ponytail", "top": "#c24a4a"}
const SIZE := Vector2i(2360, 500)
const TALL := 2.15
const WHITE := Color("#e6e3da")
const NAVY := Color("#26345c")
const TAN := Color("#8a6a45")


func build() -> void:
	begin("3. CHARACTERS", "Yellow names are new, green names are in the game today. Same low-poly style, smaller head.")
	heading("BODY TYPES")
	var vp := stage(SIZE, TALL)
	for i in 8:
		var girl := i == 1 or i > 4
		var m := person(spot(vp, i, 8, 0.4), GIRL if girl else {})
		if i > 1:
			shape(m, ["slim", "average", "heavy"][(i - 2) % 3])
	strip(vp, [["Today", "male", "have"], ["Today", "female", "have"], ["Slim", "", "new"], ["Average", "", "new"], ["Heavy", "", "new"],
		["Slim", "", "new"], ["Average", "", "new"], ["Heavy", "", "new"]])
	heading("FILIPINO CLOTHES, ADDED BESIDE TODAY'S")
	vp = stage(SIZE, TALL)
	var clothes := ["sando", "barong", "duster", "girl", "boy", "jersey", "salakot", "towel"]
	for i in 8:
		_dressed(spot(vp, i, 8, 0.4), clothes[i])
	strip(vp, [["Sando", "white, coloured trim", "new"], ["Barong", "", "new"], ["Duster", "", "new"], ["School uniform", "girl", "new"],
		["School uniform", "boy", "new"], ["Basketball jersey", "", "new"], ["Salakot", "keeps rain off", "new"], ["Face towel", "", "new"]])
	heading("ACCESSORIES, SHOWN ON THE BODY WHEN WORN")
	vp = stage(SIZE, TALL)
	var worn := ["belt", "beltbag", "sling", "backpack", "cap", "glasses", "weapon", "all"]
	for i in 8:
		var m := person(spot(vp, i, 8, PI - 0.7 if worn[i] in ["backpack", "weapon"] else 0.45), {"top": "#7a7a82"} if i % 2 == 0 else GIRL)
		shape(m)
		for id in (["belt", "sling", "cap", "glasses"] if worn[i] == "all" else [worn[i]]):
			_wear(m, id)
	strip(vp, [["Belt", "+2 carry", "new"], ["Belt bag", "+3 carry", "new"], ["Sling bag", "+6 carry", "new"], ["Backpack", "+12 carry", "new"],
		["Cap", "item today, not drawn", "new"], ["Glasses", "looks only", "new"], ["Weapon on the back", "", "new"], ["Together", "", "new"]])
	heading("ZOMBIE LOCALS")
	vp = stage(SIZE, TALL)
	zombie(spot(vp, 0, 8, 0.4), {})
	var locals := ["vendor", "driver", "student", "nurse", "police"]
	for i in 5:
		_local(spot(vp, i + 1, 8, 0.4 - 0.1 * i), locals[i], i)
	_crawler(spot(vp, 6.45, 8, 0.6))
	strip(vp, [["Today", "", "have"], ["Vendor", "slow shuffle", "new"], ["Driver", "sways", "new"], ["Student", "quick", "new"],
		["Nurse", "head tilted", "new"], ["Police", "stiff, steady", "new"], ["Crawler", "after losing a leg", "new"], ["", ""]])
	await finish("3_characters.png")


func _front(m: Node3D, size: Vector2, x: float, y: float, z: float, color: Color) -> void:
	bx(m._torso, Vector3(size.x, size.y, 0.008), Vector3(x, y, z), color)


func _skirt(m: Node3D, top: float, low: float, r0: float, r1: float, color: Color) -> MeshInstance3D:
	var s := cy(m, r1, r0, top - low, Vector3(0, (top + low) * 0.5, 0), color, Vector3.ZERO, 12)
	s.scale.z = 0.78
	return s


func _dressed(at: Node3D, id: String) -> Node3D:
	var m: Node3D
	match id:
		"sando":
			m = person(at, {"top_style": "tank", "top": "#e6e3da", "legs_style": "shorts", "shoes": "slippers", "shoe_color": "#2f4a7a"})
			_front(m, Vector2(0.17, 0.012), 0, 0.165, 0.125, Color("#2f6fa8"))
		"barong":
			m = person(at, {"top_style": "long_sleeve", "top": "#e2d9bd", "legs": "#1c1c24", "shoes": "shoes"})
			_front(m, Vector2(0.012, 0.4), 0, 0.0, 0.136, Color("#b8a878"))
			for x in [-0.05, 0.05]:
				for k in 6:
					_front(m, Vector2(0.03, 0.03), x, 0.15 - k * 0.065, 0.132, Color("#c2b080") if k % 2 == 0 else Color("#d3c69c"))
			for x in [-0.03, 0.03]:
				bx(m._torso, Vector3(0.05, 0.03, 0.01), Vector3(x, 0.265, 0.075), Color("#efe8d2"), Vector3(-0.5, 0, 0.0))
		"duster":
			m = person(at, {"gender": "female", "hair_style": "bun", "top": "#b05a78", "legs_style": "shorts", "legs": "#b05a78", "shoes": "slippers", "shoe_color": "#2e6f40"})
			_skirt(m, 1.12, 0.42, 0.155, 0.27, Color("#b05a78"))
			for k in 26:  # flowers
				var a := k * 2.4
				var y := 0.47 + 0.6 * fmod(k * 0.37, 1.0)
				var r := lerpf(0.275, 0.165, (y - 0.42) / 0.7)
				ball(m, Vector3(0.018, 0.018, 0.018), Vector3(sin(a) * r, y, cos(a) * r * 0.78), Color("#f0d9a0") if k % 2 == 0 else WHITE)
		"girl":
			m = person(at, {"gender": "female", "hair_style": "braid", "top_style": "polo", "top": "#e6e3da", "legs_style": "shorts", "legs": "#26345c", "shoes": "shoes"})
			_skirt(m, 0.98, 0.5, 0.15, 0.25, NAVY)
			for k in 12:
				var a := TAU * k / 12.0
				rod(m, Vector3(sin(a) * 0.155, 0.96, cos(a) * 0.12), Vector3(sin(a) * 0.255, 0.5, cos(a) * 0.2), 0.006, NAVY.darkened(0.35))
			for x in [-0.025, 0.025]:
				ball(m._torso, Vector3(0.028, 0.02, 0.012), Vector3(x, 0.2, 0.135), NAVY, Vector3(0, 0, x * 12))
		"boy":
			m = person(at, {"top_style": "polo", "top": "#e6e3da", "legs": "#a89674", "shoes": "shoes"})
			_front(m, Vector2(0.05, 0.05), 0.075, 0.09, 0.133, Color("#d3ccba"))
			_front(m, Vector2(0.03, 0.035), 0.075, 0.095, 0.138, NAVY)
			_wear(m, "backpack")
		"jersey":
			m = person(at, {"top_style": "tank", "top": "#c59b34", "legs_style": "shorts", "legs": "#c59b34", "shoes": "high_tops", "shoe_color": "#eeeeee"})
			words(m._torso, "7", Vector3(0, 0.05, 0.142), 0.2, NAVY)
			for x in [-1.0, 1.0]:
				bx(m._torso, Vector3(0.008, 0.38, 0.07), Vector3(x * 0.168, -0.05, 0), NAVY)
		"salakot":
			m = person(at, {"top_style": "long_sleeve", "top": "#6d7a4a", "legs": "#5a5a3a", "shoes": "slippers", "shoe_color": "#4a3320"})
			_salakot(m)
		"towel":
			m = person(at, {"top": "#4ac27a", "legs_style": "shorts", "shoes": "slippers", "shoe_color": "#a83232"})
			_towel(m)
	shape(m)
	return m


func _salakot(m: Node3D) -> void:
	cy(m._head, 0.30, 0.015, 0.17, Vector3(0, 0.165, 0), Color("#b9964f"), Vector3.ZERO, 14)
	cy(m._head, 0.305, 0.305, 0.012, Vector3(0, 0.08, 0), Color("#7a5a30"), Vector3.ZERO, 14)
	cy(m._head, 0.16, 0.158, 0.01, Vector3(0, 0.165, 0), Color("#7a5a30"), Vector3.ZERO, 14)


func _towel(m: Node3D) -> void:
	bx(m._torso, Vector3(0.09, 0.30, 0.015), Vector3(-0.115, 0.13, 0.125), WHITE, Vector3(-0.08, 0, 0))
	bx(m._torso, Vector3(0.09, 0.02, 0.2), Vector3(-0.115, 0.285, 0.02), WHITE)
	bx(m._torso, Vector3(0.09, 0.26, 0.015), Vector3(-0.115, 0.15, -0.12), WHITE)
	bx(m._torso, Vector3(0.092, 0.015, 0.017), Vector3(-0.115, 0.01, 0.135), Color("#a83232"))


func _wear(m: Node3D, id: String) -> void:
	var t: Node3D = m._torso
	match id:
		"belt":
			var b := cy(t, 0.186, 0.186, 0.045, Vector3(0, -0.215, 0), Color("#3b2a1e"), Vector3.ZERO, 10)
			b.scale.z = 0.74
			bx(t, Vector3(0.05, 0.05, 0.015), Vector3(0, -0.215, 0.142), Color("#b8902f"))
		"beltbag":
			var b := cy(t, 0.184, 0.184, 0.025, Vector3(0, -0.18, 0), Color("#26272b"), Vector3.ZERO, 10)
			b.scale.z = 0.74
			bx(t, Vector3(0.2, 0.1, 0.07), Vector3(0, -0.19, 0.165), Color("#33404f"))
			bx(t, Vector3(0.17, 0.008, 0.074), Vector3(0, -0.165, 0.166), Color("#aeb6ba"))
		"sling":
			bx(t, Vector3(0.035, 0.52, 0.01), Vector3(0.0, 0.04, 0.142), TAN.darkened(0.35), Vector3(0, 0, 0.62))
			bx(t, Vector3(0.035, 0.5, 0.01), Vector3(0.0, 0.04, -0.14), TAN.darkened(0.35), Vector3(0, 0, 0.62))
			bx(t, Vector3(0.1, 0.24, 0.26), Vector3(0.27, -0.27, 0.0), TAN)
			bx(t, Vector3(0.105, 0.1, 0.265), Vector3(0.272, -0.2, 0.0), TAN.darkened(0.2))
		"backpack":
			bx(t, Vector3(0.29, 0.40, 0.15), Vector3(0, 0.04, -0.2), Color("#3f6b52"))
			bx(t, Vector3(0.23, 0.17, 0.05), Vector3(0, -0.06, -0.295), Color("#34573f"))
			bx(t, Vector3(0.30, 0.06, 0.16), Vector3(0, 0.23, -0.2), Color("#2c4a38"))
			for x in [-0.1, 0.1]:
				bx(t, Vector3(0.035, 0.32, 0.012), Vector3(x, 0.1, 0.136), Color("#2c4a38"))
				bx(t, Vector3(0.035, 0.015, 0.25), Vector3(x, 0.268, 0.01), Color("#2c4a38"))
		"cap":
			var c := ball(m._head, Vector3(0.128, 0.10, 0.142), Vector3(0, 0.075, -0.004), Color("#a83232"))
			c.rotation.x = -0.05
			bx(m._head, Vector3(0.16, 0.012, 0.12), Vector3(0, 0.082, 0.18), Color("#7c2424"), Vector3(0.12, 0, 0))
		"glasses":
			for x in [-0.044, 0.044]:
				bx(m._head, Vector3(0.062, 0.042, 0.008), Vector3(x, 0.02, 0.124), Color("#18191d"))
				bx(m._head, Vector3(0.046, 0.028, 0.010), Vector3(x, 0.02, 0.125), Color("#9fc3d6"))
				bx(m._head, Vector3(0.006, 0.01, 0.13), Vector3(signf(x) * 0.103, 0.025, 0.06), Color("#18191d"))
		"weapon":
			var w := Node3D.new()
			t.add_child(w)
			w.position = Vector3(0, 0.02, -0.165)
			w.rotation.z = 0.6
			cy(w, 0.02, 0.036, 0.75, Vector3(0, 0.0, 0), Color("#b5834a"))
			cy(w, 0.024, 0.024, 0.16, Vector3(0, -0.33, 0), Color("#3b2a1e"))


func _wound(m: Node3D, x: float, y: float) -> void:
	ball(m._torso, Vector3(0.06, 0.045, 0.012), Vector3(x, y, 0.13), Color("#4a0d0b"))
	ball(m._torso, Vector3(0.03, 0.02, 0.014), Vector3(x, y, 0.133), Color("#8a2620"))


func _local(at: Node3D, id: String, i: int) -> void:
	var m: Node3D
	match id:
		"vendor":
			m = zombie(at, {"gender": "female", "hair_style": "bun", "top_style": "tshirt", "top": "#8c6a7a", "legs_style": "shorts", "legs": "#5a4a55", "shoes": "slippers"}, "zombie1")
			_skirt(m, 1.05, 0.5, 0.16, 0.25, Color("#7d5a6a"))
			bx(m, Vector3(0.26, 0.55, 0.01), Vector3(0, 0.88, 0.205), Color("#b9b39c"), Vector3(-0.12, 0, 0))  # apron
			ball(m, Vector3(0.07, 0.09, 0.01), Vector3(0.04, 0.85, 0.215), Color("#4a0d0b"))
		"driver":
			m = zombie(at, {"gender": "male", "hair_style": "buzz", "top_style": "polo", "top": "#3f6f80", "legs_style": "jeans", "legs": "#33415c", "shoes": "slippers"}, "zombie1")
			_towel(m)
			_wear(m, "cap")
			_wear(m, "beltbag")
		"student":
			m = zombie(at, {"gender": "female", "hair_style": "long", "top_style": "polo", "top": "#bdb9a8", "legs_style": "shorts", "legs": "#26345c", "shoes": "shoes"}, "zombie1")
			_skirt(m, 0.98, 0.5, 0.15, 0.25, NAVY.darkened(0.2))
			_wear(m, "backpack")
		"nurse":
			m = zombie(at, {"gender": "female", "hair_style": "bob", "top_style": "tshirt", "top": "#6fa8a0", "legs_style": "trousers", "legs": "#5d9189", "shoes": "shoes"}, "zombie1")
			bx(m._head, Vector3(0.16, 0.05, 0.05), Vector3(0, 0.15, 0.05), WHITE)
			bx(m._head, Vector3(0.04, 0.012, 0.004), Vector3(0, 0.15, 0.077), Color("#a83232"))
			bx(m._head, Vector3(0.012, 0.04, 0.004), Vector3(0, 0.15, 0.077), Color("#a83232"))
			_front(m, Vector2(0.05, 0.07), 0.08, 0.05, 0.14, WHITE)
		"police":
			m = zombie(at, {"gender": "male", "hair_style": "short", "top_style": "uniform", "top": "#33466b", "legs_style": "trousers", "legs": "#1f2740", "shoes": "boots"}, "zombie1")
			_wear(m, "belt")
			cy(m._head, 0.125, 0.155, 0.06, Vector3(0, 0.125, 0), Color("#1f2740"), Vector3.ZERO, 10)
			bx(m._head, Vector3(0.17, 0.01, 0.08), Vector3(0, 0.095, 0.15), Color("#18191d"), Vector3(0.2, 0, 0))
			ball(m._head, Vector3(0.02, 0.022, 0.01), Vector3(0, 0.125, 0.145), Color("#c9a227"))
	_wound(m, [-0.08, 0.07, -0.06, -0.07, 0.06][i], [0.1, -0.02, 0.05, -0.04, 0.02][i])
	m._leg_l.rotation.x = [0.15, -0.3, 0.45, 0.2, -0.2][i]
	m._leg_r.rotation.x = -m._leg_l.rotation.x
	m._head.rotation = Vector3(0.12, 0, [0.1, -0.25, 0.1, 0.45, 0.0][i])
	m._arm_l.rotation.x = [-0.5, -1.5, -1.6, -0.9, -1.4][i]
	m._arm_r.rotation.x = [-1.0, -0.7, -1.3, -1.5, -1.4][i]
	m.rotation.z = [0.05, -0.1, 0.0, 0.04, 0.0][i]
	m._head.scale = Vector3.ONE * 0.86
	m._head.position.y -= 0.028


func _crawler(at: Node3D) -> void:
	var m := zombie(at, {"gender": "male", "top_style": "tshirt", "top": "#6b5a48", "legs_style": "trousers"}, "zombie1")
	m.rotation.x = PI * 0.5 - 0.12
	m.position = Vector3(0, 0.22, -0.9)
	m._arm_l.rotation.x = -2.9
	m._arm_r.rotation.x = -2.2
	m._head.rotation = Vector3(-0.9, 0, 0)
	m._leg_l.scale = Vector3(1, 0.42, 1)
	for c in m._leg_l.get_children():
		c.visible = false
	cy(m._leg_l, 0.05, 0.075, 0.6, Vector3(0, -0.3, 0), Color("#35384f"))
	ball(m._leg_l, Vector3(0.055, 0.09, 0.055), Vector3(0, -0.62, 0), Color("#4a0d0b"))
	bx(at, Vector3(0.22, 0.006, 0.8), Vector3(-0.06, 0.004, -0.95), Color("#4a0d0b"))
