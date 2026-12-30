extends "res://scripts/character_model.gd"
## PROTOTYPE, not used by the game: three rounder looks for the character, drawn by tools/render_characters.gd.
## It keeps the parts of character_model.gd (_torso, _head, _arm_l, _leg_l and so on), so the walk cycle, the
## stances, the zombie arms, the downed tint and the silhouette all run unchanged.
## Every part is one mesh with its colours in the vertices, so a body is 6 draw calls whatever it wears.
## Meshes are cached by look and shared between bodies. Zombie colours must come from a small set for that to pay off.

const STYLES := ["rounded", "natural", "stylised"]
const DARK := Color(0.13, 0.12, 0.12)
const SOLE := Color(0.62, 0.6, 0.56)
const BLOOD := Color(0.3, 0.05, 0.04)

## segs: sides of a body or head, limb: sides of a limb, shoulder and hip: height of the arm and leg pivots,
## arm and leg: length, head: size of the head and its height, wide: body width, thick: limb width,
## hand and shoe: size, sleeve: share of the arm covered.
const SHAPE := {
	"rounded": {"segs": 8, "limb": 6, "shoulder": 1.40, "hip": 0.86, "arm": 0.62, "head": 1.22, "head_y": 1.64,
		"wide": 1.06, "thick": 1.12, "hand": 1.0, "shoe": 1.0, "sleeve": 0.76, "face": false},
	"natural": {"segs": 14, "limb": 8, "shoulder": 1.415, "hip": 0.90, "arm": 0.64, "head": 1.1, "head_y": 1.635,
		"wide": 1.0, "thick": 1.0, "hand": 1.0, "shoe": 1.0, "sleeve": 0.36, "face": true},
	"stylised": {"segs": 14, "limb": 8, "shoulder": 1.22, "hip": 0.70, "arm": 0.56, "head": 1.86, "head_y": 1.565,
		"wide": 1.10, "thick": 1.28, "hand": 1.5, "shoe": 1.38, "sleeve": 0.40, "face": true},
}

## y, half width, half depth, z offset; chin to crown of a head 0.24 m tall
const HEAD := [
	[-0.120, 0.020, 0.022, 0.046], [-0.110, 0.040, 0.044, 0.036], [-0.085, 0.056, 0.067, 0.018],
	[-0.045, 0.067, 0.084, 0.007], [0.0, 0.075, 0.094, 0.0], [0.045, 0.079, 0.099, -0.004],
	[0.080, 0.071, 0.088, -0.008], [0.105, 0.049, 0.060, -0.010], [0.120, 0.0, 0.0, -0.010],
]
const HEAD_ROUND := [
	[-0.115, 0.0, 0.0, 0.012], [-0.105, 0.040, 0.045, 0.010], [-0.075, 0.064, 0.072, 0.006], [-0.03, 0.079, 0.090, 0.002],
	[0.02, 0.084, 0.095, 0.0], [0.065, 0.075, 0.084, 0.0], [0.100, 0.048, 0.054, 0.0], [0.115, 0.0, 0.0, 0.0],
]

static var _meshes := {}

var style := "natural"
var variant := 0  # which tears, stains and hair a zombie has

var _p: Dictionary
var _top := Color.WHITE
var _legs := Color.WHITE
var _skin := SKIN
var _gender := "male"
var _hair_style := "short"
var _hair_color := Color(0.1, 0.08, 0.06)


static func _mat(color: Color) -> StandardMaterial3D:
	var key := "v" + color.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		_mats[key] = m
	return _mats[key]


func setup(top: Color, legs: Color, skin: Color = SKIN, zombie: bool = false) -> void:
	_p = SHAPE[style]
	_zombie = zombie
	_top = top
	_legs = legs
	_skin = skin
	if zombie:
		_hair_style = ["short", "bald", "long", "buzz"][variant % 4]
		_gender = "female" if variant % 4 == 2 else "male"
	_torso = _part(self, Vector3(0, 1.15, 0))
	_head = _part(self, Vector3(0, _p["head_y"], 0))
	_arm_l = _pivot(_arm_meshes)
	_arm_r = _pivot(_arm_meshes)
	_leg_l = _pivot(_leg_meshes)
	_leg_r = _pivot(_leg_meshes)
	_refresh()
	if zombie:
		_arm_l.rotation.x = -1.4
		_arm_r.rotation.x = -1.4
		_torso.rotation.x = 0.12
		_head.position.z = 0.06
		_head.rotation = Vector3(0.12, 0.0, [0.12, -0.16, 0.2, -0.08][variant % 4])


