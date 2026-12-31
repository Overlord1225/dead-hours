extends SceneTree
## Design mock-up of a Philippine subdivision street for the "street look" batch. Not used by the game: it draws one
## street with the game's roofs, camera angle and light, and saves build/screenshots/mockup_street_*.png.
## Usage: godot --path . --script res://tools/mockup_street.gd    (needs a window)

const SIZE := Vector2i(1600, 720)
const VIEWS := [["game", 11.0, Vector2(0, -2)], ["zoomout", 16.0, Vector2(0, -2)], ["wide", 52.0, Vector2(0, -4)]]  # name, view height m, look at (x,z)
const WALL_H := 2.7
const FRONT := 7.0  # |z| of the house fronts: 4 road + 0.35 gutter + 0.9 sidewalk + 1.75 setback
const LOT_LINE := 5.25
const BLOCK := 34.0  # m between street centres
const CROSS := [-26.0, -18.0]  # x of the side street, edge to edge

var Exterior: GDScript
var s  # Exterior.Shape
var stage: Node3D
var cam: Camera3D
var view := 0
var wait := 0
var booted := false


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_boot()
		return false
	wait += 1
	if wait < 20:
		return false
	var path := ProjectSettings.globalize_path("res://build/screenshots/mockup_street_%s.png" % VIEWS[view][0])
	var err := root.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])
	view += 1
	wait = 0
	if view >= VIEWS.size():
		return true
	_aim()
	return false


func _boot() -> void:
	Exterior = load("res://scripts/exterior.gd")
	DisplayServer.window_set_size(SIZE)
	root.msaa_3d = Viewport.MSAA_4X
	stage = Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.43, 0.43, 0.41)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.68, 0.66)
	env.ambient_light_energy = 0.82
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.72
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.95, 0.45, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = false  # the game's default
	stage.add_child(sun)
	s = Exterior.Shape.new()
	_ground()
	_side_street()
	_blocks()
	_street_life()
	stage.add_child(s.node("Street"))
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.rotation = Vector3(-0.6155, PI / 4.0, 0.0)
	cam.far = 600.0
	stage.add_child(cam)
	cam.current = true
	_aim()


func _aim() -> void:
	cam.size = VIEWS[view][1]
	var look: Vector2 = VIEWS[view][2]
	cam.position = Vector3(look.x, 0.0, look.y) + cam.basis.z * 200.0


func _box(x: float, z: float, w: float, d: float, y0: float, h: float, color: Color) -> void:
	s.box(Rect2(x, z, w, d), y0, y0 + h, color)


func _rnd(a: int, b: int, n: int) -> int:
	return posmod(hash("%d/%d" % [a, b]), n)


func _ground() -> void:
	var concrete := Color(0.6, 0.59, 0.55)
	_box(-70, -70, 140, 140, -0.5, 0.5, Color(0.36, 0.35, 0.3))  # yards and lots: bare concrete and soil
	for zc in [-BLOCK, 0.0, BLOCK]:  # streets, one block apart
		_box(-70, zc - 4.0, 140, 8.0, 0.0, 0.03, concrete)
		for i in range(-23, 24):  # slab joints and cracks
			_box(i * 3.0, zc - 4.0, 0.07, 8.0, 0.03, 0.004, concrete.darkened(0.28))
			if _rnd(i, int(zc), 4) == 0:
				_box(i * 3.0 + 0.6, zc - 2.4 + _rnd(i, 2, 3), 1.5, 0.05, 0.03, 0.004, concrete.darkened(0.4))
		_box(-70, zc - 0.04, 140, 0.08, 0.031, 0.004, concrete.darkened(0.28))
		for side in [-1.0, 1.0]:
			var g: float = zc + side * 4.0 - (0.35 if side < 0 else 0.0)
			_box(-70, g, 140, 0.35, 0.0, 0.035, Color(0.2, 0.2, 0.19))  # open gutter
			for i in range(-46, 46, 2):
				_box(i * 1.5, g + 0.02, 0.5, 0.31, 0.035, 0.02, concrete.darkened(0.15))  # drain covers
			var w: float = zc + side * 4.35 - (0.9 if side < 0 else 0.0)
			_box(-70, w, 140, 0.9, 0.0, 0.12, concrete.lightened(0.08))  # sidewalk


