extends RefCounted
## Street lights and the things of a Filipino street, placed beside the roads of one chunk from its plan when the chunk
## is built: nothing of it is in the map files or a save. All of it follows from the chunk's cell, so every peer sees
## the same. Each thing stands only where such a thing belongs (`_spot_suits`), and never on a road, a door or the walk
## to it. The shapes go into one mesh per chunk, worn by grit.gd's street material.
const Exterior := preload("res://scripts/exterior.gd")

const LAMP_EVERY := 18.0  # m between street lights
const LAMP_WORKING := 3  # one in this many still works, until the power fails
const LAMP_HIGH := 4.8
const LAMP_ARM := 1.25  # m the head reaches out over the road
const POLE := Color(0.56, 0.56, 0.53)
const SETBACK := 0.3  # m thin posts stand back from the road
const WOOD := Color("#8a6a45")
const RED := Color("#a83232")
const YELLOW := Color("#d9b23c")
const BLUE := Color("#2f5f9a")
const GREEN := Color("#2e6f40")
const WHITE := Color("#e6e3da")
const DARK := Color("#26272b")
const CONCRETE := Color("#c9c2ae")
const STREETS := ["MABINI ST", "RIZAL ST", "BONIFACIO ST", "LUNA ST", "DEL PILAR ST", "SAMPAGUITA ST", "ILANG-ILANG ST"]
const WARNINGS := ["BAWAL\nUMIHI DITO", "BAWAL\nMAGTAPON"]
const WARNINGS_SLOW := ["BAWAL\nTUMAWID", "DAHAN\nDAHAN"]
const BARANGAYS := ["SAMPAGUITA", "SAN ROQUE", "STO. NIÑO", "BAGONG PAG-ASA", "SAN ISIDRO"]
# name -> [width along the road, depth away from it, chance in a chunk that has a place for it], in the order placed
const THINGS := {"hoop": [1.4, 1.4, 0.3], "shed": [2.6, 1.6, 0.25], "cart": [1.8, 1.2, 0.5], "water": [2.0, 1.0, 0.6],
	"tarp": [2.4, 0.5, 0.5], "street_sign": [0.6, 0.6, 0.5], "warning": [0.8, 0.6, 0.3], "banderitas": [0.5, 0.5, 0.35]}
const NARROW := 8  # m: a road this wide or less is a side street
const MAIN_RUN := 40  # m of straight road, 6 m wide or more, for a waiting shed
const FRONT_YARD := 14  # m a home may stand back from the street it lines
const HOOP_HOMES := 14.0  # m: a hoop is put up where at least two homes stand this close
const HOOP_CLEAR := 8  # m beside and behind a hoop that hold no road: it stands where a street ends, not along one
# m kept between a lamp and a thing with a face to read or a board, so that the pole does not run across it
const LAMP_ROOM := {"hoop": 2.0, "shed": 2.0, "water": 1.6, "tarp": 2.4, "street_sign": 1.0, "warning": 1.6}
const DIRS := [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.LEFT]
const CROWDS := ["school", "church", "market"]  # where a fishball cart waits and drivers are told to slow down
const PUBLIC := ["school", "church", "market", "civic"]  # the middle of a neighbourhood

static var _glow_mat: StandardMaterial3D


