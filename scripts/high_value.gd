extends RefCounted
## What marks a high-value zone in the world: its broken fence, barriers, signs, abandoned vehicles, tents and water
## tank. Where each stands is in map.json "high_value" (tools/high_value.py); this only draws the ones of a chunk and
## says which are solid. No nodes but the signs' words and the tents, outside the tree, so a worker thread may call it.

const Exterior := preload("res://scripts/exterior.gd")
const TENT := preload("res://scripts/tent.gd")

const STEEL := Color("#6d6f6a")
const RUST := Color("#7a4a2c")
const SAND := Color("#8f8260")
const YELLOW := Color("#d0a52c")
const BLACK := Color("#1e1d1b")
const WHITE := Color("#c9c7bc")
const RED := Color("#8f2a24")
const BLUE := Color("#26395c")
const GLASS := Color("#2b3438")
const CANVAS := Color("#77795a")
# The way out of the zone from a side (map.json "d": the side at z min, x min, z max, x max).
const OUT := [Vector2.UP, Vector2.LEFT, Vector2.DOWN, Vector2.RIGHT]


## Draws into `s` the things of `zones` that stand in `area`. Returns {"solids": [{at, yaw, size}], "labels": [Label3D]}.
static func build(s: Exterior.Shape, zones: Array, area: Rect2) -> Dictionary:
	var out := {"solids": [], "labels": []}
	for zone in zones:
		for thing in zone["things"]:
			var at := Vector2(thing["x"], thing["z"])
			if area.has_point(at):
				_thing(s, str(thing["k"]), at, int(thing["d"]), out)
	return out


