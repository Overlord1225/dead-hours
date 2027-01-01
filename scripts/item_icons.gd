extends RefCounted
## A picture of every item for the bag, the containers and the menus, drawn from the item's own model (the one seen on
## the ground): a small software rasteriser, so it needs no viewport, works headless and is the same on every device.
## The colours are the model's, dulled as the town is, with a pale rim so that dark things show on a dark slot.

const WeaponModels := preload("res://scripts/weapon_models.gd")
const ItemModels := preload("res://scripts/item_models.gd")

const DIR := "res://assets/ui/items"
const SIDE := 128  # px of the picture kept; drawn twice this wide and shrunk, for smooth edges
const FILL := 0.9  # share of the square the thing takes
const RIM := Color(0.83, 0.8, 0.73, 0.85)
const LIGHT := Vector3(-0.4, 0.75, 0.55)

static var _base := {}  # key -> Image, SIDE wide
static var _cache := {}  # "key:px" -> ImageTexture


static func icon(id: String, px: int) -> Texture2D:
	var key := "key" if id.begins_with("key:") else id
	var full := "%s:%d" % [key, px]
	if not _cache.has(full):
		var img: Image = picture(key).duplicate()
		if px != SIDE:
			img.resize(px, px, Image.INTERPOLATE_LANCZOS)
		_cache[full] = ImageTexture.create_from_image(img)
	return _cache[full]


static func path(key: String) -> String:
	return "%s/%s.png" % [DIR, key]


static func picture(key: String) -> Image:
	if not _base.has(key):
		if ResourceLoader.exists(path(key)):
			var img: Image = (load(path(key)) as Texture2D).get_image()
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			_base[key] = img
		else:
			_base[key] = draw(key)
	return _base[key]


## How the thing is turned towards the eye: x across the picture, y up it, z out of it.
static func _view(id: String) -> Basis:
	if WeaponModels.has(id) and id != "stone":
		# Seen from the side, laid across the square from corner to corner.
		var side := Basis(Vector3.UP, PI * 0.5) if id in WeaponModels.FORWARD else Basis.IDENTITY
		var turn := PI * 0.25 if id in WeaponModels.FORWARD else -PI * 0.25
		return Basis(Vector3.BACK, turn) * Basis(Vector3.RIGHT, 0.2) * side
	return Basis(Vector3.RIGHT, 0.85) * Basis(Vector3.UP, 0.55)


static func draw(id: String) -> Image:
	var mesh: ArrayMesh = WeaponModels.mesh_of(id) if WeaponModels.has(id) and id != "stone" else ItemModels.item_mesh(id)
	var view := _view(id)
	var tris: Array = []  # [a, b, c, colour]
	var low := Vector2(INF, INF)
	var high := -low
	var light := LIGHT.normalized()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count := idx.size() if not idx.is_empty() else pts.size()
		for i in range(0, count - 2, 3):
			var ia := idx[i] if not idx.is_empty() else i
			var ib := idx[i + 1] if not idx.is_empty() else i + 1
			var ic := idx[i + 2] if not idx.is_empty() else i + 2
			var a := view * pts[ia]
			var b := view * pts[ib]
			var c := view * pts[ic]
			var n := (b - a).cross(c - a).normalized()
			if n.z < 0.0:
				n = -n
			var base: Color = cols[ia] if not cols.is_empty() else Color.GRAY
			# Lifted a little: at this size the dulled paint of the ground models reads as black.
			var shade := 0.72 + 0.55 * maxf(n.dot(light), 0.0)
			var col := base.lerp(Color(0.8, 0.76, 0.68), 0.12)
			tris.append([a, b, c, Color(minf(col.r * shade, 1.0), minf(col.g * shade, 1.0), minf(col.b * shade, 1.0))])
			for v: Vector3 in [a, b, c]:
				low = low.min(Vector2(v.x, v.y))
				high = high.max(Vector2(v.x, v.y))

	var wide := SIDE * 2
	var data := PackedByteArray()
	data.resize(wide * wide * 4)
	var depth := PackedFloat32Array()
	depth.resize(wide * wide)
	depth.fill(-INF)
	var size := high - low
	var scale := wide * FILL / maxf(maxf(size.x, size.y), 0.001)
	var middle := (low + high) * 0.5
	for t: Array in tris:
		var p: Array = []
		for k in 3:
			var v: Vector3 = t[k]
			p.append(Vector3((v.x - middle.x) * scale + wide * 0.5, (middle.y - v.y) * scale + wide * 0.5, v.z))
		var a: Vector3 = p[0]
		var b: Vector3 = p[1]
		var c: Vector3 = p[2]
		var area := (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
		if absf(area) < 0.0001:
			continue
		var col: Color = t[3]
		var r := int(col.r * 255.0)
		var g := int(col.g * 255.0)
		var bl := int(col.b * 255.0)
		for y in range(maxi(0, int(floor(minf(a.y, minf(b.y, c.y))))), mini(wide, int(ceil(maxf(a.y, maxf(b.y, c.y)))) + 1)):
			for x in range(maxi(0, int(floor(minf(a.x, minf(b.x, c.x))))), mini(wide, int(ceil(maxf(a.x, maxf(b.x, c.x)))) + 1)):
				var px := x + 0.5
				var py := y + 0.5
				var wa := ((b.x - px) * (c.y - py) - (b.y - py) * (c.x - px)) / area
				var wb := ((c.x - px) * (a.y - py) - (c.y - py) * (a.x - px)) / area
				var wc := 1.0 - wa - wb
				if wa < -0.001 or wb < -0.001 or wc < -0.001:
					continue
				var z := wa * a.z + wb * b.z + wc * c.z
				var at := y * wide + x
				if z <= depth[at]:
					continue
				depth[at] = z
				data[at * 4] = r
				data[at * 4 + 1] = g
				data[at * 4 + 2] = bl
				data[at * 4 + 3] = 255
	var img := Image.create_from_data(wide, wide, false, Image.FORMAT_RGBA8, data)
	img.resize(SIDE, SIDE, Image.INTERPOLATE_BILINEAR)
	_rim(img)
	return img


## A pale line, 2 px wide, around the shape.
static func _rim(img: Image) -> void:
	var data := img.get_data()
	var solid := PackedByteArray()
	solid.resize(SIDE * SIDE)
	for i in SIDE * SIDE:
		solid[i] = 1 if data[i * 4 + 3] > 110 else 0
	var near: Array[int] = []
	for y in range(-2, 3):
		for x in range(-2, 3):
			if (x != 0 or y != 0) and x * x + y * y <= 5:
				near.append(y * SIDE + x)
	for y in range(2, SIDE - 2):
		for x in range(2, SIDE - 2):
			var at := y * SIDE + x
			if solid[at] == 1:
				continue
			for off in near:
				if solid[at + off] == 1:
					img.set_pixel(x, y, RIM)
					break
