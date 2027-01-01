extends RefCounted
## Saved server list: user://servers.json, an array of {name, host, port}.

const PATH := "user://servers.json"


static func load_all() -> Array:
	if not FileAccess.file_exists(PATH):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Array:
		return []
	var out: Array = []
	for e in parsed:
		if e is Dictionary and e.has("host"):
			out.append({"name": str(e.get("name", e["host"])), "host": str(e["host"]),
				"port": int(e.get("port", 8910))})
	return out


static func save_all(list: Array) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(list))


## Parses "host" or "host:port". Returns {} when the text is not a usable address.
static func parse_address(text: String, default_port: int) -> Dictionary:
	var t := text.strip_edges()
	if t.is_empty() or t.contains(" "):
		return {}
	var host := t
	var port := default_port
	if t.count(":") == 1:
		host = t.get_slice(":", 0)
		var p := t.get_slice(":", 1)
		if not p.is_valid_int():
			return {}
		port = int(p)
	if host.is_empty() or port < 1 or port > 65535:
		return {}
	# digits and dots only is meant as a number address, and "1.2.3" or "999.1.1.1" is not one
	if host.replace(".", "").is_valid_int() and not (host.get_slice_count(".") == 4 and host.is_valid_ip_address()):
		return {}
	return {"host": host, "port": port}


static func add(list: Array, display_name: String, host: String, port: int) -> void:
	for e in list:
		if e["host"] == host and e["port"] == port:
			e["name"] = display_name
			return
	list.append({"name": display_name, "host": host, "port": port})
