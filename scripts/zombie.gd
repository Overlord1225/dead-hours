extends CharacterBody3D
## 3D zombie. AI runs on the host only; position and rotation replicate to clients.
## Senses (senses.gd): sight cone and close-range sensing, both stopped by walls, and noise (hear). Paths over the world's A* grid.
## Bashes closed doors and player-built walls it is blocked by, and takes a window into or out of a building when
## that is the shorter way: it beats the glass and boards in, and climbs through a torn out one (world.window_way).

const ModelScript := preload("res://scripts/character_model.gd")
const Smooth := preload("res://scripts/smooth.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const CharData := preload("res://scripts/character_data.gd")
const Anim := preload("res://scripts/anim.gd")
const Combat := preload("res://scripts/combat.gd")
const MOVES := ["", "lunge", "stagger", "flinch"]  # seen once, see `moves`

const SPEED := 2.2
const FAST_SPEED := 3.6  # near a player's walking speed (4.0)
const NIGHT_SPEED := 5.5  # by night, after someone or a noise: a player sprinting (6.4) barely gets away
const NIGHT_FAST_SPEED := 6.8  # a fast one by night cannot be outrun
const DAY_BASH_EVERY := 0.8  # s between blows on a door, window or wall
const NIGHT_BASH_EVERY := 1.0
const DAY_NOISE_SECONDS := 18.0  # s it makes for a noise before it gives up
const NIGHT_NOISE_SECONDS := 12.0  # does not run down until morning
const FAST_SHARE := 0.1  # of zombies are that fast by day
const FAST_SHARE_NIGHT := 0.25
const NIGHT_BITE := 1.25  # times the damage by night
const NIGHT_BLOW := 2  # damage of one blow on a door, window or wall by night (1 by day)
const DRIFT_DIST := 40.0  # m: an idle one drifts toward a player this near
const GROUP_SPREAD := 1.5  # m off the middle of a group that each makes for
const LOW_TICKS := 2  # on low graphics a far one moves on every this many physics frames
const Senses := preload("res://scripts/senses.gd")
const SEEK_MAX := 20.0  # s it walks to where it lost a player, before it gives up
const REACH := 1.0
const BITE := 9.0
const Rules := preload("res://scripts/server_rules.gd")
const FAR_DIST := 25.0  # beyond this from every player: slow AI ticks
const SLEEP_DIST := 60.0  # beyond this from every player the zombie sleeps: no AI, no movement
const CHASE_MEMORY := 5.0  # s a player lost to the stairs is still followed
const DOWN_MIN := 2.5  # s a knocked down zombie lies, at least
const DOWN_MAX := 4.0
const STAGGER := 0.7  # s a shoved zombie stands dazed
const PUSH_SECONDS := 0.3  # s a shove takes to move it
const PIN_SECONDS := 2.0  # a stomped zombie cannot get up for this long
const PIN_REACH := 1.3  # m: from the ground it gets at legs this near
const PIN_BITE_EVERY := 1.0  # s between tries
const PIN_BITE_CHANCE := 0.2  # of a try landing
const PIN_BITE := 5.0  # damage: half a bite
const ROAM_SPEED := 0.45  # of walking speed, while it has no one to go after
const MARCH_SPEED := 0.6  # of walking speed, one of a horde on its way
const MARCH_STEP := 16.0  # m of its way it works out at a time
const ROAM_MIN := 6.0  # m off that it picks a spot to amble to
const ROAM_MAX := 18.0
const ROAM_REST_MIN := 2.0  # s it stands there before the next
const ROAM_REST_MAX := 7.0
const WAKE_DIST := 3.0  # m: a lurking zombie gets up for a player this near, with nothing between
const SEEN_KEEP := 2.0  # s a zombie seen lying stays in sight, at any distance
const SIGHT_SLACK := 1.5  # m
const ARM_CHECK := 0.15  # s between looks for a wall in the way of the arms
const ARM_PROBE := 0.75  # m, a little past the reach of an outstretched arm
const OUTLINE_NEAR := 12.0  # m: this near it is rimmed orange (red in attack reach, player.gd)
const STAIR_FALL_CHANCE := 0.03  # of each flight it takes, up or down: it falls and dies
const STAIR_FALL_DROP := 0.7  # m of height it has gained or lost on the flight when it falls
static var stair_fall_chance := STAIR_FALL_CHANCE  # tests make it sure to happen or not

const MAX_HP := 100

var hp := MAX_HP
var downed := false  # replicated: lying on the ground, set on the host
var crawler := false  # replicated: lost a leg and crawls, set on the host
var lurking := false  # replicated: lies as if dead until a player is near, set on the host
var hunting := ""  # replicated: the name of the player it has in sight, set on the host
var moves := 0:  # replicated: counts moves seen once, the last two bits say which (MOVES). Looks only.
	set(v):
		if v != moves and _heard_move and _model:
			_model.play(MOVES[posmod(v, 4)])
		moves = v
		_heard_move = true
var _heard_move := false  # the first value heard is history
var climbing := false:  # replicated: going through a torn out window, set on the host
	set(v):
		climbing = v
		if _model:
			_model.held_seconds = Anim.ZOMBIE_CLIMB_SECONDS
			_model.held = "climb" if v else ""
var _climb_t := 0.0  # s into the climb
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _climb_id := ""  # the window being climbed
var _stair := {}  # the flight it is on (world.flight_at)
var _stair_from := 0.0  # height it came onto the flight at
var _stair_fall := false  # whether this flight is the one that kills it
var _way := {}  # the window it is making for (world.window_way)
var _way_t := 0.0
var _rise_t := 0.0  # s left of getting up

var _down_t := 0.0
var _pin_t := 0.0  # s a stomp still holds it down
var _stagger_t := 0.0
var _push := Vector3.ZERO  # the whole way of the shove under way
var _push_t := 0.0
var _seen_t := 0.0
var _arm_t := randf() * ARM_CHECK  # spread, so a horde does not all look in one frame
var _model: Node3D
var _draw: Node3D  # holds the model, drawn smoothly away from the host (smooth.gd)
var _smooth := Smooth.new()

var _pace_roll := 1.0  # below the share, it is one of the fast ones
var _tick := 0  # physics frames since a far one last moved (low graphics)
var _owed := 0.0  # s since then
var _roam_any := false  # the last spot drifted or grouped to could not be walked to
var _bite_cd := 0.0
var _bash_cd := 0.0
var _wander := Vector3.ZERO
var _wander_t := 0.0
var _roam_to := Vector3.ZERO
var _roam_t := 0.0  # s left to reach _roam_to, 0 while it stands about
var march := Vector3.INF  # host: where a horde is headed (horde.gd), INF for any other
var march_t := 0.0  # s it keeps at it
var _march_to := Vector3.ZERO  # the step of the way it is on
var _path_t := 0.0
var _path: Array = []
var _investigate := Vector3.ZERO
var _investigate_t := 0.0
var _chased: Node3D  # the player last seen, or lately lost to the stairs
var _lost_t := 0.0  # s since sight of _chased was lost
var _near := false  # within sight range at the last frame
var _sense_t := 0.0  # until the next look
var _phase := randf()  # spreads the looks of a horde over frames: the second look comes this early
var _target: Node3D  # the player in sight at the last look
var _noticed := {}  # player name -> 0..1, at the last look
var _last_seen := Vector3.ZERO
var _after_sight := false  # walking to where a player was last seen, to search there
var _search_t := 0.0  # s of searching left
var _hunted := ""  # name of the player it is looking for
var _groan_t := randf_range(4.0, 12.0)


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build_body()
	_pace_roll = float(posmod(hash([GameState.world_seed, String(name), "pace"]), 1000)) / 1000.0
	_heard_move = multiplayer.is_server()

	var cfg := SceneReplicationConfig.new()
	for prop in [^".:position", ^".:rotation", ^".:downed", ^".:crawler", ^".:moves", ^".:lurking", ^".:hunting", ^".:climbing"]:
		cfg.add_property(prop)
		cfg.property_set_replication_mode(prop, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"  # fixed name: auto names differ per peer and break the replication path
	sync.replication_config = cfg
	sync.root_path = ^".."
	Net.gate_sync(sync)
	sync.synchronized.connect(func(): _smooth.push(position, rotation.y))
	add_child(sync)


func _build_body() -> void:
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.7
	col.shape = shape
	col.position.y = 0.85
	add_child(col)

	_draw = Node3D.new()
	_draw.name = "Draw"
	add_child(_draw)
	_model = ModelScript.new()
	_draw.add_child(_model)
	_model.setup_dead(name)
	_model.step.connect(func(): Sfx.play("step", global_position, -5.0, Sfx.ZOMBIE_HEAR))


func _process(delta: float) -> void:
	_draw.global_transform = _smooth.sample(self)
	# The model shows it on every peer: down on its back, up again, or crawling.
	_model.set_crawler(crawler)
	_model.set_downed(downed)
	_model.set_lurking(lurking)
	var lp := get_tree().get_first_node_in_group("local_player")
	if lp == null:
		return
	var d: float = position.distance_to(lp.position)
	if multiplayer.is_server():
		hunting = String(_target.name) if is_instance_valid(_target) else ""
	# Darkness limits how far you can make out a zombie.
	# By day an aimed gun is seen along as far as it reaches.
	# One seen lying down stays in sight a while, or it would pass for dead.
	_seen_t = SEEN_KEEP if downed and visible else maxf(0.0, _seen_t - delta)
	# One seen is lost a little further out than it is found, or it blinks at the edge.
	var reach: float = maxf(17.0, lp.aim_sight()) if GameState.daylight() > 0.5 else 11.0
	_near = d < (reach + SIGHT_SLACK if _near else reach)
	visible = (_near or _seen_t > 0.0) and position.y - lp.position.y <= GEOM.STOREY * 0.5 \
		and (climbing or get_tree().current_scene.can_see(position))  # half through a window it shows
	_model.set_spotting(visible and not lurking and not lp.dead and d <= OUTLINE_NEAR)  # one lying as dead is not given away
	_arm_t -= delta
	if visible and _arm_t <= 0.0:
		_arm_t = ARM_CHECK
		_model.arm_room = _arm_room()
	_groan_t -= delta
	if _groan_t <= 0.0 and not lurking:
		_groan_t = randf_range(6.0, 14.0)
		if d < Sfx.ZOMBIE_HEAR:
			Sfx.play("groan", position, 1.0, Sfx.ZOMBIE_HEAR)
			if _at_the_walls(lp):
				Sfx.play("bang" if randf() < 0.5 else "scratch", position, 0.0, Sfx.ZOMBIE_HEAR)


## Outside, against the building the local player is in.
func _at_the_walls(lp: Node3D) -> bool:
	var home: Rect2 = get_tree().current_scene.building_at(lp.position)
	var at := Vector2(position.x, position.z)
	return home.has_area() and not home.has_point(at) and home.grow(REACH).has_point(at) \
		and GEOM.floor_of(position.y) == 0


## Free space ahead of the shoulders up to a wall or a shut door, INF with none near. Looks only.
func _arm_room() -> float:
	if downed or crawler or lurking or climbing:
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
		_investigate_t = NIGHT_NOISE_SECONDS if GameState.is_night() else DAY_NOISE_SECONDS
		_path_t = 0.0
		_forget()


## Stops the search for a lost player.
func _forget() -> void:
	_after_sight = false
	_search_t = 0.0
	_hunted = ""


## Player name -> how much this zombie has noticed them, 0..1.
func notices() -> Dictionary:
	var out := _noticed.duplicate()
	if _hunted != "":
		var left := _search_t / _search_seconds() if _search_t > 0.0 else 1.0
		out[_hunted] = maxf(float(out.get(_hunted, 0.0)), Senses.SEARCH_LEVEL * left)
	return out


func _search_seconds() -> float:
	return Senses.SEARCH_SECONDS * float(Rules.SENSE["memory"][Net.rules["memory"]])


func _head(p: Node3D) -> Vector3:
	return p.global_position + Vector3(0, Senses.LOW_HEAD if p.crouching or p.in_car else Senses.EYE, 0)


func _sees_past(p: Node3D) -> bool:
	return not Senses.blocked(get_world_3d().direct_space_state, global_position + Vector3(0, Senses.EYE, 0), _head(p))


## In a car with the lights on.
func _lit(p: Node) -> bool:
	if not p.in_car:
		return false
	var peer: int = p.name.to_int()
	return get_tree().get_nodes_in_group("vehicles").any(func(v): return v.lights and v.seats.has(peer))


## One look around: the nearest player in sight, null for none.
func _look() -> Node3D:
	_noticed.clear()
	var found: Node3D = null
	var best := INF
	var forward := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var daylight := GameState.daylight()
	var mult := float(Rules.SENSE["sight"][Net.rules["sight"]])
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or not GEOM.same_level(p.position.y, position.y) or _guarded(p):
			continue  # no sight (so no bite) through a floor
		var to: Vector3 = p.position - position
		to.y = 0.0
		var d := to.length()
		var sm := _seen_mult(p)
		var reach := Senses.sight_range(daylight, _lit(p), sm, mult)
		var level := Senses.notice(d, reach, Senses.NEAR_SENSE * sm, forward.angle_to(to) < Senses.SIGHT_CONE)
		if level <= 0.0 or not _sees_past(p):
			continue
		_noticed[String(p.name)] = level
		if level >= 1.0 and d < best:
			best = d
			found = p
	if found:
		# With one in sight it is not blind to a nearer one behind it: the closest is the one it goes for.
		for p in get_tree().get_nodes_in_group("players"):
			if p == found or p.dead or not GEOM.same_level(p.position.y, position.y) or _guarded(p):
				continue
			var d := Vector2(p.position.x - position.x, p.position.z - position.z).length()
			if d < best and d <= Senses.sight_range(daylight, _lit(p), _seen_mult(p), mult) and _sees_past(p):
				_noticed[String(p.name)] = 1.0
				best = d
				found = p
	return found


## How far off `p` is noticed, as a part of the usual: stealth, the profession and crouching shrink it.
func _seen_mult(p: Node) -> float:
	var sm: float = 1.0 - 0.1 * float(p.stealth_level)  # stealth skill shrinks how far you are noticed
	sm *= CharData.mod(p.profession, "notice")
	if p.crouching:
		sm *= 0.5  # a crouched player is harder to see
	return sm


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	var world := get_tree().current_scene

	if climbing:
		_climb(delta, world)
		return

	if lurking:
		_noticed.clear()
		_target = null
		_sense_t -= delta
		if _sense_t <= 0.0:
			_sense_t = Senses.SENSE_EVERY
			for p in get_tree().get_nodes_in_group("players"):
				if not p.dead and not _guarded(p) and GEOM.same_level(p.position.y, position.y) \
						and Vector2(p.position.x - position.x, p.position.z - position.z).length() < WAKE_DIST and _sees_past(p):
					rise()
					break
		return

	# Before the search for players: a fallen zombie gets up even with nobody alive near.
	if downed or _stagger_t > 0.0 or _rise_t > 0.0:
		_noticed.clear()
		_target = null
		_sense_t = 0.0
		_reel(delta, world)
		return

	var nearest_any := INF
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead:
			continue
		nearest_any = minf(nearest_any, Vector2(p.position.x - position.x, p.position.z - position.z).length())

	if nearest_any > SLEEP_DIST:
		_noticed.clear()
		_target = null
		return

	var steps := 1
	if Settings.low_graphics and nearest_any > FAR_DIST:
		_tick += 1
		_owed += delta
		if _tick < LOW_TICKS:
			return
		steps = _tick
		delta = _owed
	_tick = 0
	_owed = 0.0

	_sense_t -= delta
	if _sense_t <= 0.0:
		_sense_t = Senses.SENSE_EVERY * (1.0 - _phase)
		_phase = 0.0
		_target = _look()
		if _target:
			_last_seen = _target.position  # only as of a look, not wherever they are since
	if not is_instance_valid(_target) or _target.dead or not GEOM.same_level(_target.position.y, position.y) or _guarded(_target):
		_target = null
	if is_instance_valid(_chased) and _guarded(_chased):
		_chased = null
	var target: Node3D = _target
	var best := INF
	if target:
		best = Vector2(target.position.x - position.x, target.position.z - position.z).length()

	var goal := Vector3.ZERO
	var has_goal := false
	if target:
		_chased = target
		_lost_t = 0.0
		_forget()
	elif _chased != null:
		# Lost to the stairs, not to distance: go on after them, wherever on the other floor they walk to.
		# Lost from sight on this floor: go to where they were last seen and search there.
		if not is_instance_valid(_chased) or _chased.dead or _lost_t >= CHASE_MEMORY:
			_chased = null
		elif _lost_t == 0.0 and GEOM.same_level(_chased.position.y, position.y):
			_hunted = String(_chased.name)
			_chased = null
			_after_sight = true
			_investigate = _last_seen
			_investigate_t = SEEK_MAX
			_path_t = 0.0
		else:
			if _lost_t == 0.0:
				_path_t = 0.0
			_lost_t += delta
			if not GEOM.same_level(_chased.position.y, position.y):
				_investigate = _chased.position
				_investigate_t = 12.0

	var searching := false
	if target:
		goal = target.position
		has_goal = true
		_investigate_t = 0.0
	elif _search_t > 0.0:
		searching = true
		if not GameState.is_night():  # by night it does not give up until morning
			_search_t -= delta
		if _search_t <= 0.0:
			_forget()
	elif _investigate_t > 0.0:
		if not GameState.is_night():
			_investigate_t -= delta
		goal = _investigate
		has_goal = true
		var flat_i := goal - position
		flat_i.y = 0.0
		if flat_i.length() < 1.5 and _walks_straight(world, goal):
			_investigate_t = 0.0
			if _after_sight:
				_after_sight = false
				_search_t = _search_seconds()
				_wander_t = 0.0
		elif _investigate_t <= 0.0:
			_forget()

	var dir := Vector3.ZERO
	if has_goal or searching:
		_roam_t = 0.0
	_way_t -= delta
	if not has_goal or crawler:
		_way = {}
	elif _way_t <= 0.0:
		_way_t = 0.5 if nearest_any < FAR_DIST else 1.5
		_way = _find_way(world, goal)
	if not _way.is_empty():
		dir = _take_way(delta, world)
	elif has_goal:
		var flat := goal - position
		flat.y = 0.0
		if flat.length() < 3.0 and _walks_straight(world, goal) and not _in_the_way(goal):
			dir = flat.normalized()
			_path_t = 0.0
		else:
			_path_t -= delta
			if _path_t <= 0.0:
				_path_t = 0.4 if nearest_any < FAR_DIST else 1.2
				_path = world.find_path(position, goal)
			dir = _follow_path(goal)
	elif searching:
		# Short looks around the spot, so that the cone sweeps.
		_wander_t -= delta
		if _wander_t <= 0.0:
			_wander_t = randf_range(0.6, 1.4)
			var back := _investigate - position
			back.y = 0.0
			var a := randf() * TAU
			_wander = back.normalized() if back.length() > 2.0 else Vector3(cos(a), 0.0, sin(a))
		dir = _wander * 0.5
	elif march != Vector3.INF:
		dir = _march(delta, world)
	else:
		dir = _roam(delta, world)

	if target:
		_bite_cd -= delta
		# A fresh look before the bite: the last one may be from before a wall came between.
		if best < reach_to(target) and _bite_cd <= 0.0 and _sees_past(target):
			_bite_cd = 1.0
			_show("lunge")
			var hard := _hard()
			if not world.bite_car(target.name.to_int(), hard):
				target.take_damage.rpc_id(target.name.to_int(), BITE * hard, true, "", String(name))

	if climbing:
		return
	velocity = dir * (Combat.CRAWL_SPEED * SPEED if crawler else _pace(has_goal)) * steps
	move_and_slide()
	position.y = world.height_at(position)
	if _falls_on_stairs(world):
		return
	if dir.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 0.2)

	_bash_cd -= delta
	if has_goal and _bash_cd <= 0.0:
		for i in get_slide_collision_count():
			var c := get_slide_collision(i).get_collider()
			if c and c.has_meta("bash_id"):
				_bash_cd = _bash_every()
				world.bash(c.get_meta("bash_id"), _blow(), position)
				break


## `after`: it is going for someone or a noise, not ambling.
func _pace(after: bool) -> float:
	var night := GameState.is_night()
	var fast := _pace_roll < (FAST_SHARE_NIGHT if night else FAST_SHARE)
	if night and after:
		return NIGHT_FAST_SPEED if fast else NIGHT_SPEED
	return FAST_SPEED if fast else SPEED


func _bash_every() -> float:
	return NIGHT_BASH_EVERY if GameState.is_night() else DAY_BASH_EVERY


func _hard() -> float:
	var hard: float = Rules.DIFFICULTY[Net.rules["difficulty"]]["bite"]
	return hard * (NIGHT_BITE if GameState.is_night() else 1.0)


func _blow() -> int:
	return NIGHT_BLOW if GameState.is_night() else 1


## Rolled once as it comes onto a flight. One that falls tumbles to the foot of it and dies there, where the body
## can be got at: nothing lies on a flight itself.
func _falls_on_stairs(world: Node) -> bool:
	var flight: Dictionary = world.flight_at(position)
	if flight != _stair:
		_stair = flight
		_stair_from = position.y
		_stair_fall = not flight.is_empty() and randf() < stair_fall_chance
	if not _stair_fall or absf(position.y - _stair_from) < STAIR_FALL_DROP:
		return false
	position = world.stair_foot(flight)
	damage(hp)
	return true


## One of a horde walks on towards `march`, a stretch at a time.
func _march(delta: float, world: Node) -> Vector3:
	march_t -= delta
	var flat := march - position
	flat.y = 0.0
	if flat.length() < 3.0:
		march = Vector3.INF
		return Vector3.ZERO
	_path_t -= delta
	if _path_t <= 0.0:
		_path_t = 1.5 + randf() * 0.5
		_march_to = position + flat.limit_length(MARCH_STEP)
		if world.is_solid_cell(Vector2i(floori(_march_to.x), floori(_march_to.z))):  # a house in the way: pass beside it
			_march_to += flat.normalized().cross(Vector3.UP) * 5.0
		_path = world.find_path(position, _march_to)
	return _follow_path(_march_to) * MARCH_SPEED


## A player who is away or only just arrived is left alone (guard.gd).
func _guarded(p: Node) -> bool:
	var guard: Variant = get_tree().current_scene.get("guard")
	return guard != null and guard.guarded(p.name.to_int())


## The window to take to `goal`, if one is shorter than the way by the doors.
func _find_way(world: Node, goal: Vector3) -> Dictionary:
	if world.building_at(position) == world.building_at(goal):
		return {}
	var path: Array = world.find_path(position, goal)
	var walk := 0.0
	var from := position
	for wp in path:
		walk += Vector2(wp.x - from.x, wp.z - from.z).length()
		from = wp
	if path.is_empty():
		walk = position.distance_to(goal) * 2.0
	var way: Dictionary = world.window_way(position, goal, walk)
	if not way.is_empty() and way.get("id", "") != _way.get("id", ""):
		_path = world.find_path(position, way["near"])
	return way


## Walks up to the window of _way, then beats it in, or climbs through a torn out one. Returns the way to walk.
func _take_way(delta: float, world: Node) -> Vector3:
	var flat: Vector3 = _way["near"] - position
	flat.y = 0.0
	if flat.length() > 0.45:
		_path_t = 0.0
		return flat.normalized() if flat.length() < 2.0 else _follow_path(_way["near"])
	var dir: Vector3 = _way["dir"]
	rotation.y = atan2(dir.x, dir.z)
	var info: Dictionary = world.window_info(_way["id"])
	if info["gone"]:
		_start_climb(world)
	elif info["broken"] and info["barricade"] <= 0:
		_way = {}  # only the glass went: no way through for the dead
		_way_t = 3.0
	else:
		_bash_cd -= delta
		if _bash_cd <= 0.0:
			_bash_cd = _bash_every()
			_show("lunge")
			world.bash("w:" + str(_way["id"]), _blow(), position)
	return Vector3.ZERO


## One at a time: the others wait their turn outside.
func _start_climb(world: Node) -> void:
	var id: String = _way["id"]
	if get_tree().get_nodes_in_group("zombies").any(func(z): return z != self and z.climbing and z._climb_id == id):
		return
	var to: Vector3 = world.climb_spot(_way["at"], _way["dir"], [get_rid()])
	if not to.is_finite():
		_way = {}
		_way_t = 3.0
		return
	_climb_id = id
	_climb_from = position
	_climb_to = to
	_climb_t = 0.0
	climbing = true


## Through the wall while the model goes over the sill. Its body does not collide on the way.
func _climb(delta: float, world: Node) -> void:
	_climb_t += delta
	var part := _climb_t / Anim.ZOMBIE_CLIMB_SECONDS
	position = _climb_from.lerp(_climb_to, smoothstep(0.25, 0.85, part))
	position.y = world.height_at(position)
	if part >= 1.0:
		_end_climb()


## Done, or stopped half way by a blow: it ends up on the side it was nearer to.
func _end_climb() -> void:
	if not climbing:
		return
	position = _climb_to if _climb_t > Anim.ZOMBIE_CLIMB_SECONDS * 0.55 else _climb_from
	climbing = false
	_climb_id = ""
	_way = {}
	_way_t = 1.0
	_path = []
	_path_t = 0.0


## With nothing to go after it ambles from spot to spot, standing a while at each.
func _roam(delta: float, world: Node) -> Vector3:
	if _roam_t > 0.0:
		_roam_t -= delta
		if _roam_t > 0.0 and Vector2(_roam_to.x - position.x, _roam_to.z - position.z).length() > 1.0:
			return _follow_path(_roam_to) * ROAM_SPEED
		_roam_t = 0.0
		_wander_t = randf_range(ROAM_REST_MIN, ROAM_REST_MAX)
		return Vector3.ZERO
	_wander_t -= delta
	if _wander_t > 0.0:
		return Vector3.ZERO
	_wander_t = 1.0  # try again soon if no way is found
	var a := randf() * TAU
	var far := randf_range(ROAM_MIN, ROAM_MAX)
	var spot := position + Vector3(cos(a), 0.0, sin(a)) * far
	var drawn: Vector3 = Vector3.INF if _roam_any else _drawn_to(far)
	if drawn != Vector3.INF:
		spot = drawn
		far = Vector2(spot.x - position.x, spot.z - position.z).length()
	_roam_any = drawn != Vector3.INF  # cleared again below once there is a way
	# A blocked spot is left alone: looking for a way to one goes through the whole grid.
	if world.is_solid_cell(Vector2i(floori(spot.x), floori(spot.z)), GEOM.floor_of(position.y)):
		return Vector3.ZERO
	var path: Array = world.find_path(position, Vector3(spot.x, position.y, spot.z))
	if path.is_empty():
		return Vector3.ZERO
	_roam_any = false
	_path = path
	_path_t = 0.0
	_roam_to = path[-1]
	_roam_t = far / (SPEED * ROAM_SPEED) * 2.0
	return Vector3.ZERO


## Where an idle one would sooner go: toward a player within DRIFT_DIST, else to the other idle ones about it.
## INF with neither.
func _drawn_to(far: float) -> Vector3:
	var best := DRIFT_DIST
	var to := Vector3.INF
	for p in get_tree().get_nodes_in_group("players"):
		var d := Vector2(p.position.x - position.x, p.position.z - position.z).length()
		if not p.dead and d < best and not _guarded(p):
			best = d
			to = p.position
	if to != Vector3.INF:
		var flat := to - position
		flat.y = 0.0
		return position + flat.limit_length(far)
	var sum := position
	var count := 1
	for z in get_tree().get_nodes_in_group("zombies"):
		if z != self and not z.lurking and not z.downed and z.hunting == "" and GEOM.same_level(z.position.y, position.y) \
				and z.position.distance_to(position) < ROAM_MAX:
			sum += z.position
			count += 1
	if count == 1:
		return Vector3.INF
	var middle := sum / count
	return Vector3(middle.x + randf_range(-GROUP_SPREAD, GROUP_SPREAD), position.y,
		middle.z + randf_range(-GROUP_SPREAD, GROUP_SPREAD))


## How near it has to be to bite. A rider sits inside a body that keeps it further off.
func reach_to(target: Node3D) -> float:
	return REACH + (0.7 if get_tree().current_scene._vehicle_of(target.name.to_int()) != "" else 0.0)


## Down or staggered: it only slides with the shove, until the time is up.
func _reel(delta: float, world: Node) -> void:
	if _push_t > 0.0:
		velocity = _push * (minf(delta, _push_t) / PUSH_SECONDS / delta)
		_push_t -= delta
		move_and_slide()
		position.y = world.height_at(position)
	_stagger_t = maxf(0.0, _stagger_t - delta)
	_rise_t = maxf(0.0, _rise_t - delta)
	if downed:
		if _pin_t > 0.0:
			_pin_t -= delta
			_claw_legs(delta, world)
		_down_t -= delta
		if _down_t <= 0.0:
			get_up()


## Held down under a boot, it still gets at the legs of one standing over it.
func _claw_legs(delta: float, world: Node) -> void:
	_bite_cd -= delta
	if _bite_cd > 0.0:
		return
	for p in get_tree().get_nodes_in_group("players"):
		if p.dead or p.in_car or not GEOM.same_level(p.position.y, position.y) \
				or Vector2(p.position.x - position.x, p.position.z - position.z).length() > PIN_REACH or not _sees_past(p):
			continue
		_bite_cd = PIN_BITE_EVERY
		if randf() < PIN_BITE_CHANCE:
			var hard := _hard()
			p.take_damage.rpc_id(p.name.to_int(), PIN_BITE * hard, true, "legs", String(name))
		return


## Host only. A zombie already down is left alone, so more hits do not keep it there.
func knock_down() -> void:
	if not multiplayer.is_server() or downed or crawler or lurking:
		return
	_end_climb()
	downed = true
	_rise_t = 0.0
	_down_t = randf_range(DOWN_MIN, DOWN_MAX)


func get_up() -> void:
	if not downed:
		return
	downed = false
	_down_t = 0.0
	_pin_t = 0.0
	_bite_cd = 0.5
	_rise_t = Anim.ZOMBIE_GETUP_SECONDS


## Host only. A lurking zombie gets up.
func rise() -> void:
	if not lurking:
		return
	lurking = false
	_bite_cd = 0.5
	_rise_t = Anim.ZOMBIE_GETUP_SECONDS


## Shows a move on every peer.
func _show(move: String) -> void:
	@warning_ignore("integer_division")
	moves = (moves / 4 + 1) * 4 + MOVES.find(move)


## Host only.
func lose_leg() -> void:
	if not multiplayer.is_server() or crawler or hp <= 0:
		return
	_end_climb()
	downed = false
	lurking = false
	_down_t = 0.0
	_rise_t = 0.0
	crawler = true


## False if a floor or the side of a flight may be between here and `goal`, however near it is.
func _walks_straight(world: Node, goal: Vector3) -> bool:
	if not GEOM.same_level(goal.y, position.y):
		return false
	var flight: Dictionary = world.flight_at(position)
	return flight == world.flight_at(goal) and (not flight.is_empty() or world.clear_of_flights(position, goal))


## Whether furniture or a wall stands between the body and `goal`, low down. One it can bash does not count: it
## walks into that and bashes it.
func _in_the_way(goal: Vector3) -> bool:
	var to := goal - position
	to.y = 0.0
	var side := to.normalized().cross(Vector3.UP) * 0.3
	var space := get_world_3d().direct_space_state
	for s: Vector3 in [side, -side]:
		var from: Vector3 = global_position + Vector3(0, 0.4, 0) + s
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + to, 0xFFFFFFFF, [get_rid()]))
		if not hit.is_empty() and hit["collider"] is StaticBody3D and not hit["collider"].has_meta("bash_id"):
			return true
	return false