## Draws into `s`. `busy` is what already stands there ([{at, size}]), `beyond` the roads of the chunks around, and
## `entrances` the ways (Vector2) in which the village ends beyond this chunk. Returns {"solids": [{at, yaw, size}],
## "labels": [Label3D], "carts": [{at, yaw}], "lamps": [{head: Vector3, on: bool}], "placed": [{id, at, toward}]}.
static func build(s: Exterior.Shape, plan: Dictionary, area: Rect2, busy: Array, beyond: Array = [],
		entrances: Array = []) -> Dictionary:
	var out := {"solids": [], "labels": [], "carts": [], "lamps": [], "placed": []}
	if plan["roads"].is_empty() or plan.get("clean", false):
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("street/%d,%d" % [area.position.x, area.position.y])

	# One grid over this chunk and the ones around: 1 road, 2 water or built on.
	var wide_area := area.grow(area.size.x)
	var side := int(wide_area.size.x)
	var cells := PackedByteArray()
	cells.resize(side * side)
	Exterior._mark(cells, wide_area, beyond + plan["roads"].map(func(r): return Rect2(r)), 1)
	var built: Array = plan["water"].map(func(r): return Rect2(r))
	for b in plan["buildings"]:
		built.append(Rect2(b["full"]))
	Exterior._mark(cells, wide_area, built, 2)
	var at_cell := func(p: Vector2) -> int:
		if not wide_area.has_point(p):
			return -1
		var c := Vector2i((p - wide_area.position).floor())
		return cells[c.y * side + c.x]

	var taken: Array = Exterior._ways(plan)  # Rect2 nothing new goes on
	for b in plan["buildings"]:
		taken.append(Rect2(b["full"]).grow(0.3))
		for d in b["doors"]:  # the walk from a door to the road
			var way: Vector2 = {"n": Vector2(0, -1), "s": Vector2(0, 1), "w": Vector2(-1, 0), "e": Vector2(1, 0)}[d["side"]]
			var wide := Vector2(way.y, way.x).abs() * (0.6 if b["kind"] in Exterior.HOMES else 1.2)
			taken.append(Rect2(Vector2(d["pos"]) - wide, Vector2.ZERO).expand(Vector2(d["pos"]) + way * 8.0 + wide))
	taken.append_array(built)
	taken.append_array(Exterior._trodden(plan))
	for w in plan["walls"]:
		taken.append(Rect2(Vector2(w[0]), Vector2(w[1] - w[0])).abs().grow(0.4))
	for t in plan["trees"]:
		taken.append(Rect2(t - Vector2(0.6, 0.6), Vector2(1.2, 1.2)))
	for b in busy:
		var half := Vector2.ONE * maxf(b["size"].x, b["size"].z) * 0.5
		var yaw: float = b.get("yaw", 0.0)  # a wreck lies at a slant and reaches further
		var turned := Vector2(absf(cos(yaw)) * b["size"].x + absf(sin(yaw)) * b["size"].z,
				absf(sin(yaw)) * b["size"].x + absf(cos(yaw)) * b["size"].z) * 0.5
		half = half.max(turned)
		taken.append(Rect2(b["at"] - half, half * 2.0))

	# The verge: cells off the road with the road beside them, each with the way to it. A corner has road on two sides.
	var verge: Array = []  # [Vector2 middle of the cell, Vector2 towards the road, bool corner]
	for z in int(area.size.y):
		for x in int(area.size.x):
			var p := area.position + Vector2(x + 0.5, z + 0.5)
			if at_cell.call(p) != 0:
				continue
			var ways: Array = DIRS.filter(func(n): return at_cell.call(p + n) == 1)
			if not ways.is_empty():
				var corner: bool = ways.any(func(n): return ways.any(func(m): return n.dot(m) == 0.0))
				verge.append([p, ways[0], corner])

	_lamps(s, verge, taken, out)
	var corners: Array = verge.filter(func(v): return v[2]).map(func(v): return v[0])

	# Things, only where people lived.
	if not plan["buildings"].any(func(b): return b["kind"] in Exterior.HOMES or b["kind"] == "store"):
		return out
	for i in range(verge.size() - 1, 0, -1):  # shuffled, the same for everyone
		var j := rng.randi() % (i + 1)
		var keep: Array = verge[i]
		verge[i] = verge[j]
		verge[j] = keep
	# The camera looks towards -x -z at the start: a thing with its road to +x or +z shows its front, so those go first.
	verge = verge.filter(func(v): return v[1].x + v[1].y > 0.0) + verge.filter(func(v): return v[1].x + v[1].y < 0.0)

	for id: String in THINGS:
		var t: Array = THINGS[id]
		var draw := rng.randf()
		var wide: float = t[0]
		var deep: float = t[1]
		for spot in verge:
			var p: Vector2 = spot[0]
			var n: Vector2 = spot[1]
			var chance := _spot_suits(id, spot, plan, area, at_cell, entrances, corners)
			if draw >= chance * float(t[2]):
				continue
			var along := Vector2(absf(n.y), absf(n.x))
			var mid: Vector2 = p + n * 0.5 - n * deep * 0.5  # its front at the road's edge
			if id in ["street_sign", "warning"]:
				mid -= n * SETBACK  # a thin post there is clipped by passing cars
			var half := (along * wide + n.abs() * deep) * 0.5
			var foot := Rect2(mid - half, half * 2.0)
			if not area.grow(-0.2).encloses(foot) or taken.any(func(r): return r.intersects(foot)) \
					or not _off_road(at_cell, foot):
				continue
			var room := foot.grow(LAMP_ROOM.get(id, 0.0))
			if out["lamps"].any(func(l):
					var head := Vector2(l["head"].x, l["head"].z)
					return room.has_point(head) or room.has_point(head - l["along"] * LAMP_ARM)):
				continue
			if id == "banderitas":
				var far: Vector2 = p + n * (_across(at_cell, p, n) + 1)
				var post := Rect2(far - Vector2(0.25, 0.25), Vector2(0.5, 0.5))
				if taken.any(func(r): return r.intersects(post)):
					continue
				_banderitas(s, p - n * SETBACK, far + n * SETBACK, out["solids"])
				taken.append(post)
			else:
				_thing(s, id, mid, n, rng, out, _warnings_at(p, n, plan))
			out["placed"].append({"id": id, "at": mid, "toward": n})
			taken.append(foot.grow(1.5))  # room between one thing and the next
			break
	return out


