extends CharacterBody3D
## 3D zombie. AI runs on the host only; position and rotation replicate to clients.
## Senses: sight cone, close-range sensing, and noise (hear). Paths over the world's A* grid.
## Bashes closed doors and player-built walls it is blocked by.

const ModelScript := preload("res://scripts/character_model.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const CharData := preload("res://scripts/character_data.gd")

const SPEED := 2.2
const SIGHT := 14.0
const SIGHT_CONE := 1.2  # radians, half-angle
const NEAR_SENSE := 3.5
const REACH := 1.0
const BITE := 10.0
const Rules := preload("res://scripts/server_rules.gd")
const FAR_DIST := 25.0  # beyond this from every player: slow AI ticks
const SLEEP_DIST := 60.0  # beyond this from every player the zombie sleeps: no AI, no movement
const CHASE_MEMORY := 5.0  # s a player lost to the stairs is still followed
const DOWN_MIN := 2.5  # s a knocked down zombie lies, at least
const DOWN_MAX := 4.0
const STAGGER := 0.7  # s a shoved zombie stands dazed
const PUSH_SECONDS := 0.3  # s a shove takes to move it
const SEEN_KEEP := 2.0  # s a zombie seen lying stays in sight, at any distance
const ARM_CHECK := 0.15  # s between looks for a wall in the way of the arms
const ARM_PROBE := 0.75  # m, a little past the reach of an outstretched arm

var hp := 50
var downed := false  # replicated: lying on the ground, set on the host

var _down_t := 0.0
var _stagger_t := 0.0
var _push := Vector3.ZERO  # the whole way of the shove under way
var _push_t := 0.0
var _seen_t := 0.0
var _arm_t := randf() * ARM_CHECK  # spread, so a horde does not all look in one frame
var _model: Node3D

var _bite_cd := 0.0
var _bash_cd := 0.0
var _wander := Vector3.ZERO
var _wander_t := 0.0
var _path_t := 0.0
var _path: Array = []
var _investigate := Vector3.ZERO
var _investigate_t := 0.0
var _chased: Node3D  # the player last seen, or lately lost to the stairs
var _lost_t := 0.0  # s since sight of _chased was lost
var _groan_t := randf_range(4.0, 12.0)


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build_body()

	var cfg := SceneReplicationConfig.new()
	for prop in [^".:position", ^".:rotation", ^".:downed"]:
		cfg.add_property(prop)
		cfg.property_set_replication_mode(prop, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"  # fixed name: auto names differ per peer and break the replication path
	sync.replication_config = cfg
	sync.root_path = ^".."
	Net.gate_sync(sync)
	add_child(sync)


func _build_body() -> void:
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.7
	col.shape = shape
	col.position.y = 0.85
	add_child(col)

	_model = ModelScript.new()
	add_child(_model)
	var shade := float(name.hash() % 100) / 100.0
	_model.setup(
		Color.from_hsv(0.08 + shade * 0.5, 0.3, 0.35),
		Color(0.2 + shade * 0.1, 0.22, 0.28),
		Color(0.55, 0.68, 0.45), true)
	_model.step.connect(func(): Sfx.play("step", global_position, -10.0))


func _process(delta: float) -> void:
	# A downed zombie lies on its back, on every peer.
	var w := 1.0 - exp(-12.0 * delta)
	_model.rotation.x = lerpf(_model.rotation.x, -PI * 0.5 if downed else 0.0, w)
	_model.position.y = lerpf(_model.position.y, 0.2 if downed else 0.0, w)
	_model.set_downed(downed)
	var lp := get_tree().get_first_node_in_group("local_player")
	if lp == null:
		return
	var d: float = position.distance_to(lp.position)
	# Darkness limits how far you can make out a zombie.
	# By day an aimed gun is seen along as far as it reaches.
	# One seen lying down stays in sight a while, or it would pass for dead.
	_seen_t = SEEN_KEEP if downed and visible else maxf(0.0, _seen_t - delta)
	var near: bool = d < (maxf(17.0, lp.aim_sight()) if GameState.daylight() > 0.5 else 11.0)
	visible = (near or _seen_t > 0.0) and position.y - lp.position.y <= GEOM.STOREY * 0.5 \
		and get_tree().current_scene.can_see(position)
	_arm_t -= delta
	if visible and _arm_t <= 0.0:
		_arm_t = ARM_CHECK
		_model.arm_room = _arm_room()
	_groan_t -= delta
	if _groan_t <= 0.0:
		_groan_t = randf_range(6.0, 14.0)
		if d < 22.0:
			Sfx.play("groan", position, -4.0)


## Free space ahead of the shoulders up to a wall or a shut door, INF with none near. Looks only.
func _arm_room() -> float:
	if downed:
		return INF
	var space := get_world_3d().direct_space_state
	var ahead := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var side := Vector3(ahead.z, 0.0, -ahead.x) * 0.34
	var room := INF
	for s in [side, -side]:
		var from: Vector3 = global_position + Vector3(0, 1.45, 0) + s
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + ahead * ARM_PROBE, 0xFFFFFFFF, [get_rid()]))
		if not hit.is_empty() and hit["collider"] is StaticBody3D:
			room = minf(room, from.distance_to(hit["position"]))
	return room


