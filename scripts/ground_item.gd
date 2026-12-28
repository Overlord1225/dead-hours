extends Node3D
## An item lying on the ground. State lives in world.gd; this node is just the visual + pickup prompt.

var gid := 0
var item_id := ""
var count := 1


func _ready() -> void:
	add_to_group("interactables")
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.25, 0.35)
	mesh.mesh = box
	mesh.position.y = 0.15
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ItemDB.color_of(item_id)
	mesh.material_override = mat
	add_child(mesh)


func prompt() -> String:
	return "Pick up %s x%d" % [ItemDB.item_name(item_id), count]


func verb(_player: Node) -> String:
	return "PICK UP"


func interact(_player: Node) -> void:
	get_tree().current_scene.request_pickup.rpc_id(1, gid)
