extends RefCounted
## What is worn over the body: hats, glasses, skirts, belts, bags and the weapon on the back.
## All of it goes into the torso or head mesh of character_model.gd (`m`), so a body stays 6 draw calls and
## the downed tint and the silhouette cover it too.

const CharData := preload("res://scripts/character_data.gd")
const TORSO_Y := 1.15  # height of the torso part; the heights here are from the ground
const HEAD_K := 0.86  # head accessories were drawn for a head this much bigger
const DOME_AT := Vector3(0, 0.056, -0.004)  # m: the middle of the rim of a cap or beanie, from the head's middle

const CAP := Color("#2e6f40")
const BEANIE := Color("#a83232")
const STRAW := Color("#b9964f")
const STRAW_DARK := Color("#7a5a30")
const POLICE := Color("#1f2740")
const WHITE := Color("#e6e3da")
const RED := Color("#a83232")
const GOLD := Color("#b8902f")
const METAL := Color("#aeb6ba")
const LEATHER := Color("#3b2a1e")
const CANVAS := Color("#8a6a45")
const BAG_BLUE := Color("#33404f")
const BAG_GREEN := Color("#3f6b52")
const BAG_RUST := Color("#a8563a")

## Weapons long enough to show on the back: id -> [shape, colour].
const SLUNG := {"pipe": ["blunt", Color("#7d8590")], "bat": ["blunt", Color("#b5834a")], "crowbar": ["blunt", Color("#8a2f2f")],
	"shovel": ["shovel", Color("#6e5b43")], "axe": ["axe", Color("#8d9098")], "machete": ["blade", Color("#9fb0a0")],
	"sword": ["blade", Color("#d8dce8")], "rifle": ["gun", Color("#5b4a38")], "shotgun": ["gun", Color("#44382c")],
	"golf_club": ["blunt", Color("#b4bac0")], "sledgehammer": ["axe", Color("#5d6166")], "pitchfork": ["shovel", Color("#8a5a3a")],
	"carbine": ["gun", Color("#3a3f38")],
	"assault_rifle": ["gun", Color("#33343a")], "compact_rifle": ["gun", Color("#44484e")], "military_rifle": ["gun", Color("#4a5240")],
	"improvised_rifle": ["gun", Color("#74462d")], "marksman_rifle": ["gun", Color("#5a5340")], "bolt_rifle": ["gun", Color("#7a5434")],
	"double_shotgun": ["gun", Color("#8a5a3a")], "pump_shotgun": ["gun", Color("#35363a")], "light_mg": ["gun", Color("#3a3f38")],
	"improvised_mg": ["gun", Color("#7f7060")], "crossbow": ["gun", Color("#7a5434")]}


# ---------------------------------------------------------------- shapes

