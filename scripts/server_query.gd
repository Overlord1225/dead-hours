extends RefCounted
## Wire format of the server info query (UDP, game port + 1). A request is "DHQ1" plus a nonce.
## The reply is JSON that echoes the nonce, so a client only trusts an answer to its own request.

const MAGIC := "DHQ1"
const MAX_REQUEST := 64


static func query_port(game_port: int) -> int:
	return game_port + 1


static func make_request(nonce: String) -> PackedByteArray:
	return (MAGIC + nonce).to_utf8_buffer()


## Returns the nonce of a valid request, or "" when the packet is something else.
static func parse_request(packet: PackedByteArray) -> String:
	if packet.size() < MAGIC.length() + 1 or packet.size() > MAX_REQUEST:
		return ""
	var t := packet.get_string_from_utf8()
	if not t.begins_with(MAGIC):
		return ""
	return t.substr(MAGIC.length())


## info: {name, description, map, players, max_players, version, protocol, locked, world, day}
static func make_reply(info: Dictionary, nonce: String) -> PackedByteArray:
	var d := info.duplicate()
	d["magic"] = MAGIC
	d["nonce"] = nonce
	return JSON.stringify(d).to_utf8_buffer()


## Returns the info dictionary, or {} when the packet is not a valid reply to this nonce.
static func parse_reply(packet: PackedByteArray, nonce: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(packet.get_string_from_utf8()) != OK:
		return {}
	var parsed: Variant = json.data
	if not parsed is Dictionary or parsed.get("magic") != MAGIC or str(parsed.get("nonce", "")) != nonce:
		return {}
	return {
		"name": str(parsed.get("name", "")).substr(0, 40),
		"description": str(parsed.get("description", "")).substr(0, 120),
		"map": str(parsed.get("map", "")).substr(0, 24),
		"players": int(parsed.get("players", 0)),
		"max_players": int(parsed.get("max_players", 0)),
		"version": str(parsed.get("version", "")).substr(0, 24),
		"protocol": int(parsed.get("protocol", 0)),
		"locked": parsed.get("locked") == true,
		"world": str(parsed.get("world", "")).substr(0, 32),
		"day": int(parsed.get("day", 0)),
	}
