extends RefCounted
## Admin command parser and permissions. Chat and the server console both feed run().
## ctx: {"admin": bool, "handlers": {command name: Callable(args: Array) -> String}}
## The commands marked "later" are accepted and permission-checked now; their effects land in Phase 9.

const COMMANDS := {
	"help": {"usage": "/help", "info": "List the commands you can use.", "admin": false},
	"players": {"usage": "/players", "info": "List connected players.", "admin": true},
	"stop": {"usage": "/stop", "info": "Save and shut the server down.", "admin": true},
	"save": {"usage": "/save", "info": "Save the world now.", "admin": true, "later": true},
	"kick": {"usage": "/kick <player>", "info": "Remove a player.", "admin": true, "later": true},
	"ban": {"usage": "/ban <player>", "info": "Ban a player.", "admin": true, "later": true},
	"unban": {"usage": "/unban <player>", "info": "Lift a ban.", "admin": true, "later": true},
	"say": {"usage": "/say <text>", "info": "Broadcast a message.", "admin": true, "later": true},
	"time": {"usage": "/time <hour>", "info": "Set the time of day.", "admin": true, "later": true},
	"weather": {"usage": "/weather <clear|overcast|rain|storm>", "info": "Set the weather.", "admin": true, "later": true},
	"tp": {"usage": "/tp <player> [player]", "info": "Teleport.", "admin": true, "later": true},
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
		lines.append("%s  %s%s" % [m["usage"], m["info"], " (coming later)" if m.get("later", false) else ""])
	return "\n".join(lines)
