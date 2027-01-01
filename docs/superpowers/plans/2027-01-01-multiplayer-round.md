# Multiplayer Round Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Each player has a colour and shows in it, friends are seen through walls, and riding together works with two real players.

**Architecture:** The host alone assigns colours, saves them by player uid and sends a peer-to-colour table to everyone. Every client draws label, outline, silhouette, map marker and chat line from that table. Riding is covered by a new two-process test and fixed where it fails.

**Tech Stack:** Godot 4.8, GDScript, ENet RPCs, headless `--script` tests.

**Spec:** `docs/superpowers/specs/2027-01-01-multiplayer-round-design.md`

## Global Constraints

- 8 colours, never red (red marks zombies in attack reach).
- A joiner gets a random free colour, first come first served, and keeps it when they rejoin.
- Colours: blue, green, yellow, orange, purple, cyan, pink, white.
- Badge (owner, replaces coloured labels): a circle filled with the player's colour, holding the first letter of the name, upper case. The letter is dark on light fills and white on dark fills.
- With PvP on, no other player shows through walls.
- `Net.PROTOCOL` goes from 20 to 21 in `scripts/network.gd`. `GAME_VERSION` stays; no release.
- Run only the tests named here. No full suite. Only one Godot test run at a time.
- Godot: `~\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe` (set `$env:GODOT` to its Windows path).
- Commit on branch `phase10-variety`, by path. Do not push.

## Review Focus

- More than 8 players, or 8 saved colours of absent players: everyone still gets a colour, no crash (Task 1).
- A save from before this change, with no colours: loads, colours are assigned (Task 1).
- `/pvp on` while friends are showing through walls: they vanish from behind walls at once (Task 3).
- A player's connection drops while driving with a passenger: the car parks, the passenger stays seated and can get out (Task 4).
- A player dies while riding: the seat is freed (Task 4).

---

### Task 1: Colours assigned, saved and shared

**Files:**
- Create: `scripts/player_colors.gd`, `tests/player_colors_unit.gd`
- Modify: `scripts/world.gd` (`_ready` host block near line 270, `_client_ready`, `_remove_player`, save dictionary near line 3078, load near line 3160), `scripts/network.gd` (PROTOCOL)

**Interfaces (produces):**
- `player_colors.gd`: `const COLORS: Array[Color]` (blue, green, yellow, orange, purple, cyan, pink, white) and `static func pick(saved: Dictionary, uid: String, in_use: Array, rng: RandomNumberGenerator) -> int`. `saved` is uid -> index; `pick` does not change it.
- `world.gd`: `signal colors_changed`, `var player_colors := {}` (uid -> index, host, saved as `"colors"`), `var peer_colors := {}` (peer id -> index, everyone), `func color_of(peer: int) -> Color` (`Color.WHITE` when unknown), `@rpc("authority", "call_local", "reliable") func _apply_colors(table: Dictionary)`.

- [ ] **Step 1: Write the failing test** (`extends SceneTree`, `check()` as in `tests/vehicle_unit.gd`)

```gdscript
check("eight colours", P.COLORS.size() == 8)
check("none is red", P.COLORS.all(func(c): return not (c.r > 0.6 and c.g < 0.35 and c.b < 0.35)))
var r := RandomNumberGenerator.new()
r.seed = 1
var firsts := {}
for i in 60: firsts[P.pick({}, "a", [], r)] = true
check("random for a first joiner", firsts.size() > 4 and firsts.keys().all(func(i): return i >= 0 and i < 8))
for i in 40:
	check("never one in use", P.pick({}, "b", [0, 1, 2], r) > 2)
check("kept on rejoin", P.pick({"a": 0, "b": 1}, "b", [0], r) == 1)
var held := {}
for i in 7: held["p%d" % i] = i
check("absent players' colours are held", P.pick(held, "new", [], r) == 7)
check("own colour taken", P.pick({"a": 0}, "a", [0], r) != 0)
var full := {}
for i in 8: full["p%d" % i] = i
check("all held, reuse an absent one", P.pick(full, "new", [0, 1, 3, 4, 5, 6, 7], r) == 2)
check("more than eight online: fewest used", P.pick(full, "new", [0, 1, 2, 3, 4, 5, 6, 7, 0, 1, 2, 3, 4, 5, 6], r) == 7)
check("bad saved value ignored", P.pick({"a": 99}, "a", [], r) < 8)
```

