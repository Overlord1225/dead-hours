extends RefCounted
## Chat rules: cleaning, rate limit, range and player names. No scene access, so tests run it directly.

const RANGE := 25.0
const MAX_LEN := 120
const RATE_COUNT := 5
const RATE_MSEC := 10000


## Control characters and newlines become spaces; trimmed and cut to max_len.
static func clean(text: String, max_len: int = MAX_LEN) -> String:
	var out := ""
	for i in mini(text.length(), 1000):  # a huge message is not worth walking to the end
		var c := text.unicode_at(i)
		out += " " if c < 32 or (c >= 127 and c < 160) or c == 0x2028 or c == 0x2029 else text[i]
	return out.strip_edges().left(max_len).strip_edges()


## True when a sender may send now. `times` holds their recent send times and is updated.
static func allow(times: Array, now_msec: int) -> bool:
	while not times.is_empty() and now_msec - int(times[0]) >= RATE_MSEC:
		times.remove_at(0)
	if times.size() >= RATE_COUNT:
		return false
	times.append(now_msec)
	return true


static func in_range(a: Vector3, b: Vector3) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() <= RANGE


## Reads a player name off the front of command arguments. `names` is peer id -> name.
## The longest matching run of words wins, ignoring case.
static func take_name(args: Array, names: Dictionary) -> Dictionary:
	for used in range(args.size(), 0, -1):
		var wanted := " ".join(PackedStringArray(args.slice(0, used))).to_lower()
		var found: Array = []
		for id in names:
			if str(names[id]).to_lower() == wanted:
				found.append(id)
		if found.size() == 1:
			return {"peer": int(found[0]), "used": used}
		if found.size() > 1:
			return {"error": "More than one player is called %s." % wanted}
	if args.is_empty():
		return {"error": "Name a player."}
	return {"error": "No player called %s." % " ".join(PackedStringArray(args))}