## Rows of houses on both sides of each street.
func _side_street() -> void:
	_box(CROSS[0] + 1.0, -70, CROSS[1] - CROSS[0] - 2.0, 140, 0.0, 0.04, Color(0.6, 0.59, 0.55))


func _blocks() -> void:
	# [street z, side the houses stand on (-1: north of it), front faces the camera]
	var rows := [[-BLOCK, -1.0], [-BLOCK, 1.0], [0.0, -1.0], [0.0, 1.0], [BLOCK, -1.0], [BLOCK, 1.0]]
	for r in rows.size():
		var zc: float = rows[r][0]
		var side: float = rows[r][1]
		var x := -44
		var i := 0
		while x < 40:
			var w: int = 9 if x < CROSS[0] else [8, 9, 8, 9, 8, 10][_rnd(r, i, 6)]
			if x < CROSS[1] and x + w > CROSS[0]:
				x = int(CROSS[1])
				continue
			_lot(r, i, x, w, zc, side)
			x += w
			i += 1


func _lot(r: int, i: int, lot_x: int, lot_w: int, zc: float, side: float) -> void:
	var x := lot_x + 1  # 2 m between houses: eaves stay apart and the player can walk round the back
	var w := lot_w - 2
	var near := side < 0.0  # its front is the +z face, the one the camera sees
	var front: float = zc + side * FRONT
	var line: float = zc + side * LOT_LINE
	var deep := 8
	var zi := int(floor(front - deep if side < 0 else front))
	var kind := _rnd(r, i + 100, 10)
	var shop := r == 2 and i == 4
	var two := kind >= 7 and not shop
	var walls: Array = [Color(0.86, 0.8, 0.66), Color(0.62, 0.76, 0.78), Color(0.83, 0.62, 0.55),
		Color(0.72, 0.8, 0.6), Color(0.88, 0.89, 0.87), Color(0.9, 0.75, 0.42), Color(0.76, 0.7, 0.8)]
	var wall: Color = walls[_rnd(r, i + 200, walls.size())].lerp(Color(0.36, 0.32, 0.25), 0.2 + _rnd(r, i, 4) * 0.06)
	var z0: float = front - deep if side < 0 else front
	var h: float = WALL_H * (2 if two else 1)
	_box(x + 0.04, z0, w - 0.08, deep, 0.0, h, wall)
	# roof from the game, so the mock-up matches what can be built
	var look: String = "sari_sari" if shop else ["rowhouse_econ", "rowhouse_social", "duplex", "bungalow"][_rnd(r, i + 300, 4)]
	var b := {"full": Rect2i(x, zi, w, deep), "kind": "store" if shop else "house", "id": "m%d_%d" % [r, i],
		"look": "rowhouse_social" if two and look == "bungalow" else look, "doors": []}
	stage.add_child(Exterior.roof(b, b["full"], WALL_H if two else 0.0))
	if not near:
		_box(x + 0.5, front - 0.06, 1.0, 0.06, 0.0, 2.1, Color(0.36, 0.22, 0.13))  # its front door, on its own street
		return
	# front face: door, windows with grilles
	_box(x + 0.5, front, 1.0, 0.06, 0.0, 2.1, Color(0.16, 0.3, 0.3) if _rnd(r, i, 2) == 0 else Color(0.36, 0.22, 0.13))
	for floor_n in (2 if two else 1):
		var from := 1.8 if floor_n == 0 else 0.6
		_window(x + from, front, minf(2.2, w - from - 0.5), floor_n * WALL_H + 0.9, _rnd(r, i + floor_n, 6) == 0)
	if two:
		_box(x + 0.04, front, w - 0.08, 0.12, WALL_H - 0.05, 0.15, wall.darkened(0.25))
	if shop:
		_box(x + 1.7, front + 0.02, 2.8, 0.08, 0.95, 1.3, Color(0.12, 0.1, 0.09))  # counter window
		_box(x + 1.7, front + 0.02, 2.8, 0.45, 0.9, 0.08, Color(0.42, 0.29, 0.17))
		for k in 11:
			var c: Color = [Color(0.7, 0.2, 0.15), Color(0.9, 0.72, 0.2), Color(0.2, 0.4, 0.65), Color(0.25, 0.5, 0.3)][k % 4]
			_box(x + 1.85 + k * 0.23, front + 0.11, 0.15, 0.04, 1.55 + (k % 3) * 0.18, 0.3, c)  # hanging sachets
		_box(x + 2.0, front + 0.6, 1.6, 0.35, 0.0, 0.45, Color(0.42, 0.29, 0.17))  # bench
		return
	# front boundary: a wall with a steel gate, or a grille fence, or an open front
	var style := _rnd(r, i + 400, 6)
	var yard := line - 0.15
	if style == 5:
		_plants(r, i, x, w, front)
		return
	var gate_w := 2.4
	var gx := x + 0.3
	var rest := x + 0.3 + gate_w
	var back := zc + side * (FRONT + deep + 4.0)  # fence between back yards
	_box(lot_x, back, lot_w, 0.12, 0.0, 1.5, Color(0.55, 0.54, 0.5))
	_box(x - 1.0, front, 0.16, yard - front + 0.15, 0.0, 1.5, Color(0.55, 0.54, 0.5))
	if style < 3:  # hollow block wall, painted
		_box(rest, yard, x + w - rest, 0.15, 0.0, 1.5, wall.darkened(0.12))
		_box(rest, yard - 0.02, x + w - rest, 0.19, 1.5, 0.08, Color(0.6, 0.59, 0.55))
	else:  # low wall with a grille on top
		_box(rest, yard, x + w - rest, 0.15, 0.0, 0.6, Color(0.55, 0.54, 0.5))
		_bars(rest, yard + 0.04, x + w - rest, 0.6, 0.9, Color(0.18, 0.18, 0.2))
	for px in [gx - 0.2, gx + gate_w]:
		_box(px, yard - 0.05, 0.22, 0.25, 0.0, 1.85, Color(0.5, 0.49, 0.45))
	var steel: Color = [Color(0.14, 0.14, 0.16), Color(0.45, 0.16, 0.13), Color(0.14, 0.3, 0.22), Color(0.2, 0.28, 0.45)][_rnd(r, i + 500, 4)]
	if _rnd(r, i + 600, 6) == 0:  # left open
		_box(gx, yard - gate_w * 0.5, 0.07, gate_w * 0.5, 0.05, 1.55, steel)
	else:
		_box(gx, yard + 0.03, gate_w, 0.06, 0.05, 0.6, steel)
		_bars(gx, yard + 0.05, gate_w, 0.65, 0.95, steel)
	if style == 1 and w >= 5:  # carport roof over the yard
		var sheet := Color(0.54, 0.56, 0.58)
		for k in int(gate_w / 0.35):
			_box(gx + k * 0.35, front, 0.35, yard - front, 2.45 - (k % 2) * 0.03, 0.06, sheet.darkened(0.14 * (k % 2)))
		for px in [gx, gx + gate_w - 0.08]:
			_box(px, yard - 0.1, 0.08, 0.08, 0.0, 2.45, Color(0.18, 0.18, 0.2))
	else:
		_plants(r, i, x + w - 1.8, 1.8, front)


