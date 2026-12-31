extends "res://tools/mockup_today.gd"
## Mock-up sheet 2: the Filipino weapons in hand and close up, and the gun attachments.
## Usage: godot --path . --script res://tools/mockup_today_weapons.gd    (needs a window)

const WOOD := Color("#8a5f38")
const DARK := Color("#3b2a1e")
const STEEL := Color("#aeb6ba")
const BLACK := Color("#26272b")
const BAMBOO := Color("#b9964f")
const BRASS := Color("#b8902f")
const NAMES := [
	["arnis", "Arnis stick", "22 dmg, 0.35 s, common"], ["balisong", "Balisong", "22 dmg, 0.35 s, uncommon"],
	["bolo", "Bolo (itak)", "40 dmg, 0.55 s, common"], ["sibat", "Sibat", "34 dmg, 0.80 s, crafted"],
	["kampilan", "Kampilan", "55 dmg, 0.75 s, rare"], ["tirador", "Tirador", "14 dmg, 0.90 s, common"],
	["sumpit", "Sumpit", "10 dmg, 1.20 s, crafted"], ["paltik", "Paltik", "40 dmg, 1.20 s, uncommon"],
]


func build() -> void:
	begin("2. WEAPONS AND GUN ATTACHMENTS", "All new. Today no weapon is drawn in the hand, and items on the ground are plain boxes.")
	heading("IN HAND")
	var vp := stage(Vector2i(2360, 560), 2.5, Vector3(0, 0.95, 0))
	var n := NAMES.size()
	for i in n:
		var id: String = NAMES[i][0]
		var m := person(spot(vp, i - (0.22 if i == 7 else 0.0), n, 0.75), [{}, {"gender": "female", "hair_style": "ponytail", "top": "#c24a4a"}][i % 2])
		_hold(m, id)
	strip(vp, NAMES.map(func(e): return [e[1], e[2]]))
	heading("CLOSE UP (LONG ONES SCALED TO FIT)")
	vp = stage(Vector2i(2360, 330), 0.85, Vector3(0, 0.05, 0), false, false)
	for i in n:
		var id: String = NAMES[i][0]
		var h := spot(vp, i, n)
		var w := Node3D.new()
		h.add_child(w)
		var item := weapon(w, id)
		var size: float = {"arnis": 0.8, "balisong": 1.9, "bolo": 1.0, "sibat": 0.36, "kampilan": 0.6, "tirador": 2.2, "sumpit": 0.5, "paltik": 2.0}[id]
		var mid: float = {"arnis": 0.26, "balisong": 0.06, "bolo": 0.18, "sibat": 0.0, "kampilan": 0.36, "tirador": 0.06, "sumpit": 0.0, "paltik": 0.0}[id]
		item.position.y = -mid
		w.scale = Vector3.ONE * size
		# lying across the picture, face to the camera
		w.rotation = Vector3(-0.95, 0, 0)
		if id in ["paltik", "sumpit"]:
			item.rotation = Vector3(0, PI * 0.5, 0)
			item.position = Vector3(-0.06 if id == "paltik" else 0.0, 0.02, 0)
		else:
			w.rotation = Vector3(-0.95, 0, 0)
			w.rotate_object_local(Vector3.BACK, -1.0)
		w.position.y = 0.12
	strip(vp, NAMES.map(func(e): return [e[1], ""]))
	heading("GUN ATTACHMENTS (BRIGHT ORANGE MARKS THE NEW PART HERE ONLY)")
	vp = stage(Vector2i(2360, 380), 0.75, Vector3(0, 0.05, 0), false, false)
	var kits := [["suppressor", "pistol"], ["scope", "rifle"], ["magazine", "pistol"], ["light", "pistol"], ["sling", "rifle"]]
	for i in kits.size():
		var h := spot(vp, i, kits.size())
		var w := Node3D.new()
		h.add_child(w)
		var item := gun(w, kits[i][1])
		attach(item, kits[i][0], kits[i][1])
		item.rotation.y = PI * 0.5
		var long: bool = kits[i][1] == "rifle"
		item.position = Vector3(-0.2 if long else -0.1, 0, 0)
		w.scale = Vector3.ONE * (0.75 if long else 1.7)
		w.rotation.x = -0.7
		w.position.y = 0.1
	strip(vp, [["Homemade suppressor", "Half the noise, wears out. Pistol, rifle"], ["Scope", "Tighter aim, longer view. Rifle"],
		["Extended magazine", "+50% rounds. Pistol, rifle"], ["Flashlight", "Light at night. All guns"], ["Sling", "Faster swap. Rifle, shotgun"]])
	await finish("2_weapons.png")


