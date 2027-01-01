extends RefCounted
## The edge of the map, the same on every map and every peer. An invisible wall stands just inside it (players,
## vehicles and zombies all move by collision). Beyond it a belt of trees, or water where water reaches the edge,
## hides the end of the world, and a barricaded checkpoint closes every road that leaves.

const MAP := preload("res://scripts/map_data.gd")
const Exterior := preload("res://scripts/exterior.gd")
const Ground := preload("res://scripts/ground.gd")
const INSET := 2.0  # m from the edge to the face of the wall
const THICK := 10.0
const HIGH := 8.0
const SPACING := 3.6  # m between the trees of the belt
const LEAVES := [Color(0.19, 0.25, 0.13), Color(0.24, 0.29, 0.15), Color(0.29, 0.28, 0.15), Color(0.16, 0.21, 0.13)]


## The wall round the whole map.
static func walls(world_rect: Rect2) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "EdgeBody"
	body.add_to_group("see_through")
	var r := world_rect.grow(-INSET)
	for side in [
			Rect2(r.position.x - THICK, r.position.y - THICK, THICK, r.size.y + THICK * 2.0),
			Rect2(r.end.x, r.position.y - THICK, THICK, r.size.y + THICK * 2.0),
			Rect2(r.position.x, r.position.y - THICK, r.size.x, THICK),
			Rect2(r.position.x, r.end.y, r.size.x, THICK)]:
		var shape := BoxShape3D.new()
		shape.size = Vector3(side.size.x, HIGH, side.size.y)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(side.get_center().x, HIGH * 0.5, side.get_center().y)
		body.add_child(col)
	return body


## Adds to the node of chunk `c`, if it lies on the edge, the land beyond it and the checkpoints of its roads.
static func build(chunk: Node3D, map: RefCounted, c: Vector2i) -> void:
	var lo: Vector2i = map.chunk_min
	var hi: Vector2i = map.chunk_max
	if c.x != lo.x and c.x != hi.x and c.y != lo.y and c.y != hi.y:
		return
	var world_rect: Rect2 = map.world_rect()
	var here: Dictionary = map.ground_rects(c)
	var roads := _beyond(here["roads"], world_rect)
	var water := _beyond(here["water"], world_rect)
	var shape := Exterior.Shape.new()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var out := c + Vector2i(dx, dz)
			# Each chunk beyond the edge belongs to the nearest chunk of the map.
			if not map.in_bounds(out) and out.clamp(lo, hi) == c:
				_land(chunk, shape, out, roads, water)
	_checkpoints(chunk, shape, here["roads"], world_rect)
	chunk.add_child(shape.node("Edge"))


## The roads or water that reach the edge, carried on for a chunk past it.
static func _beyond(rects: Array, world_rect: Rect2) -> Array:
	var out: Array = []
	var w := Rect2i(world_rect)
	for r: Rect2i in rects:
		if r.position.x <= w.position.x + 1:
			out.append(Rect2i(w.position.x - MAP.CHUNK, r.position.y, MAP.CHUNK + 1, r.size.y))
		if r.end.x >= w.end.x - 1:
			out.append(Rect2i(w.end.x - 1, r.position.y, MAP.CHUNK + 1, r.size.y))
		if r.position.y <= w.position.y + 1:
			out.append(Rect2i(r.position.x, w.position.y - MAP.CHUNK, r.size.x, MAP.CHUNK + 1))
		if r.end.y >= w.end.y - 1:
			out.append(Rect2i(r.position.x, w.end.y - 1, r.size.x, MAP.CHUNK + 1))
	return out


