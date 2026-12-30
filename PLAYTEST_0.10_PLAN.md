# Playtest 0.10 Changes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the two bugs from the owner's phone test, apply the tweaks and new starting items, and add breaking in.

**Architecture:** Door locks are a pure function of the world seed and the building's door id, so host and clients agree without sending them. An entry in `door_state` / `door_barricade` always wins over the seed, so opened doors stay opened in the existing save keys. Boards are the existing barricade with a starting value. The host decides every break-in; the client only shows the progress.

**Tech Stack:** Godot 4.8, GDScript, headless test scripts, PowerShell runners.

**Spec:** `docs/superpowers/specs/2026-12-30-playtest-0.10-design.md`

## Global Constraints

- `PROTOCOL` 10 becomes 11 in Task 3 (new RPCs). `GAME_VERSION` becomes `0.10.1` in Task 4, not before.
- Saves from 0.10.0 must load. No save key is renamed or removed; save `"version"` stays 5.
- A test that hosts a world sets `SaveSystem.dir` to its own `user://<name>_test_saves` before `net.host`. Never the real save folder.
- Per task: run only the tests named there. `tests/run_all.ps1` runs once, in Task 4.
- Leave the uncommitted changes in `project.godot` and `scripts/network.gd` (two `@warning_ignore` lines) as they are. In Tasks 3 and 4 stage only your own lines of `network.gd`.
- Single test: `& $env:GODOT --headless --fixed-fps 60 --path . --script res://tests/<file>.gd`. Success is `0 failure` in the last line and no `SCRIPT ERROR`.
- `GODOT` = `C:\Users\Christian Pila\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe`.

## Diagnosis

**Zombie comes back.** Reproduced: the same zombie was knocked down, vanished while lying, got up unseen, and showed again standing.
- `zombie.gd` `_process` hides a zombie beyond 11 m at night, or 17 m by day (farther only while a gun is aimed). It does this to downed zombies too, and lying lasts 2.5 to 4 s.
- Seen at night when the player moved from 10.5 m to 12 m and back. By day, a rifle target at 18 m vanished as soon as aiming stopped.
- Not proven: that this is what the owner saw. The other candidate is that a stomp killed the downed zombie (it is removed at once, with no body) and a different zombie came into view. A phone log of zombie names with `downed`, `visible` and removal would settle it.
- Ruled out by code: the spawner (adds beyond 26 m, removes beyond 60 m), sleeping (no removal, no hiding), replication for a solo host.

**Rain stutter.** Proven for the picture: `world.gd` `_process` sets `_rain.amount` every frame, and the setter restarts all particles even when the value is the same.
- Measured with the mobile renderer on a PC: the drops filled a height of 0.66 m. With the amount set once they filled 19.7 m. So the rain keeps restarting instead of falling.
- Not proven: a drop in frame rate. The median frame was the same (1.6 ms); the slowest 1% took 24 ms against 17 ms, in one run. A first-use shader compile was not isolated. A phone profile of dry weather, the first rain and later rain would settle both.
- Lighting updates run in every weather and barrels tick every 5 s, so neither is specific to rain.

## Review Focus

1. A 0.10.0 save with doors the player already used: they stay unlocked and keep their barricade (Task 3).
2. A player inside a building with a locked door: it opens by hand from inside (Task 3).
3. Two players finish the same planks at once: planks are granted once (Task 3).
4. The player walks away, dies or enters a car during a break-in: it stops and nothing changes (Task 3).
5. Rain turns to storm while falling: the amount changes once, then stays (Task 1).

---

### Task 1: Bug fixes and day length

**Files:** modify `scripts/zombie.gd`, `scripts/character_model.gd`, `scripts/world.gd`, `scripts/game_state.gd`. Test: `tests/fight_unit.gd`, `tests/smoke.gd`.

**Interfaces:**
- `zombie.gd`: `const SEEN_KEEP := 2.0`, `var _seen_t := 0.0`.
- `character_model.gd`: `func set_downed(on: bool) -> void`, `const DOWN_TINT := Color(0.75, 0.3, 0.25)`, `var downed := false`.
- `world.gd`: `var _rain_weather := ""`, `func _update_rain() -> void`.
- `GameState.HOUR_SECONDS := 150.0`.

