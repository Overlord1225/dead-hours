extends CharacterBody3D
## Drivable car. The driver's peer has authority over position and rotation while driving; the host
## owns it when parked. World state (fuel, driver) lives in world.gd's vehicle_state.
## The car faces +Z (like players), so heading = (sin(rotation.y), 0, cos(rotation.y)).

const TrunkScript := preload("res://scripts/vehicle_trunk.gd")

const MAX_FUEL := 60.0
const ACCEL := 7.0
const MAX_SPEED := 13.0
const REVERSE_SPEED := 4.0
const TURN := 1.8
const DRAG := 2.5

var id := ""
var driver := 0  # peer id, 0 = parked
var fuel := 20.0
var speed := 0.0

var _engine: AudioStreamPlayer
var _last := Vector3.ZERO
var _est_speed := 0.0


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	add_to_group("vehicles")
	add_to_group("interactables")
	_build_body()

	var cfg := SceneReplicationConfig.new()
	for prop in [^".:position", ^".:rotation"]:
		cfg.add_property(prop)
		cfg.property_set_replication_mode(prop, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"  # fixed name: auto names differ per peer and break the replication path
	sync.replication_config = cfg
	sync.root_path = ^".."
	add_child(sync)

	var trunk := Node3D.new()
	trunk.set_script(TrunkScript)
	trunk.vehicle_id = id
	trunk.position = Vector3(0, 0.8, -2.4)
	add_child(trunk)

	_engine = AudioStreamPlayer.new()
	_engine.bus = "SFX"
	_engine.stream = Sfx.stream("engine")
	add_child(_engine)
	_last = position


func _box(size: Vector3, pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	m.material_override = mat
	add_child(m)


func _build_body() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9, 1.2, 4.0)
	col.shape = shape
	col.position.y = 0.75
	add_child(col)
	var paint := Color.from_hsv(float(id.hash() % 360) / 360.0, 0.5, 0.65)
	_box(Vector3(1.9, 0.7, 4.0), Vector3(0, 0.65, 0), paint)
	_box(Vector3(1.6, 0.6, 2.0), Vector3(0, 1.25, -0.2), paint.darkened(0.15))
	_box(Vector3(1.62, 0.4, 1.9), Vector3(0, 1.28, -0.2), Color(0.2, 0.3, 0.4))
	for x in [-0.95, 0.95]:
		for z in [-1.3, 1.3]:
			_box(Vector3(0.2, 0.55, 0.55), Vector3(x, 0.28, z), Color(0.08, 0.08, 0.08))


## Host/authority hands the wheel to `peer` (0 = parked, host owns it).
func set_driver(peer: int) -> void:
	driver = peer
	set_multiplayer_authority(peer if peer != 0 else 1)
	speed = 0.0


## Runs on the driver's peer every physics frame. Returns crash impact speed (0 = none).
func drive(input: Vector2, delta: float) -> float:
	var throttle := -input.y
	if fuel <= 0.0:
		throttle = 0.0
	if throttle > 0.05:
		speed += throttle * ACCEL * delta
	elif throttle < -0.05:
		speed += throttle * ACCEL * 1.4 * delta
	else:
		speed = move_toward(speed, 0.0, DRAG * delta)
	speed = clampf(speed, -REVERSE_SPEED, MAX_SPEED)
	rotation.y -= input.x * TURN * delta * clampf(speed / 4.0, -1.0, 1.0)
	velocity = Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * speed
	move_and_slide()
	position.y = 0.0
	fuel = maxf(0.0, fuel - (0.005 + absf(throttle) * 0.03) * delta)

	var impact := 0.0
	for i in get_slide_collision_count():
		var c := get_slide_collision(i).get_collider() as Node
		if c == null:
			continue
		if c.is_in_group("zombies"):
			if absf(speed) > 3.0:
				c.damage.rpc_id(1, 100)
				Sfx.play("hit", position)
				speed *= 0.85
		elif absf(speed) > 6.0:
			impact = absf(speed)
			speed *= 0.2
		else:
			speed *= 0.6
	return impact


func _process(delta: float) -> void:
	if delta > 0.0:
		_est_speed = lerpf(_est_speed, (position - _last).length() / delta, 0.2)
	_last = position
	if driver != 0:
		if not _engine.playing:
			_engine.play()
		_engine.pitch_scale = 0.6 + clampf(_est_speed / MAX_SPEED, 0.0, 1.0) * 1.2
		_engine.volume_db = Sfx.volume_db_for(position) - 8.0
	elif _engine.playing:
		_engine.stop()


func prompt() -> String:
	if driver != 0:
		return "Car is occupied"
	return "Enter car (fuel %d/%d)" % [int(fuel), int(MAX_FUEL)]


func verb(player: Node) -> String:
	if driver != 0:
		return "BUSY"
	if player.inv.count_of("fuel_can") > 0 and fuel < MAX_FUEL - 10.0:
		return "REFUEL"
	return "ENTER"


func interact(player: Node) -> void:
	var world := get_tree().current_scene
	if driver != 0:
		return
	if player.inv.count_of("fuel_can") > 0 and fuel < MAX_FUEL - 10.0:
		player.inv.remove("fuel_can", 1)
		world.request_refuel.rpc_id(1, id)
		player.toast("Refueled the car")
		return
	world.request_enter.rpc_id(1, id)