func apply_look(gender: String, hair_style: String, hair_color: Color, skin: Color) -> void:
	if _torso == null:
		return
	_gender = gender
	_hair_style = hair_style
	_hair_color = hair_color
	_skin = skin
	_refresh()


func set_outfit(top: Color, legs: Color) -> void:
	if _torso == null:
		return
	_top = top
	_legs = legs
	_refresh()


func triangles() -> int:
	var n := 0
	for m in [_torso, _head] + _arm_meshes + _leg_meshes:
		n += m.mesh.get_faces().size() / 3
	return n


func _part(parent: Node3D, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.position = pos
	m.material_override = _mat(Color.WHITE)
	parent.add_child(m)
	return m


func _pivot(into: Array) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	into.append(_part(n, Vector3.ZERO))
	return n


func _refresh() -> void:
	var female := _gender == "female"
	var ax := (0.164 if female else 0.188) * float(_p["wide"])
	var lx := (0.080 if female else 0.086) * float(_p["wide"])
	_arm_l.position = Vector3(-ax, _p["shoulder"], 0)
	_arm_r.position = Vector3(ax, _p["shoulder"], 0)
	_leg_l.position = Vector3(-lx, _p["hip"], 0)
	_leg_r.position = Vector3(lx, _p["hip"], 0)
	var z := variant if _zombie else -1
	_torso.mesh = _cached(["torso", _gender, _top, _legs, z], _build_torso)
	_head.mesh = _cached(["head", _gender, _hair_style, _hair_color, _skin, z], _build_head)
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		_arm_meshes[side].mesh = _cached(["arm", side, _gender, _top, _skin, z], _build_arm.bind(s))
		_leg_meshes[side].mesh = _cached(["leg", side, _gender, _legs, _skin, z], _build_leg.bind(s))


func _cached(key: Array, build: Callable) -> Mesh:
	var k := style + str(key)
	if not _meshes.has(k):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		build.call(st)
		st.generate_normals()
		st.index()
		_meshes[k] = st.commit()
	return _meshes[k]


# ---------------------------------------------------------------- shapes

func _tri(st: SurfaceTool, p: Array, c: Array) -> void:
	if (p[1] - p[0]).cross(p[2] - p[0]).length_squared() < 1e-13:
		return
	for i in 3:
		st.set_color(c[i])
		st.add_vertex(p[i])


## A grid of points, rows bottom to top and columns anticlockwise seen from above; `closed` joins the last column to the first.
func _grid(st: SurfaceTool, pts: Array, cols: Array, closed := true) -> void:
	for j in pts.size() - 1:
		var n: int = pts[j].size()
		for i in (n if closed else n - 1):
			var k := (i + 1) % n
			_tri(st, [pts[j][i], pts[j + 1][i], pts[j + 1][k]], [cols[j][i], cols[j + 1][i], cols[j + 1][k]])
			_tri(st, [pts[j][i], pts[j + 1][k], pts[j][k]], [cols[j][i], cols[j + 1][k], cols[j][k]])


## Rings [y, half width, half depth, z offset, colour, ragged m, x offset] bottom to top. `square` over 2 flattens the sides.
func _loft(st: SurfaceTool, rings: Array, segs: int, square := 2.0, xf := Transform3D.IDENTITY, stains: Array = []) -> void:
	var pts := []
	var cols := []
	for r in rings:
		var row := []
		var crow := []
		for i in segs:
			var a := TAU * (i + 0.5) / segs
			var s := sin(a)
			var c := cos(a)
			var rag: float = r[5] * (1.0 if i % 2 == 0 else -0.6) * (0.6 + 0.4 * sin(i * 2.3 + variant)) if r.size() > 5 else 0.0
			var v := Vector3(signf(s) * pow(absf(s), 2.0 / square) * r[1], r[0] + rag, signf(c) * pow(absf(c), 2.0 / square) * r[2] + r[3])
			if r.size() > 6:
				v.x += r[6]
			var col: Color = r[4]
			for stain in stains:
				var d: float = v.distance_to(stain[0]) / stain[1]
				col = col.lerp(BLOOD, clampf(1.5 - 1.5 * d, 0.0, 0.85))
			row.append(xf * v)
			crow.append(col)
		pts.append(row)
		cols.append(crow)
	_grid(st, pts, cols)


func _ball(st: SurfaceTool, at: Vector3, r: Vector3, color: Color, segs := 6, rows := 4, basis := Basis.IDENTITY) -> void:
	var rings := []
	for j in rows + 1:
		var a := PI * j / rows
		rings.append([-cos(a) * r.y, sin(a) * r.x, sin(a) * r.z, 0.0, color])
	_loft(st, rings, segs, 2.0, Transform3D(basis, at))


## Half the width of the neck in metres.
func _neck() -> float:
	return (0.048 if _gender == "female" else 0.055) * float(_p["head"]) * (0.78 if style == "stylised" else 1.0)


func _build_torso(st: SurfaceTool) -> void:
	var w: float = _p["wide"]
	var female := _gender == "female"
	var t := _top
	var low := t.darkened(0.22)
	var hem := t.darkened(0.12)
	var l := _legs.darkened(0.06)
	var hip: float = _p["hip"]
	var sh: float = _p["shoulder"]
	# heights run from the hip joint (0) to the shoulder joint (1)
	var neck := _neck() / w
	var body := [
		[-0.10, 0.060, 0.060, 0.0, l], [-0.02, 0.140, 0.098, -0.004, l], [0.10, 0.158, 0.106, -0.004, l],
		[0.06, 0.160, 0.108, -0.004, low], [0.06, 0.172, 0.120, -0.004, hem], [0.11, 0.173, 0.121, -0.004, hem],
		[0.30, 0.161, 0.112, 0.0, t], [0.50, 0.160, 0.111, 0.004, t], [0.74, 0.186, 0.124, 0.006, t],
		[0.90, 0.200, 0.116, 0.0, t], [1.02, 0.172, 0.092, -0.008, t.lightened(0.04)], [1.10, 0.112, 0.074, -0.012, t.lightened(0.04)],
		[1.12, neck + 0.014, neck + 0.010, -0.010, hem], [1.155, neck + 0.006, neck + 0.006, -0.012, hem], [1.155, neck - 0.012, neck - 0.012, -0.012, low],
	]
	if female:
		body[6] = [0.30, 0.142, 0.102, 0.0, t]
		body[7] = [0.50, 0.134, 0.098, 0.002, t]
		body[8] = [0.74, 0.160, 0.128, 0.016, t]
		body[9] = [0.90, 0.176, 0.112, 0.004, t]
		body[10] = [1.02, 0.150, 0.086, -0.008, t.lightened(0.04)]
		body[11] = [1.10, 0.100, 0.070, -0.012, t.lightened(0.04)]
	if _zombie:
		body[4].append(0.03)
	var rings := []
	for r in body:
		var ring: Array = r.duplicate()
		ring[0] = lerpf(hip, sh, r[0]) - 1.15
		ring[1] = r[1] * w
		ring[2] = r[2] * w
		rings.append(ring)
	var stains := []
	if _zombie:
		stains = [[Vector3(0.05, 0.12, 0.13), 0.17], [Vector3(-0.12, -0.10, 0.10), 0.11]] if variant % 2 == 0 else [[Vector3(-0.06, 0.02, 0.13), 0.20], [Vector3(0.12, 0.2, -0.08), 0.12]]
	_loft(st, rings, _p["segs"], 2.5, Transform3D.IDENTITY, stains)


func _build_arm(st: SurfaceTool, side: float) -> void:
	var k: float = _p["thick"] * (0.88 if _gender == "female" else 1.0)
	var h: float = _p["hand"]
	var len: float = _p["arm"]
	var sleeve: float = _p["sleeve"]
	if _zombie and side > 0.0 and variant % 2 == 1:
		sleeve *= 0.6
	var t := _top
	var s := _skin
	var wrist := -len + 0.135 * h  # the hand is 0.135 m at size 1
	# along the bare arm: share of the way to the wrist, half thickness, forward bend
	var arm := [[1.0, 0.028, 0.040], [0.80, 0.036, 0.024], [0.62, 0.041, 0.010], [0.50, 0.038, 0.0], [0.30, 0.046, 0.0]]
	var rings := []
	var hz := 0.042
	rings.append_array([
		[wrist - 0.135 * h, 0.0, 0.0, hz + 0.030 * h, s], [wrist - 0.128 * h, 0.012 * h, 0.022 * h, hz + 0.028 * h, s.darkened(0.12)],
		[wrist - 0.095 * h, 0.019 * h, 0.036 * h, hz + 0.018 * h, s.darkened(0.05)], [wrist - 0.055 * h, 0.022 * h, 0.040 * h, hz + 0.008 * h, s],
		[wrist - 0.02 * h, 0.021 * h, 0.030 * h, hz, s],
	])
	for a in arm:
		if a[0] > sleeve + 0.03:
			rings.append([wrist * a[0], a[1] * k, a[1] * k * 1.04, a[2], s])
	var cuff: Color = t.darkened(0.14)
	var cr := (0.052 if sleeve < 0.6 else 0.042) * k
	var bend := maxf(0.0, (sleeve - 0.5) * 0.09)
	var rag := 0.028 if _zombie else 0.0
	rings.append([wrist * sleeve + 0.012, cr * 0.72, cr * 0.72, bend, s.darkened(0.35)])
	rings.append([wrist * sleeve, cr, cr * 1.05, bend, cuff, rag])
	rings.append([wrist * sleeve + 0.03, cr, cr * 1.05, bend, cuff])
	if sleeve >= 0.6:
		rings.append([wrist * 0.50, 0.047 * k, 0.049 * k, 0.0, t])
	rings.append_array([
		[wrist * 0.18, 0.054 * k, 0.058 * k, 0.0, t], [-0.005, 0.056 * k, 0.062 * k, -0.002, t],
		[0.024, 0.046 * k, 0.052 * k, -0.004, t.lightened(0.04)], [0.046, 0.0, 0.0, -0.006, t.lightened(0.04)],
	])
	# the shoulder leans into the body and the elbow stands off it
	for ring in rings:
		while ring.size() < 6:
			ring.append(0.0)
		var y: float = ring[0]
		ring.append(side * (0.034 * smoothstep(0.0, 0.3, -y) - 0.030 * smoothstep(-0.03, 0.054, y)))
	var stains := [[Vector3(side * 0.034, -len, 0.05), 0.17]] if _zombie else []
	_loft(st, rings, _p["limb"], 2.0, Transform3D.IDENTITY, stains)
	_ball(st, Vector3(side * (0.034 - 0.012 * h), wrist - 0.052 * h, hz + 0.042 * h), Vector3(0.012, 0.034, 0.013) * h,
		s.lerp(BLOOD, 0.6) if _zombie else s, 5, 3, Basis(Vector3.RIGHT, -0.5))


func _build_leg(st: SurfaceTool, side: float) -> void:
	var k: float = _p["thick"] * (0.93 if _gender == "female" else 1.0)
	var f: float = _p["shoe"]
	var g: float = -_p["hip"]
	var l := _legs
	var shoe := DARK if style != "stylised" else Color(0.24, 0.17, 0.13)
	var hem := l.darkened(0.2)
	var bare := _zombie and (variant % 2 == 0) == (side > 0.0)  # one trouser leg is torn at the knee
	var rings := [
		[g, 0.0, 0.0, 0.035 * f, SOLE.darkened(0.4)], [g, 0.043 * f, 0.118 * f, 0.036 * f, SOLE.darkened(0.3)],
		[g + 0.026 * f, 0.047 * f, 0.124 * f, 0.037 * f, SOLE], [g + 0.026 * f, 0.046 * f, 0.122 * f, 0.037 * f, shoe],
		[g + 0.056 * f, 0.044 * f, 0.108 * f, 0.026 * f, shoe], [g + 0.080 * f, 0.041 * f, 0.075 * f, 0.004 * f, shoe.lightened(0.06)],
		[g + 0.110 * f, 0.040 * f, 0.050 * f, -0.010, shoe],
	]
	if bare:
		rings.append_array([
			[g + 0.13 * f, 0.036 * k, 0.038 * k, -0.010, _skin.darkened(0.15)], [g * 0.66, 0.049 * k, 0.053 * k, -0.014, _skin],
			[g * 0.55, 0.044 * k, 0.048 * k, -0.002, _skin.darkened(0.3)], [g * 0.56, 0.060 * k, 0.064 * k, 0.0, hem, 0.045],
		])
	else:
		rings.append_array([
			[g + 0.100 * f, 0.040 * k, 0.044 * k, -0.010, hem.darkened(0.4)], [g + 0.085 * f, 0.055 * k, 0.062 * k, -0.006, hem],
			[g * 0.80, 0.054 * k, 0.060 * k, -0.010, l.darkened(0.06)], [g * 0.64, 0.060 * k, 0.067 * k, -0.012, l],
		])
	rings.append_array([
		[g * 0.47, 0.062 * k, 0.067 * k, 0.004, l], [g * 0.24, 0.074 * k, 0.082 * k, 0.004, l],
		[g * 0.05, 0.081 * k, 0.092 * k, -0.002, l.darkened(0.05)], [0.05, 0.062 * k, 0.076 * k, -0.004, l.darkened(0.15)], [0.075, 0.0, 0.0, 0.0, l],
	])
	var stains := [[Vector3(0.0, g * 0.52, 0.06), 0.13]] if bare else []
	_loft(st, rings, _p["limb"], 2.3, Transform3D(Basis(Vector3.UP, side * 0.12), Vector3.ZERO), stains)


# ---------------------------------------------------------------- head and hair

func _head_rings() -> Array:
	return HEAD_ROUND if style == "rounded" else HEAD


## A point of the skull at height y in direction a (0 is the face).
func _skull(y: float, a: float) -> Vector3:
	var h := _head_rings()
	for i in h.size() - 1:
		if y <= h[i + 1][0]:
			var t := clampf(inverse_lerp(h[i][0], h[i + 1][0], y), 0.0, 1.0)
			if h[i + 1][1] == 0.0 or h[i][1] == 0.0:  # round over the poles
				t = 1.0 - sqrt(1.0 - t) if h[i + 1][1] == 0.0 else sqrt(t)
			return Vector3(sin(a) * lerpf(h[i][1], h[i + 1][1], t), y, cos(a) * lerpf(h[i][2], h[i + 1][2], t) + lerpf(h[i][3], h[i + 1][3], t))
	return Vector3(0, y, h[-1][3])


func _build_head(st: SurfaceTool) -> void:
	var k: float = _p["head"]
	var s := _skin
	var xf := Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO)
	var female := _gender == "female"
	var rings := []
	for r in _head_rings():
		var jaw := 0.92 if female and r[0] < -0.02 else 1.0
		rings.append([r[0], r[1] * jaw, r[2], r[3], s.darkened(0.10) if r[0] < -0.1 else s])
	_loft(st, rings, _p["segs"], 2.15, xf, [[Vector3(0.0, -0.085, 0.09), 0.055]] if _zombie else [])
	# the neck runs down into the collar
	var neck := _neck() / k
	var base: float = (lerpf(_p["hip"], _p["shoulder"], 1.09) - float(_p["head_y"])) / k
	var back := -0.012 / k
	_loft(st, [[base, neck, neck, back, s.darkened(0.25)], [-0.10, neck, neck, back, s.darkened(0.25)], [-0.05, neck, neck, back, s.darkened(0.2)]], 8, 2.0, xf)
	for side in [-1.0, 1.0]:
		_ball(st, xf * Vector3(side * (0.077 if style != "rounded" else 0.083), -0.008, -0.004), Vector3(0.010, 0.026, 0.016) * k, s.darkened(0.08), 5, 3)
	if _p["face"]:
		var big := 1.25 if style == "stylised" else 1.0
		_loft(st, [[-0.040, 0.0, 0.0, 0.088, s], [-0.034, 0.014, 0.022, 0.090, s.darkened(0.06)], [0.012, 0.007, 0.010, 0.090, s], [0.022, 0.0, 0.0, 0.090, s]], 5, 2.0, xf)
		var eye := Color(0.09, 0.07, 0.06) if not _zombie else Color(0.75, 0.72, 0.5)
		for side in [-1.0, 1.0]:
			var a: float = side * 0.40
			var turn := Basis(Vector3.UP, a)
			if _zombie:  # a sunken socket round a pale eye
				_ball(st, xf * _skull(0.004, a), Vector3(0.018, 0.015, 0.005) * k * big, s.darkened(0.6), 6, 4, turn)
			_ball(st, xf * _skull(0.004, a), Vector3(0.0105, 0.0095, 0.007) * k * big, eye, 6, 4, turn)
			_ball(st, xf * _skull(0.028, a), Vector3(0.020, 0.005, 0.007) * k, _hair_color.lerp(s, 0.25), 5, 3, turn * Basis(Vector3.BACK, side * -0.12))
		_ball(st, xf * (_skull(-0.066, 0.0) + Vector3(0, 0, -0.002)), Vector3(0.022, 0.0045, 0.006) * k, s.lerp(Color(0.45, 0.16, 0.14), 0.6), 6, 3)
	_build_hair(st, xf)