## Street lights stand at the corners, then every LAMP_EVERY metres along one side of each road.
static func _lamps(s: Exterior.Shape, verge: Array, taken: Array, out: Dictionary) -> void:
	var lamps: Array[Vector2] = []
	for corners in [true, false]:
		for spot in verge:
			var p: Vector2 = spot[0]
			var n: Vector2 = spot[1]
			if spot[2] != corners:
				continue
			# the same side and the same places along it on both sides of a chunk's edge
			if not corners and (n.x + n.y < 0.0 or posmod(floori(p.x if n.x == 0.0 else p.y), int(LAMP_EVERY)) != 9):
				continue
			var foot := Rect2(p - Vector2(0.2, 0.2), Vector2(0.4, 0.4))
			if lamps.any(func(q): return q.distance_to(p) < LAMP_EVERY * 0.7) or taken.any(func(r): return r.intersects(foot)):
				continue
			lamps.append(p)
			taken.append(foot.grow(0.3))
			var pole := p - n * SETBACK  # back from the road, still inside its cell
			var head := Vector3(p.x + n.x * LAMP_ARM, LAMP_HIGH, p.y + n.y * LAMP_ARM)
			s.box(Rect2(pole, Vector2.ZERO).grow(0.09), 0.0, LAMP_HIGH - 0.2, POLE)
			s.box(Rect2(pole, Vector2.ZERO).expand(p + n * LAMP_ARM).grow(0.05), LAMP_HIGH - 0.2, LAMP_HIGH - 0.08, POLE)
			var half := Vector2(0.12, 0.12) + n.abs() * 0.14
			s.box(Rect2(Vector2(head.x, head.z) - half, half * 2.0), LAMP_HIGH - 0.14, LAMP_HIGH, Color(0.29, 0.29, 0.28))
			out["lamps"].append({"head": head, "along": n, "on": _works(p)})
			out["solids"].append(Exterior._solid(pole, Vector2(0.2, 0.2), LAMP_HIGH))


## Metres of road from the verge cell `p` straight towards `n`.
static func _across(at_cell: Callable, p: Vector2, n: Vector2, most: int = 24) -> int:
	var k := 0
	while k < most and at_cell.call(p + n * (k + 1)) == 1:
		k += 1
	return k


## The building a thing at `p` stands in front of: the first one within `reach` metres away from the road, or {}.
static func _behind(plan: Dictionary, p: Vector2, n: Vector2, reach: int) -> Dictionary:
	for k in range(1, reach + 1):
		for b in plan["buildings"]:
			if Rect2(b["full"]).has_point(p - n * k):
				return b
	return {}


static func _near(plan: Dictionary, p: Vector2, kinds: Array, metres: float) -> bool:
	return plan["buildings"].any(func(b): return b["kind"] in kinds and Rect2(b["full"]).grow(metres).has_point(p))


## Whether a home stands near the road at `road`, on its `side`.
static func _homes_on(plan: Dictionary, road: Vector2, side: Vector2) -> bool:
	return plan["buildings"].any(func(b): return b["kind"] in Exterior.HOMES \
		and Rect2(b["full"]).grow(FRONT_YARD + 6).has_point(road) and (Rect2(b["full"]).get_center() - road).dot(side) > 3.0)


