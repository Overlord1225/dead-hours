extends SceneTree
## Headless unit test: server config, admin commands, query packets, community list parsing.
## Run: godot --headless --path <project> --script res://tests/server_unit.gd

const ServerConfig := preload("res://scripts/server_config.gd")
const ServerQuery := preload("res://scripts/server_query.gd")
const Admin := preload("res://scripts/admin.gd")
const Skills := preload("res://scripts/skills.gd")
const CharData := preload("res://scripts/character_data.gd")
const CommunityList := preload("res://scripts/community_list.gd")
const Rules := preload("res://scripts/server_rules.gd")

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _rules() -> void:
	check("switches read as on or off", [true, "on", "true", " ON "].all(func(v): return Rules.on_off(v) == true)
		and [false, "off", "False"].all(func(v): return Rules.on_off(v) == false))
	check("other values are no switch", ["maybe", "", 1, 0, null, []].all(func(v): return Rules.on_off(v) == null))
	check("sanitize fills in the defaults", Rules.sanitize({}) == Rules.DEFAULTS)
	var s := Rules.sanitize({"pvp": "on", "difficulty": "HARD", "respawn": "maybe", "password": "x", "junk": 1})
	check("sanitize keeps only valid rules", s == {"respawn": false, "difficulty": "hardcore", "keep_inventory": false, "pvp": true, "whitelist": false,
		"hordes": true, "sight": "normal", "hearing": "normal", "memory": "normal"}, str(s))
	check("sanitize refuses a bad difficulty", Rules.sanitize({"difficulty": "brutal"})["difficulty"] == "normal")
	var file := Rules.DEFAULTS.duplicate()
	var saved := Rules.sanitize({"pvp": true, "difficulty": "hard"})
	var m := Rules.merge(file, saved, file.duplicate())
	check("a change made in game survives a restart", m["pvp"] and m["difficulty"] == "hardcore", str(m))
	var old_file := file.duplicate()
	old_file["difficulty"] = "hard"  # as a world saved before the new name has it
	var new_file := file.duplicate()
	new_file["difficulty"] = "hardcore"
	m = Rules.merge(new_file, {"pvp": true, "difficulty": "easy"}, old_file)
	check("a save from when it was called hard keeps the change made in game", m["difficulty"] == "easy" and m["pvp"], str(m))
	var soft := Rules.sanitize({"respawn": true, "difficulty": "easy"})
	m = Rules.merge(file, soft, soft.duplicate())
	check("a saved world keeps permadeath off when the file says on", m["respawn"], str(m))
	var on_file := file.duplicate()
	on_file["respawn"] = true
	check("and stays permadeath when the file turns it off", not Rules.merge(on_file, file, on_file)["respawn"]
		and not Rules.merge(on_file, file, {})["respawn"])
	var hard_file := file.duplicate()
	hard_file["difficulty"] = "hardcore"
	m = Rules.merge(hard_file, soft, file)
	check("a hardcore file cannot add permadeath to a saved world", m["respawn"] and m["difficulty"] == "easy", str(m))
	check("hardcore is always permadeath", not Rules.sanitize({"difficulty": "hard", "respawn": true})["respawn"])
	check("permadeath is on by default", not Rules.DEFAULTS["respawn"])
	var warned := ServerConfig.parse('[server]\nrespawn="on"\n')
	check("turning permadeath off is warned about", warned["config"]["respawn"] and warned["errors"].is_empty()
		and warned["warnings"].size() == 1 and warned["warnings"][0].contains("OFF"), str(warned))
	warned = ServerConfig.parse('[server]\ndifficulty=hard\nrespawn=on\n')
	check("an old hard config reads as hardcore permadeath", warned["config"]["difficulty"] == "hardcore"
		and not warned["config"]["respawn"] and warned["errors"].is_empty() and warned["warnings"].size() == 1, str(warned))
	check("the default file warns about nothing", ServerConfig.parse(ServerConfig.DEFAULT_TEXT)["warnings"].is_empty())
	var edited := file.duplicate()
	edited["difficulty"] = "easy"
	m = Rules.merge(edited, saved, file)
	check("an edited line of the file wins, the others keep the change", m["difficulty"] == "easy" and m["pvp"], str(m))
	check("a save without rules gives the file's", Rules.merge(edited, {}, {}) == edited)
	check("saved rules without the file's values are not used", Rules.merge(file, saved, {}) == file)
	var back: Dictionary = JSON.parse_string(JSON.stringify({"rules": saved, "rules_file": file}))
	check("rules survive the save file", Rules.merge(file, back["rules"], back["rules_file"]) == saved)
	check("texts for players", Rules.text("respawn", file) == "Respawn is off: permadeath is on." and Rules.text("difficulty", saved) == "Difficulty is hardcore."
		and Rules.text("keep_inventory", file) == "Keep inventory is off." and Rules.text("pvp", saved) == "PvP is on."
		and Rules.text("whitelist", file) == "The whitelist is off.")