func _build_hair(st: SurfaceTool, xf: Transform3D) -> void:
	if _hair_style == "bald":
		return
	var c := _hair_color
	var thick := 0.018
	var front := 0.068  # height of the hairline over the brow, at the temple and at the nape
	var temple := -0.012
	var nape := -0.075
	match _hair_style:
		"buzz":
			thick = 0.010
			temple = 0.015
			nape = -0.055
			c = c.lerp(_skin, 0.22)
		"long":
			thick = 0.020
			front = 0.074
		"bun":
			thick = 0.013
			front = 0.076
			temple = 0.0
	_cap(st, xf, c, thick, front, temple, nape)
	if _hair_style == "long":
		_curtain(st, xf, c, thick)
	elif _hair_style == "bun":
		_ball(st, xf * Vector3(0, 0.112, -0.112), Vector3(0.046, 0.044, 0.044) * float(_p["head"]), c.lightened(0.07), 8, 5)
		_ball(st, xf * Vector3(0, 0.092, -0.088), Vector3(0.034, 0.034, 0.034) * float(_p["head"]), DARK, 6, 4)


func _hairline(a: float, front: float, temple: float, nape: float) -> float:
	var d := absf(wrapf(a, -PI, PI))
	if d < 0.75:
		return front - 0.012 * d
	if d < 1.2:
		return lerpf(front - 0.009, temple, smoothstep(0.75, 1.2, d))
	return lerpf(temple, nape, smoothstep(1.55, 2.3, d))