## How well a verge cell suits a thing: 0 not at all, 1 fully, in between for a lesser place.
static func _spot_suits(id: String, spot: Array, plan: Dictionary, area: Rect2, at_cell: Callable,
		entrances: Array, corners: Array) -> float:
	var p: Vector2 = spot[0]
	var n: Vector2 = spot[1]
	var corner: bool = spot[2]
	match id:
		"street_sign":
			# beside the corner: the lamp has the corner itself
			return 1.0 if corners.any(func(c): return c.distance_to(p) <= 3.0) else 0.0
		"warning":  # along a wall or a fence line, not at a crossing
			return 1.0 if not corner and not _behind(plan, p, n, 6).is_empty() else 0.0
		"cart":
			var shop := _behind(plan, p, n, 8)
			if _near(plan, p, CROWDS, 10.0):
				return 1.0
			return 0.6 if shop.get("kind", "") == "store" else 0.0
		"water":  # in front of a shop, the water station first
			var shop := _behind(plan, p, n, 8)
			if corner or shop.get("kind", "") != "store":
				return 0.0
			return 1.7 if shop.get("look", "") == "water_station" else 0.2
		"tarp":
			if corner:
				return 0.0
			if _near(plan, p, PUBLIC, 14.0):  # the plaza
				return 1.0
			var mid := area.get_center()
			# the way into the village: a road that runs out of it, near that edge
			return 0.5 if entrances.any(func(e): return (p - mid).dot(e) > area.size.x * 0.25 and n.dot(e) == 0.0) else 0.0
	if corner:
		return 0.0
	var across := _across(at_cell, p, n)
	var road := p + n * (ceilf(across * 0.5))
	var along := Vector2(absf(n.y), absf(n.x))
	match id:
		"shed":  # the curb of a main road
			return 1.0 if across >= 6 and across < 24 \
					and _across(at_cell, road, along, 48) + _across(at_cell, road, -along, 48) >= MAIN_RUN else 0.0
		"banderitas":  # across a side street with homes on both sides
			var far := p + n * (across + 1)
			return 1.0 if across >= 3 and across <= NARROW and at_cell.call(far) == 0 \
					and _homes_on(plan, road, -n) and _homes_on(plan, road, n) else 0.0
		"hoop":  # where a side street of a barangay ends: homes around, the road ahead of it and nowhere to its sides
			var q := p + n * 3.0
			var homes: Array = plan["buildings"].filter(func(b): return b["kind"] in Exterior.HOMES \
					and Rect2(b["full"]).grow(HOOP_HOMES).has_point(p))
			return 1.0 if homes.size() >= 2 and across >= 14 and _road_ends(at_cell, p, n) \
					and _across(at_cell, q, along) + _across(at_cell, q, -along) < NARROW else 0.0
	return 0.0


## True if no road runs beside or behind the verge cell `p` that has its road towards `n`. A road at a slant is laid as
## a staircase of cells, and a notch in its side would otherwise pass for the end of a street.
static func _road_ends(at_cell: Callable, p: Vector2, n: Vector2) -> bool:
	var along := Vector2(absf(n.y), absf(n.x))
	for back in HOOP_CLEAR:
		for side in range(-HOOP_CLEAR, HOOP_CLEAR + 1):
			if at_cell.call(p - n * back + along * side) == 1:
				return false
	return true


## What a warning sign may say there.
static func _warnings_at(p: Vector2, n: Vector2, plan: Dictionary) -> Array:
	return WARNINGS_SLOW if _near(plan, p - n, CROWDS, 14.0) else WARNINGS


## Its own random draw: Exterior.pick is uneven over 3.
static func _works(p: Vector2) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("lamp/%.1f,%.1f" % [p.x, p.y])
	return rng.randi() % LAMP_WORKING == 0


static func _off_road(at_cell: Callable, r: Rect2) -> bool:
	for x in ceili(r.size.x) + 1:
		for z in ceili(r.size.y) + 1:
			var p := r.position + Vector2(minf(x, r.size.x - 0.05), minf(z, r.size.y - 0.05))
			if at_cell.call(p) != 0:
				return false
	return true


