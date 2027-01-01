extends SceneTree
## Headless unit test: which colour a joining player gets (player_colors.gd).
## Run: godot --headless --path <project> --script res://tests/player_colors_unit.gd

const P := preload("res://scripts/player_colors.gd")

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if not cond:
		fails += 1
	print("PASS  " if cond else "FAIL  ", name, "" if cond else "  " + detail)


func _process(_delta: float) -> bool:
	check("eight colours", P.COLORS.size() == 8)
	check("none is red", P.COLORS.all(func(c): return not (c.r > 0.6 and c.g < 0.35 and c.b < 0.35)))
	var r := RandomNumberGenerator.new()
	r.seed = 1
	var firsts := {}
	for i in 60:
		firsts[P.pick({}, "a", [], r)] = true
	check("random for a first joiner", firsts.size() > 4 and firsts.keys().all(func(i): return i >= 0 and i < 8))
	for i in 40:
		check("never one in use", P.pick({}, "b", [0, 1, 2], r) > 2)
	check("kept on rejoin", P.pick({"a": 0, "b": 1}, "b", [0], r) == 1)
	var held := {}
	for i in 7:
		held["p%d" % i] = i
	check("absent players' colours are held", P.pick(held, "new", [], r) == 7)
	check("own colour taken", P.pick({"a": 0}, "a", [0], r) != 0)
	var full := {}
	for i in 8:
		full["p%d" % i] = i
	check("all held, reuse an absent one", P.pick(full, "new", [0, 1, 3, 4, 5, 6, 7], r) == 2)
	check("more than eight online: fewest used", P.pick(full, "new", [0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3, 4, 5, 6], r) == 7)
	check("bad saved value ignored", P.pick({"a": 99}, "a", [], r) < 8)
	print("---- player colors: %d failure(s) ----" % fails)
	quit(1 if fails > 0 else 0)
	return true
