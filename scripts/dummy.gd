extends "res://scripts/zombie.gd"
## Target dummy of the playtest world (playground.gd). In the zombie group, so that every weapon, boot and shove finds
## it, but it does not see, move, bite or die: it shows the damage of each hit and the tally, and may be knocked down.
## Made by every peer under the same name, so nothing is replicated: the host tells the others what happened.

const FORGET := 5.0  # s without a hit before the tally starts again

var total := 0
var hits := 0
var _idle_t := 0.0
var _tally: Label3D


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build_body()
	_heard_move = true
	_tally = _label("Dummy", 2.15, Color(0.85, 0.85, 0.85))


func _process(delta: float) -> void:
	_model.set_downed(downed)
	if _idle_t > 0.0:
		_idle_t -= delta
		if _idle_t <= 0.0:
			total = 0
			hits = 0
			_tally.text = "Dummy"


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_rise_t = maxf(0.0, _rise_t - delta)
	if downed:
		_down_t -= delta
		if _down_t <= 0.0:
			get_up()
			_tell(0, "")


func hear(_pos: Vector3) -> void:
	pass


@rpc("any_peer", "call_local", "reliable")
func damage(amount: int) -> void:
	if multiplayer.is_server():
		_tell(amount, "")


@rpc("any_peer", "call_local", "reliable")
func strike(amount: int, chance: float) -> void:
	if not multiplayer.is_server():
		return
	if randf() < clampf(chance, 0.0, 1.0):
		knock_down()
	_tell(amount, "" if downed else "flinch")


@rpc("any_peer", "call_local", "reliable")
func shove(_push_by: Vector3, chance: float) -> void:
	if not multiplayer.is_server() or downed:
		return
	if randf() < clampf(chance, 0.0, 1.0):
		knock_down()
	_tell(0, "" if downed else "stagger")


## Host: shows a hit here and on every other peer.
func _tell(amount: int, move: String) -> void:
	_shown(amount, downed, move)
	for peer in get_tree().current_scene._ready_peers:
		_shown.rpc_id(peer, amount, downed, move)


@rpc("authority", "reliable")
func _shown(amount: int, down: bool, move: String) -> void:
	downed = down
	if move != "":
		_model.play(move)
	if amount <= 0:
		return
	total += amount
	hits += 1
	_idle_t = FORGET
	_tally.text = "%d dmg, %d hit%s" % [total, hits, "" if hits == 1 else "s"]
	var number := _label(str(amount), 2.45, Color(1.0, 0.85, 0.25))
	number.font_size = 96
	var tween := number.create_tween().set_parallel()
	tween.tween_property(number, "position:y", 3.4, 0.9)
	tween.tween_property(number, "modulate:a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(number.queue_free)


func _label(text: String, high: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 48
	l.outline_size = 12
	l.pixel_size = 0.006
	l.position.y = high
	add_child(l)
	return l