## One thing at `at`, facing `n` (towards the road): u runs along the road, v towards it.
static func _thing(s: Exterior.Shape, id: String, at: Vector2, n: Vector2, rng: RandomNumberGenerator,
		out: Dictionary, warnings: Array) -> void:
	var t := Vector2(n.y, -n.x)
	var box := func(u0: float, v0: float, u1: float, v1: float, y0: float, y1: float, color: Color) -> void:
		s.box(Rect2(at + t * u0 + n * v0, Vector2.ZERO).expand(at + t * u1 + n * v1), y0, y1, color)
	var drum := func(u: float, v: float, y0: float, y1: float, radius: float, color: Color) -> void:
		Exterior._drum(s, at + t * u + n * v, y0, y1, radius, color)
	# Written on the face towards `face` (+1 the road, -1 away from it).
	var words := func(text: String, u: float, v: float, y: float, size: float, color: Color, face: float = 1.0) -> void:
		var p := at + t * u + n * v
		var label := Label3D.new()
		label.text = text
		label.font_size = 64
		label.outline_size = 0
		label.pixel_size = size / 64.0
		label.modulate = color.lerp(Color(0.42, 0.34, 0.24), 0.25)
		label.shaded = true
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.double_sided = false
		label.position = Vector3(p.x, y, p.y)
		label.rotation.y = atan2(n.x * face, n.y * face)
		out["labels"].append(label)
	var solid := func(u: float, v: float, wide: float, deep: float, high: float) -> void:
		out["solids"].append(Exterior._solid(at + t * u + n * v, t.abs() * wide + n.abs() * deep, high))
	match id:
		"shed":
			for u in [-0.95, 0.95]:
				box.call(u - 0.07, 0.28, u + 0.07, 0.42, 0.0, 2.1, CONCRETE)
			box.call(-1.02, -0.5, 1.02, -0.4, 0.0, 1.9, CONCRETE)
			box.call(-1.2, -0.65, 1.2, 0.65, 2.1, 2.2, GREEN)
			box.call(-0.85, -0.4, 0.85, -0.02, 0.41, 0.49, Color("#a39c88"))
			box.call(-0.8, -0.24, 0.8, -0.16, 0.02, 0.41, Color("#8f8977"))
			box.call(-1.2, 0.63, 1.2, 0.68, 2.17, 2.47, YELLOW)
			words.call("WAITING SHED", 0.0, 0.7, 2.32, 0.24, Color("#171411"))
			words.call("WAITING SHED", 0.0, 0.61, 2.32, 0.24, Color("#171411"), -1.0)
			solid.call(0.0, -0.45, 2.05, 0.1, 1.9)
		"hoop":
			box.call(-0.07, -0.44, 0.07, -0.3, 0.0, 2.9, WOOD)
			box.call(-0.6, -0.3, 0.6, -0.24, 2.2, 3.0, Color("#d8d2c2"))
			box.call(-0.23, -0.24, 0.23, -0.235, 2.35, 2.65, RED)
			box.call(-0.19, -0.235, 0.19, -0.23, 2.39, 2.61, Color("#d8d2c2"))
			var rim := Color("#c9702f")  # one ring, fixed to the board
			box.call(-0.23, -0.24, -0.18, 0.22, 2.28, 2.34, rim)
			box.call(0.18, -0.24, 0.23, 0.22, 2.28, 2.34, rim)
			box.call(-0.23, -0.24, 0.23, -0.19, 2.28, 2.34, rim)
			box.call(-0.23, 0.17, 0.23, 0.22, 2.28, 2.34, rim)
			for u in [-0.2, 0.0, 0.2]:  # what is left of the net
				box.call(u - 0.012, 0.18, u + 0.012, 0.204, 2.04 if u != 0.0 else 2.14, 2.29, WHITE)
			box.call(-0.2, 0.18, 0.2, 0.2, 2.16, 2.18, WHITE)
			Exterior._blob(s, Vector3(at.x + t.x * 0.45 + n.x * 0.3, 0.13, at.y + t.y * 0.45 + n.y * 0.3),
					Vector3(0.13, 0.13, 0.13), rim)
			solid.call(0.0, -0.4, 0.14, 0.14, 2.9)
		"cart":
			box.call(-0.65, -0.35, 0.65, 0.35, 0.35, 0.95, BLUE)
			box.call(-0.7, -0.4, 0.7, 0.4, 0.95, 1.0, Color("#aeb6ba"))
			for u in [-0.5, 0.5]:
				box.call(u - 0.22, 0.35, u + 0.22, 0.42, 0.02, 0.46, DARK)
				for v in [-0.33, 0.33]:
					box.call(u * 1.2 - 0.02, v - 0.02, u * 1.2 + 0.02, v + 0.02, 1.0, 1.97, WOOD)
			for k in 6:
				box.call(-0.78 + k * 0.26, -0.5, -0.52 + k * 0.26, 0.5, 1.97, 2.03, RED if k % 2 == 0 else WHITE)
			drum.call(-0.25, 0.0, 1.0, 1.08, 0.26, Color("#3a3a3a"))
			for k in 7:
				drum.call(-0.25 + sin(k * 0.9) * 0.15, cos(k * 0.9) * 0.15, 1.08, 1.13, 0.045, Color("#d9a860"))
			for k in 3:
				drum.call(0.25 + k * 0.14, 0.1, 1.0, 1.2, 0.05, [RED, Color("#7a4a30"), YELLOW][k])
			words.call("FISHBALL", 0.0, 0.37, 0.68, 0.24, YELLOW)
			words.call("FISHBALL", 0.0, -0.37, 0.68, 0.24, YELLOW, -1.0)
			out["carts"].append({"at": at, "yaw": atan2(n.x, n.y)})  # its collision and loot: chunk_builder.gd
		"tarp":
			for u in [-1.05, 1.05]:
				box.call(u - 0.05, -0.05, u + 0.05, 0.05, 0.0, 2.6, WOOD)
				solid.call(u, 0.0, 0.1, 0.1, 2.6)
			box.call(-1.0, 0.02, 1.0, 0.05, 1.15, 2.15, YELLOW)
			box.call(-1.0, 0.02, 1.0, 0.055, 2.15, 2.45, RED)
			var home: String = "BARANGAY\n" + BARANGAYS[rng.randi() % BARANGAYS.size()]
			for face in [1.0, -1.0]:
				var v := 0.08 if face > 0.0 else -0.01
				words.call("HAPPY FIESTA", 0.0, v, 2.3, 0.24, Color("#efe8d2"), face)
				words.call(home, 0.0, v, 1.66, 0.25, Color("#26345c"), face)
		"water":
			for k in 7:
				var u := -0.7 + (k % 4) * 0.42 + (0.21 if k >= 4 else 0.0)
				var y := 0.0 if k < 4 else 0.48
				drum.call(u, 0.1, y, y + 0.4, 0.18, Color("#6fa9cf"))
				drum.call(u, 0.1, y + 0.4, y + 0.48, 0.06, BLUE)
			for u in [-0.75, 0.75]:
				box.call(u - 0.03, -0.23, u + 0.03, -0.17, 0.0, 1.55, POLE)
			box.call(-0.8, -0.23, 0.8, -0.18, 1.55, 1.95, BLUE)
			words.call("TUBIG 25", 0.0, -0.16, 1.75, 0.3, Color("#efe8d2"))
			words.call("TUBIG 25", 0.0, -0.25, 1.75, 0.3, Color("#efe8d2"), -1.0)
			solid.call(0.0, 0.0, 1.7, 0.6, 0.9)
		"street_sign":
			box.call(-0.04, -0.04, 0.04, 0.04, 0.0, 2.3, POLE)
			box.call(-0.62, -0.02, 0.62, 0.04, 2.3, 2.6, GREEN)
			var street: String = STREETS[rng.randi() % STREETS.size()]
			words.call(street, 0.0, 0.07, 2.45, 0.2, Color("#efe8d2"))
			words.call(street, 0.0, -0.06, 2.45, 0.2, Color("#efe8d2"), -1.0)
			solid.call(0.0, 0.0, 0.1, 0.1, 2.3)
		"warning":
			box.call(-0.04, -0.04, 0.04, 0.04, 0.0, 1.45, POLE)
			box.call(-0.55, -0.02, 0.55, 0.04, 1.4, 2.1, WHITE)
			var warning: String = warnings[rng.randi() % warnings.size()]
			words.call(warning, 0.0, 0.07, 1.75, 0.22, RED)
			words.call(warning, 0.0, -0.05, 1.75, 0.22, RED, -1.0)
			solid.call(0.0, 0.0, 0.1, 0.1, 1.45)