func _window(x: float, z: float, w: float, y: float, boarded: bool) -> void:
	_box(x, z, w, 0.04, y, 1.2, Color(0.13, 0.17, 0.2))
	if boarded:
		for k in 3:
			_box(x - 0.1, z + 0.05, w + 0.2, 0.05, y + 0.12 + k * 0.4, 0.22, Color(0.45, 0.32, 0.18))
		return
	_bars(x, z + 0.07, w, y, 1.2, Color(0.78, 0.78, 0.74))
	_box(x - 0.08, z, w + 0.16, 0.16, y - 0.08, 0.08, Color(0.6, 0.59, 0.55))


## Upright bars with a rail at the top and the bottom.
func _bars(x: float, z: float, w: float, y: float, h: float, color: Color) -> void:
	for k in int(w / 0.22) + 1:
		_box(x + k * 0.22, z, 0.04, 0.04, y, h, color)
	_box(x, z, w, 0.05, y + h - 0.05, 0.05, color)
	_box(x, z, w, 0.05, y, 0.05, color)


func _plants(r: int, i: int, x: float, w: float, front: float) -> void:
	for k in int(w / 0.5):
		if _rnd(r * 50 + i, k, 3) == 0:
			continue
		var at := Vector2(x + 0.25 + k * 0.5, front + 0.45)
		var pot: Color = [Color(0.6, 0.3, 0.18), Color(0.25, 0.3, 0.4), Color(0.7, 0.68, 0.6)][k % 3]
		_box(at.x - 0.14, at.y - 0.14, 0.28, 0.28, 0.0, 0.3, pot)
		_box(at.x - 0.2, at.y - 0.2, 0.4, 0.4, 0.3, 0.2 + 0.12 * _rnd(i, k, 3), Color(0.2, 0.38, 0.16))


