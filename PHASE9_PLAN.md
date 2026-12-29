# Phase 9 plan: chat, emoji and server commands

Goal (from ROADMAP): two phones chat at close range, nobody far away sees it, and an admin can run every command. Community servers need players to talk and owners to moderate.

## What was there

`scripts/admin.gd` parses and permission-checks every command, but most have no effect yet. Commands reach the dedicated server only through its console and `console.txt`. A phone-hosted game has no admins. There is no chat.

## Approaches

The server receives every message, checks it and sends it only to players in range. Filtering on the receiving phone was rejected: it would send far-away chat to every client.

## Decisions

1. **Chat panel.** A Chat button (Enter on a keyboard) opens a panel with recent lines and a text box. The on-screen keyboard must not hide the box.
2. **Proximity.** 25 m. A bubble shows above the speaker for about 5 s. Walls do not block chat. Dead players cannot send.
3. **Limits.** 120 characters, 5 messages per 10 s. Both are enforced by the server.
4. **Emoji.** A picker with about 24 common ones, drawn with the device's own emoji font. If a device shows blank boxes, ask the user before bundling a font.
5. **Commands.** Typed in the chat box; replies go only to the sender. `/say` reaches everyone. `/tp Ana` moves the sender to Ana, `/tp Ana Ben` moves Ana to Ben. The others are `/kick /ban /unban /save /time /weather /players /stop /help`.
6. **Admins.** On a dedicated server, the device ids in `admins=`. In a phone-hosted game, the host.
7. **Bans.** By device id, saved in the server folder.
8. **Logging.** Chat goes into `server.log` on a dedicated server.
9. **Protocol 6, version 0.7.0.**

## Known limits

Each client reports its own device id and the server trusts it. Someone who learns an admin's id can act as that admin, and a banned player can get a new id by clearing app data. A `/login` password and IP bans were proposed and dropped as beyond the roadmap.

## Not in this phase

Chat history across sessions, private messages, global player chat, voice, new maps (10, 11).

## Left to the builder

Matching player names that are duplicated or contain spaces, panel layout, the emoji list, bubble styling, message wording.

---

# Implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Proximity chat with emoji and speech bubbles, and working admin commands.

**Architecture:** Pure rules live in `scripts/chat.gd` and `scripts/moderation.gd`. A `Chat` node under `World` (`scripts/chat_net.gd`) holds the RPCs and runs every command, so it works on a dedicated server and on a phone host. `scripts/chat_panel.gd` is the UI.

**Tech stack:** Godot 4.8, GDScript, ENet high-level multiplayer.

**Spec:** the design above.

## Global constraints

- Range 25 m. Bubble about 5 s. 120 characters. 5 messages per 10 s. All enforced by the server.
- `Net.PROTOCOL` 6, `Net.GAME_VERSION` "0.7.0".
- Never send device ids to non-admins.
- Chat is shown with `Label`/`Label3D`, never `RichTextLabel` (no markup from players).
- `$G` below is `~/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64.exe`.

## Review focus

1. A modified client sends an empty, huge or multi-line message: the server cleans or drops it (Task 1).
2. Player names with spaces, different case or duplicates in commands: resolve or say it is ambiguous (Task 1).
3. A corrupt `bans.json`: the server still starts and keeps a copy of the bad file (Task 2).
4. `/tp` on a driver or a dead player: the driver leaves the car first, a dead player is refused (Task 4).
5. A kicked or banned player returns to the menu with the reason, not a frozen world (Task 4).

## Tasks

### Task 1: Chat rules

**Files:** Create `scripts/chat.gd`, `tests/chat_unit.gd`. Modify `tests/run_all.ps1` (add a "chat unit test" group like the combat one, pass string `chat done: 0 failure`).

**Interfaces (produces, all static on `preload("res://scripts/chat.gd")`):**
- `const RANGE := 25.0`, `MAX_LEN := 120`, `RATE_COUNT := 5`, `RATE_MSEC := 10000`
- `clean(text: String) -> String`: control characters and newlines become spaces, trimmed, cut to `MAX_LEN`
- `allow(times: Array, now_msec: int) -> bool`: prunes old stamps; appends `now_msec` when it returns true
- `in_range(a: Vector3, b: Vector3) -> bool`: ground-plane distance <= `RANGE`
- `take_name(args: Array, names: Dictionary) -> Dictionary`: `names` is peer id -> name. Matches the longest leading run of `args` (joined with spaces, case-insensitive). Returns `{"peer": int, "used": int}` or `{"error": String}` (unknown or ambiguous).

