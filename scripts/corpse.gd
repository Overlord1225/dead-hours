extends Node3D
## The body a killed zombie leaves. World state lives in world.gd; this node only shows it: no collision,
## nothing to hit, and it never moves. Bodies rot, and staying by them makes a player sick (player.gd).

const ModelScript := preload("res://scripts/character_model.gd")
const GEOM := preload("res://scripts/building_geometry.gd")

const FRESH_HOURS := 24.0  # game hours until a body rots
const GONE_HOURS := 72.0  # game hours until nothing is left
const MAX := 40  # the oldest goes first: phones
const NEAR := 1.2  # m from a fresh body that counts as staying by it
const NEAR_ROTTEN := 2.0
const SICK_AFTER := 10.0  # s by fresh bodies until a player is sick
const SICK_AFTER_ROTTEN := 5.0
const ROT_TINT := Color(0.18, 0.24, 0.14)

var zombie_name := ""  # the clothes are chosen by the zombie's name
var born := 0.0  # GameState.abs_hours() of the death

var _model: Node3D
var _rotten := false


func _ready() -> void:
	add_to_group("corpses")
	_model = ModelScript.new()
	add_child(_model)
	var shade := float(zombie_name.hash() % 100) / 100.0
	_model.setup(
		Color.from_hsv(0.08 + shade * 0.5, 0.3, 0.35),
		Color(0.2 + shade * 0.1, 0.22, 0.28),
		Color(0.55, 0.68, 0.45))  # not posed as a zombie: the arms lie by its sides
	_model.set_process(false)
	_model.rotation.x = -PI * 0.5
	_model.position.y = 0.2
	_process(0.0)


func is_rotten() -> bool:
	return GameState.abs_hours() - born >= FRESH_HOURS


func _process(_delta: float) -> void:
	if not _rotten and is_rotten():
		_rotten = true
		_model.tint(ROT_TINT, 0.7)
	var lp := get_tree().get_first_node_in_group("local_player")
	visible = lp == null or position.y - lp.position.y <= GEOM.STOREY * 0.5