func _follow_path(goal: Vector3) -> Vector3:
	while not _path.is_empty():
		var wp: Vector3 = _path[0]
		var to := wp - position
		to.y = 0.0
		# The close grid's waypoints (world._fine_path) are rounded no wider than they lie apart.
		if to.length() < (0.6 if fposmod(wp.x, 1.0) == 0.5 and fposmod(wp.z, 1.0) == 0.5 else 0.2):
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
	rise()
	if hp <= 0:
		_end_climb()
		var world := get_tree().current_scene
		if world != null and world.has_method("add_corpse"):
			world.add_corpse(String(name), position, rotation.y, crawler)
		queue_free()


## A weapon hit, which may knock the zombie down.
@rpc("any_peer", "call_local", "reliable")
func strike(amount: int, chance: float) -> void:
	if not multiplayer.is_server():
		return
	var stomped := downed and chance <= 0.0  # only a stomp has no chance of its own to floor
	damage(amount)
	if hp <= 0:
		return
	if stomped:
		_pin_t = PIN_SECONDS
		_down_t = maxf(_down_t, PIN_SECONDS)
	if Combat.takes_leg(amount, randf()):
		lose_leg()
	elif randf() < clampf(chance, 0.0, 1.0):
		knock_down()
	if not downed:
		_show("flinch")


## Pushed back and dazed by a player, without harm.
@rpc("any_peer", "call_local", "reliable")
func shove(push: Vector3, chance: float) -> void:
	if not multiplayer.is_server() or downed or lurking or hp <= 0 or not push.is_finite():
		return
	_end_climb()
	_push = Vector3(push.x, 0.0, push.z).limit_length(2.0)
	_push_t = PUSH_SECONDS
	_stagger_t = STAGGER
	_show("stagger")
	if randf() < clampf(chance, 0.0, 1.0):
		knock_down()
