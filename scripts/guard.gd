extends Node
## Players who are away (the app in the background, or nothing heard from them) and the few seconds of safety a player
## gets on joining, rejoining and coming back. Zombies leave a guarded player alone, and their own game takes no
## damage while `safe` runs. A node of the world with the same path on every peer.

const SAFE_SECONDS := 5.0
const SILENT_SECONDS := 3.0  # a player not heard from this long is away
const BEAT := 1.0  # s between a client's signs of life
const AWAY_REJOIN := 5.0  # s in the background after which a client joins again: ENet never drops a link sooner

var safe := 0.0  # the local player's seconds of safety left
var _paused := false  # this app is in the background
var _joined := false  # the local player has been in the loaded world
var _paused_at := 0.0  # unix time, which also counts while the phone sleeps
var _beat := 0.0
var _heard := {}  # host: peer -> msec of its last sign of life, none before it has loaded
var _away := {}  # host: peer -> true once it said it was leaving the screen
var _until := {}  # host: peer -> msec its safety ends


func _ready() -> void:
	multiplayer.peer_disconnected.connect(func(id: int):
		_heard.erase(id)
		_away.erase(id)
		_until.erase(id))


## Host: whether zombies are to leave this player alone.
func guarded(peer: int) -> bool:
	if peer == multiplayer.get_unique_id():
		return safe > 0.0 or _paused
	var now := Time.get_ticks_msec()
	return not _heard.has(peer) or _away.has(peer) or now - int(_heard[peer]) > SILENT_SECONDS * 1000.0 \
		or now < int(_until.get(peer, 0))


func _process(delta: float) -> void:
	var world := get_parent()
	if world.local_player() == null or world.loading:
		return
	if not _joined:
		_joined = true
		safe = SAFE_SECONDS
	safe = maxf(0.0, safe - delta)
	_beat -= delta
	if _beat <= 0.0 and not multiplayer.is_server():
		_beat = BEAT
		_alive.rpc_id(1)


## Client: whether this app is, or just was, in the background too long for the host to have kept it.
func was_away() -> bool:
	return _paused_at > 0.0 and Time.get_unix_time_from_system() - _paused_at > AWAY_REJOIN


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_paused = true
		_paused_at = Time.get_unix_time_from_system()
		if _joined and not multiplayer.is_server():
			_gone.rpc_id(1)
			get_parent()._flush_net()  # the app may be frozen before the next frame
	elif what == NOTIFICATION_APPLICATION_RESUMED and _paused:
		_paused = false
		safe = SAFE_SECONDS  # before the damage that queued up meanwhile arrives
		_beat = 0.0
		if not multiplayer.is_server() and was_away():
			get_parent().rejoin()
		_paused_at = 0.0


@rpc("any_peer", "reliable")
func _gone() -> void:
	if multiplayer.is_server():
		_away[multiplayer.get_remote_sender_id()] = true


@rpc("any_peer", "reliable")
func _alive() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	var now := Time.get_ticks_msec()
	if guarded(id) and now >= int(_until.get(id, 0)):  # just loaded, or back
		_until[id] = now + int(SAFE_SECONDS * 1000.0)
	_away.erase(id)
	_heard[id] = now