- [ ] **Step 1: Write the failing tests.** In `fight_unit.gd`, `_check_downed_seen()` (restore time and position after it):
  - Time 23.0, zombie at 10.5 m, `knock_down()`, 5 frames: `visible`. Move the player to 12 m, 5 frames: still `visible`.
  - `get_up()`, then 60 frames: still `visible`. After 90 more frames: not `visible`.
  - A zombie that was never seen and is knocked down at 12 m stays hidden. One seen while down and then put at `y = 3.0` is hidden.
  - While down, `_model.downed` is true, the torso material's `albedo_color` differs from before, and a leg's `rotation.x` changes over 30 frames. After `get_up()` the torso has its first material again.
  - In `smoke.gd`: with weather `rain`, wait 2 frames, set `world._rain.amount = 123`, wait 3 frames: it is still 123. Weather `storm`, 2 frames: 700. Weather `clear`: `emitting` is false.
  - In `smoke.gd`: `HOUR_SECONDS * 24.0 == 3600.0`.
- [ ] **Step 2:** Run `fight_unit` and `smoke`; the new checks fail.
- [ ] **Step 3: Zombie.** The normal sight rule stays. While `downed` and already `visible`, set `_seen_t = SEEN_KEEP`; otherwise count it down. A zombie with `_seen_t > 0` is shown at any distance. The floor rule (`GEOM.STOREY * 0.5`) always applies.
- [ ] **Step 4: Downed look.** `set_downed` acts only on a change. On: torso, arms and legs get their colour lerped 0.5 to `DOWN_TINT`, through `_mat`. Off: the stored materials return. While down, arms and legs jerk by up to 0.35 rad in short bursts, about 2 per second, on every peer. `zombie.gd` calls it from `_process`, before the local player check.
- [ ] **Step 5: Rain.** `_update_rain()` replaces the two `_rain` lines in `_process`. It returns at once if `GameState.weather == _rain_weather`. Otherwise it stores the weather, sets `amount` (rain 350, storm 700, not touched when dry) and sets `emitting`.
- [ ] **Step 6: Day length.** Set the constant. Crops, spoilage, loot bags and weather already use `abs_hours()`. Hunger, thirst, rest, barrels and generators run on real seconds: leave them. Fix any test that assumed 30 s per hour.
- [ ] **Step 7:** Both tests pass. Commit.

### Task 2: Crowbar, starting items and texts

**Files:** modify `scripts/item_db.gd`, `scripts/loot_tables.gd`, `scripts/character_data.gd`, `scripts/player.gd` (`create_character`). Test: `tests/professions_unit.gd`, `tests/combat_unit.gd`, `tests/loot_unit.gd`.

**Interfaces:**
- Produces item id `crowbar`: name "Crowbar", type `melee`, class `blunt`, weight 1.8, stack 1, damage 29, range 1.7, arc 1.1, cooldown 0.6, targets 2, noise 5.0, stamina 8, durability 80, color `#8a2f2f`.
- An entry of `"items"` may have a third value: rounds loaded, `["pistol", 1, 9]`. `create_character` passes `ItemDB.with_loaded(<full durability>, rounds)` as `dur` to `inv.add`.

| Profession | `items` | Other changes |
|---|---|---|
| unemployed | canned_beans 1, water_bottle 1, bandage 2 | |
| security_guard | pistol 1 (9 loaded), boots 1, bandage 1 | `rest_drain` 1.25; debuff "Rest drains 25% faster"; desc "Trained to fight. Starts with a pistol and 9 rounds." |
| athlete | bat 1, water_bottle 2 | desc "Fit and quick. Starts with a baseball bat and water." |
| burglar | crowbar 1, cloth 2, beanie 1 | buff "Zombies must be 20% closer to notice you."; desc "Quiet and light-fingered. Starts with a crowbar." |
| park_ranger | canned_beans 2, knife 1, bandage 2, boots 1 | desc "Knows the wild. Starts with food, a knife and first aid." |

Every character also gets 1 bandage, 1 water bottle and 1 crackers, as now.

- [ ] **Step 1: Write the failing tests.**
  - `professions_unit.gd`: for each changed profession, `inv.count_of` of every item in the table, common items included (unemployed: 3 bandages; guard: 2). The guard has no `bat` and no `ammo_9mm`, and its pistol has `ItemDB.loaded(dur) == 9` with full `dur_now`. The athlete has no `sneakers`, the ranger no `seed_potato`, the burglar no `knife`. All items fit the bag.
  - Change the guard ratio check to 1.25. `CharData.mod("security_guard", "notice") == 1.0`. The burglar buff text matches exactly.
  - `combat_unit.gd`: add `crowbar` to `named`; its class is `blunt` and its damage is within 3 of the pipe's.
  - `loot_unit.gd`: the `garage`, `hardware` and `warehouse` tables hold `crowbar`.
