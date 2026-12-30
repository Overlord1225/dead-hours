extends SceneTree
## Headless unit test: chat rules and the ban list.
## Run: godot --headless --path <project> --script res://tests/chat_unit.gd

const Chat = preload("res://scripts/chat.gd")
const Moderation = preload("res://scripts/moderation.gd")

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


	var names := {2: "Ana", 3: "Juan Cruz", 4: "Bo", 5: "bo"}
	var r: Dictionary = Chat.take_name(["ana"], names)
	check("name matches ignoring case", r.get("peer") == 2 and r.get("used") == 1, str(r))
	r = Chat.take_name(["Juan", "Cruz", "Ana"], names)
	check("name with a space takes both words", r.get("peer") == 3 and r.get("used") == 2, str(r))
	check("duplicate names are ambiguous", Chat.take_name(["bo"], names).has("error"))
	check("unknown name reported", Chat.take_name(["zed"], names).has("error"))
	check("no name reported", Chat.take_name([], names).has("error"))

	r = Chat.take_name(["#5"], names)
	check("a player can be picked by number", r.get("peer") == 5 and r.get("used") == 1, str(r))
	check("an unknown number is reported", Chat.take_name(["#99"], names).has("error"))
	var clash := str(Chat.take_name(["bo"], names).get("error"))
	check("ambiguity error gives the numbers", clash.contains("#4") and clash.contains("#5"), clash)
	check("name cannot forge a log line", not Chat.clean_name("Ana\n[12:00] Ben (3): hi").contains("\n"))
	check("double spaces in a name collapse", Chat.clean_name("Juan   Cruz") == "Juan Cruz")
	check("long name is cut", Chat.clean_name("x".repeat(500)).length() == Chat.NAME_MAX)
	check("empty name gets a stand-in", Chat.clean_name(" \n ") == "?")
	check("brackets are reserved for the server", Chat.clean_name("[SERVER]") == "SERVER")

	var dead := {"aa11": "Ana", "bb22": "ana", "cc33": "Juan Cruz"}
	check("find_player: an exact id", Chat.find_player(["bb22"], dead) == {"uid": "bb22", "name": "ana"})
	check("find_player: a name with spaces, any case", Chat.find_player(["juan", "CRUZ"], dead) == {"uid": "cc33", "name": "Juan Cruz"})
	var two := str(Chat.find_player(["Ana"], dead).get("error"))
	check("find_player: two equal names list their ids", two.contains("aa11") and two.contains("bb22"), two)
	check("find_player: nobody", Chat.find_player(["Zed"], dead).has("error"))

	_bans()

	print("chat done: ", fails, " failure(s)")
	quit(fails)
	return true


func _bans() -> void:
	var dir := "user://chat_test"
	DirAccess.make_dir_recursive_absolute(dir)
	for f in ["bans.json", "bans.json.bad"]:
		if FileAccess.file_exists(dir + "/" + f):
			DirAccess.remove_absolute(dir + "/" + f)
	var m = Moderation.new(dir)
	check("empty list without a file", not m.has("aa") and m.warning == "")
	m.add("aa", "Ana")
	var again = Moderation.new(dir)
	check("ban survives a restart", again.has("aa"))
	check("unban by name, any case", again.remove("ANA") and not again.has("aa"))
	check("unban unknown is false", not again.remove("nobody"))
	again.add("bb", "Ben")
	check("unban by id", again.remove("bb") and not Moderation.new(dir).has("bb"))
	var f := FileAccess.open(dir + "/bans.json", FileAccess.WRITE)
	f.store_string("{oops")
	f.close()
	var bad = Moderation.new(dir)
	check("corrupt file gives an empty list and a warning", not bad.has("aa") and bad.warning != "")
	var listed = Moderation.new(dir, "whitelist.json", "whitelist")
	listed.add("cc", "Cat")
	bad.add("dd", "Dan")
	check("the two lists keep their own files", not Moderation.new(dir).has("cc") and not Moderation.new(dir, "whitelist.json", "whitelist").has("dd")
		and Moderation.new(dir, "whitelist.json", "whitelist").has("cc"))
	var torn_file := FileAccess.open(dir.path_join("whitelist.json"), FileAccess.WRITE)
	torn_file.store_string("{{{")
	torn_file.close()
	var torn = Moderation.new(dir, "whitelist.json", "whitelist")
	check("a damaged whitelist is empty and the warning names it", not torn.has("cc") and torn.warning.contains("the whitelist starts empty"), torn.warning)
	check("corrupt file is kept", FileAccess.get_file_as_string(dir + "/bans.json.bad") == "{oops")