## A box with flat faces. `at` is its middle.
static func box(m, st: SurfaceTool, at: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var w := size.x * 0.5 * sqrt(2.0)
	var d := size.z * 0.5 * sqrt(2.0)
	var h := size.y * 0.5
	st.set_smooth_group(-1)
	m._loft(st, [[-h, 0.0, 0.0, 0.0, color], [-h, w, d, 0.0, color], [h, w, d, 0.0, color], [h, 0.0, 0.0, 0.0, color]],
		4, 2.0, Transform3D(basis, at))
	st.set_smooth_group(0)


## A cylinder or cone along the y of `basis`: radius below, radius above.
static func tube(m, st: SurfaceTool, at: Vector3, r0: float, r1: float, long: float, color: Color, basis := Basis.IDENTITY, sides := 8) -> void:
	var h := long * 0.5
	st.set_smooth_group(-1)
	m._loft(st, [[-h, 0.0, 0.0, 0.0, color], [-h, r0, r0, 0.0, color], [h, r1, r1, 0.0, color], [h, 0.0, 0.0, 0.0, color]],
		sides, 2.0, Transform3D(basis, at))
	st.set_smooth_group(0)


# ---------------------------------------------------------------- head

## `at` and sizes are of the drawings; HEAD_K fits them to the head.
static func head(m, st: SurfaceTool, look: Dictionary) -> void:
	var k := HEAD_K
	var hat := str(look.get("hat", "none"))
	var painted := str(look.get("hat_color", ""))
	var straw := STRAW if painted == "" else Color(painted)
	var cap := CAP if painted == "" else Color(painted)
	var beanie := BEANIE if painted == "" else Color(painted)
	# the hats with no colour constant of their own
	var own: Color = Color(painted) if painted != "" else CharData.HAT_OWN.get(hat, Color.GRAY)
	match hat:
		"salakot":
			var dark := STRAW_DARK if painted == "" else straw.darkened(0.35)
			# the head ring, snug on the brow: what the cone sits on, so that it does not hang in the air
			m._loft(st, [[0.030, 0.0, 0.0, 0.0, dark], [0.030, 0.096, 0.107, 0.0, dark], [0.056, 0.098, 0.109, 0.0, dark],
				[0.056, 0.0, 0.0, 0.0, dark]], 14, 2.0)
			m._loft(st, [[0.050, 0.0, 0.0, 0.0, dark], [0.050, 0.262, 0.262, 0.0, dark], [0.063, 0.264, 0.264, 0.0, dark],
				[0.063, 0.250, 0.250, 0.0, straw], [0.205, 0.013, 0.013, 0.0, straw], [0.205, 0.0, 0.0, 0.0, straw]], 14, 2.0)
		"cap":
			_dome(m, st, cap, -0.17)
			_peak(m, st, cap, 0.0, Vector3(0, 0.068, 0.112))
			m._ball(st, Vector3(0, 0.146, -0.022), Vector3(0.012, 0.008, 0.012), cap.darkened(0.3), 6, 3)
		"beanie":
			_dome(m, st, beanie, -0.22)
			var tilt := Transform3D(Basis(Vector3.RIGHT, -0.22), DOME_AT)
			var cuff := beanie.darkened(0.3)
			m._loft(st, [[-0.014, 0.106, 0.118, 0.0, cuff], [-0.008, 0.111, 0.123, 0.0, cuff],
				[0.020, 0.108, 0.120, 0.0, cuff], [0.026, 0.102, 0.114, 0.0, cuff]], 10, 2.0, tilt)
		"cap_back":
			_dome(m, st, own, -0.10)
			_peak(m, st, own, PI, Vector3(0, 0.052, -0.118))
			m._ball(st, Vector3(0, 0.146, -0.012), Vector3(0.012, 0.008, 0.012), own.darkened(0.3), 6, 3)
			# the gap and strap of the back, now over the forehead
			box(m, st, Vector3(0, 0.060, 0.114), Vector3(0.050, 0.022, 0.006), own.darkened(0.55))
			box(m, st, Vector3(0, 0.050, 0.117), Vector3(0.056, 0.008, 0.006), own.lightened(0.1))
		"bandana":
			_dome(m, st, own, -0.12)
			var tilt := Transform3D(Basis(Vector3.RIGHT, -0.12), DOME_AT)
			var fold := own.darkened(0.25)
			m._loft(st, [[-0.014, 0.105, 0.117, 0.0, fold], [0.010, 0.104, 0.116, 0.0, fold]], 10, 2.0, tilt)
			for i in 9:  # the print
				var a := i * 2.4
				var y := 0.028 + 0.04 * fmod(i * 0.37, 1.0)
				var r := lerpf(0.100, 0.066, (y - 0.022) / 0.055)
				m._ball(st, tilt * Vector3(sin(a) * r, y, cos(a) * r * 1.12), Vector3.ONE * 0.004, own.lightened(0.5), 5, 3)
			# the knot at the back and its two ends
			m._ball(st, Vector3(0, 0.040, -0.125), Vector3(0.022, 0.018, 0.018), fold, 6, 4)
			for side in [-1.0, 1.0]:
				box(m, st, Vector3(side * 0.022, 0.002, -0.135), Vector3(0.026, 0.072, 0.008), own,
					Basis(Vector3.BACK, side * 0.4) * Basis(Vector3.RIGHT, 0.25))
		"bucket":
			var band := own.darkened(0.3)
			m._loft(st, [[0.052, 0.0, 0.0, 0.0, own], [0.052, 0.112, 0.124, 0.0, own], [0.138, 0.090, 0.100, 0.0, own],
				[0.152, 0.072, 0.080, 0.0, own.lightened(0.05)], [0.152, 0.0, 0.0, 0.0, own.lightened(0.05)]], 12, 2.0)
			m._loft(st, [[0.060, 0.114, 0.126, 0.0, band], [0.082, 0.109, 0.120, 0.0, band]], 12, 2.0)
			# the brim, sloping down all round
			m._loft(st, [[0.028, 0.0, 0.0, 0.0, band], [0.028, 0.160, 0.170, 0.0, band], [0.035, 0.162, 0.172, 0.0, own],
				[0.068, 0.110, 0.122, 0.0, own], [0.068, 0.0, 0.0, 0.0, own]], 12, 2.0)
		"buri":  # a farmer's woven hat: a round crown and a wide flat brim, worn at the edge
			var weave := own.darkened(0.18)
			m._loft(st, [[0.050, 0.0, 0.0, 0.0, weave], [0.050, 0.214, 0.214, 0.0, weave], [0.060, 0.222, 0.222, 0.0, own],
				[0.068, 0.165, 0.165, 0.0, own.darkened(0.08)], [0.072, 0.0, 0.0, 0.0, own]], 14, 2.0)
			m._loft(st, [[0.060, 0.0, 0.0, 0.0, own], [0.060, 0.112, 0.124, 0.0, own], [0.128, 0.104, 0.114, 0.0, weave],
				[0.160, 0.076, 0.084, 0.0, own], [0.172, 0.0, 0.0, 0.0, own]], 12, 2.0)
			m._loft(st, [[0.072, 0.115, 0.127, 0.0, LEATHER], [0.096, 0.112, 0.123, 0.0, LEATHER]], 12, 2.0)
			for i in 14:  # loose ends at the edge
				var a := TAU * (i + 0.3) / 14.0
				box(m, st, Vector3(sin(a) * 0.222, 0.056, cos(a) * 0.222), Vector3(0.010, 0.004, 0.030 + 0.016 * (i % 3)), weave,
					Basis(Vector3.UP, a))
		"hard_hat":
			var edge := own.darkened(0.25)
			m._loft(st, [[0.040, 0.0, 0.0, 0.0, edge], [0.040, 0.128, 0.142, 0.0, edge], [0.056, 0.128, 0.142, 0.0, own],
				[0.060, 0.112, 0.124, 0.0, own], [0.104, 0.102, 0.113, 0.0, own], [0.140, 0.076, 0.084, 0.0, own.lightened(0.05)],
				[0.160, 0.0, 0.0, 0.0, own.lightened(0.08)]], 12, 2.0)
			for p in [[0.100, 0.100, 0.9], [0.142, 0.058, 0.45], [0.159, 0.0, 0.0], [0.142, -0.058, -0.45], [0.100, -0.100, -0.9]]:
				box(m, st, Vector3(0, p[0], p[1]), Vector3(0.032, 0.012, 0.062), own.lightened(0.12), Basis(Vector3.RIGHT, p[2]))
		"helmet":  # the half helmet of a motorcycle rider
			var trim := Color("#18191d")
			m._loft(st, [[0.040, 0.0, 0.0, 0.0, trim], [0.040, 0.122, 0.136, 0.0, trim], [0.052, 0.128, 0.142, 0.0, own],
				[0.104, 0.120, 0.134, 0.0, own], [0.146, 0.092, 0.102, 0.0, own], [0.170, 0.046, 0.052, 0.0, own.lightened(0.08)],
				[0.176, 0.0, 0.0, 0.0, own.lightened(0.08)]], 14, 2.0)
			box(m, st, Vector3(0, 0.066, 0.146), Vector3(0.150, 0.012, 0.050), trim, Basis(Vector3.RIGHT, 0.2))  # the visor
			box(m, st, Vector3(0, 0.168, -0.004), Vector3(0.030, 0.012, 0.100), RED)  # a stripe
			for side in [-1.0, 1.0]:  # ear covers and the strap to under the chin
				box(m, st, Vector3(side * 0.108, 0.018, -0.022), Vector3(0.020, 0.070, 0.086), trim)
				_bar(m, st, Vector3(side * 0.108, -0.010, -0.004), Vector3(side * 0.062, -0.090, 0.050), 0.010, trim)
			_bar(m, st, Vector3(-0.062, -0.090, 0.050), Vector3(0.0, -0.118, 0.090), 0.010, trim)
			_bar(m, st, Vector3(0.062, -0.090, 0.050), Vector3(0.0, -0.118, 0.090), 0.010, trim)
		"nurse":
			box(m, st, Vector3(0, 0.15, 0.05) * k, Vector3(0.16, 0.05, 0.07) * k, WHITE)
			box(m, st, Vector3(0, 0.15, 0.087) * k, Vector3(0.04, 0.012, 0.006) * k, RED)
			box(m, st, Vector3(0, 0.15, 0.087) * k, Vector3(0.012, 0.04, 0.006) * k, RED)
		"police":
			tube(m, st, Vector3(0, 0.125, 0) * k, 0.125 * k, 0.155 * k, 0.06 * k, POLICE, Basis.IDENTITY, 10)
			box(m, st, Vector3(0, 0.095, 0.15) * k, Vector3(0.17, 0.012, 0.08) * k, Color("#18191d"), Basis(Vector3.RIGHT, 0.2))
			m._ball(st, Vector3(0, 0.125, 0.145) * k, Vector3(0.02, 0.022, 0.012) * k, GOLD, 6, 3)
	# the arms hug the head and go into the hair: wider than this they stick out like wings seen from the front
	_glasses(m, st, str(look.get("glasses", "none")), 0.088 if look.get("hair_style", "short") == "bald" else 0.091)


## The crown of a cap or beanie, over the skull and the pressed hair; `tilt` lifts its front off the brow.
## Its sizes are in metres, and it is closed underneath.
static func _dome(m, st: SurfaceTool, color: Color, tilt: float) -> void:
	var low := color.darkened(0.12)
	m._loft(st, [[-0.012, 0.0, 0.0, 0.0, low], [-0.012, 0.103, 0.115, 0.0, low], [0.022, 0.100, 0.112, 0.0, color],
		[0.052, 0.085, 0.095, 0.0, color], [0.077, 0.054, 0.060, 0.0, color], [0.090, 0.0, 0.0, 0.0, color]],
		10, 2.0, Transform3D(Basis(Vector3.RIGHT, tilt), DOME_AT))


## The peak of a cap at `at`, turned round the head by `turn`: rounded, and down a little at its far edge.
static func _peak(m, st: SurfaceTool, color: Color, turn: float, at: Vector3) -> void:
	var basis := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.16)
	m._loft(st, [[-0.004, 0.0, 0.0, 0.0, color.darkened(0.3)], [-0.004, 0.070, 0.074, 0.0, color.darkened(0.3)],
		[0.004, 0.070, 0.074, 0.0, color.darkened(0.15)], [0.004, 0.0, 0.0, 0.0, color.darkened(0.15)]],
		12, 2.0, Transform3D(basis, at))