## The hair on the skull: a shell that starts at the hairline. Lifted a little to one side over the brow.
func _cap(st: SurfaceTool, xf: Transform3D, c: Color, thick: float, front: float, temple: float, nape: float) -> void:
	var segs: int = _p["segs"] if _hair_style == "buzz" else _p["segs"] + 4
	var rows := 6
	var pts := []
	var cols := []
	for j in rows + 1:
		var row := []
		var crow := []
		for i in segs:
			var a := TAU * (i + 0.5) / segs
			var low := _hairline(a, front, temple, nape)
			if thick > 0.01 and cos(a) > 0.3:  # an uneven fringe, higher at the parting
				low += (0.007 if i % 2 == 0 else -0.007) + 0.012 * sin(a * 1.6 + 0.4)
			var t := maxf(0.0, float(j - 1) / (rows - 1))
			var y := lerpf(low, 0.120 if style != "rounded" else 0.115, sin(t * PI * 0.5))
			var v := _skull(y, a)
			var out := (v - Vector3(0, 0.0, -0.004)).normalized()
			var th := 0.0 if j == 0 else thick
			if j > 0 and thick > 0.01:
				var face := maxf(0.0, cos(a))
				th += 0.012 * face * (1.0 - t) * (0.7 + 0.5 * sin(a + 0.6))  # a fringe
				if j < rows:
					th += 0.004 * (1.0 if i % 2 == 0 else -1.0)  # locks
			row.append(xf * (v + out * th - Vector3(0, 0.002 if j == 0 else 0.0, 0)))
			crow.append(c.darkened(0.25 * (1.0 - t)).lightened(0.05 * t + (0.04 if i % 2 == 0 else 0.0)) if j > 0 else c.darkened(0.4))
		pts.append(row)
		cols.append(crow)
	_grid(st, pts, cols)


