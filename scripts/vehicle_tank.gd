extends Node3D
## Interaction point at the fuel flap of a vehicle: pour in a full fuel can, or siphon one can out into an empty one.

const VehicleDB := preload("res://scripts/vehicle_db.gd")

var vehicle: Node3D


func _ready() -> void:
	add_to_group("interactables")


func prompt() -> String:
	return "Fuel tank (%d/%d L)" % [int(vehicle.fuel), int(vehicle.max_fuel)]


func verb(player: Node) -> String:
	if player.inv.count_of("fuel_can") > 0 and vehicle.fuel <= vehicle.max_fuel - VehicleDB.CAN_LITRES:
		return "REFUEL"
	if player.inv.count_of("fuel_can_empty") > 0 and vehicle.fuel >= VehicleDB.CAN_LITRES:
		return "SIPHON"
	return "TANK"


func interact(player: Node) -> void:
	var world := get_tree().current_scene
	if vehicle.driver != 0:
		player.toast("Wait until it has stopped")
		return
	match verb(player):
		"REFUEL":
			player.inv.remove("fuel_can", 1)
			player.inv.add("fuel_can_empty", 1)
			world.request_refuel.rpc_id(1, vehicle.id)
			player.toast("Poured a can into the tank")
		"SIPHON":
			world.request_siphon.rpc_id(1, vehicle.id)
		_:
			player.toast("Tank: %d of %d L. Bring a full can to refuel, or an empty one to siphon." % [int(vehicle.fuel), int(vehicle.max_fuel)])
