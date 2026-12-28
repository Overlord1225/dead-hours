extends Node3D
## Low-poly humanoid built from boxes and a sphere, with a walk cycle driven by how fast the parent moves.
## Works for players and zombies. Emits `step` once per stride for footstep sounds.

signal step

const SKIN := Color(0.87, 0.7, 0.55)

static var _mats := {}

var _torso: MeshInstance3D
var _head: MeshInstance3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_meshes: Array = []
var _leg_meshes: Array = []
var _zombie := false
var _last := Vector3.ZERO
var _have_last := false
var _phase := 0.0
var _speed := 0.0
var _prev_sin := 0.0


static func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		_mats[key] = m
	return _mats[key]


func _box(size: Vector3, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	parent.add_child(m)
	return m


func _limb(pivot_pos: Vector3, size: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pivot_pos
	add_child(pivot)
	_box(size, Vector3(0, -size.y * 0.5, 0), pivot)
	return pivot


func setup(top: Color, legs: Color, skin: Color = SKIN, zombie: bool = false) -> void:
	_zombie = zombie
	_torso = _box(Vector3(0.52, 0.7, 0.28), Vector3(0, 1.15, 0), self)
	_head = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.18
	s.height = 0.36
	s.radial_segments = 8
	s.rings = 4
	_head.mesh = s
	_head.position = Vector3(0, 1.66, 0)
	_head.material_override = _mat(skin)
	add_child(_head)

	_arm_l = _limb(Vector3(-0.34, 1.47, 0), Vector3(0.15, 0.62, 0.15))
	_arm_r = _limb(Vector3(0.34, 1.47, 0), Vector3(0.15, 0.62, 0.15))
	_leg_l = _limb(Vector3(-0.13, 0.8, 0), Vector3(0.19, 0.8, 0.19))
	_leg_r = _limb(Vector3(0.13, 0.8, 0), Vector3(0.19, 0.8, 0.19))
	for pivot in [_arm_l, _arm_r]:
		_arm_meshes.append(pivot.get_child(0))
	for pivot in [_leg_l, _leg_r]:
		_leg_meshes.append(pivot.get_child(0))
	set_outfit(top, legs)
	if zombie:
		_arm_l.rotation.x = -1.4
		_arm_r.rotation.x = -1.4
		_torso.rotation.x = 0.12
		_head.position.z = 0.06


func set_outfit(top: Color, legs: Color) -> void:
	if _torso == null:
		return
	_torso.material_override = _mat(top)
	for m in _arm_meshes:
		m.material_override = _mat(top)
	for m in _leg_meshes:
		m.material_override = _mat(legs)


func _process(delta: float) -> void:
	if delta <= 0.0 or _torso == null:
		return
	var gp := global_position
	if _have_last:
		var d := gp - _last
		d.y = 0.0
		_speed = lerpf(_speed, d.length() / delta, 0.3)
	_last = gp
	_have_last = true

	var moving := _speed > 0.4
	if moving:
		_phase += _speed * delta * 2.4
	var swing := sin(_phase) * 0.75 * clampf(_speed / 3.0, 0.0, 1.0)
	_leg_l.rotation.x = swing
	_leg_r.rotation.x = -swing
	if _zombie:
		_arm_l.rotation.x = -1.4 + swing * 0.15
		_arm_r.rotation.x = -1.4 - swing * 0.15
	else:
		_arm_l.rotation.x = -swing * 0.8
		_arm_r.rotation.x = swing * 0.8
	var s := sin(_phase)
	if moving and s * _prev_sin < 0.0:
		step.emit()
	_prev_sin = s