func _street_life() -> void:
	var wood := Color(0.34, 0.27, 0.2)
	var wire := Color(0.07, 0.07, 0.07)
	for zc in [-BLOCK, 0.0, BLOCK]:
		var z: float = zc - 4.9
		for i in range(-4, 5):
			var x: float = i * 11.0 - 3.0
			_box(x, z, 0.28, 0.28, 0.0, 6.6, Color(0.5, 0.49, 0.45))
			_box(x + 0.02, z - 0.6, 0.12, 1.5, 6.2, 0.12, wood)
			if i % 2 == 0:
				_box(x - 0.1, z + 0.3, 0.45, 0.45, 5.2, 0.7, Color(0.54, 0.56, 0.58))  # transformer
		for k in 4:  # bundles of wires
			_box(-50, z - 0.55 + k * 0.4, 100, 0.025, 6.3 - (k % 2) * 0.3, 0.025, wire)
		_box(-50, z + 0.1, 100, 0.04, 5.0, 0.04, wire)
	_tricycle(Vector2(5.0, -3.0))
	_tricycle(Vector2(-19.0, 1.0))
	_jeepney(Vector2(8.0, 0.8))
	_player(Vector2(0.5, 0.4))
	for i in range(-18, 18):  # litter and leaves
		var at := Vector2(i * 2.1 + _rnd(i, 9, 3), -3.8 + _rnd(i, 10, 76) * 0.1)
		_box(at.x, at.y, 0.18, 0.14, 0.035, 0.03, [Color(0.75, 0.74, 0.68), Color(0.35, 0.3, 0.15), Color(0.6, 0.2, 0.15)][_rnd(i, 11, 3)])
	_decay()
	for x in [-12.0, 2.0, 17.0, -27.0]:
		for zc in [-BLOCK * 0.5, BLOCK * 0.5]:  # trees in the back yards
			Exterior.tree(s, Vector2(x + _rnd(int(x), int(zc), 4), zc))


## Months after the outbreak: weeds along the gutters, dirt, blood, rubbish bags.
func _decay() -> void:
	for i in 420:
		var x: float = -40.0 + _rnd(i, 20, 800) * 0.1
		var zc: float = [-BLOCK, 0.0, BLOCK][i % 3]
		var edge: float = [-3.95, 3.95, -3.6, 3.6, -5.0][_rnd(i, 21, 5)]
		var h := 0.08 + _rnd(i, 22, 4) * 0.07
		_box(x, zc + edge, 0.1 + _rnd(i, 23, 3) * 0.08, 0.1, 0.03, h, Color(0.3, 0.36, 0.14).lerp(Color(0.45, 0.38, 0.18), _rnd(i, 24, 10) * 0.1))
	for i in 130:
		var at := Vector2(-30.0 + _rnd(i, 30, 600) * 0.1, -3.8 + _rnd(i, 31, 76) * 0.1)
		var size := 0.2 + _rnd(i, 32, 6) * 0.12
		var color: Color = Color(0.27, 0.05, 0.04) if _rnd(i, 33, 12) == 0 else Color(0.42, 0.39, 0.32)
		_box(at.x, at.y, size, size * 0.6, 0.034, 0.002 + _rnd(i, 34, 4) * 0.001, color)
	for at in [Vector2(-8.0, -5.0), Vector2(3.6, -5.0), Vector2(13.0, -5.0), Vector2(-3.0, 4.4)]:
		for k in 4:
			_box(at.x + k * 0.3, at.y + (k % 2) * 0.12, 0.34, 0.34, 0.1, 0.3 + (k % 3) * 0.08,
				Color(0.1, 0.1, 0.1) if k % 3 != 1 else Color(0.5, 0.5, 0.45))