## Called by the world (host) when a noise happens within range.
func hear(pos: Vector3) -> void:
	if _investigate_t <= 0.0 or randf() < 0.5:
		_investigate = pos
		_investigate_t = 12.0
		_path_t = 0.0


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	var world := get_tree().current_scene

	# Before the search for players: a fallen zombie gets up even with nobody alive near.
	if downed or _stagger_t > 0.0:
		_reel(delta, world)
		return

	var target: Node3D = null
	var best := SIGHT
	var nearest_any := INF
	var forward := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead:
			continue
		var to: Vector3 = p.position - position
		to.y = 0.0
		var d := to.length()
		nearest_any = minf(nearest_any, d)
		if not GEOM.same_level(p.position.y, position.y):
			continue  # no sight (so no bite) through a floor
		var sm: float = 1.0 - 0.1 * float(p.stealth_level)  # stealth skill shrinks how far you are noticed
		sm *= CharData.mod(p.profession, "notice")
		if p.crouching:
			sm *= 0.5  # a crouched player is harder to see
		if d < minf(best, SIGHT * sm) and (d < NEAR_SENSE * sm or forward.angle_to(to) < SIGHT_CONE):
			best = d
			target = p

	if nearest_any > SLEEP_DIST:
		return

	var goal := Vector3.ZERO
	var has_goal := false
	if target:
		_chased = target
		_lost_t = 0.0
	elif _chased != null:
		# Lost to the stairs, not to distance: go on after them, wherever on the other floor they walk to.
		var gone: bool = not is_instance_valid(_chased) or _chased.dead or _lost_t >= CHASE_MEMORY
		if gone or (_lost_t == 0.0 and GEOM.same_level(_chased.position.y, position.y)):
			_chased = null
		else:
			if _lost_t == 0.0:
				_path_t = 0.0
			_lost_t += delta
			if not GEOM.same_level(_chased.position.y, position.y):
				_investigate = _chased.position
				_investigate_t = 12.0

	if target:
		goal = target.position
		has_goal = true
		_investigate_t = 0.0
	elif _investigate_t > 0.0:
		_investigate_t -= delta
		goal = _investigate
		has_goal = true
		var flat_i := goal - position
		flat_i.y = 0.0
		if flat_i.length() < 1.5 and _walks_straight(world, goal):
			_investigate_t = 0.0

	var dir := Vector3.ZERO
	if has_goal:
		var flat := goal - position
		flat.y = 0.0
		if flat.length() < 3.0 and _walks_straight(world, goal):
			dir = flat.normalized()
			_path_t = 0.0
		else:
			_path_t -= delta
			if _path_t <= 0.0:
				_path_t = 0.4 if nearest_any < FAR_DIST else 1.2
				_path = world.find_path(position, goal)
			dir = _follow_path(goal)
	else:
		_wander_t -= delta
		if _wander_t <= 0.0:
			_wander_t = randf_range(1.0, 3.0)
			var a := randf() * TAU
			_wander = Vector3(cos(a), 0.0, sin(a)) if randf() < 0.6 else Vector3.ZERO
		dir = _wander * 0.4

	if target:
		_bite_cd -= delta
		if best < REACH and _bite_cd <= 0.0:
			_bite_cd = 1.0
			var hard: float = Rules.DIFFICULTY[Net.rules["difficulty"]]["bite"]
			target.take_damage.rpc_id(target.name.to_int(), BITE * hard, true)

	velocity = dir * SPEED
	move_and_slide()
	position.y = world.height_at(position)
	if dir.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 0.2)

	_bash_cd -= delta
	if has_goal and _bash_cd <= 0.0:
		for i in get_slide_collision_count():
			var c := get_slide_collision(i).get_collider()
			if c and c.has_meta("bash_id"):
				_bash_cd = 1.0
				world.bash(c.get_meta("bash_id"), 1)
				break