## u runs along the thing and v across it. For what stands on the perimeter, v points out of the zone.
static func _thing(s: Exterior.Shape, kind: String, at: Vector2, d: int, out: Dictionary) -> void:
	var placed := kind in ["ambulance", "police", "tent", "water_tank"]  # d: lying along x (0) or z (1)
	var n: Vector2 = (Vector2.DOWN if d == 0 else Vector2.RIGHT) if placed else OUT[d]
	var t := Vector2(n.y, -n.x).abs()
	var box := func(u0: float, v0: float, u1: float, v1: float, y0: float, y1: float, color: Color) -> void:
		s.box(Rect2(at + t * u0 + n * v0, Vector2.ZERO).expand(at + t * u1 + n * v1), y0, y1, color)
	var solid := func(u: float, v: float, wide: float, deep: float, high: float) -> void:
		var one := Exterior._solid(at + t * u + n * v, t.abs() * wide + n.abs() * deep, high)
		one["zone"] = true  # no wreck here (Exterior.ruin)
		out["solids"].append(one)
	match kind:
		"fence":
			for u in [-2.0, -0.04]:
				box.call(u, -0.06, u + 0.1, 0.06, 0.0, 2.1, STEEL)
			for y in [0.35, 1.1, 1.85]:
				box.call(-2.0, -0.025, 2.0, 0.025, y, y + 0.06, STEEL)
			for i in 11:
				var u := -1.85 + i * 0.36
				box.call(u, -0.02, u + 0.035, 0.02, 0.2, 1.95 if i % 4 != 2 else 1.3, RUST if i % 3 == 0 else STEEL)
			solid.call(0.0, 0.0, 4.0, 0.25, 2.0)
		"fence_lean":  # pushed half over: the rails step down and out
			box.call(-2.0, -0.06, -1.9, 0.06, 0.0, 2.1, STEEL)
			for i in 6:
				var u := -1.9 + i * 0.65
				var high := 1.8 - i * 0.24
				box.call(u, i * 0.06, u + 0.66, i * 0.06 + 0.05, high, high + 0.06, RUST)
				box.call(u, i * 0.06, u + 0.66, i * 0.06 + 0.05, high * 0.45, high * 0.45 + 0.06, STEEL)
				box.call(u + 0.3, i * 0.06, u + 0.34, i * 0.06 + 0.04, 0.0, high, STEEL)
			solid.call(0.0, 0.15, 4.0, 0.4, 1.2)
		"fence_down":  # flat on the ground, walked over
			for v in [0.15, 0.85, 1.55]:
				box.call(-1.85, v, 1.75, v + 0.06, 0.02, 0.07, RUST)
			for i in 9:
				var u := -1.75 + i * 0.42
				box.call(u, 0.1, u + 0.04, 1.65 if i % 3 != 1 else 1.2, 0.02, 0.06, STEEL)
			box.call(1.9, -0.06, 2.0, 0.06, 0.0, 0.5, STEEL)  # the stump of its post
		"sandbags":
			for row in 3:
				var count := 5 - row
				for i in count:
					var u := (i - count * 0.5) * 0.66
					box.call(u + 0.02, -0.28, u + 0.64, 0.28, row * 0.24, row * 0.24 + 0.22, SAND.darkened(0.06 * ((i + row) % 3)))
			solid.call(0.0, 0.0, 3.3, 0.6, 0.75)
		"barrier":
			for u in [-0.85, 0.75]:
				box.call(u, -0.3, u + 0.1, 0.3, 0.0, 0.12, BLACK)
				box.call(u, -0.05, u + 0.1, 0.05, 0.1, 1.15, BLACK)
			for y in [0.55, 0.92]:
				for i in 6:
					box.call(-1.0 + i / 3.0, -0.06, -1.0 + (i + 1) / 3.0, 0.08, y, y + 0.22, YELLOW if i % 2 == 0 else BLACK)
			solid.call(0.0, 0.0, 2.0, 0.4, 1.1)
		"sign":
			for u in [-0.65, 0.6]:
				box.call(u, -0.04, u + 0.06, 0.04, 0.0, 1.9, STEEL)
			box.call(-0.85, 0.03, 0.85, 0.08, 0.95, 1.95, YELLOW)
			for i in 8:  # a hazard strip under the words
				box.call(-0.85 + i * 0.2125, 0.08, -0.85 + (i + 1) * 0.2125, 0.09, 0.95, 1.1, BLACK if i % 2 == 0 else YELLOW)
			var label := Label3D.new()
			label.text = "QUARANTINE\nBAWAL PUMASOK"
			label.font_size = 64
			label.outline_size = 0
			label.pixel_size = 0.21 / 64.0
			label.modulate = BLACK
			label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
			label.double_sided = false
			var p := at + n * 0.1
			label.position = Vector3(p.x, 1.53, p.y)
			label.rotation.y = atan2(n.x, n.y)
			out["labels"].append(label)
			solid.call(0.0, 0.0, 1.5, 0.2, 1.9)
		"ambulance", "police":
			var body := WHITE if kind == "ambulance" else BLUE
			var high := 2.2 if kind == "ambulance" else 1.5
			for u in [-1.6, 1.4]:
				for v in [-1.08, 0.86]:
					box.call(u - 0.4, v, u + 0.4, v + 0.22, 0.0, 0.7, BLACK)
			box.call(-2.4, -1.0, 1.2, 1.0, 0.45, high, body)  # the back
			box.call(1.2, -1.0, 2.4, 1.0, 0.45, 1.15, body if kind == "ambulance" else WHITE)  # the front
			box.call(1.2, -0.92, 1.85, 0.92, 1.15, 1.7 if kind == "ambulance" else 1.45, GLASS)
			for v in [-1.02, 1.0]:
				box.call(-2.4, v, 2.4, v + 0.02, 0.85, 1.05, RED if kind == "ambulance" else WHITE)
			if kind == "ambulance":
				box.call(-1.3, -0.2, -0.1, 0.2, high, high + 0.03, RED)  # the cross on the roof
				box.call(-0.9, -0.6, -0.5, 0.6, high, high + 0.03, RED)
				box.call(-3.1, -1.05, -2.4, -0.99, 0.5, 2.1, WHITE)  # a back door left open
			box.call(0.6, -0.7, 0.95, 0.7, high, high + 0.16, BLACK)  # the dead light bar
			box.call(0.62, -0.68, 0.93, -0.05, high + 0.02, high + 0.19, RED)
			box.call(0.62, 0.05, 0.93, 0.68, high + 0.02, high + 0.19, BLUE.lightened(0.25))
			solid.call(0.0, 0.0, 4.8, 2.1, high)
		"tent":
			out["labels"].append(_tent(at, t, n))
			# Canvas at the back and the sides; the flap end is open, to anyone who walks or shambles in.
			solid.call(-1.85, 0.0, 0.14, 3.5, 2.0)
			for v in [-1.68, 1.68]:
				solid.call(0.0, v, 3.7, 0.14, 1.2)
		"water_tank":
			for u in [-1.6, 1.6]:
				for v in [-1.6, 1.6]:
					box.call(u - 0.14, v - 0.14, u + 0.14, v + 0.14, 0.0, 10.0, STEEL)
					solid.call(u, v, 0.4, 0.4, 3.0)
			for y in [3.2, 6.4, 9.7]:
				for v in [-1.65, 1.57]:
					box.call(-1.6, v, 1.6, v + 0.08, y, y + 0.14, RUST)
					box.call(v, -1.6, v + 0.08, 1.6, y, y + 0.14, RUST)
			for i in 30:  # the ladder
				box.call(-0.3, 1.7, 0.3, 1.74, 0.3 + i * 0.32, 0.34 + i * 0.32, STEEL)
			for u in [-0.34, 0.3]:
				box.call(u, 1.68, u + 0.04, 1.76, 0.0, 10.0, STEEL)
			Exterior._drum(s, at, 10.0, 10.5, 2.5, RUST)
			Exterior._drum(s, at, 10.5, 11.6, 2.4, WHITE)
			for i in 2:
				Exterior._drum(s, at, 11.6 + i * 0.35, 11.95 + i * 0.35, 2.43, YELLOW if i == 0 else BLACK)
			Exterior._drum(s, at, 12.3, 13.3, 2.4, WHITE)
			Exterior._drum(s, at, 13.3, 13.7, 2.0, RUST)
			Exterior._drum(s, at, 13.7, 14.1, 1.1, RUST.darkened(0.2))