func _wheel(x: float, z: float, size: float) -> void:
	_box(x, z, size, 0.2, 0.0, size, Color(0.06, 0.06, 0.06))


## A motorcycle with a roofed sidecar.
func _tricycle(at: Vector2) -> void:
	var paint := Color(0.2, 0.36, 0.62)
	var chrome := Color(0.7, 0.71, 0.72)
	_wheel(at.x, at.y, 0.5)
	_wheel(at.x + 1.3, at.y, 0.5)
	_wheel(at.x + 0.35, at.y + 1.05, 0.45)
	_box(at.x + 0.3, at.y - 0.02, 1.1, 0.25, 0.4, 0.3, Color(0.45, 0.16, 0.13))
	_box(at.x + 1.35, at.y - 0.15, 0.08, 0.5, 0.95, 0.08, chrome)
	_box(at.x, at.y + 0.35, 1.7, 0.85, 0.3, 0.55, paint)  # sidecar
	_box(at.x, at.y + 0.35, 1.7, 0.85, 0.85, 0.06, chrome)
	for px in [0.05, 1.55]:
		_box(at.x + px, at.y + 1.12, 0.08, 0.08, 0.85, 0.75, chrome)
		_box(at.x + px, at.y + 0.35, 0.08, 0.08, 0.85, 0.75, chrome)
	_box(at.x - 0.1, at.y - 0.1, 1.9, 1.4, 1.6, 0.1, Color(0.9, 0.72, 0.2))


func _jeepney(at: Vector2) -> void:
	var chrome := Color(0.72, 0.73, 0.74)
	for dx in [0.3, 3.7]:
		for dz in [-0.05, 1.55]:
			_wheel(at.x + dx, at.y + dz, 0.7)
	_box(at.x, at.y, 3.4, 1.75, 0.45, 0.8, chrome)  # passenger body
	_box(at.x, at.y, 3.4, 1.75, 1.25, 0.12, Color(0.66, 0.2, 0.15))
	for k in 6:
		_box(at.x + k * 0.66, at.y + 1.69, 0.08, 0.06, 1.37, 0.65, chrome)
		_box(at.x + k * 0.66, at.y, 0.08, 0.06, 1.37, 0.65, chrome)
	_box(at.x - 0.15, at.y - 0.1, 4.6, 1.95, 2.02, 0.16, Color(0.9, 0.72, 0.2))  # roof
	_box(at.x + 3.4, at.y, 0.9, 1.75, 0.45, 1.57, Color(0.66, 0.2, 0.15))  # cab
	_box(at.x + 4.3, at.y + 0.2, 0.85, 1.35, 0.45, 0.65, chrome)  # hood
	_box(at.x, at.y + 1.73, 4.3, 0.04, 0.7, 0.18, Color(0.17, 0.45, 0.45))


## The game's own character model, for scale.
func _player(at: Vector2) -> void:
	var m = load("res://scripts/character_model.gd").new()
	stage.add_child(m)
	m.setup(Color("#4a78c2"), Color("#35384f"))
	m.dress(load("res://scripts/character_data.gd").sanitize({"gender": "male", "hair_style": "short", "top": "#4a78c2"}))
	m.position = Vector3(at.x, 0.03, at.y)
	m.rotation.y = 0.6