func _rules_file() -> void:
	var r := ServerConfig.parse('[server]\nname="Old"\nport=9000\n')
	check("an old file gets the default rules", Rules.DEFAULTS.keys().all(func(k): return r["config"][k] == Rules.DEFAULTS[k])
		and r["config"]["password"] == "" and r["errors"].is_empty() and r["fatal"] == "", str(r))
	for line in ['pvp="on"', "pvp=on", "pvp=true", "pvp = on ; fights\r"]:
		r = ServerConfig.parse("[server]\n%s\n" % line)
		check("read " + line.strip_edges(), r["config"]["pvp"] == true and r["errors"].is_empty(), str(r))
	r = ServerConfig.parse('[server]\npassword=0123\n')
	check("a bare number is kept as typed", r["config"]["password"] == "0123", str(r["config"]["password"]))
	r = ServerConfig.parse('[server]\npassword=abc\nname="N"\n')
	check("a bare word password", r["config"]["password"] == "abc" and r["config"]["name"] == "N")
	r = ServerConfig.parse('[server]\npassword="%s"\n' % "a".repeat(40))
	check("a long password is cut", r["config"]["password"] == "a".repeat(32))
	r = ServerConfig.parse('[server]\npassword="hunter2"\ndifficulty="brutal"\nwhitelist="maybe"\n')
	check("a bad difficulty is normal with an error, a bad whitelist stays closed", r["config"]["difficulty"] == "normal"
		and r["config"]["whitelist"] == true and r["errors"].size() == 2 and r["fatal"] == "", str(r))
	check("no error holds the password", not str(r["errors"]).contains("hunter2"))
	r = ServerConfig.parse('[server]\npassword="hunter2"\nname=Bad Name\n')
	check("an unreadable file with a password is fatal", r["fatal"] != "" and not (str(r["errors"]) + r["fatal"]).contains("hunter2"), str(r))
	r = ServerConfig.parse('[server]\nwhitelist=on\nname=Bad Name\n')
	check("an unreadable file with a whitelist is fatal", r["fatal"] != "", str(r))
	r = ServerConfig.parse('[server]\npassword=""\nwhitelist="off"\nname=Bad Name\n')
	check("an unreadable open server still starts", r["fatal"] == "" and r["errors"].size() == 1, str(r))
	r = ServerConfig.parse('[sever]\npassword="hunter2"\n')
	check("a password under a mistyped section is fatal", r["fatal"] != "" and not r["fatal"].contains("hunter2"), str(r))