## A lens facing forward: a flat disc, `wide` by `high` across.
static func _lens(m, st: SurfaceTool, at: Vector3, wide: float, high: float, color: Color) -> void:
	var flat := Basis(Vector3.RIGHT, PI * 0.5)  # a tube stands along y: lay it to look along z
	var shape := Basis.from_scale(Vector3(1.0, high / wide, 1.0)) * flat
	tube(m, st, at * HEAD_K, wide * 0.5 * HEAD_K, wide * 0.5 * HEAD_K, 0.006 * HEAD_K, color, shape, 12)


## A thin bar from `a` to `b`, in metres.
static func _bar(m, st: SurfaceTool, a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	box(m, st, (a + b) * 0.5, Vector3(thick, thick, a.distance_to(b) + thick * 0.5), color, Basis.looking_at(b - a))


## One arm: from the corner of the frame back along the head to the ear, with a hook down behind it.
static func _arm(m, st: SurfaceTool, side: float, corner: float, out: float, y: float, color: Color) -> void:
	var hinge := Vector3(side * corner, y, 0.105)
	var temple := Vector3(side * out, y, 0.050)
	var ear := Vector3(side * out, y - 0.002, -0.004)
	_bar(m, st, hinge, temple, 0.007, color)
	_bar(m, st, temple, ear, 0.007, color)
	_bar(m, st, ear, ear + Vector3(-side * 0.004, -0.026, -0.016), 0.007, color)


## A wraparound visor: one tinted band bent round the face in short flat pieces, lifted over the nose.
static func _visor(m, st: SurfaceTool, out: float) -> void:
	var tint := Color("#d2571f")
	var dark := Color("#18191d")
	var high := [0.020, 0.028, 0.034, 0.035, 0.026, 0.035, 0.034, 0.028, 0.020]  # from one side to the other
	var at := func(i: int) -> Vector3:
		var a := lerpf(-1.15, 1.15, float(i) / high.size())
		return Vector3(sin(a) * 0.092, 0.0, cos(a) * 0.108)
	for i in high.size():
		var from: Vector3 = at.call(i)
		var to: Vector3 = at.call(i + 1)
		var turn := Basis(Vector3.UP, atan2(from.z - to.z, to.x - from.x))
		var mid := (from + to) * 0.5
		var long := from.distance_to(to) + 0.002
		box(m, st, mid + Vector3(0, 0.035 - float(high[i]) * 0.5, 0), Vector3(long, high[i], 0.005), tint, turn)
		box(m, st, mid + Vector3(0, 0.037, 0), Vector3(long, 0.007, 0.007), dark, turn)
		if i == 2:  # a glint
			box(m, st, mid + Vector3(0, 0.026, 0) + turn.z * 0.003, Vector3(long * 0.7, 0.005, 0.002), tint.lightened(0.55), turn)
	for side in [-1.0, 1.0]:
		var end := Vector3(side * 0.084, 0.034, 0.044)
		var ear := Vector3(side * out, 0.028, -0.004)
		_bar(m, st, end, ear, 0.008, dark)
		_bar(m, st, ear, ear + Vector3(-side * 0.004, -0.026, -0.016), 0.007, dark)


static func _glasses(m, st: SurfaceTool, kind: String, out: float) -> void:
	if kind == "none":
		return
	var k := HEAD_K
	var dark := Color("#18191d")
	var frame := GOLD if kind == "aviator" else (METAL if kind == "round" else dark)
	var clear := Color("#9fc3d6")
	if kind == "sport":
		_visor(m, st, out)
		return
	box(m, st, Vector3(0, 0.028 if kind == "aviator" else 0.02, 0.122) * k, Vector3(0.03, 0.008, 0.008) * k, frame)
	for side in [-1.0, 1.0]:
		var x: float = side * 0.046
		var edge := 0.077  # the outer edge of a lens, where its arm starts
		var high := 0.02
		match kind:
			"glasses":
				box(m, st, Vector3(x, 0.02, 0.119) * k, Vector3(0.062, 0.042, 0.008) * k, dark)
				box(m, st, Vector3(x, 0.02, 0.123) * k, Vector3(0.044, 0.026, 0.006) * k, clear)
			"round":
				_lens(m, st, Vector3(x, 0.02, 0.121), 0.064, 0.064, frame)
				_lens(m, st, Vector3(x, 0.02, 0.124), 0.048, 0.048, clear)
				edge = 0.078
			"shades":
				box(m, st, Vector3(x, 0.022, 0.122) * k, Vector3(0.07, 0.042, 0.01) * k, dark)
				box(m, st, Vector3(x - 0.012, 0.031, 0.128) * k, Vector3(0.022, 0.007, 0.002) * k, Color("#6f7682"))  # a glint
				edge = 0.081
				high = 0.032
			"aviator":
				_lens(m, st, Vector3(x, 0.012, 0.121), 0.072, 0.064, frame)
				_lens(m, st, Vector3(x, 0.012, 0.125), 0.060, 0.052, Color("#2f4a3a"))
				edge = 0.080
		_arm(m, st, side, edge * k, out, high * k, frame)


# ---------------------------------------------------------------- torso

static func skirt(m, st: SurfaceTool, top: float, low: float, r_top: float, r_low: float, color: Color, xf: Transform3D) -> void:
	m._loft(st, [[low - TORSO_Y, r_low, r_low * 0.78, 0.0, color.darkened(0.15)], [low + 0.03 - TORSO_Y, r_low - 0.005, (r_low - 0.005) * 0.78, 0.0, color],
		[top - TORSO_Y, r_top, r_top * 0.78, 0.0, color]], 12, 2.0, xf)


## Over the clothes, by the rings of this torso (character_model._surface and _strap).
static func torso(m, st: SurfaceTool, rings: Array, look: Dictionary) -> void:
	var top: String = look["top_style"]
	# a zombie leans forward: its skirt hangs straight all the same
	var hang := Transform3D(Basis(Vector3.RIGHT, -m.pitch()), Vector3.ZERO)
	if top == "duster":
		var c := Color(str(look["top"]))
		skirt(m, st, 1.10, 0.44, 0.17, 0.27, c, hang)
		for k in 22:  # flowers
			var a := k * 2.4
			var y := 0.49 + 0.55 * fmod(k * 0.37, 1.0)
			var r := lerpf(0.272, 0.175, (y - 0.44) / 0.66)
			m._ball(st, hang * Vector3(sin(a) * r, y - TORSO_Y, cos(a) * r * 0.78), Vector3.ONE * 0.017,
				Color("#f0d9a0") if k % 2 == 0 else WHITE, 5, 3)
	elif look["legs_style"] == "school_skirt":
		var c := Color(str(look["legs"]))
		skirt(m, st, 1.0, 0.50, 0.19, 0.26, c, hang)
		for k in 12:  # pleats
			var a := TAU * k / 12.0
			var from := hang * Vector3(sin(a) * 0.193, 0.98 - TORSO_Y, cos(a) * 0.151)
			var to := hang * Vector3(sin(a) * 0.262, 0.51 - TORSO_Y, cos(a) * 0.205)
			tube(m, st, (from + to) * 0.5, 0.007, 0.007, from.distance_to(to), c.darkened(0.35),
				Basis(Quaternion(Vector3.UP, from.direction_to(to))), 4)
	if str(look.get("local", "")) == "vendor":  # an apron over a duster-like skirt
		skirt(m, st, 1.04, 0.52, 0.19, 0.25, Color("#7d5a6a"), hang)
		box(m, st, hang * Vector3(0, 0.82 - TORSO_Y, 0.205), Vector3(0.26, 0.46, 0.012), Color("#b9b39c"), hang.basis * Basis(Vector3.RIGHT, -0.1))
		m._ball(st, hang * Vector3(0.04, 0.82 - TORSO_Y, 0.225), Vector3(0.06, 0.08, 0.01), m.BLOOD, 6, 4)
	_belt(m, st, str(look.get("belt", "none")))
	_back(m, st, rings, str(look.get("back", "none")))
	_slung(m, st, str(look.get("slung", "none")), str(look.get("back", "none")))


static func _ring(m, st: SurfaceTool, y: float, high: float, w: float, d: float, color: Color) -> void:
	var at := y - TORSO_Y
	m._loft(st, [[at - high * 0.5, w, d, -0.003, color], [at + high * 0.5, w, d, -0.003, color]], m.SEGS, 2.5)


static func _belt(m, st: SurfaceTool, kind: String) -> void:
	match kind:
		"belt", "tool_belt":
			var c := LEATHER if kind == "belt" else CANVAS
			_ring(m, st, 0.935, 0.05, 0.188, 0.135, c)
			box(m, st, Vector3(0, 0.935 - TORSO_Y, 0.132), Vector3(0.055, 0.052, 0.016), GOLD)
			if kind == "tool_belt":
				for side in [-1.0, 1.0]:
					var at := Vector3(side * 0.15, 0.89 - TORSO_Y, 0.10)
					box(m, st, at, Vector3(0.11, 0.12, 0.06), c.darkened(0.25), Basis(Vector3.UP, side * 0.7))
					tube(m, st, at + Vector3(0, 0.09, 0), 0.014, 0.014, 0.10, RED)
		"belt_bag":
			_ring(m, st, 0.97, 0.03, 0.186, 0.133, Color("#26272b"))
			box(m, st, Vector3(0, 0.95 - TORSO_Y, 0.165), Vector3(0.21, 0.11, 0.075), BAG_BLUE)
			box(m, st, Vector3(0, 0.975 - TORSO_Y, 0.167), Vector3(0.18, 0.01, 0.078), METAL)


static func _back(m, st: SurfaceTool, rings: Array, kind: String) -> void:
	match kind:
		"sling":
			# across the body from the left shoulder to the right hip, front and back
			var pts := []  # up the front, over the shoulder and down the back
			var cols := []
			var c := CANVAS.darkened(0.35)
			for side in [1.0, -1.0]:
				for i in 11:
					var t: float = (i if side > 0.0 else 10 - i) / 10.0
					var x := lerpf(0.15, -0.095, t)
					var y := lerpf(0.98, 1.452, t) - TORSO_Y
					var off := Vector3(0, 0, side * 0.01)
					pts.append([m._surface(rings, y, x - 0.019, side) + off, m._surface(rings, y, x + 0.019, side) + off])
					cols.append([c, c])
				if side > 0.0:
					var top: float = m._shoulder(rings)
					pts.append([Vector3(-0.114, top, -0.012), Vector3(-0.076, top, -0.012)])
					cols.append([c, c])
			m._grid(st, pts, cols, false)
			box(m, st, Vector3(0.255, 0.88 - TORSO_Y, 0), Vector3(0.10, 0.23, 0.25), CANVAS)
			box(m, st, Vector3(0.258, 0.95 - TORSO_Y, 0), Vector3(0.106, 0.09, 0.256), CANVAS.darkened(0.2))
		"backpack", "hiking":
			var big := 1.0 if kind == "backpack" else 1.2
			var c := BAG_GREEN if kind == "backpack" else BAG_RUST
			var z := -0.125 - 0.075 * big
			box(m, st, Vector3(0, 0.04, z), Vector3(0.29, 0.40, 0.15) * big, c)
			box(m, st, Vector3(0, 0.04 - 0.10 * big, z - 0.095 * big), Vector3(0.23, 0.17, 0.05) * big, c.darkened(0.15))
			box(m, st, Vector3(0, 0.04 + 0.19 * big, z), Vector3(0.30, 0.06, 0.16) * big, c.darkened(0.3))
			if kind == "hiking":  # a bedroll on top
				tube(m, st, Vector3(0, 0.04 + 0.27 * big, z), 0.065, 0.065, 0.40, Color("#6d7a4a"), Basis(Vector3.BACK, PI * 0.5))
			for side in [-1.0, 1.0]:
				m._strap(st, rings, side * 0.095, 1.13 - TORSO_Y, 1.13 - TORSO_Y, 0.018, c.darkened(0.3), 0.008)


## A long weapon across the back, behind the bag if there is one.
static func _slung(m, st: SurfaceTool, id: String, back: String) -> void:
	if not SLUNG.has(id):
		return
	var z: float = -{"backpack": 0.32, "hiking": 0.37}.get(back, 0.16)
	var turn := Basis(Vector3.BACK, 0.6)
	var mid := Vector3(0, 0.03, z)
	var c: Color = SLUNG[id][1]
	match SLUNG[id][0]:
		"blunt":
			tube(m, st, mid, 0.02, 0.036, 0.75, c, turn)
			tube(m, st, mid + turn * Vector3(0, -0.33, 0), 0.025, 0.025, 0.16, LEATHER, turn)
		"shovel":
			tube(m, st, mid, 0.018, 0.018, 0.68, c, turn)
			box(m, st, mid + turn * Vector3(0, 0.38, 0), Vector3(0.14, 0.18, 0.025), Color("#7d8590"), turn)
		"axe":
			tube(m, st, mid, 0.02, 0.02, 0.66, Color("#8a5a3a"), turn)
			box(m, st, mid + turn * Vector3(0.07, 0.29, 0), Vector3(0.16, 0.12, 0.028), c, turn)
		"blade":
			box(m, st, mid + turn * Vector3(0, 0.08, 0), Vector3(0.05, 0.56, 0.014), c, turn)
			box(m, st, mid + turn * Vector3(0, -0.21, 0), Vector3(0.11, 0.022, 0.03), LEATHER, turn)
			tube(m, st, mid + turn * Vector3(0, -0.30, 0), 0.019, 0.019, 0.16, LEATHER, turn)
		"gun":
			tube(m, st, mid + turn * Vector3(0, 0.14, 0), 0.018, 0.016, 0.52, Color("#33343a"), turn)
			box(m, st, mid + turn * Vector3(0, -0.22, 0), Vector3(0.065, 0.30, 0.035), c, turn)
