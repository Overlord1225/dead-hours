extends SceneTree
## Headless unit test: server config, admin commands, query packets, community list parsing.
## Run: godot --headless --path <project> --script res://tests/server_unit.gd

const ServerConfig := preload("res://scripts/server_config.gd")
const ServerQuery := preload("res://scripts/server_query.gd")
const Admin := preload("res://scripts/admin.gd")
const CommunityList := preload("res://scripts/community_list.gd")

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	# Config.
	var r := ServerConfig.parse(ServerConfig.DEFAULT_TEXT)
	check("default template parses without errors", r["errors"].is_empty(), str(r["errors"]))
	check("default template matches defaults", r["config"] == ServerConfig.defaults(), str(r["config"]))
	r = ServerConfig.parse('[server]\nname="  Manila Nights  "\nport=9100\nmax_players=12\nadmins="aa11, bb22 ,,"\nmap="town"\n')
	check("name trimmed", r["config"]["name"] == "Manila Nights")
	check("port read", r["config"]["port"] == 9100 and r["config"]["max_players"] == 12)
	check("admins split on commas", r["config"]["admins"] == ["aa11", "bb22"], str(r["config"]["admins"]))
	r = ServerConfig.parse('[server]\nport=80\nmax_players="many"\nmap="atlantis"\n')
	check("bad values fall back with errors", r["config"]["port"] == 8910 and r["config"]["max_players"] == 8
		and r["config"]["map"] == "town" and r["errors"].size() == 3, str(r["errors"]))
	r = ServerConfig.parse("[server\nport==\n\"")
	check("broken file gives defaults and an error", r["config"] == ServerConfig.defaults() and r["errors"].size() == 1)
	r = ServerConfig.parse('[server]\nport=65535\n')
	check("port 65535 rejected (query needs port+1)", r["config"]["port"] == 8910)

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
	check("permission checked before availability", Admin.run("/kick bob", user).contains("permission"))

	# Query packets.
	var req := ServerQuery.make_request("abc123")
	check("request round trip", ServerQuery.parse_request(req) == "abc123")
	check("garbage request ignored", ServerQuery.parse_request("hello".to_utf8_buffer()).is_empty())
	check("oversized request ignored", ServerQuery.parse_request(("DHQ1" + "x".repeat(100)).to_utf8_buffer()).is_empty())
	var info := {"name": "S", "description": "d", "map": "town", "players": 2, "max_players": 8, "version": "0.2.0", "protocol": 1}
	var rep := ServerQuery.parse_reply(ServerQuery.make_reply(info, "n1"), "n1")
	check("reply round trip", rep == info, str(rep))
	check("reply with wrong nonce rejected", ServerQuery.parse_reply(ServerQuery.make_reply(info, "n1"), "n2").is_empty())
	check("junk reply rejected", ServerQuery.parse_reply("{{{".to_utf8_buffer(), "n1").is_empty())

	# Community list.
	var list := CommunityList.parse('{"version":1,"servers":[{"name":"A","host":"a.example.com","port":9000,"description":"x"},'
		+ '{"name":"bad","host":"has space"},{"host":"b.example.com"},{"nohost":1},"junk"]}')
	check("community list keeps valid entries only", list.size() == 2, str(list))
	check("community default port and name", list.size() == 2 and list[1]["port"] == 8910 and list[1]["name"] == "b.example.com")
	check("community garbage gives empty list", CommunityList.parse("<html>").is_empty() and CommunityList.parse("[]").is_empty())
	var repo_file := FileAccess.get_file_as_string("res://community/servers.json")
	check("shipped community list file is valid JSON", JSON.parse_string(repo_file) is Dictionary and CommunityList.parse(repo_file).is_empty())

	print("---- server unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
	return true