- [ ] **Step 2:** Run the three tests; they fail.
- [ ] **Step 3:** Implement. Loot entries: `["crowbar", 2, 1, 1]` in garage and warehouse, `["crowbar", 3, 1, 1]` in the hardware container table.
- [ ] **Step 4:** Search the tests that create a `security_guard` for a need of the bat (`ui_test`, `smoke`, `floors_game`) and give them the bat by hand where they need it.
- [ ] **Step 5:** The three tests, `ui_test` and `fight_unit` pass. Commit.

### Task 3: Breaking in

**Files:** create `scripts/break_in.gd`, `tests/break_in_unit.gd`. Modify `scripts/door.gd`, `scripts/chunk_builder.gd` (`_build_door`), `scripts/world.gd` (doors section), `scripts/player.gd` (tasks, `_use_kit`), `scripts/network.gd` (`PROTOCOL := 11`), `tests/run_all.ps1`, `tests/smoke.gd`, `tests/mp_host.gd`, `tests/mp_client.gd`.

**Interfaces:**
- `break_in.gd` (`extends RefCounted`, pure, preloaded as `BreakIn`):
  - `enum {OPEN, LOCKED, BOARDED}`; `static var forced := -1` (tests set a state for every outer door; -1 is normal play).
  - `const BOARDED_SHARE := 0.10`, `const LOCKED_SHARE := 0.33`, `const LOCKED_HP := 16`, `const BOARD_HP := 16`, `const PLANKS := 2`, `const REACH := 3.5`.
  - `const SECONDS := {"pry": 4.0, "planks": 5.0}`, `const NOISE := {"pry": 10.0, "planks": 8.0, "bash": 30.0}`.
  - `const BASH_PERIOD := 1.2`, `const BASH_STAMINA := 4.0`.
  - `static func building_of(door_id: String) -> String`: `d_L5_1` gives `d_L5`; `d_3_4_0_1` gives `d_3_4_0`.
  - `static func initial(world_seed: int, door_id: String) -> int`: a room door (its id contains `_r`) is always `OPEN`, also when forced. Else one `randf()` of an RNG seeded with `absi(world_seed ^ ("lock:" + building_of(door_id)).hash()) + 5`: under 0.10 `BOARDED`, under 0.43 `LOCKED`.
  - `static func door(states: Dictionary, bars: Dictionary, world_seed: int, id: String) -> Dictionary`: `{open: bool, barricade: int, locked: bool}`. `locked` only if `states` has no `id` and the initial state is `LOCKED`. `barricade` is `bars[id]` if there, else `BOARD_HP` for `BOARDED`, else 0.
- `door.gd`: `var locked := false`; `func apply_state(is_open: bool, bar: int, silent: bool = false, is_locked: bool = false) -> void`.
- `world.gd`: `func door_info(id: String) -> Dictionary` (calls `BreakIn.door`), and `@rpc("any_peer", "call_local", "reliable") func request_break(id: String, how: String) -> void`.
- `player.gd`: `func start_break(door: Node3D, how: String) -> void`.

