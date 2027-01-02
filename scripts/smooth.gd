extends RefCounted
## Draws a synced body a little behind the last state received, blended between states, so that it glides instead of
## jumping. The body itself stays where the network put it: hit and bite checks use that. Only what is hung under the
## body's "Draw" node moves.

const DELAY := 0.1  # s the drawing runs behind
const SNAP := 4.0  # m between two states that is a move, not a walk: drawn there at once

var _states: Array = []  # [time, position, yaw], oldest first
var _key := 0


## A new state has arrived. A change of `key` (into a car, dead or alive) is not blended either.
func push(position: Vector3, yaw: float, key: int = 0) -> void:
	var now := _now()
	if not _states.is_empty():
		var last: Array = _states.back()
		if key != _key or position.distance_to(last[1]) > SNAP:
			_states.clear()
		elif now - float(last[0]) < 0.002:  # several read in one frame: the newest counts
			_states.pop_back()
	_key = key
	_states.append([now, position, yaw])


## Where `body` is drawn now. Its own transform for its owner, and until something has arrived.
func sample(body: Node3D) -> Transform3D:
	if body.is_inside_tree() and body.is_multiplayer_authority():
		_states.clear()
	if _states.is_empty() or not body.is_inside_tree():
		return body.global_transform
	var at := _now() - DELAY
	while _states.size() > 1 and float(_states[1][0]) <= at:
		_states.pop_front()
	var a: Array = _states[0]
	var b: Array = _states[mini(1, _states.size() - 1)]
	var span := float(b[0]) - float(a[0])
	var part := clampf((at - float(a[0])) / span, 0.0, 1.0) if span > 0.0 else 0.0
	return Transform3D(Basis(Vector3.UP, lerp_angle(a[2], b[2], part)), (a[1] as Vector3).lerp(b[1], part))


func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0