## Two strings of little flags and a star lantern over the road, from a post at `a` to one at `b`.
static func _banderitas(s: Exterior.Shape, a: Vector2, b: Vector2, solids: Array) -> void:
	for p in [a, b]:
		s.box(Rect2(p - Vector2(0.05, 0.05), Vector2(0.1, 0.1)), 0.0, 4.2, WOOD)
		solids.append(Exterior._solid(p, Vector2(0.1, 0.1), 4.2))
	var along := (b - a).normalized()
	var side := along.orthogonal()
	var across := Vector3(side.x, 0.0, side.y)
	var count := int(a.distance_to(b) / 0.32)
	var colors := [RED, YELLOW, BLUE, GREEN]
	for row in 2:
		for k in count:
			var f := (k + 0.5) / count
			var p := a.lerp(b, f) + side * (row * 0.5 - 0.25)
			var y := 4.1 - 0.45 * sin(f * PI)
			var w := Vector3(along.x, 0.0, along.y) * 0.11
			var top := Vector3(p.x, y, p.y)
			for face in [across, -across]:
				s.tri(top - w, top + w, top + Vector3(0, -0.26, 0), colors[(k + row) % 4], face)
	var mid := (a + b) * 0.5
	var star := Vector3(mid.x, 3.1, mid.y)
	var flat := Vector3(along.x, 0.0, along.y)
	for k in 5:  # the parol
		var turn := TAU * k / 5.0
		var tip := star + flat * sin(turn) * 0.36 + Vector3(0, cos(turn) * 0.36, 0)
		var left := star + flat * sin(turn - 0.63) * 0.15 + Vector3(0, cos(turn - 0.63) * 0.15, 0)
		var right := star + flat * sin(turn + 0.63) * 0.15 + Vector3(0, cos(turn + 0.63) * 0.15, 0)
		for face in [across, -across]:
			s.tri(left, tip, right, RED if k % 2 == 0 else YELLOW, face)
			s.tri(left, right, star, Color("#efe8d2"), face)
	s.box(Rect2(mid - Vector2(0.02, 0.02), Vector2(0.04, 0.04)), 3.4, 3.68, WOOD)