**Rules:**
- All outer doors of a building share one state. Every read of `door_state` / `door_barricade` in `request_door`, `bash` and `_build_door` goes through `BreakIn.door`. `_apply_door` writes both entries, which ends the lock for good.
- USE on a door: barricade first, with a hammer or crowbar in the bag "planks", else with a melee weapon in hand "bash", else the toast "Boarded up. Use a hammer or a crowbar, or bash it with a weapon."
- Then locked: from inside (`world.is_indoors(player.position)`) it opens as usual. From outside, a crowbar in the bag gives "pry", else a melee weapon in hand "bash", else the toast "Locked. Use a crowbar, or bash it with a weapon."
- `verb()`: `PLANKS`, `PRY`, `BASH`, `LOCKED`, `OPEN`, `CLOSE`. A locked door looks like a shut one; its prompt says "Locked".
- "pry" and "planks" are timed. "bash" repeats every `BASH_PERIOD` until the door gives: each hit costs `BASH_STAMINA` and 1 durability, shows a swing and sends one `request_break`. It stops when the weapon breaks or the player is exhausted.
- Moving, dying, a car, or more than `REACH` m from the door ends any of them, with "You stopped". Reuse the progress text and pattern of `_tick_task`, without changing vehicle tasks.
- Host, `request_break`: ignore it unless the sender is alive, within `REACH` + 1 m, on the same level, and the door is shut and in a state that `how` fits. Then make `NOISE[how]` at the door. "pry" needs `locked`: `_apply_door(id, true, 0)`. "planks" needs a barricade: `_apply_door(id, false, 0)` and `_grant` `PLANKS` planks to the sender. "bash" calls `bash("d:" + id, 1)`.
- `request_door` refuses a locked door unless the sender is indoors. `bash` uses `LOCKED_HP` instead of `DOOR_HP` for a locked door, so zombies need as long as players.
- A barricade kit skips locked doors, and `request_barricade` refuses them: otherwise boarding and unboarding would open a lock.
- Two planks for any barricade, damaged or not. A kit costs a carpenter 2 planks after the saving, so nothing is gained.
- Old saves: doors that were used keep their state; untouched buildings may now be locked or boarded.

- [ ] **Step 1: Write `tests/break_in_unit.gd`** (lab map, `forced` as needed, prints `break in done: N failure(s)`), and add it to `run_all.ps1` like the fight test.
  - Pure: `building_of` as above; same seed and id give the same state; doors `d_1_2_0` and `d_1_2_0_1` match; `d_1_2_0_r0_0` is always `OPEN`; over 3000 buildings `LOCKED` is 0.28 to 0.38 and `BOARDED` 0.07 to 0.13.
  - On `town`, `city` and `suburb`, no `spawn_points` entry is inside the `full` rect of a building in its own or a neighbouring chunk.
  - Locked: `request_door` from outside changes nothing; from inside it opens. Without a tool the door stays shut. With a crowbar it is open within 4.5 s. A bat needs 16 hits and loses 16 durability. A zombie near a door hears a hit from 25 m.
  - Boarded: a hammer takes the boards off and gives 2 planks, and the door then opens by hand. A second `request_break(id, "planks")` gives nothing.
  - Moving after 2 s stops a pry and the door stays locked. `request_break` from 10 m does nothing. A barricade kit on a locked door is refused and not used up.
  - Save: pry a door open, `_save_data()` through `JSON`, `_load_save()`: still open; an untouched one is still locked. A save with `doors: {id: false}` and no barricade gives an unlocked door even with `forced = LOCKED`.
- [ ] **Step 2:** Run it; it fails.
- [ ] **Step 3:** Implement `break_in.gd`, then the door, chunk builder and world, then the player.
- [ ] **Step 4: Other tests.** `smoke.gd`, `mp_host.gd` and `mp_client.gd` set `BreakIn.forced = BreakIn.OPEN` at the start. In the multiplayer test, both sides print the state of 20 fixed door ids with `forced = -1`, and the client compares its list with one computed from the received seed. The fake worlds in `large_building_unit.gd` and `walls_unit.gd` must keep working unchanged.
- [ ] **Step 5:** Set `PROTOCOL := 11`.
- [ ] **Step 6:** `break_in_unit`, `smoke`, `floors_game`, `large_building_unit`, `walls_unit`, `professions_unit` and `tests/run_mp.ps1` pass. Commit.

### Task 4: Docs, version and full run

**Files:** modify `scripts/network.gd` (`GAME_VERSION := "0.10.1"`), `README.md`, `SERVER.md`, `ROADMAP.md`.

- [ ] **Step 1:** Document the 60 minute day, the new starting items and breaking in, wherever these files describe the old behaviour. `SERVER.md`: 0.10.0 clients cannot join a 0.10.1 server; old saves load.
- [ ] **Step 2:** Set the version.
- [ ] **Step 3:** Run `powershell -File tests/run_all.ps1`. Expected: `ALL TESTS PASSED`. Check the `.err` files in `%TEMP%` for `SCRIPT ERROR`, which the runner does not look at.
- [ ] **Step 4:** Commit. The main session exports the APK, pushes and releases.
- [ ] **Step 5: For the owner, on the phone:** rain falls evenly and does not stutter, the first time and later; a downed zombie twitches, is tinted and does not vanish; break in with a crowbar, a hammer and a bat.
