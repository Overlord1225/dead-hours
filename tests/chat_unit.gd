extends SceneTree
## Headless unit test: chat rules and the ban list.
## Run: godot --headless --path <project> --script res://tests/chat_unit.gd

const Chat := preload("res://scripts/chat.gd")

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	check("newlines and tabs become spaces", Chat.clean("  hi\nthere\t ") == "hi there", Chat.clean("  hi\nthere\t "))
	check("blank message is empty", Chat.clean("\n \t") == "")
	check("long message cut to 120", Chat.clean("x".repeat(500)).length() == 120)

	var times: Array = []
	var got: Array = []
	for i in 6:
		got.append(Chat.allow(times, 0))
	check("five messages then refused", got == [true, true, true, true, true, false], str(got))
	check("allowed again after 10 s", Chat.allow(times, 10000))

	check("25 m is in range", Chat.in_range(Vector3.ZERO, Vector3(25.0, 0, 0)))
	check("25.1 m is not", not Chat.in_range(Vector3.ZERO, Vector3(25.1, 0, 0)))
	check("height does not count", Chat.in_range(Vector3.ZERO, Vector3(25.0, 30.0, 0)))

	var names := {2: "Ana", 3: "Juan Cruz", 4: "Bo", 5: "bo"}
	var r: Dictionary = Chat.take_name(["ana"], names)
	check("name matches ignoring case", r.get("peer") == 2 and r.get("used") == 1, str(r))
	r = Chat.take_name(["Juan", "Cruz", "Ana"], names)
	check("name with a space takes both words", r.get("peer") == 3 and r.get("used") == 2, str(r))
	check("duplicate names are ambiguous", Chat.take_name(["bo"], names).has("error"))
	check("unknown name reported", Chat.take_name(["zed"], names).has("error"))
	check("no name reported", Chat.take_name([], names).has("error"))

	print("chat done: ", fails, " failure(s)")
	quit(fails)
	return true