- [ ] **Step 1:** Write `tests/chat_unit.gd` (pattern of `tests/combat_unit.gd`):
  - `clean("  hi\nthere\t ") == "hi there"`, `clean("\n \t") == ""`, `clean("x".repeat(500)).length() == 120`
  - six `allow` calls at 0 ms: five true, sixth false; at 10000 ms true again
  - `in_range` true at 25.0 m, false at 25.1 m
  - with `{2: "Ana", 3: "Juan Cruz", 4: "Bo", 5: "bo"}`: `["ana"]` -> peer 2, used 1; `["Juan","Cruz","Ana"]` -> peer 3, used 2; `["bo"]` -> error; `["zed"]` -> error; `[]` -> error
- [ ] **Step 2:** `"$G" --headless --path . --script res://tests/chat_unit.gd` fails.
- [ ] **Step 3:** Implement `scripts/chat.gd`.
- [ ] **Step 4:** Same command prints `chat done: 0 failure(s)`.
- [ ] **Step 5:** Commit "Chat rules".

### Task 2: Ban list

**Files:** Create `scripts/moderation.gd`. Test in `tests/chat_unit.gd`.

**Interfaces (produces):** `Moderation.new(dir: String)`; `is_banned(uid: String) -> bool`; `ban(uid: String, name: String) -> void`; `unban(who: String) -> bool` (id, or name case-insensitive); `warning: String`. Stored as `<dir>/bans.json` (`{uid: name}`), written on every change.

- [ ] **Step 1:** Tests, in a temp `user://chat_test` folder: ban, then a new instance on the same dir reports banned; `unban("ANA")` true and no longer banned; `unban("nobody")` false; a `bans.json` containing `{oops` gives an empty list, a non-empty `warning` and a `bans.json.bad` copy.
- [ ] **Step 2:** Run, expect failure.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run, expect 0 failures.
- [ ] **Step 5:** Commit "Ban list".

### Task 3: Chat node, delivery and world commands

**Files:** Create `scripts/chat_net.gd`, `tests/chat_client.gd`, `tests/run_chat.ps1`. Modify `scripts/world.gd` (add child named `Chat` in `_ready` before `_client_ready`), `scripts/admin.gd`, `scripts/server.gd`, `scripts/network.gd` (version, protocol), `tests/server_unit.gd`, `tests/run_server.ps1`, `tests/run_all.ps1`, `export_presets.cfg` (version).

**Interfaces:**
- Consumes: `chat.gd`, `world._ready_peers`, `world.entities/<peer>` (`position`, `dead`, `display_name`), `Net.peer_uids`, `Server.log_line`.
- Produces on the `Chat` node: `signal message(speaker: String, peer: int, text: String)`; `signal notice(text: String)`; `send(text: String) -> void` (client entry, chat or command); `run_command(line: String, peer: int, from_console: bool) -> String` (server); `is_admin_peer(peer: int) -> bool` (dedicated: `Server.is_admin(uid)`; otherwise `peer == 1`).

RPCs: `_submit(text)` any_peer, call_local, reliable, sent to id 1; `_deliver(speaker, peer, text)` and `_system(text)` authority, call_local, reliable. The server ignores unverified peers and dead speakers, cleans and rate-limits, and delivers to ready peers (plus peer 1 when not dedicated) that are in range. Lines starting with `/` are commands, cut to 200 characters; they are rate-limited only for non-admins.

`Server.run_command` delegates to the `Chat` node. Command effects in this task: `/players` (name and id), `/save`, `/say <text>` (everyone, speaker "Server"), `/time <hour>` (0 to under 24; then `weather_until = abs_hours() + 4`), `/weather <name>` (also reschedules the next roll), `/stop` (dedicated: `Server.shutdown`; host: `world.leave_game()`). `/time` and `/weather` push `GameState._sync` at once. Remove the `later` flags only as each command gets its effect.

- [ ] **Step 1:** Write `tests/run_chat.ps1` (copy the start, wait and check helpers of `run_server.ps1`, own port 9133, `admins="srv-test-A"`, pass string `CHAT TEST PASSED`) and `tests/chat_client.gd <A|B> <port>`. A drives every step; B records `message`/`notice` and reacts to cues sent with `/say`. Checks:
  - near: A says "near" and B receives it
  - far: on cue B moves 40 m away; A says "far"; B does not receive it within 3 s; `/say all` still reaches B
  - B sending `/time 3` gets "permission"
  - B sending 6 messages at once: A receives 5
  - B sends `"x".repeat(500)`: A receives 120 characters
  - `/time 22` and `/weather storm`: B's `GameState.time` is within 0.5 of 22 and `weather == "storm"`
  - `/time abc` and `/weather snow` answer with the usage line
