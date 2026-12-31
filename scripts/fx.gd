extends Node3D
## Short-lived effects in the look of tools/mockup_animations.gd: bits thrown, puffs, stains, muzzle flashes and the
## ring that fills over the head. Looks only: nothing here touches the game. Each is one node with one draw call
## (a flash also has a light), and there are at most MAX_LIVE of them and MAX_STAINS stains.

const BLOOD := Color("#6e120e")
const STAIN := Color("#3d0c0a")
const DUST := Color("#9a8c72")
const PLASTER := Color("#b8b09c")
const SMOKE := Color("#8f8d86")
const MAX_LIVE := 48
const MAX_STAINS := 60
const STAIN_SECONDS := 90.0

static var _live := 0
static var _stains: Array = []
static var _box: BoxMesh
static var _puff_mesh: SphereMesh
static var _solid: StandardMaterial3D
static var _soft: StandardMaterial3D
static var _glow: StandardMaterial3D

var age := 0.0
var life := 1.0
var _kind := ""
var _from := Vector3.ZERO
var _vel: PackedVector3Array = []
var _sizes: PackedFloat32Array = []
var _spin: Array = []
var _fall := 0.0
var _color := Color.WHITE
var _multi: MultiMesh


## 0 off, 1 reduced, 2 full. Reduced where there are no settings (tools).
static func blood() -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var s: Node = tree.root.get_node_or_null("Settings") if tree else null
	return int(s.blood) if s else 1


static func _material(shaded: bool, see_through: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not shaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if see_through:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func _meshes() -> void:
	if _box != null:
		return
	_solid = _material(true, false)
	_soft = _material(true, true)
	_glow = _material(false, false)
	_box = BoxMesh.new()
	_box.size = Vector3.ONE
	_puff_mesh = SphereMesh.new()
	_puff_mesh.radius = 1.0
	_puff_mesh.height = 2.0
	_puff_mesh.radial_segments = 8
	_puff_mesh.rings = 4


## A new effect under `host`, null when there is no room or nowhere to put it.
static func _make(host: Node, kind: String, seconds: float) -> Node3D:
	if host == null or not host.is_inside_tree() or (kind != "stain" and _live >= MAX_LIVE):
		return null
	_meshes()
	var f: Node3D = load("res://scripts/fx.gd").new()
	f._kind = kind
	f.life = seconds
	f.top_level = true
	host.add_child(f)
	f.global_transform = Transform3D.IDENTITY
	return f


func _enter_tree() -> void:
	if _kind != "stain":
		_live += 1


func _exit_tree() -> void:
	if _kind != "stain":
		_live -= 1


func _many(mesh: Mesh, material: Material, count: int) -> void:
	_multi = MultiMesh.new()
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_colors = true
	_multi.mesh = mesh
	_multi.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = _multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## `n` bits thrown from `from` along `dir`.
static func spray(host: Node, from: Vector3, dir: Vector3, spread: float, n: int, color: Color, size: float, fall := 4.0,
		seconds := 0.45) -> void:
	var f := _make(host, "spray", seconds)
	if f == null:
		return
	f._from = from
	f._fall = fall
	f._many(_box, _solid, n)
	for i in n:
		f._vel.append(dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread)
		f._sizes.append(size * randf_range(0.5, 1.4))
		f._spin.append(Basis.from_euler(Vector3(randf(), randf(), 0) * 3.0))
		f._multi.set_instance_color(i, color.darkened(randf() * 0.35))
	f._process(0.0)


## A soft cloud that swells, rises and fades.
static func puff(host: Node, at: Vector3, color: Color, size: float, seconds: float) -> void:
	var f := _make(host, "puff", seconds)
	if f == null:
		return
	f._from = at
	f._color = color
	f._many(_puff_mesh, _soft, 6)
	for i in 6:
		f._vel.append(Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)) * size)
		f._sizes.append(size)
	f._process(0.0)


## A pool of radius `r` with `n - 1` drops round it, flat on the floor at `at`.
static func stain(host: Node, at: Vector3, r: float, n: int, color := STAIN) -> void:
	var f := _make(host, "stain", STAIN_SECONDS)
	if f == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var mid := at + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * r * (0.3 if i == 0 else 1.6)
		var size := r * (1.0 if i == 0 else randf_range(0.15, 0.45))
		mid.y = at.y + 0.008 + i * 0.0002 + randf() * 0.002
		st.set_color(color.darkened(randf() * 0.2))
		st.set_normal(Vector3.UP)
		for k in 9:
			st.add_vertex(mid)
			st.add_vertex(mid + Vector3(cos(k * TAU / 9.0), 0, sin(k * TAU / 9.0)) * size)
			st.add_vertex(mid + Vector3(cos((k + 1) * TAU / 9.0), 0, sin((k + 1) * TAU / 9.0)) * size)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _solid
	f.add_child(node)
	_stains = _stains.filter(func(s): return is_instance_valid(s) and not s.is_queued_for_deletion())
	_stains.append(f)
	while _stains.size() > MAX_STAINS:
		_stains.pop_front().queue_free()


static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, color: Color) -> void:
	var along := a.direction_to(b)
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := along.cross(side)
	st.set_color(color)
	for k in 4:
		var p := side * cos(k * TAU / 4.0) * r + up * sin(k * TAU / 4.0) * r
		var q := side * cos((k + 1) * TAU / 4.0) * r + up * sin((k + 1) * TAU / 4.0) * r
		for v in [a + p, b + p, b + q, a + p, b + q, a + q]:
			st.add_vertex(v)


