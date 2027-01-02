extends RefCounted
## Draws a top-down picture of a map, so a layout can be reviewed without opening the game.
## Pure CPU (Image), so it works headless. Used by tools/render_map.gd.
##
## Colors: ground dark green, soil brown, roads gray, building floors by kind, walls dark, doors yellow,
## trees green dots, containers cyan, vehicles blue, spawn points red crosses, chunk borders faint lines.

const MAP := preload("res://scripts/map_data.gd")
const GEOM := preload("res://scripts/building_geometry.gd")

const GROUND := Color(0.13, 0.17, 0.12)
const ROAD := Color(0.36, 0.36, 0.38)
const WALL := Color(0.05, 0.05, 0.06)
const POST := Color(0.75, 0.75, 0.68)  # gate posts
const DOOR := Color(1.0, 0.85, 0.1)
const WATER := Color(0.1, 0.25, 0.5)
const SOIL := Color(0.3, 0.2, 0.11)
const TREE := Color(0.08, 0.32, 0.12)
const CONTAINER := Color(0.1, 0.9, 0.9)
const VEHICLE := Color(0.25, 0.45, 1.0)
const SPAWN := Color(1.0, 0.15, 0.15)
const GRID := Color(1, 1, 1, 0.10)
const GRID_MAJOR := Color(1, 1, 1, 0.28)
const LABEL := Color(1, 1, 1, 0.75)
const KIND_COLORS := {
	"house": Color(0.62, 0.52, 0.38), "store": Color(0.85, 0.55, 0.2), "apartment": Color(0.55, 0.45, 0.6),
	"church": Color(0.9, 0.9, 0.8), "school": Color(0.4, 0.7, 0.5), "hospital": Color(0.9, 0.4, 0.45),
	"police": Color(0.3, 0.4, 0.8), "warehouse": Color(0.5, 0.5, 0.45),
	"shack": Color(0.5, 0.38, 0.3), "market": Color(0.95, 0.75, 0.25), "civic": Color(0.3, 0.7, 0.75),
	"gas": Color(0.9, 0.3, 0.2), "clinic": Color(0.95, 0.6, 0.65), "farm": Color(0.7, 0.65, 0.3),
	"shed": Color(0.65, 0.65, 0.7), "mall": Color(0.95, 0.5, 0.75),
}

# 3x5 digit font, rows top to bottom, 3 bits per row.
const DIGITS := {
	"0": [7, 5, 5, 5, 7], "1": [2, 6, 2, 2, 7], "2": [7, 1, 7, 4, 7], "3": [7, 1, 7, 1, 7], "4": [5, 5, 7, 1, 1],
	"5": [7, 4, 7, 1, 7], "6": [7, 4, 7, 5, 7], "7": [7, 1, 1, 2, 2], "8": [7, 5, 7, 5, 7], "9": [7, 5, 7, 1, 7],
	"-": [0, 0, 7, 0, 0], ",": [0, 0, 0, 2, 4],
}


## Image of `area` (world meters, x/z) at `scale` pixels per meter.
static func render(map, area: Rect2i, scale: int) -> Image:
	var img := Image.create(area.size.x * scale, area.size.y * scale, false, Image.FORMAT_RGBA8)
	img.fill(GROUND)
	var lo_c := MAP.chunk_of(Vector3(area.position.x, 0, area.position.y))
	var hi_c := MAP.chunk_of(Vector3(area.end.x - 1, 0, area.end.y - 1))
	var plans: Array = []
	for cx in range(lo_c.x, hi_c.x + 1):
		for cz in range(lo_c.y, hi_c.y + 1):
			var c := Vector2i(cx, cz)
			if map.in_bounds(c):
				plans.append(map.plan(c))
	for p in plans:
		for r in p["soil"]:
			_rect(img, area, scale, r, SOIL)
	for p in plans:
		for r in p["water"]:
			_rect(img, area, scale, r, WATER)
	for p in plans:
		for r in p["roads"]:
			_rect(img, area, scale, r, ROAD)
	for p in plans:
		for b in p["buildings"]:
			_rect(img, area, scale, b["rect"], KIND_COLORS.get(b["kind"], Color(0.5, 0.5, 0.5)))
	for p in plans:
		for b in p["buildings"]:
			for cell in GEOM.wall_cells(b):
				_rect(img, area, scale, Rect2i(cell, Vector2i.ONE), WALL)
			for door in b["doors"]:
				for cell in GEOM.door_cells(door):
					_rect(img, area, scale, Rect2i(cell, Vector2i.ONE), DOOR)
	for p in plans:
		for w in p["walls"]:
			for cell in GEOM.segment_cells(w[0], w[1]):
				_rect(img, area, scale, Rect2i(cell, Vector2i.ONE), WALL)
		for post in p["posts"]:
			_rect(img, area, scale, Rect2i(post, Vector2i.ONE), POST)
	for p in plans:
		for t in p["trees"]:
			_rect(img, area, scale, Rect2i(floori(t.x), floori(t.y), 1, 1), TREE)
		for ct in p["containers"]:
			_rect(img, area, scale, Rect2i(floori(ct["pos"].x), floori(ct["pos"].y), 1, 1), CONTAINER)
		for v in p["vehicles"]:
			_rect(img, area, scale, Rect2i(floori(v["pos"].x) - 1, floori(v["pos"].z), 3, 2), VEHICLE)
	for sp in map.spawn_points:
		var cx := floori(sp.x)
		var cz := floori(sp.z)
		_rect(img, area, scale, Rect2i(cx - 3, cz, 7, 1), SPAWN)
		_rect(img, area, scale, Rect2i(cx, cz - 3, 1, 7), SPAWN)
	_grid(img, area, scale)
	return img