- [ ] **Step 2: Run** `& $env:GODOT --headless --path . --script res://tests/player_colors_unit.gd` — expect a load failure (script missing).
- [ ] **Step 3: Write `player_colors.gd`.** Order: saved index if valid and not in use; else random among those neither in use nor held by another uid; else random among those not in use; else random among the fewest used.
- [ ] **Step 4: Run again** — all PASS.
- [ ] **Step 5: Wire into `world.gd`.** Host assigns for its own player (not on a dedicated server) and in `_client_ready` before `_spawn_player`; writes `player_colors[uid]`; sends the whole `peer_colors` table to every ready peer. `_remove_player` erases the peer and resends. Load uses `data.get("colors", {})` with values cast to `int` (JSON gives floats). Bump PROTOCOL to 21.
- [ ] **Step 6: Run** `tests/late_join.gd` via `powershell -File tests/run_late_join.ps1` — expect `late join: 0 failure(s)`.
- [ ] **Step 7: Commit** "Give each player a colour"

### Task 2: Show the colour

**Files:**
- Create: `scripts/player_badge.gd`, `tests/ride.gd`, `tests/run_ride.ps1` (copy the process handling of `late_join.gd` / `run_late_join.ps1`; Task 4 extends them)
- Modify: `scripts/character_model.gd` (`set_outline`/`_overlay`), `scripts/player.gd` (label setup near line 340, update near line 474), `scripts/minimap.gd` (`marks` near line 248, `"mate"` draw near line 317), `scripts/chat_panel.gd` (`add_line`, `text`, the `chat.message` connect)

**Interfaces:**
- Consumes: `world.color_of(peer)`, `world.peer_colors`.
- Produces: `player_badge.gd`: `static func initial(name: String) -> String` (first character after trimming, upper case, `"?"` when empty), `static func letter_color(fill: Color) -> Color`, `static func texture(fill: Color) -> Texture2D` (filled circle with a dark rim, cached per colour). `character_model.gd`: `func set_team(color: Variant) -> void` (a `Color`, or `null` to remove), `var team: Variant`; outline material per model; the red zombie `set_outline` is unchanged. `chat_panel.gd`: `func add_line(text: String, who := "", color := Color.WHITE)`. `minimap.gd` mate marks become `["mate", pos, name, color]`.

- [ ] **Step 1: Write the failing test** in `tests/ride.gd` (host and client A), checks on A after both are up:
  - `"colours differ"`: `world.color_of(1) != world.color_of(my_peer)`
  - `"initial"`: `P.initial(" lateA") == "L"` and `P.initial("") == "?"`
  - `"letter readable"`: `P.letter_color(Color.WHITE).get_luminance() < 0.3` and `P.letter_color(Color("#1f4fd0")).get_luminance() > 0.7`
  - `"badge over host"`: host body `_badge.visible`, `_badge.modulate == world.color_of(1)`, `_badge_letter.text == "L"`
  - `"outline on both"`: both bodies' `_model.team == world.color_of(their peer)`
  - `"map marker in colour"`: the minimap's `"mate"` mark has `m[3] == world.color_of(1)`
  - `"chat name only"`: the last chat line's parsed text is `"Latehost: hi"`, the name run is coloured and `": hi"` is not
- [ ] **Step 2: Run** `powershell -File tests/run_ride.ps1` — expect FAIL.
- [ ] **Step 3: Implement.** Over the head: the badge sits left of the name and health text, which stays white; both billboarded with `no_depth_test`, kept side by side from any camera angle, and sharp enough to read at the default zoom. Map: the badge replaces the green dot (a smaller circle with the letter on the small map, plus the name on the big map). Chat: small badge, then the name in the colour, then the message in the normal colour. Use `RichTextLabel` with `push_color` + `add_text` + `add_image` (never BBCode parsing: what players type is text, not markup; update that comment); `fit_content = true`; `text()` uses `get_parsed_text()`. Outline: same grown front-culled material as the zombie one, in the team colour, `grow_amount = 0.02`. Own body gets the outline only while another player is in the game. If a colour is hard to read, adjust its shade and keep its name.
- [ ] **Step 4: Run** `tests/run_ride.ps1` and `tests/run_chat.ps1` — no failures.
- [ ] **Step 5: Screenshot** two windowed instances side by side (host and join), look at badge, outline, map and chat, in all 8 colours on grass and indoors. Fix what cannot be read.
- [ ] **Step 6: Commit** "Show players in their colours"

