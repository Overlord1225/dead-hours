extends StaticBody3D
## 3D door. World state (open, barricade) lives in world.gd; this node only shows it.
## Body origin is at floor level, centered in the doorway. The leaf swings around its left hinge.

const SIZE := Vector3(2.0, 2.4, 0.2)
const WALL := preload("res://scripts/wall.gd")
# Looks only. The walls reach 0.15 m into each side of the 2 m gap, so the leaf hangs inside that.
const LEAF_W := 1.62
const OPEN_SHARE := 0.32  # of the leaf's width still drawn when open
const LEAF_COLOR := Color(0.09, 0.42, 0.45)  # unlike any wall, floor or piece of furniture
const TRIM_COLOR := Color(0.95, 0.85, 0.55)
const JAMB_W := 0.16
const JAMB_CUT_H := 0.85  # the posts stand above a cut wall, so the doorway shows from anywhere

var id := ""
var open := false
var barricade := 0
var locked := false
var cut := false

var _col: CollisionShape3D
var _pivot: Node3D
var _planks: MeshInstance3D
var _jambs: Array[MeshInstance3D] = []
var _lintel: MeshInstance3D


func _ready() -> void:
	add_to_group("doors")
	add_to_group("barriers")  # while shut: an open door has no collision
	add_to_group("interactables")
	set_meta("bash_id", "d:" + id)

	_col = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = SIZE
	_col.shape = shape
	_col.position.y = SIZE.y * 0.5
	add_child(_col)

	_pivot = Node3D.new()
	_pivot.position = Vector3(-LEAF_W * 0.5, 0, 0)
	add_child(_pivot)
	_part(_pivot, Vector3(LEAF_W, SIZE.y, SIZE.z), Vector3(LEAF_W * 0.5, SIZE.y * 0.5, 0), LEAF_COLOR)
	# A bright top edge and a knob on both sides: they show on a leaf that is shut, open or cut down.
	_part(_pivot, Vector3(LEAF_W, 0.08, SIZE.z + 0.04), Vector3(LEAF_W * 0.5, SIZE.y, 0), TRIM_COLOR)
	_part(_pivot, Vector3(0.14, 0.14, SIZE.z + 0.14), Vector3(LEAF_W - 0.2, 1.1, 0), TRIM_COLOR)
	# The frame: two posts, a lintel and a threshold that stays when the leaf has swung away.
	for x in [-1.0, 1.0]:
		_jambs.append(_part(self, Vector3(JAMB_W, SIZE.y, 0.42), Vector3(x * (LEAF_W + JAMB_W) * 0.5, SIZE.y * 0.5, 0), TRIM_COLOR))
	_lintel = _part(self, Vector3(LEAF_W + JAMB_W * 2.0, 0.16, 0.42), Vector3(0, SIZE.y, 0), TRIM_COLOR)
	_part(self, Vector3(LEAF_W, 0.08, 0.7), Vector3(0, 0.04, 0), TRIM_COLOR.darkened(0.25))

	_planks = MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(SIZE.x + 0.2, 0.25, 0.35)
	_planks.mesh = pbox
	_planks.position = Vector3(0, 1.2, 0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.65, 0.45, 0.25)
	_planks.material_override = pmat
	_planks.visible = false
	add_child(_planks)
	set_cut(cut)
	apply_state(open, barricade, true)


## A box of one colour under `parent`.
func _part(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.material_override = mat
	parent.add_child(part)
	return part


## Cut down like the walls around it (wall.gd). Collision never changes.
func set_cut(on: bool) -> void:
	cut = on
	if _pivot == null:
		return
	var share: float = WALL.CUT_H / SIZE.y if on else 1.0
	_pivot.scale.y = share
	_planks.scale.y = share
	_planks.position.y = 1.2 * share
	for jamb in _jambs:
		jamb.scale.y = JAMB_CUT_H / SIZE.y if on else 1.0
		jamb.position.y = (JAMB_CUT_H if on else SIZE.y) * 0.5
	_lintel.visible = not on


func apply_state(is_open: bool, bar: int, silent: bool = false, is_locked: bool = false) -> void:
	if not silent and is_open != open:
		Sfx.play("door", global_position)
	open = is_open
	barricade = bar
	locked = is_locked
	if _col == null:
		return  # not in the tree yet (chunk builder sets the state first): _ready applies it
	_col.set_deferred("disabled", open)
	_pivot.rotation.y = -PI * 0.5 if open else 0.0
	# Open, the leaf is drawn short and thin, so that it does not stick out into the room.
	_pivot.scale.x = OPEN_SHARE if open else 1.0
	_pivot.scale.z = 0.5 if open else 1.0
	_planks.visible = barricade > 0 and not open
	get_tree().call_group("indoor_view", "dirty")


func prompt() -> String:
	if barricade > 0:
		return "Barricaded"
	if locked and not open:
		return "Locked"
	return "Close door" if open else "Open door"


## Short action word for the USE button (at most 8 characters).
func verb(player: Node) -> String:
	match _how(player):
		"planks":
			return "PLANKS"
		"pry":
			return "PRY"
		"bash":
			return "BASH"
		"":
			return "LOCKED"
	return "CLOSE" if open else "OPEN"


func interact(player: Node) -> void:
	var how := _how(player)
	match how:
		"open":
			get_tree().current_scene.request_door.rpc_id(1, id)
		"":
			player.toast("Boarded up. Use a hammer or a crowbar, or bash it with a weapon." if barricade > 0
				else "Locked. Use a crowbar, or bash it with a weapon.")
		_:
			player.start_break(self, how)


## What USE does for `player`: "open" (or close), "planks", "pry", "bash", or "" when nothing they hold helps.
func _how(player: Node) -> String:
	if barricade > 0:
		if player.inv.count_of("hammer") > 0 or player.inv.count_of("crowbar") > 0:
			return "planks"
	elif not locked or open or get_tree().current_scene.is_indoors(player.position):
		return "open"  # a lock opens by hand from inside
	elif player.inv.count_of("crowbar") > 0:
		return "pry"
	return "bash" if player.has_melee() else ""
