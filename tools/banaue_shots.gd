extends "res://tools/screenshot.gd"
## Screenshots of the mountain test area, saved as build/screenshots/banaue_test_<name>.png.
## Usage: godot --path . --script res://tools/banaue_shots.gd -- [map]   (needs a window, not --headless)

var turned := 0.0
var ridden := ""


func _boot() -> void:
	map_name = "banaue_test"
	super()


func _pick_shots() -> void:
	shots = [
		{"name": "spawn", "at": Vector2(-31, 49), "view": 0.0},
		{"name": "overview", "at": Vector2(-31, 49), "look": Vector2(0, -20), "view": 120.0},
		{"name": "hamlet", "at": Vector2(-38, -34), "look": Vector2(-40, -44), "view": 40.0},
		{"name": "terraces", "at": Vector2(-40, -2), "view": 0.0},
		{"name": "terraces_turned", "at": Vector2(-40, -2), "view": 0.0, "turn": PI},
		{"name": "forest", "at": Vector2(74, -17), "view": 0.0},
		{"name": "footbridge", "at": Vector2(11, -40), "look": Vector2(22, -40), "view": 24.0},
		{"name": "logbridge", "at": Vector2(58, -20), "view": 0.0},
		{"name": "roadbridge", "at": Vector2(12, 56), "view": 0.0},
		{"name": "motorcycle", "at": Vector2(-36, 52), "view": 0.0, "ride": "motorcycle"},
		{"name": "quad", "at": Vector2(-31, 52), "view": 0.0, "ride": "quad"},
		{"name": "jeep", "at": Vector2(-25, 51.5), "view": 0.0, "ride": "jeep"},
	]


func _next_shot() -> void:
	if player != null and player.in_car:
		player.exit_vehicle()
	super()
	if shot < shots.size():
		player.cam_yaw = player.CAM_YAW + float(shots[shot].get("turn", 0.0))
		player._update_camera()


func _process(delta: float) -> bool:
	var quit_now := super(delta)
	if shot >= 0 and shot < shots.size() and wait == 20 and shots[shot].has("ride") and not player.in_car:
		for v in get_nodes_in_group("vehicles"):
			if v.type == shots[shot]["ride"] and Vector2(v.position.x, v.position.z).distance_to(shots[shot]["at"]) < 2.0:
				world.request_enter.rpc_id(1, v.id, false)
	return quit_now
