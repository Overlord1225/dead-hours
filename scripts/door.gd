extends StaticBody3D
## 3D door. World state (open, barricade) lives in world.gd; this node only shows it.
## Body origin is at floor level, centered in the doorway. The leaf swings around its left hinge.

const SIZE := Vector3(2.0, 2.4, 0.2)
const WALL := preload("res://scripts/wall.gd")

var id := ""
var open := false
var barricade := 0
var locked := false
var faded := false
var _materials: Array[StandardMaterial3D] = []  # the leaf and the planks

var _col: CollisionShape3D
var _pivot: Node3D
var _planks: MeshInstance3D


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
	_pivot.position = Vector3(-SIZE.x * 0.5, 0, 0)
	add_child(_pivot)
	var leaf := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = SIZE
	leaf.mesh = box
	leaf.position = Vector3(SIZE.x * 0.5, SIZE.y * 0.5, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.33, 0.18)
	leaf.material_override = mat
	_pivot.add_child(leaf)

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
	_materials = [mat, pmat]
	set_faded(faded)
	apply_state(open, barricade, true)


## See-through like the walls around it (wall.gd). Collision never changes.
func set_faded(on: bool) -> void:
	faded = on
	for m in _materials:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if on else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.albedo_color.a = WALL.FADE_ALPHA if on else 1.0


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
	_planks.visible = barricade > 0 and not open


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
