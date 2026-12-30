extends RefCounted
## Chat rules: cleaning, rate limit and player names. No scene access, so tests run it directly.

const MAX_LEN := 120
const RATE_COUNT := 5
const RATE_MSEC := 10000
const NAME_MAX := 14  # the menu's limit; a modified client can send anything


## Control characters and newlines become spaces; trimmed and cut to max_len.
static func clean(text: String, max_len: int = MAX_LEN) -> String:
	var out := ""
	for i in mini(text.length(), 1000):  # a huge message is not worth walking to the end
		var c := text.unicode_at(i)
		out += " " if c < 32 or (c >= 127 and c < 160) or c == 0x2028 or c == 0x2029 else text[i]
	return out.strip_edges().left(max_len).strip_edges()


## A player name as chat and commands use it: one line, single spaces, no brackets (those mark the server).
static func clean_name(raw: String) -> String:
	var name := clean(raw.replace("[", "").replace("]", ""), 100)
	name = " ".join(name.split(" ", false)).left(NAME_MAX).strip_edges()
	return name if not name.is_empty() else "?"


## True when a sender may send now. `times` holds their recent send times and is updated.
static func allow(times: Array, now_msec: int) -> bool:
	while not times.is_empty() and now_msec - int(times[0]) >= RATE_MSEC:
		times.remove_at(0)
	if times.size() >= RATE_COUNT:
		return false
	times.append(now_msec)
	return true


## The player all of `args` name, among uid -> name: an exact uid, else a name ignoring case.
## Returns {uid, name} or {error}.
static func find_player(args: Array, known: Dictionary) -> Dictionary:
	var wanted := " ".join(PackedStringArray(args))
	if known.has(wanted):
		return {"uid": wanted, "name": str(known[wanted])}
	var found: Array = known.keys().filter(func(uid): return str(known[uid]).to_lower() == wanted.to_lower())
	if found.size() == 1:
		return {"uid": str(found[0]), "name": str(known[found[0]])}
	if found.size() > 1:
		return {"error": "More than one player is called %s. Use an id: %s." % [wanted, ", ".join(PackedStringArray(found))]}
	return {"error": "No player called %s." % wanted}


## Reads a player off the front of command arguments. `names` is peer id -> name.
## "#<number>" (from /players) picks directly; else the longest matching run of words wins, ignoring case.
static func take_name(args: Array, names: Dictionary) -> Dictionary:
	if not args.is_empty() and str(args[0]).begins_with("#"):
		var number := str(args[0]).substr(1)
		if number.is_valid_int() and names.has(number.to_int()):
			return {"peer": number.to_int(), "used": 1}
	for used in range(args.size(), 0, -1):
		var wanted := " ".join(PackedStringArray(args.slice(0, used))).to_lower()
		var found: Array = []
		for id in names:
			if str(names[id]).to_lower() == wanted:
				found.append(id)
		if found.size() == 1:
			return {"peer": int(found[0]), "used": used}
		if found.size() > 1:
			var numbers := ", ".join(PackedStringArray(found.map(func(id): return "#%d" % id)))
			return {"error": "More than one player is called %s. Use a number: %s." % [wanted, numbers]}
	if args.is_empty():
		return {"error": "Name a player."}
	return {"error": "No player called %s." % " ".join(PackedStringArray(args))}