## Long hair: a curtain with an inside, from ear to ear behind the head and down on the shoulders.
func _curtain(st: SurfaceTool, xf: Transform3D, c: Color, thick: float) -> void:
	var n := 11
	var levels := [0.045, 0.0, -0.06, -0.13, -0.19, -0.225]
	var flare := [1.0, 1.05, 1.07, 1.07, 1.0, 0.86]
	var pts := []
	var cols := []
	for inside in 2:
		for q in levels.size():
			var j: int = levels.size() - 1 - q if inside == 0 else q
			var row := []
			var crow := []
			for i in n:
				var a := lerpf(1.32, TAU - 1.32, float(i) / (n - 1))
				var edge := i == 0 or i == n - 1
				var v := _skull(0.045, a)
				var r := Vector3(v.x, 0, v.z)
				r += r.normalized() * thick
				r *= flare[j]
				if inside == 1:
					r -= r.normalized() * (0.0 if edge else 0.022)
				r.y = levels[j] + (0.03 if edge and j > 2 else 0.0)
				row.append(xf * r)
				crow.append(c.darkened(0.45 if inside == 1 else 0.05 * j + (0.06 if i % 2 == 0 else 0.0)))
			pts.append(row)
			cols.append(crow)
	pts.append(pts[0])
	cols.append(cols[0])
	_grid(st, pts, cols, false)