## Down or staggered: it only slides with the shove, until the time is up.
func _reel(delta: float, world: Node) -> void:
	if _push_t > 0.0:
		velocity = _push * (minf(delta, _push_t) / PUSH_SECONDS / delta)
		_push_t -= delta
		move_and_slide()
		position.y = world.height_at(position)
	_stagger_t = maxf(0.0, _stagger_t - delta)
	if downed:
		_down_t -= delta
		if _down_t <= 0.0:
			get_up()


## Host only. A zombie already down is left alone, so more hits do not keep it there.
func knock_down() -> void:
	if not multiplayer.is_server() or downed:
		return
	downed = true
	_down_t = randf_range(DOWN_MIN, DOWN_MAX)


func get_up() -> void:
	if not downed:
		return
	downed = false
	_down_t = 0.0
	_bite_cd = 0.5


## False if a floor or the side of a flight may be between here and `goal`, however near it is.
func _walks_straight(world: Node, goal: Vector3) -> bool:
	if not GEOM.same_level(goal.y, position.y):
		return false
	var flight: Dictionary = world.flight_at(position)
	return flight == world.flight_at(goal) and (not flight.is_empty() or world.clear_of_flights(position, goal))


func _follow_path(goal: Vector3) -> Vector3:
	while not _path.is_empty():
		var wp: Vector3 = _path[0]
		var to := wp - position
		to.y = 0.0
		if to.length() < 0.6:
			_path.pop_front()
		else:
			return to.normalized()
	var flat := goal - position
	flat.y = 0.0
	return flat.normalized()


@rpc("any_peer", "call_local", "reliable")
func damage(amount: int) -> void:
	if not multiplayer.is_server() or hp <= 0:
		return
	hp -= amount
	if hp <= 0:
		var world := get_tree().current_scene
		if world != null and world.has_method("add_corpse"):
			world.add_corpse(String(name), position, rotation.y)
		queue_free()


## A weapon hit, which may knock the zombie down.
@rpc("any_peer", "call_local", "reliable")
func strike(amount: int, chance: float) -> void:
	if not multiplayer.is_server():
		return
	damage(amount)
	if hp > 0 and randf() < clampf(chance, 0.0, 1.0):
		knock_down()


## Pushed back and dazed by a player, without harm.
@rpc("any_peer", "call_local", "reliable")
func shove(push: Vector3, chance: float) -> void:
	if not multiplayer.is_server() or downed or hp <= 0 or not push.is_finite():
		return
	_push = Vector3(push.x, 0.0, push.z).limit_length(2.0)
	_push_t = PUSH_SECONDS
	_stagger_t = STAGGER
	if randf() < clampf(chance, 0.0, 1.0):
		knock_down()