## Puts `id` in the hands and poses the arms. In a hand, y of the arm runs down it and z is ahead of the knuckles.
func _hold(m: Node3D, id: String) -> void:
	var right := -0.95
	var left := 0.1
	var turn := PI * 0.5
	match id:
		"arnis":
			right = -1.3
			left = -0.9
		"kampilan":
			right = -1.2
			left = -1.2
		"sibat":
			right = -1.0
			turn = 1.0
		"tirador":
			right = -1.05
			left = -1.5
		"sumpit":
			right = -1.75
			left = -1.6
		"paltik":
			right = -1.45
			left = -1.4
	m._arm_r.rotation.x = right
	m._arm_l.rotation.x = left
	if id == "sumpit":
		var tube := weapon(m, id)
		tube.position = Vector3(0.03, 1.58, 0.72)
		return
	var hands := [m._arm_r] if id != "arnis" else [m._arm_r, m._arm_l]
	if id == "tirador":
		hands = [m._arm_l]
	for hand in hands:
		var grip := Node3D.new()
		hand.add_child(grip)
		grip.position = Vector3(0.034 * (1.0 if hand == m._arm_r else -1.0), -0.555, 0.055)
		grip.rotation.x = turn
		if id == "tirador":
			grip.rotation.x = 1.5
		weapon(grip, id)


## Blades and sticks run up y from the grip; guns point along z.
func weapon(parent: Node3D, id: String) -> Node3D:
	var w := Node3D.new()
	parent.add_child(w)
	match id:
		"arnis":
			cy(w, 0.014, 0.014, 0.68, Vector3(0, 0.26, 0), BAMBOO)
			for y in [0.1, 0.25, 0.4, 0.55]:
				cy(w, 0.0155, 0.0155, 0.012, Vector3(0, y, 0), DARK)
			cy(w, 0.017, 0.017, 0.13, Vector3(0, 0, 0), Color("#8c2f2a"))
		"balisong":
			for x in [-0.011, 0.011]:
				bx(w, Vector3(0.013, 0.13, 0.016), Vector3(x, 0, 0), BRASS)
				bx(w, Vector3(0.015, 0.06, 0.018), Vector3(x, 0, 0), DARK)
			bx(w, Vector3(0.026, 0.10, 0.005), Vector3(0, 0.115, 0), STEEL)
			_point(w, 0.026, 0.045, 0.005, Vector3(0, 0.1875, 0), STEEL)
		"bolo":
			cy(w, 0.018, 0.015, 0.14, Vector3(0, 0, 0), WOOD)
			bx(w, Vector3(0.042, 0.17, 0.007), Vector3(0.004, 0.155, 0), STEEL)
			bx(w, Vector3(0.062, 0.16, 0.007), Vector3(0.012, 0.31, 0), STEEL)
			_point(w, 0.062, 0.08, 0.007, Vector3(0.012, 0.43, 0), STEEL)
			cy(w, 0.02, 0.02, 0.02, Vector3(0, 0.07, 0), BRASS)
		"sibat":
			cy(w, 0.015, 0.015, 1.6, Vector3(0, 0, 0), BAMBOO)
			for y in [-0.5, -0.2, 0.2, 0.5]:
				cy(w, 0.0175, 0.0175, 0.015, Vector3(0, y, 0), DARK)
			cy(w, 0.02, 0.02, 0.08, Vector3(0, 0.79, 0), Color("#cbb98d"))
			bx(w, Vector3(0.05, 0.12, 0.008), Vector3(0, 0.88, 0), STEEL)
			_point(w, 0.05, 0.13, 0.008, Vector3(0, 1.005, 0), STEEL)
		"kampilan":
			cy(w, 0.018, 0.016, 0.2, Vector3(0, -0.03, 0), DARK)
			bx(w, Vector3(0.075, 0.03, 0.02), Vector3(0.012, -0.15, 0), WOOD, Vector3(0, 0, 0.5))
			bx(w, Vector3(0.14, 0.025, 0.03), Vector3(0, 0.08, 0), WOOD)
			bx(w, Vector3(0.036, 0.35, 0.007), Vector3(0, 0.265, 0), STEEL)
			bx(w, Vector3(0.05, 0.3, 0.007), Vector3(0.005, 0.59, 0), STEEL)
			bx(w, Vector3(0.066, 0.12, 0.007), Vector3(0.011, 0.8, 0), STEEL)
			_point(w, 0.066, 0.07, 0.007, Vector3(0.011, 0.895, 0), STEEL)
			cy(w, 0.02, 0.0, 0.1, Vector3(-0.02, -0.21, 0), Color("#8c2f2a"))
		"tirador":
			cy(w, 0.012, 0.012, 0.13, Vector3(0, 0, 0), WOOD)
			for x in [-1.0, 1.0]:
				rod(w, Vector3(0, 0.06, 0), Vector3(x * 0.045, 0.14, 0), 0.011, WOOD)
				rod(w, Vector3(x * 0.045, 0.13, 0), Vector3(x * 0.012, 0.09, -0.15), 0.005, Color("#a8483f"))
			bx(w, Vector3(0.04, 0.025, 0.012), Vector3(0, 0.09, -0.155), DARK)
			ball(w, Vector3.ONE * 0.014, Vector3(0, 0.09, -0.145), Color("#77736a"))
		"sumpit":
			cy(w, 0.014, 0.014, 1.2, Vector3(0, 0, 0), BAMBOO, Vector3(PI * 0.5, 0, 0))
			for z in [-0.4, -0.1, 0.2, 0.5]:
				cy(w, 0.017, 0.017, 0.018, Vector3(0, 0, z), DARK, Vector3(PI * 0.5, 0, 0))
			cy(w, 0.022, 0.014, 0.05, Vector3(0, 0, -0.6), WOOD, Vector3(PI * 0.5, 0, 0))
		"paltik":
			gun(w, "paltik")
	return w


