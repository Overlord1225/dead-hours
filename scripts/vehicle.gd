extends CharacterBody3D
## Drivable car. The driver's peer has authority over position and rotation while driving; the host
## owns it when parked. World state (fuel, driver) lives in world.gd's vehicle_state.
## The car faces +Z (like players), so heading = (sin(rotation.y), 0, cos(rotation.y)).

const TrunkScript := preload("res://scripts/vehicle_trunk.gd")
const VehicleDB := preload("res://scripts/vehicle_db.gd")
const VehicleModel := preload("res://scripts/vehicle_model.gd")
const VehicleSim := preload("res://scripts/vehicle_sim.gd")


var id := ""
var type := "sedan"  # key of VehicleDB.TYPES, set before the node enters the tree
var driver := 0  # peer id of seat 0, 0 = nobody is driving
var seats: Array = []  # peer id per seat, 0 = free. Seat 0 is the driver
var fuel := 20.0
var max_fuel := 50.0  # litres, from the type
var stats: Dictionary = {}  # VehicleDB stats of `type`
var speed := 0.0

var _engine: AudioStreamPlayer
var _last := Vector3.ZERO
var _est_speed := 0.0


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	add_to_group("vehicles")
	add_to_group("interactables")
	stats = VehicleDB.stats(type)
	max_fuel = float(stats["max_fuel"])
	seats.resize(int(stats["seats"]))
	seats.fill(0)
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
	trunk.position = Vector3(0, 0.8, -stats["size"].z * 0.5 - 0.2)
	add_child(trunk)

	_engine = AudioStreamPlayer.new()
	_engine.bus = "SFX"
	_engine.stream = Sfx.stream("engine")
	add_child(_engine)
	_last = position


func _build_body() -> void:
	var size: Vector3 = stats["size"]
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position.y = size.y * 0.5 + 0.1
	add_child(col)
	var paint := Color.from_hsv(float(id.hash() % 360) / 360.0, 0.5, 0.65)
	if type == "jeepney":
		paint = Color.from_hsv(float(id.hash() % 360) / 360.0, 0.75, 0.8)  # bright, as jeepneys are
	add_child(VehicleModel.build(type, paint))


## Host/authority hands the wheel to `peer` (0 = nobody drives, the host owns the car).
func set_driver(peer: int) -> void:
	driver = peer
	set_multiplayer_authority(peer if peer != 0 else 1)
	speed = 0.0


## Puts `peer` in a seat (0 frees it). Seat 0 is the driver seat.
func set_seat(seat: int, peer: int) -> void:
	if seat < 0 or seat >= seats.size():
		return
	seats[seat] = peer
	if seat == 0:
		set_driver(peer)


func free_seats() -> int:
	return seats.count(0)


## World position of a seat, a little below the seat surface so a standing model sits in the car.
func seat_world_pos(seat: int) -> Vector3:
	return global_transform * ((stats["seat_pos"][seat] as Vector3) - Vector3(0.0, 0.55, 0.0))


## Runs on the driver's peer every physics frame. Returns crash impact speed (0 = none).
## Input: x steers (right is positive), y is the joystick (up = -1 = gas, down = brake, then reverse).
func drive(input: Vector2, delta: float) -> float:
	var throttle := -input.y
	speed = VehicleSim.step_speed(speed, throttle, stats, delta, fuel > 0.0)
	rotation.y += VehicleSim.yaw_delta(input.x, speed, stats, delta)
	velocity = Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * speed
	move_and_slide()
	position.y = 0.0  # the City is flat, bridges included
	fuel = maxf(0.0, fuel - VehicleSim.fuel_burn(speed, stats, delta))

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
		_engine.pitch_scale = 0.6 + clampf(_est_speed / float(stats["max_speed"]), 0.0, 1.0) * 1.2
		_engine.volume_db = Sfx.volume_db_for(position) - 8.0
	elif _engine.playing:
		_engine.stop()


func prompt() -> String:
	var n: String = stats["name"]
	if free_seats() == 0:
		return "%s is full" % n
	if driver != 0:
		return "Ride in the %s (%d free)" % [n, free_seats()]
	return "Drive the %s (fuel %d/%d)" % [n, int(fuel), int(max_fuel)]


func verb(player: Node) -> String:
	if driver == 0 and player.inv.count_of("fuel_can") > 0 and fuel < max_fuel - 10.0:
		return "REFUEL"
	if free_seats() == 0:
		return "FULL"
	return "RIDE" if driver != 0 else "DRIVE"


func interact(player: Node) -> void:
	var world := get_tree().current_scene
	if driver == 0 and player.inv.count_of("fuel_can") > 0 and fuel < max_fuel - 10.0:
		player.inv.remove("fuel_can", 1)
		world.request_refuel.rpc_id(1, id)
		player.toast("Refueled the car")
		return
	if free_seats() == 0:
		return
	world.request_enter.rpc_id(1, id)
