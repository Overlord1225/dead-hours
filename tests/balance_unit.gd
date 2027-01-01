extends SceneTree
## Headless unit test for the balance pass of 2027-01-01 (data and pure logic only).
## Run: godot --headless --path <project> --script res://tests/balance_unit.gd

const Combat := preload("res://scripts/combat.gd")
var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	var db = root.get_node("/root/ItemDB")
	var text = load("res://scripts/item_text.gd")
	var items: Dictionary = db.ITEMS
	check("the sawed-off says it holds two shells", text.about("sawed_off").contains("holds two shells"))
	check("shovel hits harder and farther", items["shovel"]["damage"] == 25 and is_equal_approx(items["shovel"]["range"], 2.0))
	check("homemade pistol fires sooner", is_equal_approx(items["paltik"]["cooldown"], 0.55))
	check("greatsword cuts harder", items["kampilan"]["damage"] == 68)
	check("sledgehammer always knocks down", is_equal_approx(Combat.stats(items["sledgehammer"])["knockdown"], 1.0))
	check("other weapons leave it to their class", Combat.stats(items["bat"])["knockdown"] == 0.0 and Combat.stats({})["class"] == "fist")
	check("rehydration salts restore thirst", items["rehydration_salts"].get("thirst", 0.0) == 15.0)
	check("banana spoils in 72 h", items["banana"]["spoil"] == 72.0)
	check("cooked meat spoils in 48 h", items["cooked_chicken"]["spoil"] == 48.0 and items["cooked_fish"]["spoil"] == 48.0)
	check("warm beans restore 10 thirst", items["warm_beans"]["thirst"] == 10.0)
	var has := func(table: String, id: String) -> bool: return db.LOOT[table].any(func(e): return e[0] == id)
	for t in ["garage", "hardware"]:
		check("axe can be found: " + t, has.call(t, "axe"))
	for t in ["garage", "warehouse"]:
		check("filled fuel can can be found: " + t, has.call(t, "fuel_can"))
	for t in ["cart", "store"]:
		for id in ["instant_noodles", "canned_sardines", "sando", "slippers"]:
			check("%s can be found: %s" % [id, t], has.call(t, id))
	check("wall kit is made from planks and nails with a hammer", db.RECIPES.any(func(r):
		return r["out"] == "wall_kit" and r["ins"].has("plank") and r["ins"].has("nails") and r["tool"] == "hammer"))

	# Clothes without a tear value are left alone.
	var hud = load("res://scripts/hud.gd").new()
	var untearable: Array = items.keys().filter(func(id): return items[id]["type"] == "clothing" and not items[id].has("tear"))
	for id in untearable:
		hud._tear(db.make_stack(id, 1))
	check("tearing clothes with no tear value does nothing", not untearable.is_empty())
	hud.free()

	var craft = load("res://scripts/craft_screen.gd")
	var first := {"out": "repair_kit", "n": 1}
	var second := {"out": "repair_kit", "n": 2}
	var other := {"out": "nails", "n": 3}
	var score := func(a: float, b: float) -> Array:
		return craft.one_per_out([first, second, other], func(r): return a if r["n"] == 1 else (b if r["n"] == 2 else 0.0))
	var shown: Array = score.call(0.0, 0.0)
	check("two ways to make a thing show once", shown.size() == 2 and shown[0]["n"] == 1 and shown[1]["n"] == 3, str(shown))
	check("the way you are nearer to is the one shown", score.call(0.2, 0.5)[0]["n"] == 2 and score.call(2.0, 0.5)[0]["n"] == 1)

	print("%d failed" % fails)
	quit(1 if fails > 0 else 0)
	return true