## The tip of a blade: a flat triangle.
func _point(parent: Node3D, wide: float, high: float, thick: float, at: Vector3, color: Color) -> void:
	var p := PrismMesh.new()
	p.size = Vector3(wide, high, thick)
	p.left_to_right = 0.8
	_add(parent, p, at, color)


func gun(parent: Node3D, id: String) -> Node3D:
	var w := Node3D.new()
	parent.add_child(w)
	var along := Vector3(PI * 0.5, 0, 0)
	if id == "rifle":
		cy(w, 0.011, 0.011, 0.55, Vector3(0, 0.03, 0.5), BLACK, along)
		bx(w, Vector3(0.04, 0.05, 0.42), Vector3(0, 0.005, 0.2), WOOD)
		bx(w, Vector3(0.036, 0.04, 0.2), Vector3(0, 0.035, 0.06), BLACK)
		bx(w, Vector3(0.04, 0.09, 0.26), Vector3(0, -0.035, -0.2), WOOD, Vector3(-0.2, 0, 0))
		bx(w, Vector3(0.028, 0.07, 0.05), Vector3(0, -0.045, 0.09), BLACK)
		rod(w, Vector3(0.02, 0.04, 0.02), Vector3(0.06, 0.03, 0.02), 0.006, STEEL)
		return w
	var home := id == "paltik"
	var body := Color("#6b6259") if home else BLACK
	bx(w, Vector3(0.028, 0.034, 0.18), Vector3(0, 0.045, 0.05), body)
	bx(w, Vector3(0.026, 0.02, 0.13), Vector3(0, 0.02, 0.03), body.darkened(0.2))
	bx(w, Vector3(0.028, 0.11, 0.045), Vector3(0, -0.025, -0.02), WOOD if home else body.lightened(0.08), Vector3(0.2, 0, 0))
	bx(w, Vector3(0.008, 0.008, 0.05), Vector3(0, -0.012, 0.04), body)
	cy(w, 0.009, 0.009, 0.03, Vector3(0, 0.047, 0.15), body.darkened(0.3), along)
	if home:  # a pipe barrel, tape round the grip, a revolver drum
		cy(w, 0.013, 0.013, 0.12, Vector3(0, 0.047, 0.17), Color("#8a7a68"), along)
		cy(w, 0.024, 0.024, 0.045, Vector3(0, 0.035, 0.035), RUSTY, along)
		bx(w, Vector3(0.031, 0.05, 0.049), Vector3(0, -0.035, -0.022), Color("#2f3b44"), Vector3(0.2, 0, 0))
	return w


const RUSTY := Color("#7a4a30")


func attach(g: Node3D, kind: String, on: String) -> void:
	var mark := Color("#e07a2a")
	var along := Vector3(PI * 0.5, 0, 0)
	match kind:
		"suppressor":
			cy(g, 0.022, 0.022, 0.15, Vector3(0, 0.047, 0.235), mark, along)
			for z in [0.18, 0.235, 0.29]:
				cy(g, 0.0235, 0.0235, 0.012, Vector3(0, 0.047, z), BLACK, along)
		"scope":
			cy(g, 0.018, 0.018, 0.2, Vector3(0, 0.095, 0.08), mark, along)
			cy(g, 0.026, 0.02, 0.05, Vector3(0, 0.095, 0.2), mark, along)
			cy(g, 0.022, 0.022, 0.03, Vector3(0, 0.095, -0.03), mark, along)
			for z in [0.03, 0.13]:
				bx(g, Vector3(0.012, 0.03, 0.015), Vector3(0, 0.068, z), BLACK)
		"magazine":
			bx(g, Vector3(0.024, 0.09, 0.036), Vector3(0, -0.115, -0.04), mark, Vector3(0.2, 0, 0))
		"light":
			cy(g, 0.012, 0.012, 0.07, Vector3(0, 0.0, 0.09), mark, along)
			cy(g, 0.013, 0.017, 0.02, Vector3(0, 0.0, 0.13), mark, along)
			cy(g, 0.014, 0.014, 0.004, Vector3(0, 0.0, 0.142), Color("#fff2b8"), along)
		"sling":
			var last := Vector3(0, -0.02, 0.36)
			for i in range(1, 9):
				var t := i / 8.0
				var p := Vector3(0, -0.02 - 0.05 * t - 0.13 * sin(t * PI), lerpf(0.36, -0.28, t))
				rod(g, last, p, 0.009, mark)
				last = p
