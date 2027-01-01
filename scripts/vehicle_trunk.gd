extends Node3D
## Interaction point at the back of a car. Opens the trunk as a searchable container.

const Opening := preload("res://scripts/opening.gd")

var vehicle_id := ""


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("openables")


func open_id() -> String:
	return vehicle_id + "_trunk"


func set_open(on: bool) -> void:
	Opening.set_on(self, on, "trunk", get_parent().stats["size"])
	var lid := get_node_or_null("Opening") as Node3D
	if lid != null:
		lid.rotation.y = PI  # its front is behind the car


func prompt() -> String:
	return "Search trunk"


func verb(_player: Node) -> String:
	return "SEARCH"


func interact(player: Node) -> void:
	player.show_emote(Opening.motion("trunk"))
	get_tree().current_scene.open_container.rpc_id(1, vehicle_id + "_trunk", "trunk")
