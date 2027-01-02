extends RefCounted
## Recovery codes: after a reinstall the host gives a character back to whoever types its code. The code gives
## the character only, never admin or host rights: those stay with device ids. Codes are never logged.

const LETTERS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"  # no 0/O or 1/I/L: they are read wrong
const LENGTH := 12  # about 59 bits
const WINDOW_MSEC := 600000
const PER_ADDRESS := 5  # wrong codes in the window
const TOTAL := 30  # from everyone together, against an attacker with many addresses

var _wrong := []  # [msec, address]


static func make() -> String:
	var crypto := Crypto.new()
	var out := ""
	@warning_ignore("integer_division")
	var limit := 256 / LETTERS.length() * LETTERS.length()  # higher bytes would favour the first letters
	while out.length() < LENGTH:
		for b in crypto.generate_random_bytes(LENGTH):
			if b < limit and out.length() < LENGTH:
				out += LETTERS[b % LETTERS.length()]
	return "%s-%s-%s" % [out.substr(0, 4), out.substr(4, 4), out.substr(8, 4)]


## What was typed, in the stored form; "" when it cannot be a code.
static func normalize(text: String) -> String:
	var t := text.to_upper().replace("-", "").replace(" ", "")
	if t.length() != LENGTH:
		return ""
	for c in t:
		if not LETTERS.contains(c):
			return ""
	return "%s-%s-%s" % [t.substr(0, 4), t.substr(4, 4), t.substr(8, 4)]


func blocked(address: String, now: int) -> bool:
	_wrong = _wrong.filter(func(e): return now - int(e[0]) < WINDOW_MSEC)
	return _wrong.size() >= TOTAL or _wrong.filter(func(e): return e[1] == address).size() >= PER_ADDRESS


func wrong(address: String, now: int) -> void:
	_wrong.append([now, address])