func _process(_delta: float) -> bool:
	# Config.
	var r := ServerConfig.parse(ServerConfig.DEFAULT_TEXT)
	check("default template parses without errors", r["errors"].is_empty(), str(r["errors"]))
	check("default template matches defaults", r["config"] == ServerConfig.defaults(), str(r["config"]))
	r = ServerConfig.parse('[server]\nname="  Manila Nights  "\nport=9100\nmax_players=12\nadmins="aa11, bb22 ,,"\nmap="city"\n')
	check("name trimmed", r["config"]["name"] == "Manila Nights")
	check("port read", r["config"]["port"] == 9100 and r["config"]["max_players"] == 12)
	check("map read", r["config"]["map"] == "city" and r["errors"].is_empty(), str(r))
	check("admins split on commas", r["config"]["admins"] == ["aa11", "bb22"], str(r["config"]["admins"]))
	r = ServerConfig.parse('[server]\nport=80\nmax_players="many"\nmap="atlantis"\n')
	check("bad values fall back with errors", r["config"]["port"] == 8910 and r["config"]["max_players"] == 8
		and r["config"]["map"] == "suburb" and r["errors"].size() == 3, str(r["errors"]))
	OS.unset_environment(ServerConfig.TEST_ENV)
	r = ServerConfig.parse('[server]\nmap="town"\n')
	check("the removed Town map falls back to the suburb", r["config"]["map"] == "suburb" and r["errors"].size() == 1, str(r))
	r = ServerConfig.parse("[server\nport==\n\"")
	check("broken file gives defaults and an error", r["config"] == ServerConfig.defaults() and r["errors"].size() == 1 and r["fatal"] == "")
	r = ServerConfig.parse('[server]\nport=65535\n')
	check("port 65535 rejected (query needs port+1)", r["config"]["port"] == 8910)
	_rules()
	_rules_file()

	# Admin.
	var p := Admin.parse("/Kick  Bob   now ")
	check("parse command and args", p.get("cmd") == "kick" and p.get("args") == ["Bob", "now"], str(p))
	check("plain text is not a command", Admin.parse("hello").is_empty() and Admin.parse("/").is_empty())
	var user := {"admin": false, "handlers": {}}
	var admin := {"admin": true, "handlers": {"players": func(_a): return "ok players"}}
	check("anyone can /help", Admin.run("/help", user).contains("/help") and not Admin.run("/help", user).contains("/kick"))
	check("admin /help lists admin commands", Admin.run("/help", admin).contains("/kick"))
	check("non-admin refused", Admin.run("/players", user).contains("permission"))
	check("admin handler runs", Admin.run("/players", admin) == "ok players")
	check("unfinished command says so", Admin.run("/kick bob", admin).contains("not available yet"))
	check("unknown command reported", Admin.run("/nope", admin).contains("Unknown"))
	for line in ["/difficulty hard", "/keepinventory on", "/pvp on"]:
		check("non-admin refused " + line, Admin.run(line, user).contains("permission"))
	for line in ["/respawn off", "/revive bob"]:
		check("no such command " + line, Admin.run(line, admin).contains("Unknown"))
	check("permission checked before availability", Admin.run("/kick bob", user).contains("permission"))

	# Query packets.
	var req := ServerQuery.make_request("abc123")
	check("request round trip", ServerQuery.parse_request(req) == "abc123")
	check("garbage request ignored", ServerQuery.parse_request("hello".to_utf8_buffer()).is_empty())
	check("oversized request ignored", ServerQuery.parse_request(("DHQ1" + "x".repeat(100)).to_utf8_buffer()).is_empty())
	var info := {"name": "S", "description": "d", "map": "town", "players": 2, "max_players": 8, "version": "0.2.0", "protocol": 1, "locked": true, "world": "", "day": 0}
	var rep := ServerQuery.parse_reply(ServerQuery.make_reply(info, "n1"), "n1")
	check("reply round trip", rep == info, str(rep))
	check("reply with wrong nonce rejected", ServerQuery.parse_reply(ServerQuery.make_reply(info, "n1"), "n2").is_empty())
	var Network = load("res://scripts/network.gd")
	var proof: String = Network.password_proof("open sesame", "n1")
	check("password proof depends on the nonce", proof != Network.password_proof("open sesame", "n2") and not proof.contains("sesame"))
	check("junk reply rejected", ServerQuery.parse_reply("{{{".to_utf8_buffer(), "n1").is_empty())

	# Community list.
	var list := CommunityList.parse('{"version":1,"servers":[{"name":"A","host":"a.example.com","port":9000,"description":"x"},'
		+ '{"name":"bad","host":"has space"},{"host":"b.example.com"},{"nohost":1},"junk"]}')
	check("community list keeps valid entries only", list.size() == 2, str(list))
	check("community default port and name", list.size() == 2 and list[1]["port"] == 8910 and list[1]["name"] == "b.example.com")
	check("community garbage gives empty list", CommunityList.parse("<html>").is_empty() and CommunityList.parse("[]").is_empty())
	var repo_file := FileAccess.get_file_as_string("res://community/servers.json")
	check("shipped community list file is valid JSON", JSON.parse_string(repo_file) is Dictionary and CommunityList.parse(repo_file).is_empty())

	# Skills and characters (Phase 3).
	var sk := Skills.new()
	check("skill starts at level 0", sk.lvl("combat") == 0)
	sk.add_xp("combat", 374.0)
	check("374 xp is still level 0", sk.lvl("combat") == 0)
	sk.add_xp("combat", 1.0)
	check("375 xp reaches level 1", sk.lvl("combat") == 1)
	sk.add_xp("combat", 875.0)
	check("1250 xp reaches level 2", sk.lvl("combat") == 2)
	sk.add_xp("combat", 99999.0)
	check("level caps at 5 with 14250 xp", sk.lvl("combat") == 5 and sk.xp["combat"] == 14250.0)
	sk.grant_level("stealth", 1)
	sk.grant_level("stealth", 0)
	check("profession bonus gives level 1 and never lowers", sk.lvl("stealth") == 1)
	var prog := sk.progress("stealth")
	check("progress inside a level", prog["cur"] == 0.0 and prog["need"] == 875.0, str(prog))
	var back := Skills.new()
	back.load_save(sk.to_save())
	check("skills save and load", back.lvl("combat") == 5 and back.lvl("stealth") == 1)
	var cheap := Skills.new()
	cheap.load_save({"xp": {"combat": 300.0}})  # level 2 when levels cost less
	check("a save from before the dearer levels keeps its level", cheap.lvl("combat") == 2 and cheap.xp["combat"] == 1250.0)
	var second := Skills.new()
	second.load_save({"v": 2, "xp": {"combat": 500.0, "fitness": 1750.0, "stealth": 6250.0}})
	check("a version 2 save keeps its levels and its way to the next", second.xp["combat"] == 812.5 and second.lvl("fitness") == 3 and second.lvl("stealth") == 5, str(second.xp))
	var old := Skills.new()
	old.load_save({"level": {"melee": 4, "shooting": 1, "carpentry": 3, "cooking": 1}, "xp": {"melee": 5.0}})
	check("old save converts (melee 4 -> combat 2, carpentry 3 -> crafting 2)", old.lvl("combat") == 2 and old.lvl("crafting") == 2 and old.lvl("survival") == 1)
	var c := CharData.sanitize({"gender": "robot", "hair_style": "wig", "skin": "red", "top": "#FF0000", "profession": "wizard", "pick": "luck"})
	check("bad character values fall back", c["gender"] == "male" and c["hair_style"] == "short" and c["skin"] == CharData.defaults()["skin"]
		and c["profession"] == "unemployed" and not c.has("pick"), str(c))
	check("valid colour kept (lower-cased)", c["top"] == "#ff0000")
	check("sanitize is idempotent", CharData.sanitize(c) == c)
	check("six professions, none with traits", CharData.PROFESSIONS.size() == 6 and not CharData.PROFESSIONS.has("nurse"))
	check("each profession but the challenge one has a real skill", CharData.PROFESSIONS.keys().all(func(id): return id == "unemployed" or Skills.NAMES.has(CharData.PROFESSIONS[id]["skill"])))
	check("profession items exist", CharData.PROFESSIONS.values().all(func(p): return p["items"].all(func(i): return not root.get_node("/root/ItemDB").info(i[0]).is_empty())))
	# A character or settings file saved while Unemployed picked a skill.
	var saved := CharData.sanitize({"profession": "unemployed", "pick": "stealth", "hair_style": "bun"})
	check("an old picked skill still loads and is dropped", saved["profession"] == "unemployed" and saved["hair_style"] == "bun" and not saved.has("pick"), str(saved))
	var none := Skills.new()
	none.grant_level(CharData.starting_skill(saved), 1)
	check("unemployed starts with no skill level", CharData.starting_skill(saved) == "" and Skills.NAMES.all(func(n): return none.lvl(n) == 0 and none.xp[n] == 0.0))
	check("its description says it is the challenge start", CharData.PROFESSIONS["unemployed"]["desc"].to_lower().contains("challenge"))

	print("---- server unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
	return true
