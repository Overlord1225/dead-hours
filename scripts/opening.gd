extends Node3D
## What swings, lifts, runs or burns on a thing while someone has it open (player.opened, world.gd). Looks only. Made
## when it is first opened and freed once shut again, so a shut thing costs nothing to draw. Its +z is the front of the
## thing, where one stands. The map checker compiles this without autoloads: reach them by path.

const SWING := 0.25  # s to open or shut
const LOW := ["cupboard", "toolbox", "crate", "workbench", "campfire", "generator"]
const HIGH := ["wardrobe", "locker", "armoury", "shelf", "rack"]
const DARK := Color("#14100d")
const STEEL := Color("#aab4b9")
const WATER := Color("#6fb6d6")
const SOUNDING := ["fridge", "cupboard", "wardrobe", "cabinet", "locker", "armoury", "toolbox", "crate", "trunk", "generator", "workbench"]

static var _mats := {}

var shutting := false
var _moves: Array = []  # [node, property, shut, open]
var _flames: Array = []  # they flicker


## The body move for using a thing of this kind (Anim.EMOTES).
static func motion(kind: String) -> String:
	return "crouch" if kind in LOW else ("reach_up" if kind in HIGH else "reach")


## Opens or shuts `host`, of `kind` and `size`. Saying the same again changes nothing.
static func set_on(host: Node3D, on: bool, kind: String, size: Vector3) -> void:
	var now := host.get_node_or_null("Opening")
	if on == (now != null):
		return
	var sfx := host.get_node_or_null("/root/Sfx")
	if sfx != null and kind in SOUNDING:
		sfx.play("door", host.global_position, -10.0)
	if not on:
		now.shut()
		return
	var made: Node3D = (load("res://scripts/opening.gd") as GDScript).new()
	made.name = "Opening"
	host.add_child(made)
	made._build(kind, size)
	made._move(true)


func shut() -> void:
	shutting = true
	name = "Shutting"  # a new one may be opened while this one closes
	_flames.clear()
	for f in get_children():
		if f.has_meta("live"):
			f.visible = false  # flames and water stop at once
	_move(false)


func _move(open: bool) -> void:
	if _moves.is_empty():
		if not open:
			queue_free()
		return
	var tween := create_tween().set_parallel()
	for m in _moves:
		tween.tween_property(m[0], m[1], m[3] if open else m[2], SWING)
	if not open:
		tween.chain().tween_callback(queue_free)


func _process(_delta: float) -> void:
	for f in _flames:
		f.scale.y = randf_range(0.7, 1.3)


