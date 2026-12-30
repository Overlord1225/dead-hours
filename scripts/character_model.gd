extends Node3D
## Low-poly humanoid built from boxes and a sphere, with a walk cycle driven by how fast the parent moves.
## Works for players and zombies. Emits `step` once per stride for footstep sounds.

signal step

const SKIN := Color(0.87, 0.7, 0.55)
const POSE_BLEND := 0.1  # s into and out of a pose
const ACT_SECONDS := [0.2, 0.15, 0.3, 0.25]  # swing, shot, stomp, shove
const DOWN_TINT := Color(0.75, 0.3, 0.25)
const JERK := 0.35  # rad the limbs of a downed body jerk
const JERK_SHARE := 0.35  # of each half second spent jerking
const ARM_LENGTH := 0.62
const ARM_HALF := 0.075  # half the thickness of an arm
const ZOMBIE_ARM_X := 0.275  # with ARM_HALF, no wider than the zombie's collision capsule
const ARM_EASE := 4.0  # rad/s the arms come back up

static var _mats := {}
static var _silhouette_mat: StandardMaterial3D

var _torso: MeshInstance3D
var _head: MeshInstance3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_meshes: Array = []
var _leg_meshes: Array = []
var _zombie := false
var _hair: Node3D
var _last := Vector3.ZERO
var _have_last := false
var _phase := 0.0
var _speed := 0.0
var _prev_sin := 0.0

var stance := 0  # 0 none, 1 melee, 2 gun
var _held := Vector2.ZERO  # right and left arm of the last stance, to blend out of
var _blend := 0.0
var _act := -1  # the move being shown, -1 for none
var _act_t := 0.0
var _from := 0.0  # right arm where a swing left it
var _recover := 0.0
var downed := false
var arm_room := INF  # m of free space ahead of a zombie's shoulders, set by zombie.gd
var _arm_lift := PI * 0.5  # rad the arms may be raised now
var _up_mats := {}  # mesh -> the material it had before going down
var _jerk_t := randf()  # so a heap of bodies does not twitch in step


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
		_arm_l.position.x = -ZOMBIE_ARM_X
		_arm_r.position.x = ZOMBIE_ARM_X
		_arm_l.rotation.x = -1.4
		_arm_r.rotation.x = -1.4
		_torso.rotation.x = 0.12
		_head.position.z = 0.06


## Gender changes the build, hair_style and hair_color the hair, skin the head tint. Players only.
func apply_look(gender: String, hair_style: String, hair_color: Color, skin: Color) -> void:
	if _torso == null:
		return
	var female := gender == "female"
	_torso.scale = Vector3(0.86, 1.0, 0.92) if female else Vector3.ONE
	_arm_l.position.x = -0.31 if female else -0.34
	_arm_r.position.x = 0.31 if female else 0.34
	_leg_l.position.x = -0.12 if female else -0.13
	_leg_r.position.x = 0.12 if female else 0.13
	for pivot in [_leg_l, _leg_r]:
		pivot.scale.x = 0.95 if female else 1.0
	_head.material_override = _mat(skin)
	if _hair:
		_hair.queue_free()
		_hair = null
	if hair_style == "bald":
		return
	_hair = Node3D.new()
	add_child(_hair)
	var m := _mat(hair_color)
	match hair_style:
		"buzz":
			_hair_box(Vector3(0.37, 0.06, 0.37), Vector3(0, 1.82, 0), m)
		"long":
			_hair_box(Vector3(0.39, 0.12, 0.39), Vector3(0, 1.8, 0), m)
			_hair_box(Vector3(0.39, 0.5, 0.1), Vector3(0, 1.58, -0.16), m)
		"bun":
			_hair_box(Vector3(0.39, 0.12, 0.39), Vector3(0, 1.8, 0), m)
			_hair_box(Vector3(0.14, 0.14, 0.14), Vector3(0, 1.93, -0.06), m)
		_:  # short
			_hair_box(Vector3(0.39, 0.12, 0.39), Vector3(0, 1.8, 0), m)
			_hair_box(Vector3(0.39, 0.18, 0.08), Vector3(0, 1.7, -0.17), m)


func _hair_box(size: Vector3, pos: Vector3, m: Material) -> void:
	_box(size, pos, _hair).material_override = m


func set_outfit(top: Color, legs: Color) -> void:
	if _torso == null:
		return
	_torso.material_override = _mat(top)
	for m in _arm_meshes:
		m.material_override = _mat(top)
	for m in _leg_meshes:
		m.material_override = _mat(legs)


