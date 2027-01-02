extends CharacterBody3D
## Drivable car. The driver's peer has authority over position and rotation while driving; the host
## owns it when parked. World state (fuel, driver) lives in world.gd's vehicle_state.
## The car faces +Z (like players), so heading = (sin(rotation.y), 0, cos(rotation.y)).

const TrunkScript := preload("res://scripts/vehicle_trunk.gd")
const Smooth := preload("res://scripts/smooth.gd")
const VehicleDB := preload("res://scripts/vehicle_db.gd")
const VehicleModel := preload("res://scripts/vehicle_model.gd")
const VehicleSim := preload("res://scripts/vehicle_sim.gd")
const TankScript := preload("res://scripts/vehicle_tank.gd")
const GEOM := preload("res://scripts/building_geometry.gd")


var id := ""
var type := "sedan"  # key of VehicleDB.TYPES, set before the node enters the tree
var driver := 0  # peer id of seat 0, 0 = nobody is driving
var seats: Array = []  # peer id per seat, 0 = free. Seat 0 is the driver
var fuel := 20.0
var keyed := false  # needs its key (or a hotwire) to be entered
var locked := false  # currently locked: a keyed vehicle with nobody in it
var hp := 100.0  # replicated: the driver peer changes it while driving, the host when parked
var lights := false  # replicated: headlights on
var flipped := false  # replicated: lying on its side, engine dead until it is righted
var max_fuel := 50.0  # litres, from the type
var stats: Dictionary = {}  # VehicleDB stats of `type`
var speed := 0.0

