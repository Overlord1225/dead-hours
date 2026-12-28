extends SceneTree
## Headless test: a client announcing the wrong game version must be rejected with a message and must
## never get into the world. Runs next to the normal host/client pair (see tests/run_mp.ps1).

var booted := false
var started := 0
var rejected_reason := ""
var accepted := false
var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		var net = root.get_node("/root/Net")
		net.player_uid = "mp-test-bad"
		net.client_version = "0.0.1-old"
		net.rejected.connect(func(reason): rejected_reason = reason)
		net.connected.connect(func(): accepted = true)
		var args := OS.get_cmdline_user_args()  # optional: the server's port (used by tests/run_server.ps1)
		print("join() = ", net.join("127.0.0.1", int(args[0]) if args.size() > 0 else net.GAME_PORT))
		started = Time.get_ticks_msec()
		return false
	var waited := Time.get_ticks_msec() - started
	if rejected_reason != "" or waited > 20000:
		check("old client is rejected", rejected_reason != "", "no rejection after %d ms" % waited)
		check("rejection explains the version", rejected_reason.contains("Version mismatch"), rejected_reason)
		check("old client never accepted", not accepted)
		print("---- badclient done: ", fails, " failure(s) ----")
		quit(1 if fails > 0 else 0)
	return false
