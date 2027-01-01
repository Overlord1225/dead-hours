extends SceneTree
## Headless unit test for how long food, water and rest last, in real time, with nothing speeding them up.
## Run: godot --headless --path <project> --script res://tests/drain_unit.gd

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	var player = load("res://scripts/player.gd")
	for row in [["water", player.THIRST_RATE, 30.0], ["food", player.HUNGER_RATE, 45.0], ["rest", player.FATIGUE_RATE, 60.0]]:
		var minutes: float = 100.0 / row[1] / 60.0
		check("%s lasts %d minutes from full" % [row[0], int(row[2])], absf(minutes - row[2]) < 0.1, "%.2f" % minutes)
	print("%d failed" % fails)
	quit(1 if fails > 0 else 0)
	return true