## The light of the working lamps of a chunk as one mesh and so one draw call: the lit heads and a soft round patch on
## the ground under each, all added on top of what is there. null when none works. world.gd shows it at night while the
## power is on.
static func glow(lamps: Array) -> MeshInstance3D:
	var working: Array = lamps.filter(func(l): return l["on"])
	if working.is_empty():
		return null
	var heads := Exterior.Shape.new()
	var pool := PackedVector3Array()
	var colors := PackedColorArray()
	for l in working:
		var head: Vector3 = l["head"]
		var half: Vector2 = Vector2(0.13, 0.13) + (l["along"] as Vector2).abs() * 0.15
		heads.box(Rect2(Vector2(head.x, head.z) - half, half * 2.0), head.y - 0.16, head.y + 0.01, Color("#ffe9a8"))
		var mid := Vector3(head.x, 0.06, head.z)
		for i in 16:
			for p in [Vector2.ZERO, Vector2.from_angle(TAU * i / 16.0), Vector2.from_angle(TAU * (i + 1) / 16.0)]:
				pool.append(mid + Vector3(p.x, 0.0, p.y) * 4.5)
				colors.append(Color(1.0, 0.75, 0.4, 0.22 if p == Vector2.ZERO else 0.0))
	if _glow_mat == null:
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow_mat.vertex_color_use_as_albedo = true
		_glow_mat.vertex_color_is_srgb = true
		_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = heads.verts + pool
	arrays[Mesh.ARRAY_COLOR] = heads.colors + colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var out := MeshInstance3D.new()
	out.name = "StreetGlow"
	out.mesh = mesh
	out.material_override = _glow_mat
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.set_meta("lamps", working.map(func(l): return l["head"]))
	out.add_to_group("street_glow")
	out.visible = false
	return out
