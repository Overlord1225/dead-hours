extends Node
## Community server list: a JSON file in the game repository, fetched over HTTPS.
## Format: {"version": 1, "servers": [{"name": "...", "host": "...", "port": 8910, "description": "..."}]}
## Add a server by opening a pull request that edits community/servers.json.

signal loaded(servers: Array)
signal failed(reason: String)

const URL := "https://raw.githubusercontent.com/Overlord1225/dead-hours/main/community/servers.json"
const MAX_SERVERS := 100
const MAX_BYTES := 64 * 1024

var servers: Array = []
var _http: HTTPRequest


## Validates the JSON text. Entries with a bad address are dropped, never fatal. Returns the clean list.
static func parse(text: String) -> Array:
	var json := JSON.new()
	if json.parse(text) != OK:
		return []
	var parsed: Variant = json.data
	if not parsed is Dictionary or not parsed.get("servers") is Array:
		return []
	var out: Array = []
	for e in parsed["servers"]:
		if out.size() >= MAX_SERVERS:
			break
		if not e is Dictionary or not e.has("host"):
			continue
		var addr: Dictionary = preload("res://scripts/server_store.gd").parse_address(
			"%s:%d" % [str(e["host"]), int(e.get("port", 8910))], 8910)
		if addr.is_empty():
			continue
		out.append({"name": str(e.get("name", addr["host"])).substr(0, 40), "host": addr["host"],
			"port": addr["port"], "description": str(e.get("description", "")).substr(0, 120)})
	return out


func fetch(url: String = URL) -> void:
	if _http:
		return
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	_http.body_size_limit = MAX_BYTES
	add_child(_http)
	_http.request_completed.connect(_on_done)
	if _http.request(url) != OK:
		_cleanup()
		failed.emit("Could not start the request.")


func _on_done(res: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_cleanup()
	if res != HTTPRequest.RESULT_SUCCESS or code != 200:
		failed.emit("Community list unavailable (result %d, HTTP %d)." % [res, code])
		return
	servers = parse(body.get_string_from_utf8())
	loaded.emit(servers)


func _cleanup() -> void:
	if _http:
		_http.queue_free()
		_http = null