static func _lines(host: Node, kind: String, seconds: float, rods: Array, material: bool) -> Node3D:
	var f := _make(host, kind, seconds)
	if f == null:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rods:
		_rod(st, r[0], r[1], r[2], r[3])
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _glow if material else _solid
	f.add_child(node)
	return f


## Two frames of light at the muzzle, a tracer, then smoke. `dir` is where the gun points.
static func muzzle(host: Node, at: Vector3, dir: Vector3) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	var up := side.cross(dir)
	var rods := []
	for i in 5:
		var spin := i * TAU / 5.0
		rods.append([at, at + side * cos(spin) * 0.08 + up * sin(spin) * 0.08 + dir * 0.1, 0.016, Color("#ffb53d")])
	rods.append([at, at + dir * 0.3, 0.035, Color("#fff0a8")])
	rods.append([at + dir * 0.35, at + dir * 1.2, 0.008, Color("#ffe08a")])
	var f := _lines(host, "flash", 0.07, rods, true)
	if f != null:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.75, 0.35)
		lamp.light_energy = 3.0
		lamp.omni_range = 2.2
		lamp.position = at + dir * 0.1
		f.add_child(lamp)
	puff(host, at + up * 0.02 + dir * 0.05, SMOKE, 0.035, 0.45)
	spray(host, at - dir * 0.14, side * 0.8 + Vector3.UP, 0.1, 1, Color("#c9a23c"), 0.035, 4.0, 0.5)


## A shot into a wall at `at`, flying along `dir`: a hole with cracks, chips and plaster dust.
static func impact(host: Node, at: Vector3, dir: Vector3) -> void:
	var side := dir.cross(Vector3.UP).normalized()
	var face := at - dir * 0.02
	var rods := [[face - side * 0.02, face + side * 0.02, 0.018, Color("#1d1b18")]]
	for a in [0.4, 2.3, 4.1]:
		rods.append([face, face + side * cos(a) * 0.13 + Vector3.UP * sin(a) * 0.13, 0.005, Color("#3a372f")])
	_lines(host, "hole", 12.0, rods, false)
	spray(host, face, -dir * 1.3 + Vector3.UP * 0.6, 0.9, 14, Color("#b3ab98"), 0.035)
	puff(host, face - dir * 0.06, PLASTER, 0.05, 0.55)


## A hit on a body at `at` (chest or head), by something flying along `dir`. What it looks like follows the blood
## setting: grey dust with blood off, a little red when reduced.
static func hit(host: Node, at: Vector3, dir: Vector3, head: bool, floor_y: float) -> void:
	var level := blood()
	if level == 0:
		spray(host, at, -dir * 0.6 + Vector3.UP * 0.3, 0.8, 6, Color("#e8dfc0"), 0.04, 4.0, 0.2)
		puff(host, at, SMOKE, 0.06 if head else 0.05, 0.35)
		return
	var full := level == 2
	var behind := Vector3(at.x, floor_y, at.z) + dir * (0.65 if head else 0.55)
	if head:
		spray(host, at, dir * (1.2 if full else 1.0) + Vector3.UP * (1.4 if full else 0.8), 1.5 if full else 0.7, 50 if full else 12,
			BLOOD, 0.065 if full else 0.04, 5.0, 0.6 if full else 0.5)
		if full:
			spray(host, at, dir * 0.6 + Vector3.UP * 1.8, 1.0, 8, Color("#9c8f7c"), 0.05, 5.0, 0.55)
		stain(host, behind, 0.34 if full else 0.14, 16 if full else 3)
		return
	spray(host, at, -dir * 0.6 + Vector3.UP * 0.3, 0.8, 6, Color("#8a1a14"), 0.04, 4.0, 0.2)
	spray(host, at, dir * 1.4 + Vector3.UP * 0.9, 1.1 if full else 0.6, 34 if full else 8, BLOOD, 0.055 if full else 0.035, 5.0, 0.55)
	stain(host, behind, 0.24 if full else 0.09, 12 if full else 3)


func _process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
		return
	var f := age / life
	match _kind:
		"spray":
			for i in _vel.size():
				var p := _from + _vel[i] * age + Vector3(0, -_fall * age * age, 0)
				p.y = maxf(p.y, _from.y - 1.7 if _from.y > 1.7 else 0.01)
				_multi.set_instance_transform(i, Transform3D((_spin[i] as Basis).scaled(Vector3.ONE * _sizes[i] * (1.0 - f * 0.5)), p))
		"puff":
			var size: float = _sizes[0]
			for i in _vel.size():
				var p := _from + _vel[i] * (0.6 + f * 2.0) + Vector3(0, f * size, 0)
				_multi.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size * (0.6 + f)), p))
				_multi.set_instance_color(i, Color(_color, 0.65 * (1.0 - f)))


## The ring over the head, as a node of its own that a body keeps while it works.
static func ring() -> MultiMeshInstance3D:
	_meshes()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = _puff_mesh
	multi.instance_count = 16
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = _glow
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.top_level = true
	return node


## Puts the ring round `at`, filled up to `part`, facing a camera whose basis is `view`.
static func fill_ring(node: MultiMeshInstance3D, at: Vector3, view: Basis, part: float) -> void:
	node.global_transform = Transform3D(Basis.IDENTITY, at)
	for i in 16:
		var a := i * TAU / 16.0
		var p := view.x * sin(a) * 0.11 + view.y * cos(a) * 0.11
		node.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.022), p))
		node.multimesh.set_instance_color(i, Color("#e8c547") if i <= part * 16.0 else Color("#2b2a26"))
