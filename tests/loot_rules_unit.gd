extends SceneTree
## Headless unit test for the loot rules of 2027-01-01: picks per container, fading and the better places.
## Run: godot --headless --path <project> --script res://tests/loot_rules_unit.gd

const BETTER := ["police", "pharmacy", "ward", "warehouse", "hardware", "store", "supermarket"]
var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	var db = root.get_node("/root/ItemDB")
	var state = root.get_node("/root/GameState")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	# [fewest, most] stacks seen with nothing lost to fading
	var seen := func(table: String) -> Array:
		var out := [99, 0]
		for i in 600:
			var n: int = db.roll_loot(table, rng, 0.0).size()
			out = [mini(out[0], n), maxi(out[1], n)]
		return out
	for t in ["kitchen", "bedroom", "living", "garage", "trunk"]:
		var got: Array = seen.call(t)
		var rare: bool = db.LOOT[t].any(func(e): return db.ITEMS[e[0]].has("rare"))
		var want: Array = [2, 4] if t == "trunk" else [3, 6]
		check("%d to %d picks: %s" % [want[0], want[1], t], got[1] == want[1] and (got[0] == want[0] or rare and got[0] < want[0]), str(got))
	for t in BETTER:
		var got: Array = seen.call(t)
		var rare: bool = db.LOOT[t].any(func(e): return db.ITEMS[e[0]].has("rare"))
		check("4 to 8 picks: " + t, got[1] == 8 and (got[0] == 4 or rare and got[0] < 4), str(got))

	# Share of a table's weight that is of these item types.
	var share := func(table: String, types: Array) -> float:
		var total := 0.0
		var themed := 0.0
		for e in db.LOOT[table]:
			total += e[1]
			if db.ITEMS[e[0]]["type"] in types:
				themed += e[1]
		return themed / total
	for row in [["police", ["ammo", "attachment", "firearm"], 0.6], ["pharmacy", ["medical"], 0.85], ["ward", ["medical"], 0.85],
			["warehouse", ["tool", "material", "kit"], 0.65], ["hardware", ["tool", "material", "kit"], 0.7],
			["store", ["food", "drink"], 0.5], ["supermarket", ["food", "drink"], 0.92]]:
		var got: float = share.call(row[0], row[1])
		check("the %s leans to its theme" % row[0], got >= row[2], "%.3f" % got)
	for t in ["police", "warehouse"]:
		var military := 0.0
		var total := 0.0
		for e in db.LOOT[t]:
			total += e[1]
			if e[0] in ["assault_rifle", "compact_rifle", "military_rifle", "marksman_rifle", "light_mg"]:
				military += e[1]
		check("military guns stay very rare: " + t, military > 0.0 and military / total < 0.02, "%.4f" % (military / total))

	var world = load("res://scripts/world.gd").new()
	for row in [[1, 0.0], [2, 0.02], [11, 0.2], [21, 0.4], [100, 0.4]]:
		state.day = row[0]
		check("day %d loses %d%% of picks" % [row[0], roundi(row[1] * 100)], is_equal_approx(world._scarcity(), row[1]), str(world._scarcity()))
	state.day = 1
	world.free()

	print("%d failed" % fails)
	quit(1 if fails > 0 else 0)
	return true