## Border lines on every chunk edge (brighter every 8 chunks) and, from 2 px/m up, a "x,z" label per chunk.
static func _grid(img: Image, area: Rect2i, scale: int) -> void:
	var cs := MAP.CHUNK
	var x0 := int(ceil(float(area.position.x) / cs)) * cs
	var z0 := int(ceil(float(area.position.y) / cs)) * cs
	for x in range(x0, area.end.x, cs):
		var col := GRID_MAJOR if (x / cs) % 8 == 0 else GRID
		_blend_rect(img, Rect2i((x - area.position.x) * scale, 0, 1, img.get_height()), col)
	for z in range(z0, area.end.y, cs):
		var col := GRID_MAJOR if (z / cs) % 8 == 0 else GRID
		_blend_rect(img, Rect2i(0, (z - area.position.y) * scale, img.get_width(), 1), col)
	if scale < 2:
		return
	for cx in range(floori(float(area.position.x) / cs), floori(float(area.end.x - 1) / cs) + 1):
		for cz in range(floori(float(area.position.y) / cs), floori(float(area.end.y - 1) / cs) + 1):
			text(img, Vector2i((cx * cs - area.position.x) * scale + 3, (cz * cs - area.position.y) * scale + 3),
				"%d,%d" % [cx, cz], LABEL)


static func _rect(img: Image, area: Rect2i, scale: int, r: Rect2i, color: Color) -> void:
	var clipped := r.intersection(area)
	if clipped.size.x <= 0 or clipped.size.y <= 0:
		return
	img.fill_rect(Rect2i((clipped.position - area.position) * scale, clipped.size * scale), color)


static func _blend_rect(img: Image, r: Rect2i, color: Color) -> void:
	var clipped := r.intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	for y in range(clipped.position.y, clipped.end.y):
		for x in range(clipped.position.x, clipped.end.x):
			img.set_pixel(x, y, img.get_pixel(x, y).blend(color))


## Digits, minus and comma in a 3x5 pixel font. Other characters are skipped.
static func text(img: Image, at: Vector2i, s: String, color: Color) -> void:
	var x := at.x
	for ch in s:
		if DIGITS.has(ch):
			var rows: Array = DIGITS[ch]
			for ry in 5:
				for rx in 3:
					if (int(rows[ry]) >> (2 - rx)) & 1:
						var px := x + rx
						var py := at.y + ry
						if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
							img.set_pixel(px, py, color)
		x += 4


## Writes full.png (1 px/m) and crop_<x>_<z>.png tiles (2 px/m, equal tiles of at most 500 m)
## into `out_dir`. Returns the file paths written. Works tile by tile and lets the plans go, so that the memory
## needed does not grow with everything on the map.
static func render_all(map, out_dir: String) -> Array[String]:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var written: Array[String] = []
	var world := Rect2i(map.world_rect())
	var full := Image.create(world.size.x, world.size.y, false, Image.FORMAT_RGBA8)
	# Equal tiles of at most 500 m, so the last one is never a sliver.
	var nx := ceili(world.size.x / 500.0)
	var nz := ceili(world.size.y / 500.0)
	var tw := ceili(float(world.size.x) / nx)
	var th := ceili(float(world.size.y) / nz)
	for tx in nx:
		for tz in nz:
			var x := world.position.x + tx * tw
			var z := world.position.y + tz * th
			var area := Rect2i(x, z, mini(tw, world.end.x - x), mini(th, world.end.y - z))
			var part := render(map, area, 1)
			full.blit_rect(part, Rect2i(Vector2i.ZERO, area.size), area.position - world.position)
			var p := out_dir.path_join("crop_%d_%d.png" % [tx, tz])
			if render(map, area, 2).save_png(p) == OK:
				written.append(p)
			var lo := MAP.chunk_of(Vector3(area.position.x, 0, area.position.y))
			var hi := MAP.chunk_of(Vector3(area.end.x - 1, 0, area.end.y - 1))
			for cx in range(lo.x, hi.x + 1):
				for cz in range(lo.y, hi.y + 1):
					map.drop_plan(Vector2i(cx, cz))
	var path := out_dir.path_join("full.png")
	if full.save_png(path) == OK:
		written.push_front(path)
	return written