var _engine: AudioStreamPlayer
var _running := false  # a driver and an engine that can run, as of the last frame
var _last := Vector3.ZERO
var _est_speed := 0.0
var _wheels: Array = []  # the model's wheel pivots
var _rolled := 0.0  # rad the wheels have turned, by a metre of radius
var _steer := 0.0
var _last_yaw := 0.0
var _model: Node3D
var _draw: Node3D  # holds all that is seen, drawn smoothly for all but the driver (smooth.gd)
var _smooth := Smooth.new()
var _smoke: CPUParticles3D
var _lights_override := -1  # -1 automatic (on when dark), 0 off, 1 on: the driver chose
var _lamps_lit := false
var _spots: Array = []
var _roll := 0.0  # build-up of flip danger, see VehicleSim.roll_step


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
	for prop in [^".:position", ^".:rotation", ^".:hp", ^".:flipped", ^".:fuel", ^".:lights"]:
		cfg.add_property(prop)
		cfg.property_set_replication_mode(prop, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"  # fixed name: auto names differ per peer and break the replication path
	sync.replication_config = cfg
	sync.root_path = ^".."
	Net.gate_sync(sync)
	sync.synchronized.connect(func(): _smooth.push(position, rotation.y))
	add_child(sync)

	var trunk := Node3D.new()
	trunk.set_script(TrunkScript)
	trunk.vehicle_id = id
	trunk.position = Vector3(0, 0.8, -stats["size"].z * 0.5 - 0.2)
	add_child(trunk)

	var tank := Node3D.new()
	tank.set_script(TankScript)
	tank.vehicle = self
	tank.position = Vector3(float(stats["size"].x) * 0.5 + 0.35, 0.7, -float(stats["size"].z) * 0.25)
	add_child(tank)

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
	# Whole and each its own colour, however worn: nothing like the burnt and rusted wrecks at the roadsides.
	var paint := Color.from_hsv(float(id.hash() % 360) / 360.0, 0.75, 0.9)
	_draw = Node3D.new()
	_draw.name = "Draw"
	add_child(_draw)
	_model = VehicleModel.build(type, paint, VehicleModel.wear_of(id))
	_draw.add_child(_model)
	_wheels = _model.find_children("*", "Node3D", true, false).filter(func(n): return n.has_meta("wheel"))
	for lamp_name in ["LampL", "LampR"]:
		var spot := SpotLight3D.new()
		spot.spot_range = 24.0
		spot.spot_angle = 38.0
		spot.light_energy = 3.0
		spot.shadow_enabled = false
		spot.rotation = Vector3(-0.1, PI, 0.0)  # the lamps look along +Z, a spot looks along -Z; tilted a little down
		spot.visible = false
		_model.get_node(lamp_name).add_child(spot)
		_spots.append(spot)
	_smoke = CPUParticles3D.new()
	_smoke.amount = 14
	_smoke.lifetime = 1.6
	_smoke.direction = Vector3.UP
	_smoke.spread = 25.0
	_smoke.initial_velocity_min = 1.0
	_smoke.initial_velocity_max = 2.0
	_smoke.gravity = Vector3(0, 0.6, 0)
	_smoke.scale_amount_min = 0.5
	_smoke.scale_amount_max = 1.1
	var puff := SphereMesh.new()
	puff.radius = 0.22
	puff.height = 0.44
	puff.radial_segments = 6
	puff.rings = 3
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.albedo_color = Color(0.55, 0.55, 0.55, 0.6)
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.material = puff_mat
	_smoke.mesh = puff
	_smoke.position = Vector3(0, size.y + 0.1, size.z * 0.5 - 0.7)
	_smoke.emitting = false
	_draw.add_child(_smoke)


## Host/authority hands the wheel to `peer` (0 = nobody drives, the host owns the car).
func set_driver(peer: int) -> void:
	if peer != driver:
		_lights_override = -1
		if peer == 0:
			lights = false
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


## Where the car is drawn: where it is for its driver, a little behind and gliding for everyone else.
func drawn() -> Transform3D:
	return _smooth.sample(self)


## World position of a seat, a little below the seat surface so a standing model sits in the car.
func seat_world_pos(seat: int) -> Vector3:
	return drawn() * ((stats["seat_pos"][seat] as Vector3) - Vector3(0.0, 0.55, 0.0))


## The driver flips the headlights. This overrides the automatic setting until the driver leaves.
func toggle_lights() -> void:
	lights = not lights
	_lights_override = 1 if lights else 0


## Headlight spots are costly, so only the nearest few lit vehicles get real light.
func _spot_allowed() -> bool:
	var lp := get_tree().get_first_node_in_group("local_player")
	var here: Vector3 = lp.global_position if lp else global_position
	var d := position.distance_squared_to(here)
	var closer := 0
	for other in get_tree().get_nodes_in_group("vehicles"):
		if other != self and other.lights and other.position.distance_squared_to(here) < d:
			closer += 1
	return closer < VehicleSim.MAX_LIT_VEHICLES


func _set_lamps(on: bool) -> void:
	_lamps_lit = on
	for pair in _model.get_meta("lamp_mats", []):
		var mat: StandardMaterial3D = pair[0]
		mat.emission_energy_multiplier = 2.5 if on else 0.0
		mat.albedo_color = (pair[1] as Color) if on else (pair[1] as Color).darkened(0.35)


## True when the engine can run: fuel, not wrecked, not on its side.
func engine_ok() -> bool:
	return fuel > 0.0 and hp > 0.0 and not flipped


## Runs on the driver's peer every physics frame. Returns crash impact speed (0 = none).
## Input: x steers (right is positive), y is the joystick (up = -1 = gas, down = brake, then reverse).
func drive(input: Vector2, delta: float) -> float:
	var running := engine_ok()
	var throttle := -input.y
	var world := get_tree().current_scene
	var ground := VehicleSim.ground_mult(stats, world.ground_at(position)) if world != null and world.has_method("ground_at") else 1.0
	speed = VehicleSim.step_speed(speed, throttle, stats, delta, running, VehicleSim.top_mult(hp, stats), ground)
	rotation.y += VehicleSim.yaw_delta(input.x, speed, stats, delta)
	velocity = Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * speed
	var v_before := velocity
	move_and_slide()
	position.y = 0.0  # the City is flat, bridges included
	if running:
		fuel = maxf(0.0, fuel - VehicleSim.fuel_burn(speed, stats, delta, ground))
	if _lights_override == -1:
		lights = GameState.daylight() < 0.5  # dark: lamps on by themselves
	_roll = VehicleSim.roll_step(_roll, input.x, speed, stats, delta)

	var impact := 0.0
	var side_hit := false
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var c := col.get_collider() as Node
		if c == null:
			continue
		if c.is_in_group("zombies"):
			if not GEOM.same_level((c as Node3D).position.y, position.y):
				continue  # up the stairs: neither run over nor a wall
			var dmg := VehicleSim.zombie_damage(speed)
			if dmg > 0:
				c.damage.rpc_id(1, dmg)
				Sfx.play("hit", position)
				hp = maxf(0.0, hp - VehicleSim.zombie_hp_cost(speed, stats))
				speed *= VehicleSim.zombie_slow(stats)
		else:
			# Only the part of the speed that points into the surface counts: scraping along a wall is not a crash.
			var into := absf(v_before.dot(col.get_normal()))
			if into > 6.0:
				impact = maxf(impact, into)
				var lateral := absf(col.get_normal().dot(global_transform.basis.x))
				if VehicleSim.side_flips(into, lateral, stats):
					side_hit = true
				speed *= 0.2
			elif into > 1.5:
				speed *= 0.6
	if impact > 0.0:
		hp = maxf(0.0, hp - VehicleSim.crash_hp(impact, stats))
		get_tree().current_scene.request_crash.rpc_id(1, id, impact)
	if (side_hit or _roll > VehicleSim.ROLL_FLIP) and not flipped:
		flipped = true
		_roll = 0.0
		speed = 0.0
		get_tree().current_scene.request_flip.rpc_id(1, id, position, rotation.y, fuel, hp)
	return impact


func _turn_wheels(delta: float, at: Vector3, yaw: float) -> void:
	var ahead := Vector3(sin(yaw), 0.0, cos(yaw))
	var rolled := (at - _last).dot(ahead)
	if absf(rolled) > 3.0:
		rolled = 0.0  # put somewhere, not driven there
	var turned := angle_difference(_last_yaw, yaw)
	_last_yaw = yaw
	_rolled = fposmod(_rolled + rolled, 1000.0)
	var lock := clampf(turned / rolled * 2.5, -0.5, 0.5) if absf(rolled) > 0.01 else 0.0
	_steer = lerpf(_steer, lock, minf(1.0, delta * 8.0))
	for w: Node3D in _wheels:
		w.rotation = Vector3(_rolled / float(w.get_meta("wheel")), _steer if w.position.z > 0.3 else 0.0, 0.0)


func _process(delta: float) -> void:
	var seen := drawn()
	_draw.global_transform = seen
	var at := seen.origin  # the parent of the cars is not moved, so this is their position
	if delta > 0.0:
		_est_speed = lerpf(_est_speed, (at - _last).length() / delta, 0.2)
		_turn_wheels(delta, at, seen.basis.get_euler().y)  # from how the car has moved, so that every player sees it
	_last = at
	if lights != _lamps_lit:
		_set_lamps(lights)
	var spots_on := lights and _spot_allowed()
	for spot in _spots:
		spot.visible = spots_on
	# Roll onto the side when flipped, and back when righted.
	var body: Node3D = _model.get_node("Body") if _model else null
	if body:
		var side: float = float(stats["size"].x) * 0.5
		body.rotation.z = lerp_angle(body.rotation.z, PI * 0.5 if flipped else 0.0, minf(1.0, delta * 6.0))
		body.position.y = lerpf(body.position.y, side if flipped else 0.0, minf(1.0, delta * 6.0))
	if _smoke:
		var state := VehicleSim.hp_state(hp, stats)
		_smoke.emitting = state != "ok"
		_smoke.amount = 14 if state == "damaged" else 30
		(_smoke.mesh.material as StandardMaterial3D).albedo_color = Color(0.55, 0.55, 0.55, 0.6) if state == "damaged" else Color(0.12, 0.12, 0.12, 0.75)
	var running := driver != 0 and engine_ok()
	if running != _running:  # every player sees the driver come and go, so each plays it for themselves
		_running = running
		Sfx.play("engine_start" if running else "engine_stop", position)
	if running:
		if not _engine.playing:
			_engine.play()
		_engine.pitch_scale = 0.6 + clampf(_est_speed / float(stats["max_speed"]), 0.0, 1.0) * 1.2
		_engine.volume_db = Sfx.volume_db_for(position) - 8.0
		_engine.bus = Sfx.bus_for(position)
	elif _engine.playing:
		_engine.stop()


## One word for the vehicle's condition, shown in prompts and the HUD.
func condition() -> String:
	if flipped:
		return "flipped"
	var st := VehicleSim.hp_state(hp, stats)
	return "engine dead" if st == "wrecked" else ("damaged" if st == "damaged" else "")


func prompt() -> String:
	var n: String = stats["name"]
	var cond := condition()
	var extra := (", " + cond) if cond != "" else ""
	if flipped:
		return "%s is on its side" % n
	if locked:
		return "%s is locked%s" % [n, extra]
	if free_seats() == 0:
		return "%s is full" % n
	if driver != 0:
		return "Ride in the %s (%d free%s)" % [n, free_seats(), extra]
	return "Drive the %s (fuel %d/%d%s)" % [n, int(fuel), int(max_fuel), extra]


func has_key(player: Node) -> bool:
	return player.inv.count_of(VehicleDB.key_id(type, id)) > 0


func can_hotwire(player: Node) -> bool:
	if player.skills.lvl("crafting") < VehicleDB.HOTWIRE_CRAFTING:
		return false
	for tool_id in VehicleDB.HOTWIRE_TOOLS:
		if player.inv.count_of(tool_id) > 0:
			return true
	return false


func _can_repair(player: Node) -> bool:
	return driver == 0 and hp < float(stats["hp"]) * 0.9 and player.inv.count_of("repair_kit") > 0


## A motorcycle is light enough to stand up by hand; anything bigger needs a lead pipe as a lever.
func can_right(player: Node) -> bool:
	return stats.get("class", "") == "motorcycle" or player.inv.count_of("pipe") > 0


func verb(player: Node) -> String:
	if flipped:
		return "RIGHT" if can_right(player) else "FLIPPED"
	if _can_repair(player):
		return "REPAIR"
	if locked and not has_key(player):
		return "HOTWIRE" if can_hotwire(player) else "LOCKED"
	if free_seats() == 0:
		return "FULL"
	return "RIDE" if driver != 0 else "DRIVE"


func interact(player: Node) -> void:
	var world := get_tree().current_scene
	if flipped:
		if can_right(player):
			player.start_task(self, "right")
		else:
			player.toast("It needs a lead pipe as a lever to turn it back over")
		return
	if _can_repair(player):
		player.start_task(self, "repair")
		return
	if locked and not has_key(player):
		if can_hotwire(player):
			player.start_task(self, "hotwire")
		else:
			player.toast("It is locked. Find its key, or hotwire it (Crafting 2 and a pipe, hammer, knife or screwdriver).")
		return
	if free_seats() == 0:
		return
	world.request_enter.rpc_id(1, id, has_key(player))