static func _mat(color: Color, glow: bool) -> StandardMaterial3D:
	var key := [color, glow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		if glow:
			m.emission_enabled = true
			m.emission = color
		_mats[key] = m
	return _mats[key]


func _add(mesh: Mesh, at: Vector3, color: Color, parent: Node3D = null, glow := false) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.material_override = _mat(color, glow)
	out.position = at
	(parent if parent != null else self as Node3D).add_child(out)
	return out


func _box(size: Vector3, at: Vector3, color: Color, parent: Node3D = null, glow := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(mesh, at, color, parent, glow)


func _cylinder(top: float, bottom: float, height: float, at: Vector3, color: Color, parent: Node3D = null,
		glow := false) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return _add(mesh, at, color, parent, glow)


func _pivot(at: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = at
	add_child(p)
	return p


func _flame(at: Vector3, r: float, h: float, color: Color) -> void:
	var f := _cylinder(0.0, r, h, at, color, null, true)
	f.set_meta("live", true)
	_flames.append(f)


## A leaf on the front, from `bottom` to `top`, hung at `hinge` (x) and reaching `width` towards the middle.
func _leaf(hinge: float, width: float, bottom: float, top: float, front: float, color: Color) -> void:
	var p := _pivot(Vector3(hinge, 0, front + 0.035))
	var way := -signf(hinge)
	_box(Vector3(width - 0.02, top - bottom, 0.035), Vector3(way * width * 0.5, (top + bottom) * 0.5, 0), color, p)
	_box(Vector3(0.04, 0.16, 0.05), Vector3(way * (width - 0.1), (top + bottom) * 0.5, 0.03), STEEL, p)
	_moves.append([p, "rotation:y", 0.0, -way * 1.75])


## The dark inside behind the leaves, with a shelf across it.
func _inside(width: float, bottom: float, top: float, front: float) -> void:
	_box(Vector3(width, top - bottom, 0.01), Vector3(0, (top + bottom) * 0.5, front + 0.012), DARK)
	_box(Vector3(width, 0.03, 0.02), Vector3(0, lerpf(bottom, top, 0.55), front + 0.022), STEEL.darkened(0.3))


## A lid over the whole top, hung along the back.
func _lid(size: Vector3, color: Color) -> void:
	_box(Vector3(size.x - 0.12, 0.01, size.z - 0.12), Vector3(0, size.y + 0.006, 0), DARK)
	var p := _pivot(Vector3(0, size.y + 0.03, -size.z * 0.5))
	_box(Vector3(size.x, 0.05, size.z), Vector3(0, 0, size.z * 0.5), color, p)
	_moves.append([p, "rotation:x", 0.0, -1.9])


func _build(kind: String, size: Vector3) -> void:
	var w := size.x
	var h := size.y
	var front := size.z * 0.5
	match kind:
		"fridge":
			_inside(w - 0.08, 0.08, h - 0.08, front)
			_leaf(-w * 0.5, w, 0.04, h - 0.04, front, Color("#e8ebec"))
		"cupboard", "wardrobe":
			var color := Color("#b0814e") if kind == "cupboard" else Color("#6e4a2c")
			var top := 0.82 if kind == "cupboard" else h - 0.1
			_inside(w - 0.1, 0.08, top, front)
			_leaf(-w * 0.5, w * 0.5, 0.05, top + 0.03, front, color)
			_leaf(w * 0.5, w * 0.5, 0.05, top + 0.03, front, color)
		"cabinet", "locker", "armoury":
			_inside(w - 0.08, 0.08, h - 0.08, front)
			_leaf(-w * 0.5, w, 0.04, h - 0.04, front, Color("#cfd3d4") if kind == "cabinet" else Color("#49523f") if kind == "armoury" else Color("#667a8f"))
		"toolbox":
			_lid(Vector3(w, 0.62, size.z), Color("#8e2a20"))
		"crate":
			_lid(size, Color("#8c6133"))
		"cart":
			_lid(size, Color("#6e4a2c"))
		"trunk":  # behind a car: the lid over its tail
			_box(Vector3(w * 0.75, 0.01, 0.6), Vector3(0, 0.22, -0.55), DARK)
			var p := _pivot(Vector3(0, 0.27, -0.9))
			_box(Vector3(w * 0.82, 0.07, 0.72), Vector3(0, 0, 0.36), Color("#4b4d52"), p)
			_moves.append([p, "rotation:x", 0.0, -1.15])
		"workbench":  # its drawer slides out
			var p := _pivot(Vector3(0, h - 0.22, front - 0.22))
			_box(Vector3(w * 0.5, 0.16, 0.44), Vector3.ZERO, Color("#6b4a2a"), p)
			_box(Vector3(w * 0.46, 0.01, 0.4), Vector3(0, 0.082, 0), DARK, p)
			_box(Vector3(0.2, 0.03, 0.03), Vector3(0, 0, 0.235), STEEL, p)
			_moves.append([p, "position:z", front - 0.22, front + 0.16])
		"generator":  # the front cover folds down off the works
			_box(Vector3(w * 0.7, h * 0.55, 0.01), Vector3(0, h * 0.47, front + 0.006), DARK)
			for x: float in [-0.2, 0.05, 0.25]:
				_box(Vector3(0.14, 0.2, 0.02), Vector3(x, h * 0.46, front + 0.015), STEEL.darkened(0.4))
			var p := _pivot(Vector3(0, h * 0.18, front + 0.035))
			_box(Vector3(w * 0.74, h * 0.58, 0.03), Vector3(0, h * 0.29, 0), Color("#b86a1c"), p)
			_moves.append([p, "rotation:x", 0.0, 1.9])
		"barrel":  # the lid comes off the water
			_cylinder(0.34, 0.34, 0.01, Vector3(0, h + 0.006, 0), WATER)
			var p := _pivot(Vector3(0, h + 0.04, 0))
			_cylinder(0.42, 0.42, 0.05, Vector3.ZERO, Color("#2c527d"), p)
			_moves.append([p, "position", Vector3(0, h + 0.04, 0), Vector3(0.5, h * 0.7, 0.2)])
			_moves.append([p, "rotation:z", 0.0, -1.2])
		"campfire":
			for i in 5:
				var at := Vector2.from_angle(TAU * i / 5.0) * 0.18
				_flame(Vector3(at.x, h + 0.2, at.y), 0.09, 0.36, Color(1.0, 0.72, 0.15))
		"stove":
			for i in 8:
				var at := Vector2.from_angle(TAU * i / 8.0) * 0.09
				_flame(Vector3(-0.22 + at.x, 0.995, 0.2 + at.y), 0.025, 0.07, Color(0.25, 0.55, 1.0))
			_cylinder(0.13, 0.11, 0.13, Vector3(-0.22, 1.09, 0.2), STEEL.darkened(0.35))
		"sink":
			var stream := _cylinder(0.012, 0.018, 0.23, Vector3(0, 1.05, -0.08), WATER, null, true)
			stream.set_meta("live", true)
			_flames.append(stream)
			_box(Vector3(0.2, 0.012, 0.16), Vector3(0, 0.946, -0.06), WATER).set_meta("live", true)
		"pump":  # the hose off its hook, the nozzle held out
			var path := [Vector3(0.36, 1.05, 0.05), Vector3(0.42, 0.45, 0.35), Vector3(0.3, 0.35, 0.6), Vector3(0.2, 0.75, 0.75)]
			for i in path.size() - 1:
				var along: Vector3 = path[i + 1] - path[i]
				var piece := _cylinder(0.03, 0.03, along.length(), (path[i] + path[i + 1]) * 0.5, Color("#1c1c20"))
				piece.quaternion = Quaternion(Vector3.UP, along.normalized())
			_box(Vector3(0.08, 0.1, 0.22), Vector3(0.2, 0.78, 0.8), STEEL)