- [ ] **Step 2:** Run `powershell -File tests/run_chat.ps1 -Godot $G`, expect failure.
- [ ] **Step 3:** Implement. Update the "not available" expectations in `server_unit.gd` and `run_server.ps1`.
- [ ] **Step 4:** Run `run_chat.ps1`, `run_server.ps1` and `server_unit.gd`, all pass.
- [ ] **Step 5:** Commit "Proximity chat and world commands".

### Task 4: Player commands

**Files:** Modify `scripts/chat_net.gd`, `scripts/network.gd`, `scripts/world.gd`, `scripts/player.gd`, `scripts/admin.gd`. Extend `tests/chat_client.gd`.

**Interfaces:**
- Consumes: `Chat.take_name`, `Moderation`, `player.exit_vehicle()`.
- Produces: `Net.reject_peer(id: int, reason: String)` (the existing reject-then-disconnect from `_hello`, extracted); `player.teleport(pos: Vector3)`.

`/kick <player>`, `/ban <player>`, `/unban <player or id>`, `/tp <player> [player]`. Kicking or banning yourself or peer 1 is refused. `_client_ready` rejects a banned uid before sending the world. `Moderation` uses `SaveSystem.dir`, and its `warning` is logged. The server sends teleports to the owning peer (positions are client-owned): 1.5 m beside the target, leaving any vehicle first; dead players are refused. `World` connects `Net.rejected` and returns to the menu with the reason kept.

- [ ] **Step 1:** Add checks: `/tp ClientB` puts A within 2 m of B; `/tp ClientB ClientA` moves B to A; B seated as driver can be teleported and ends with `driving == null`; A `/kick ClientA` is refused; `/kick ClientB` gives B a reason containing "kicked" and B returns to the menu; B rejoins; `/ban ClientB` removes B and a rejoin is rejected with "banned"; `/unban ClientB` lets B join again. Add a dead-target case: B calls `_die()`, `/tp ClientB` answers that the player is dead.
- [ ] **Step 2:** Run `run_chat.ps1`, expect the new checks to fail.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `run_chat.ps1`, passes.
- [ ] **Step 5:** Commit "Kick, ban and teleport".

### Task 5: Chat UI, emoji and bubbles

**Files:** Create `scripts/chat_panel.gd`. Modify `scripts/hud.gd`, `scripts/player.gd`, `scripts/touch_controls.gd` (only if HUD buttons need registering as blocked), `tests/ui_test.gd`.

**Interfaces:**
- Consumes: `Chat` node `send`, `message`, `notice`.
- Produces: `hud.toggle_chat(force = null)`, `hud.is_chat_open() -> bool`, `player.show_bubble(text: String)`.

A Chat button left of the pause button. The panel sits in the top half so the on-screen keyboard cannot cover it: last 50 lines, a `LineEdit` (`max_length` 200 so commands fit), Send, an emoji button with a grid. Enter opens and sends; Escape closes the panel before anything else; `is_panel_open()` includes it, so movement and attacks stop. New lines show as a toast while the panel is closed. The bubble is a billboard `Label3D` above the name, word-wrapped, hidden after 5 s or on death.

Emoji (single code points only): 😀 😂 😊 😍 😎 😢 😭 😡 😱 🤔 👍 👎 👋 🙏 💪 👀 ❤ 💀 🧟 🔫 🔪 🍞 💧 🚗

- [ ] **Step 1:** Add to `ui_test.gd`: the panel opens and closes; `is_panel_open()` is true while open; picking the first emoji appends it to the text box; Escape closes chat and does not pause.
- [ ] **Step 2:** Run, expect failure.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `ui_test.gd` and `run_chat.ps1`, both pass. Then start a windowed game and screenshot the panel and a bubble to check the emoji draw.
- [ ] **Step 5:** Commit "Chat panel, emoji and speech bubbles".

### Task 6: Documentation and release

**Files:** Modify `SERVER.md` (section 6 and the chat sentence), `README.md`, the keyboard help in `scripts/hud.gd` (add "Enter chat"), the `admins` comment in `scripts/server_config.gd` (ids come from `/players`, not the Character screen).

- [ ] **Step 1:** Update the docs, including the known limits above.
- [ ] **Step 2:** `GODOT=<windows path> powershell -File tests/run_all.ps1` prints `ALL TESTS PASSED`.
- [ ] **Step 3:** Export `build/dead-hours-0.7.0.apk`, commit, push, `gh release create v0.7.0 --prerelease`.