## Tints the body while it lies, so that it does not pass for dead.
func set_downed(on: bool) -> void:
	if on == downed or _torso == null:
		return
	downed = on
	if on:
		for m in [_torso] + _arm_meshes + _leg_meshes:
			_up_mats[m] = m.material_override
			m.material_override = _mat(m.material_override.albedo_color.lerp(DOWN_TINT, 0.5))
	else:
		for m in _up_mats:
			m.material_override = _up_mats[m]
		_up_mats.clear()


## A flat shape drawn where something stands in front of the body.
func set_silhouette(on: bool) -> void:
	if _torso == null or on == (_torso.material_overlay != null):
		return
	if on and _silhouette_mat == null:
		_silhouette_mat = StandardMaterial3D.new()
		_silhouette_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_silhouette_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_silhouette_mat.depth_test = BaseMaterial3D.DEPTH_TEST_INVERTED
		_silhouette_mat.albedo_color = Color(0.55, 0.75, 0.95, 0.55)
	for m in [_torso, _head] + _arm_meshes + _leg_meshes:
		m.material_overlay = _silhouette_mat if on else null


## Mixes `color` into the whole body, for good.
func tint(color: Color, share: float) -> void:
	for m in [_torso, _head] + _arm_meshes + _leg_meshes:
		m.material_override = _mat(m.material_override.albedo_color.lerp(color, share))


## Short bursts in the limbs, two a second.
func _twitch(delta: float) -> void:
	_jerk_t += delta
	var burst := fmod(_jerk_t, 0.5) / (0.5 * JERK_SHARE)
	if burst >= 1.0:
		return
	var a := sin(burst * PI) * JERK * sin(_jerk_t * 40.0)
	_arm_l.rotation.x += a
	_arm_r.rotation.x -= a
	_leg_l.rotation.x -= a
	_leg_r.rotation.x += a


## A move of a fighting player: 0 swing, 1 shot, 2 stomp, 3 shove.
func act(kind: int) -> void:
	_act = kind
	_act_t = 0.0


## Stance and moves, on top of the walk cycle already set.
func _pose(delta: float) -> void:
	if stance != 0:
		_held = Vector2(-2.2, -0.9) if stance == 1 else Vector2(-1.4, -1.4)
	_blend = move_toward(_blend, 1.0 if stance != 0 else 0.0, delta / POSE_BLEND)
	var right := lerpf(_arm_r.rotation.x, _held.x, _blend)
	var left := lerpf(_arm_l.rotation.x, _held.y, _blend)
	_recover = maxf(0.0, _recover - delta / POSE_BLEND)
	right = lerpf(right, _from, _recover)
	if _act >= 0:
		_act_t += delta
		var t := minf(_act_t / float(ACT_SECONDS[_act]), 1.0)
		var there := 1.0 - absf(2.0 * t - 1.0)  # out and back
		match _act:
			0:
				right = lerpf(-2.2, -0.3, t)
			1:
				right = lerpf(right, -1.7, there)
				left = lerpf(left, -1.7, there)
			2:
				_leg_r.rotation.x = lerpf(_leg_r.rotation.x, -1.0, there)
			3:
				right = lerpf(right, -1.5, there)
				left = lerpf(left, -1.5, there)
		if t >= 1.0:
			if _act == 0:
				_from = right
				_recover = 1.0
			_act = -1
	_arm_r.rotation.x = right
	_arm_l.rotation.x = left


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
		# Arms come down far enough to stop short of a wall ahead: at once, and back up gently.
		var most := PI * 0.5
		var free := (arm_room - ARM_HALF - 0.02) / ARM_LENGTH
		if free < 1.0:
			most = asin(maxf(free, 0.0))
		_arm_lift = minf(most, _arm_lift + ARM_EASE * delta)
		_arm_l.rotation.x = maxf(-1.4 + swing * 0.15, -_arm_lift)
		_arm_r.rotation.x = maxf(-1.4 - swing * 0.15, -_arm_lift)
	else:
		_arm_l.rotation.x = -swing * 0.8
		_arm_r.rotation.x = swing * 0.8
		_pose(delta)
	if downed:
		_twitch(delta)
	var s := sin(_phase)
	if moving and s * _prev_sin < 0.0:
		step.emit()
	_prev_sin = s