static func _land(chunk: Node3D, shape: Exterior.Shape, out: Vector2i, roads: Array, water: Array) -> void:
	var origin := out * MAP.CHUNK
	var plane := PlaneMesh.new()
	plane.size = Vector2(MAP.CHUNK, MAP.CHUNK)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = Ground.material(origin, MAP.CHUNK,
		{"roads": roads, "soil": [], "water": water, "trails": [], "tracks": [], "paddy": [], "forest": []})
	ground.position = Vector3(origin.x + MAP.CHUNK * 0.5, 0.0, origin.y + MAP.CHUNK * 0.5)
	chunk.add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(out)
	var steps := int(MAP.CHUNK / SPACING)
	var step := float(MAP.CHUNK) / steps
	for i in steps:
		for k in steps:
			var at := Vector2(origin) + Vector2(i + rng.randf_range(0.15, 0.85), k + rng.randf_range(0.15, 0.85)) * step
			var clear := func(r: Rect2i) -> bool: return not Rect2(r).grow(1.2).has_point(at)
			if not roads.all(clear) or not water.all(clear):
				continue
			var tall := rng.randf_range(3.5, 6.0)
			var leaves: Color = LEAVES[rng.randi() % LEAVES.size()]
			shape.box(Rect2(at - Vector2(0.18, 0.18), Vector2(0.36, 0.36)), 0.0, 1.2, Exterior.WOOD.darkened(0.35))
			Exterior._cone(shape, Vector3(at.x, 0.9, at.y), rng.randf_range(1.6, 2.4), tall, leaves)


## Barriers across every road at the wall: striped concrete blocks, sandbags behind them and a warning.
static func _checkpoints(chunk: Node3D, shape: Exterior.Shape, roads: Array, world_rect: Rect2) -> void:
	for side in 4:  # west, east, north, south
		var along_z := side < 2
		var far := side % 2 == 1
		var line: float = (world_rect.end if far else world_rect.position)[0 if along_z else 1]
		var inward := -1.0 if far else 1.0
		var spans: Array = []  # [from, to] along the edge
		for r: Rect2i in roads:
			var a := Rect2(r)
			var reaches := (a.end if far else a.position)[0 if along_z else 1]
			if absf(reaches - line) <= 1.0:
				var from := a.position.y if along_z else a.position.x
				spans.append(Vector2(from, from + (a.size.y if along_z else a.size.x)))
		spans.sort()
		var merged: Array = []
		for s: Vector2 in spans:
			if not merged.is_empty() and s.x <= merged[-1].y + 0.5:
				merged[-1].y = maxf(merged[-1].y, s.y)
			else:
				merged.append(s)
		var face := line  # behind the wall, so nobody walks into the blocks
		# A rect `deep` m into the map from the map's edge, over [from, from + long] along the edge.
		var strip := func(from: float, long: float, off: float, deep: float) -> Rect2:
			var near := face + inward * off
			var low := minf(near, near + inward * deep)
			return Rect2(low, from, deep, long) if along_z else Rect2(from, low, long, deep)
		for s: Vector2 in merged:
			var count := maxi(1, roundi((s.y - s.x) / 1.5))
			var each := (s.y - s.x) / count
			for i in count:
				var u := s.x + i * each
				shape.box(strip.call(u + 0.05, each - 0.1, 0.0, 0.6), 0.0, 0.85, Exterior.CONCRETE)
				shape.box(strip.call(u + 0.05, each - 0.1, 0.05, 0.5), 0.85, 1.1,
					Exterior.RED if i % 2 == 0 else Exterior.WHITE)
				shape.box(strip.call(u + 0.2, each - 0.35, 1.1 + (i % 3) * 0.15, 0.6), 0.0, 0.35 if i % 2 == 0 else 0.55,
					Color(0.52, 0.46, 0.31))
			var mid := (s.x + s.y) * 0.5
			for post in [mid - 1.6, mid + 1.6]:
				shape.box(strip.call(post - 0.08, 0.16, -0.5, 0.16), 0.0, 2.6, Exterior.GREY.darkened(0.4))
			shape.box(strip.call(mid - 2.0, 4.0, -0.5, 0.12), 1.8, 2.8, Exterior.YELLOW)
			var label := Label3D.new()
			label.text = "QUARANTINE\nROAD CLOSED"
			label.font_size = 64
			label.pixel_size = 0.0065
			label.outline_size = 0
			label.modulate = Color(0.1, 0.08, 0.05)
			var at := face + inward * (-0.5 + 0.2)
			label.position = Vector3(at, 2.3, mid) if along_z else Vector3(mid, 2.3, at)
			label.rotation.y = (PI * 0.5 * inward) if along_z else (0.0 if inward > 0.0 else PI)
			chunk.add_child(label)