# ---------------------------------------------------------------- the minimap picture

const MINI_SIDE := 3000  # pixels: no side of a minimap picture is longer, so that any phone can hold it
const MINI_GROUND := Color("#3a3d33")
const MINI_SOIL := Color("#4e422f")
const MINI_PADDY := Color("#5a6b34")
const MINI_WAY := Color("#8a7350")  # jeep tracks and trails
const MINI_WALL := Color("#6e6a5e")
const MINI_WATER := Color("#2f5468")
const MINI_ROAD := Color("#a9a291")
const MINI_BUILDING := Color("#c59b34")
const MINI_EDGE := Color("#171411")
const MINI_ZONE := Color("#1f201b")  # the ground of a high-value zone


## Pixels per meter of a map's minimap picture.
static func mini_scale(map) -> float:
	var size: Vector2 = map.world_rect().size
	return minf(2.0, MINI_SIDE / maxf(size.x, size.y))


## Where the picture of a map is kept (tools/render_minimaps.gd). The name changes with the map's data.
static func mini_path(map) -> String:
	return "res://assets/map/%s_%s.png" % [map.map_name, str(map.data_hash).left(8)]


## Ground, water, roads and buildings of the whole map. Reads every chunk and lets the plans go, so give it a
## MapData of its own when the game is running.
static func render_mini(map) -> Image:
	var world: Rect2 = map.world_rect()
	var scale := mini_scale(map)
	var img := Image.create(ceili(world.size.x * scale), ceili(world.size.y * scale), false, Image.FORMAT_RGB8)
	img.fill(MINI_GROUND)
	for zone in map.high_value:
		_mini_blob(img, world, scale, zone["area"], str(zone["id"]))
	var buildings := {}  # whole footprint -> true: a large building comes in pieces
	var roads: Array = []
	for c in map.data_chunks():
		var p: Dictionary = map.plan(c)
		for r in p["soil"]:
			_mini_rect(img, world, scale, r, MINI_SOIL)
		for paddy in p["paddy"]:
			_mini_rect(img, world, scale, paddy[0], MINI_PADDY)
		for t in p["terraces"]:
			_mini_rect(img, world, scale, Rect2i(Vector2i(((t[0] + t[1]) * 0.5).floor()), Vector2i(2, 2)), MINI_WALL)
		for r in p["water"]:
			_mini_rect(img, world, scale, r, MINI_WATER)
		for r in p["tracks"] + p["trails"]:
			_mini_rect(img, world, scale, r, MINI_WAY)
		roads.append_array(p["roads"])
		for b in p["buildings"]:
			buildings[b.get("full", b["rect"])] = true
		map.drop_plan(c)
	for r in roads:  # over all the water, for the bridges
		_mini_rect(img, world, scale, r, MINI_ROAD)
	for r in buildings:
		var at := _mini_rect(img, world, scale, r, MINI_EDGE)
		if at.size.x > 2 and at.size.y > 2:
			img.fill_rect(at.grow(-1), MINI_BUILDING)
		else:
			img.fill_rect(at, MINI_BUILDING)
	return img


## The darker ground of a high-value zone: a soft, uneven patch that covers all of its rect, the same every time
## for the same zone. No line round it.
static func _mini_blob(img: Image, world: Rect2, scale: float, area: Rect2, id: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = id.hash()
	var waves: Array = []  # [times round, phase, share]
	for w in [[2, 0.45], [3, 0.3], [5, 0.17], [9, 0.08]]:
		waves.append([w[0], rng.randf() * TAU, w[1]])
	var middle := (area.get_center() - world.position) * scale
	# A rounded shape this much wider than the rect still holds its corners.
	var half := area.size * 0.5 * 1.19 * scale
	var reach := Vector2i((half * 1.5).ceil())
	var from := Vector2i(middle) - reach
	var box := Rect2i(from, reach * 2).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := (Vector2(x + 0.5, y + 0.5) - middle) / half
			var far := pow(pow(absf(p.x), 4.0) + pow(absf(p.y), 4.0), 0.25)
			var angle := p.angle()
			var edge := 1.17
			for w in waves:
				edge += 0.16 * w[2] * sin(w[0] * angle + w[1])
			var soft := 1.0 - smoothstep(edge - 0.16, edge + 0.08, far)
			if soft > 0.0:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(MINI_ZONE, soft))


static func _mini_rect(img: Image, world: Rect2, scale: float, r: Rect2i, color: Color) -> Rect2i:
	var from := Vector2i(((Vector2(r.position) - world.position) * scale).floor())
	var to := Vector2i(((Vector2(r.end) - world.position) * scale).ceil())
	var at := Rect2i(from, to - from)
	img.fill_rect(at, color)
	return at