### Task 3: Friends through walls

**Files:**
- Modify: `scripts/character_model.gd`, `scripts/world.gd` (`_update_silhouettes` near line 828), `scripts/player.gd` (`visible = ...` near line 467)
- Test: `tests/ride.gd`

**Interfaces:**
- Consumes: `set_team`, `Net.rules["pvp"]`, `world.can_see(pos)`.
- Produces: `character_model.gd`: `func set_friend_shape(mode: int) -> void` (0 off, 1 behind things, 2 nothing drawn but the shape); `player.gd`: `func shows_through() -> bool` (another peer's body, not dead, not `in_car`, PvP off).

- [ ] **Step 1: Write the failing test.** Host moves into another building (or 2 storeys up); on A:
  - `"friend still drawn"`: `friend.visible`
  - `"friend shape on"`: `friend._model.friend_shape == 2` when `not world.can_see(friend.position)`, else `1`
  - after host sets `world.set_rule("pvp", true)`: `friend._model.friend_shape == 0` and `friend.visible == (old rule result)`
- [ ] **Step 2: Run** `tests/run_ride.ps1` — expect FAIL.
- [ ] **Step 3: Implement.** Shape material per model, in the team colour at alpha 0.45, transparent, unshaded, `render_priority = 105` (over the indoor darkness at 100). Mode 1 uses `DEPTH_TEST_INVERTED`; mode 2 uses `no_depth_test = true`. It replaces the blue outdoor silhouette for other players, and the colour outline is its `next_pass`. With PvP on, other players get no shape at all, the old outdoor blue one included. The local player's own blue silhouette and the zombies' are unchanged. `visible` is true when `shows_through()`, whatever the floor or indoor sight.
- [ ] **Step 4: Run** `tests/run_ride.ps1` — no failures.
- [ ] **Step 5: Screenshot** a friend: behind a building, in a closed room, one floor up, one floor down. Look at each.
- [ ] **Step 6: Commit** "Show friends through walls"

### Task 4: Riding together

**Files:**
- Test: `tests/ride.gd`, `tests/run_ride.ps1`
- Modify: only what the test shows broken (likely `scripts/world.gd` seat RPCs, `scripts/player.gd` `_ride`/`exit_vehicle`)

**Interfaces:** Consumes `world.vehicle_state[vid]["seats"]`, `world.request_enter`, `player.exit_vehicle()`, `player.riding`, `player.driving`.

- [ ] **Step 1: Write the checks**, on a hosted game and on a dedicated server with two clients, each with a car and with a motorcycle:
  - driver takes seat 0, second player seat 1; both see the same `seats`
  - the rider's body stays within 2.5 m of the car while the driver moves it 30 m
  - swap: both get out, the other one drives
  - getting out puts the player on free ground, `in_car == false`, the seat reads 0
  - third player on a full motorcycle is refused
  - a crash (`world` crash report from the driver) lowers the rider's health less than the driver's
  - driver's process is killed: seat 0 reads 0, the car stays, the rider is still seated and can get out
  - rider's process is killed: the seat reads 0, the driver keeps driving
  - the rider dies in the seat: the seat reads 0
- [ ] **Step 2: Run** `powershell -File tests/run_ride.ps1`; list the failures.
- [ ] **Step 3: Fix each at its cause** (superpowers:systematic-debugging), one commit per fix.
- [ ] **Step 4: Run** `tests/run_ride.ps1`, `tests/run_late_join.ps1`, `tests/vehicle_unit.gd` — no failures.
- [ ] **Step 5: Commit** "Test riding together"