## A worn ridge tent, open at the +u end, its ridge and walls sagging between the poles. A node of its own, so that
## it can turn see-through round a player inside (tent.gd).
static func _tent(at: Vector2, t: Vector2, n: Vector2) -> MeshInstance3D:
	var s := Exterior.Shape.new()
	var at3 := func(u: float, v: float, y: float) -> Vector3:
		var p := at + t * u + n * v
		return Vector3(p.x, y, p.y)
	var side := Vector3(n.x, 0.0, n.y)
	var front := Vector3(t.x, 0.0, t.y)
	var line := func(a: Vector3, b: Vector3, thick: float, color: Color) -> void:
		var along := (b - a).normalized()
		var x := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized() * thick
		var y := along.cross(x).normalized() * thick
		for w: Vector3 in [x, y, -x, -y]:
			var o := Vector3(-w.z, 0.0, w.x) if w.y == 0.0 else w.cross(along)
			s.quad(a + w + o, b + w + o, b + w - o, a + w - o, color, w)
	# Across one side, from the peg line to the ridge: [v, y, how much of the sag it takes].
	var rows := [[1.78, 0.02, 0.0], [1.68, 0.5, 0.3], [0.98, 1.22, 1.0], [0.42, 1.78, 0.8], [0.0, 2.25, 0.7]]
	var stations := [[-1.85, 0.0], [-1.23, 0.75], [-0.62, 1.0], [0.0, 0.45], [0.62, 1.0], [1.23, 0.75], [1.85, 0.0]]
	var point := func(i: int, k: int, sgn: float) -> Vector3:
		var sag: float = stations[i][1] * rows[k][2]
		return at3.call(stations[i][0], sgn * (rows[k][0] - sag * 0.1), rows[k][1] - sag * 0.17)
	for sgn: float in [-1.0, 1.0]:
		for i in stations.size() - 1:
			for k in rows.size() - 1:
				var tone := CANVAS.darkened([0.24, 0.07, 0.0, 0.05][k] + 0.035 * ((i * 3 + k) % 3))
				s.quad(point.call(i, k, sgn), point.call(i + 1, k, sgn), point.call(i + 1, k + 1, sgn), point.call(i, k + 1, sgn), tone, side * sgn + Vector3.UP)
		for i in stations.size() - 1:  # the ridge seam
			line.call(point.call(i, 4, sgn), point.call(i + 1, 4, sgn), 0.022, CANVAS.darkened(0.4))
		for i in [0, stations.size() - 1]:  # the seams down the ends
			for k in rows.size() - 1:
				line.call(point.call(i, k, sgn), point.call(i, k + 1, sgn), 0.018, CANVAS.darkened(0.35))
		for k in rows.size() - 1:  # the back gable
			s.tri(point.call(0, k, sgn), point.call(0, k + 1, sgn), at3.call(-1.85, 0.0, 0.02), CANVAS.darkened(0.14 + 0.03 * (k % 2)), -front)
		# Guy lines from the eaves and the ridge to pegs.
		for i in [0, 3, 6]:
			var from: Vector3 = point.call(i, 1, sgn)
			var peg: Vector3 = at3.call(stations[i][0] * 1.12, sgn * 2.35, 0.0)
			line.call(from, peg, 0.012, SAND)
			line.call(peg, peg + Vector3(0, 0.18, 0) + side * sgn * 0.07, 0.03, RUST)
	# The front: one flap hangs half shut, the other is tied back.
	s.tri(at3.call(1.85, -1.78, 0.02), point.call(6, 2, -1.0), at3.call(1.85, -0.75, 0.02), CANVAS.darkened(0.12), front)
	s.tri(at3.call(1.85, -0.75, 0.02), point.call(6, 2, -1.0), point.call(6, 4, -1.0), CANVAS.darkened(0.06), front)
	s.tri(point.call(6, 4, 1.0), point.call(6, 2, 1.0), at3.call(2.35, 1.72, 0.65), CANVAS.darkened(0.2), front + side)
	s.tri(point.call(6, 2, 1.0), at3.call(1.85, 1.78, 0.02), at3.call(2.35, 1.72, 0.65), CANVAS.darkened(0.26), front + side)
	line.call(at3.call(2.35, 1.72, 0.65), point.call(6, 1, 1.0), 0.02, SAND)
	for u: float in [-1.85, 1.85]:  # poles and the ridge lines
		var top: Vector3 = at3.call(u, 0.0, 2.38)
		line.call(at3.call(u, 0.0, 0.0), top, 0.035, STEEL)
		var peg: Vector3 = at3.call(u * 1.55, 0.0, 0.0)
		line.call(top, peg, 0.012, SAND)
		line.call(peg, peg + Vector3(0, 0.18, 0), 0.03, RUST)
	# A red cross and two patches, lying on the canvas.
	var lay := func(u0: float, u1: float, low: float, high: float, lift: float, color: Color) -> void:
		var on := func(u: float, h: float) -> Vector3:  # h: 0 at the row 2 height, 1 at row 3
			var i := 0
			while i < stations.size() - 2 and u > stations[i + 1][0]:
				i += 1
			var f: float = (u - stations[i][0]) / (stations[i + 1][0] - stations[i][0])
			var a: Vector3 = (point.call(i, 2, 1.0) as Vector3).lerp(point.call(i + 1, 2, 1.0), f)
			var b: Vector3 = (point.call(i, 3, 1.0) as Vector3).lerp(point.call(i + 1, 3, 1.0), f)
			return a.lerp(b, h) + (side + Vector3.UP).normalized() * lift
		s.quad(on.call(u0, low), on.call(u1, low), on.call(u1, high), on.call(u0, high), color, side + Vector3.UP)
	lay.call(-0.55, 0.55, -0.1, 0.95, 0.03, WHITE.darkened(0.08))
	lay.call(-0.14, 0.14, 0.02, 0.83, 0.045, RED)
	lay.call(-0.43, 0.43, 0.28, 0.57, 0.046, RED)
	lay.call(-1.55, -1.1, -0.35, 0.05, 0.03, SAND.darkened(0.25))
	lay.call(0.95, 1.4, 0.45, 0.8, 0.03, CANVAS.darkened(0.3))
	s.quad(at3.call(-1.8, -1.65, 0.015), at3.call(1.8, -1.65, 0.015), at3.call(1.8, 1.65, 0.015), at3.call(-1.8, 1.65, 0.015), Color("#43422f"), Vector3.UP)
	var node := s.node("Tent") as MeshInstance3D
	node.set_script(TENT)
	node.inside = Rect2(at + t * -1.85 + n * -1.7, Vector2.ZERO).expand(at + t * 1.95 + n * 1.7)
	return node
