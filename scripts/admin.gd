extends RefCounted
## Admin command parser and permissions. Chat and the server console both feed run().
## ctx: {"admin": bool, "handlers": {command name: Callable(args: Array) -> String}}
## The handlers come from chat_net.gd.

const COMMANDS := {
	"help": {"usage": "/help", "info": "List the commands you can use.", "admin": false},
	"players": {"usage": "/players", "info": "List connected players.", "admin": true},
	"stop": {"usage": "/stop", "info": "Save and shut the server down.", "admin": true},
	"save": {"usage": "/save", "info": "Save the world now.", "admin": true},
	"kick": {"usage": "/kick <player>", "info": "Remove a player.", "admin": true},
	"ban": {"usage": "/ban <player>", "info": "Ban a player.", "admin": true},
	"unban": {"usage": "/unban <player>", "info": "Lift a ban.", "admin": true},
	"whitelist": {"usage": "/whitelist <add|remove> <player>", "info": "Choose who may join.", "admin": true},
	"say": {"usage": "/say <text>", "info": "Broadcast a message.", "admin": true},
	"time": {"usage": "/time <hour>", "info": "Set the time of day.", "admin": true},
	"weather": {"usage": "/weather <clear|overcast|rain|storm>", "info": "Set the weather.", "admin": true},
	"tp": {"usage": "/tp <player> [player]", "info": "Teleport.", "admin": true},
	"revive": {"usage": "/revive <player>", "info": "Bring back a dead player.", "admin": true},
	"respawn": {"usage": "/respawn <on|off>", "info": "Turn permadeath off (dead players come back) or on.", "admin": true},
	"difficulty": {"usage": "/difficulty <easy|normal|hardcore>", "info": "Set how hard the zombies are.", "admin": true},
	"sight": {"usage": "/sight <low|normal|high>", "info": "Set how far zombies see.", "admin": true},
	"hearing": {"usage": "/hearing <low|normal|high>", "info": "Set how well zombies hear.", "admin": true},
	"memory": {"usage": "/memory <low|normal|high>", "info": "Set how long zombies search.", "admin": true},
	"keepinventory": {"usage": "/keepinventory <on|off>", "info": "Keep things on death.", "admin": true},
	"pvp": {"usage": "/pvp <on|off>", "info": "Let players hurt each other.", "admin": true},
}


## "/kick  Bob  now" -> {cmd: "kick", args: ["Bob", "now"]}. {} when the line is not a command.
static func parse(line: String) -> Dictionary:
	var t := line.strip_edges()
	if not t.begins_with("/") or t.length() < 2:
		return {}
	var parts := t.substr(1).split(" ", false)
	if parts.is_empty():
		return {}
	var args: Array = []
	for i in range(1, parts.size()):
		args.append(parts[i])
	return {"cmd": parts[0].to_lower(), "args": args}


## Runs a line and returns the text to show the sender.
static func run(line: String, ctx: Dictionary) -> String:
	var p := parse(line)
	if p.is_empty():
		return "Commands start with /. Try /help."
	var cmd: String = p["cmd"]
	if not COMMANDS.has(cmd):
		return "Unknown command /%s. Try /help." % cmd
	var meta: Dictionary = COMMANDS[cmd]
	if meta["admin"] and not ctx.get("admin", false):
		return "You do not have permission to use /%s." % cmd
	if cmd == "help":
		return help_text(ctx.get("admin", false))
	var handlers: Dictionary = ctx.get("handlers", {})
	if handlers.has(cmd):
		return str(handlers[cmd].call(p["args"]))
	return "/%s is not available yet." % cmd


static func help_text(admin: bool) -> String:
	var lines: Array = []
	for c in COMMANDS:
		var m: Dictionary = COMMANDS[c]
		if m["admin"] and not admin:
			continue
		lines.append("%s  %s" % [m["usage"], m["info"]])
	return "\n".join(lines)
