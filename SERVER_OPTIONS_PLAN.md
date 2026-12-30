# Death rules and server options: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Subagents implement, the main session reviews (owner's choice). Steps use checkbox (`- [ ]`) syntax.

**Goal:** A solo world ends when its character dies. In local and server games the character and its skills survive death and the items pay for it. Hosts and server owners set respawn, difficulty, keep inventory, PvP, a password and a whitelist, and admins change them in game. Solo games get a difficulty choice.

**Architecture:** One dictionary, `Net.rules`, holds the live settings on every peer. The host screen or `server.cfg` fills it before the world loads, admin commands change it, the host sends it to clients, and it is saved with the world. The password is checked in `Net` before a client counts as verified. The whitelist and the list of dead players are checked in `world._client_ready`, next to the ban check.

**Tech Stack:** Godot 4.8 GDScript. No new addons or autoloads.

**Spec:** `docs/superpowers/specs/2026-12-29-server-options-design.md` (approved by the owner, binding), including its section "Added by the owner after approval".

## Global Constraints

- Defaults: respawn on, difficulty `normal`, keep inventory off, PvP off, password off, whitelist off. With the defaults, local and server games behave as before this plan, except for what death does to character and items (Tasks 4 to 6).
- Resources are finite: nothing in this plan may give a player items for dying, beyond the three basic items when their bag is empty.
- Not wanted: day length, loot amount or loot refill settings; spectator mode.
- The build that ships has `PROTOCOL` 10 (raised once, in Task 2) and `GAME_VERSION` 0.10.0 (raised in Task 12, not before and not again by `PHASE10_VARIETY_PLAN.md`).
- In `scripts/network.gd` the RPCs `_accepted`, `_hello` and `_rejected` keep their names and arguments, and every new RPC there starts with `_secret_`. Godot numbers RPCs alphabetically, so any new name sorting before `_rejected` stops 0.9.0 clients from seeing "Version mismatch" (checked with a test project).
- The password never appears in `server.log`, the info query, the LAN broadcast, a command reply or an error message, and is never sent over the network as typed.
- Players are identified by device id (uid), like bans and admins. On the host use `world._uid_of(peer)`, never an id sent inside a message. Never send another player's uid to clients, except in replies to admins.
- This plan is built after `MOBILE_COMBAT_PLAN.md` (all 7 tasks), the profession modifiers and the late-join fix. Find code by function name, read it as it is now, and keep that behaviour:
  - A packed `"dur"` is `loaded * 10000 + wear * 1000 + durability left`. Read it only with `ItemDB.dur_now`, `wear_of` and `loaded`, and never replace it with a plain number: that would delete a gun's rounds or its wear.
  - A profession's modifiers (`player._mod(key)`, `_apply_modifiers()`) last for the character's life, so they survive death too.
  - `world._ready_peers` is the same dictionary as `Net.ready_peers`: never assign a new one, only add, erase or clear. Every synchronizer goes through `Net.gate_sync` before `add_child`. In `_client_ready` keep the order: entities, ready mark, `Net.update_syncs()`, `_share_ready_peers`, `_spawn_player`. Refusals return before all of that. `tests/run_late_join.ps1` guards it.
- Texts shown to players are plain English, no jargon. Phone screen first: buttons at least 64 px high.
- Tests write saves only to a test folder (`SaveSystem.dir`), never the owner's saves.
- `GODOT` = `C:\Users\Christian Pila\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe`. Every task ends with `powershell -File tests/run_all.ps1` printing `ALL TESTS PASSED`.
- Commits end with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`. Stage files by name. Never stage `project.godot`, `FIXES_LATER.md` or `PHASE10_MAP_PLAN.md`.

## Review Focus

1. A solo save must not come back after death through autosave, app pause, window close or "Main menu" (Task 3).
2. Dying or rejoining must not create items, dodge the penalty, or apply it twice (Tasks 4, 6).
3. A dead player on a no-respawn world cannot get back in by rejoining, by a late state report, or by the host choosing Continue (Task 7).
4. Clothing in 0.9.0 saves has durability 0: it must load as new, not vanish at the next death (Task 5).
5. The death penalty must not create or delete rounds loaded in a gun that is kept or broken, nor reset its wear (Tasks 5, 6).
6. With PvP off nobody can hurt a player, also not with a modified client (Task 8).
7. A typo in `server.cfg` must not silently open a server that has a password or whitelist (Task 1).
8. Old saves and old `server.cfg` files without the new keys load with the defaults (Tasks 1, 2).

---

### Task 1: Rules and the server settings file

**Files:** create `scripts/server_rules.gd`; modify `scripts/server_config.gd`, `scripts/server.gd` (`_start`); test `tests/server_unit.gd`.

**Interfaces:** Produces in `server_rules.gd` (`extends RefCounted`, static only):
- `const DEFAULTS := {"respawn": true, "difficulty": "normal", "keep_inventory": false, "pvp": false, "whitelist": false}`
- `const DIFFICULTY := {"easy": {"zombies": 0.6, "bite": 0.6}, "normal": {"zombies": 1.0, "bite": 1.0}, "hard": {"zombies": 1.5, "bite": 1.5}}`
- `on_off(v: Variant) -> Variant`: `true` for `true`, `"on"`, `"true"`; `false` for `false`, `"off"`, `"false"` (any case, trimmed); otherwise `null`.
- `sanitize(raw: Dictionary) -> Dictionary`: exactly the keys of `DEFAULTS`; missing or invalid values become the default.
- `merge(file: Dictionary, saved: Dictionary, saved_file: Dictionary) -> Dictionary`: per key, the saved value when `saved_file` has the key and it equals `file`'s value, else `file`'s value. So an in-game change survives a restart until the owner edits that setting in the file.
- `text(key: String, rules: Dictionary) -> String`: "Respawn is on.", "Difficulty is hard.", "Keep inventory is off.", "PvP is on.", "The whitelist is off."

`ServerConfig.defaults()` gains the five keys of `DEFAULTS` plus `"password": ""` (flat, same level as `name`). `parse` and `load_file` also return `fatal: String` ("" when fine).

- [ ] **Step 1:** Failing tests for the functions above and for the file: `DEFAULT_TEXT` still equals `defaults()`; a file without the new keys gives the defaults and no errors; `pvp="on"`, `pvp=on` and `pvp=true` all give `true`; `password=0123` gives `"0123"`; `password=abc` gives `"abc"`; a 40-character password is cut to 32; `difficulty="brutal"` gives `normal` plus an error; `whitelist="maybe"` gives `true` plus an error; no error text contains the password; an unparseable file with `password="x"` has a non-empty `fatal`, and the existing broken-file test has `fatal == ""`.
- [ ] **Step 2:** Implement. Before `ConfigFile.parse`, quote bare values of `respawn`, `difficulty`, `keep_inventory`, `pvp`, `whitelist` and `password` with a multiline regex (`^(\s*(?:...)\s*=\s*)([^"\s][^\r\n]*?)\s*$`): Godot rejects the whole file on `pvp=on` and reads `0123` as 123. `fatal` is set when the file still does not parse and has a `password` or `whitelist` line that is not empty or off. Text: "The config file is not valid and it sets a password or whitelist. Fix the file: the server will not start open to everyone."
- [ ] **Step 3:** Add to `DEFAULT_TEXT`, each with a one-line `;` comment: `respawn="on"`, `difficulty="normal"`, `keep_inventory="off"`, `pvp="off"`, `password=""`, `whitelist="off"`. `server.gd` logs `fatal` and calls `get_tree().quit(1)` before opening the port.
- [ ] **Step 4:** Full tests. Commit `Add server rules to the settings file`.

### Task 2: Live rules, commands and difficulty

**Files:** modify `scripts/network.gd`, `scripts/server.gd`, `scripts/world.gd` (`_init_host`, `_client_ready`, `_save_data`, `_physics_process`), `scripts/admin.gd`, `scripts/chat_net.gd`, `scripts/game_state.gd`, `scripts/zone_spawner.gd`, `scripts/zombie.gd`; test `tests/server_unit.gd`, `tests/zone_unit.gd`, `tests/smoke.gd`, `tests/chat_client.gd`.

**Interfaces:**
- Consumes `scripts/server_rules.gd`: `DEFAULTS`, `DIFFICULTY`, `on_off`, `sanitize`, `merge`, `text`.
- Produces `Net.rules: Dictionary` (a copy of `DEFAULTS` at start), `signal Net.rules_changed`, `Net.solo: bool` (set by `host(..., solo)`). `Net.leave()` resets `rules` to the defaults and `solo` to false. `PROTOCOL := 10`.
- Produces `world.set_rule(key: String, value: Variant)` (host): changes `Net.rules`, sends it to all `_ready_peers`, emits `rules_changed`, calls `save_now()`. RPC `world._sync_rules(rules: Dictionary)` (authority, reliable): sanitizes, stores, emits `rules_changed`. `_client_ready` sends it to the new client before `_restore_player`.
- Save keys `"rules"` (live values) and, on a dedicated server, `"rules_file"` (values from `server.cfg`).
- `GameState.zombie_cap(mult: float = 1.0)`; `ZONES.plan(..., is_free, density_mult: float = 1.0)`, which multiplies `local_target`.

- [ ] **Step 1:** Failing tests: `zombie_cap` on day 1 at noon is 2, 3, 5 for easy, normal, hard; at 22:00 it is 2, 4, 6; on day 60 at noon 24, 40, 40; `plan` with `density_mult` 1.5 fills a zone further than 1.0; a world saved with `pvp` on in `rules` and off in `rules_file` starts with PvP on when the file still says off; `/difficulty hard` by the admin answers "Difficulty is hard." and the other client's `Net.rules` changes; `/difficulty silly` shows the usage; a non-admin is refused.
- [ ] **Step 2:** Rules flow. `server.gd` sets `Net.rules = Rules.sanitize(config)`. After `_init_host` has decided whether the save is usable, a dedicated server keeps the file values in `rules_file`, merges the save in, and logs one line per setting that differs: "Difficulty is hard. (changed in game; the settings file says otherwise)". A local host does not merge: the host screen already decided.
- [ ] **Step 3:** Difficulty. `mult` = `DIFFICULTY[rules.difficulty].zombies`; `zombie_cap` = `mini(roundi(mini(today's value before the limit, ZOMBIE_MAX) * mult), ZOMBIE_MAX)`. The limit of 40 stays for every difficulty, for phones. The spawner passes `mult` to both functions. In `zombie.gd` the bite is `BITE * bite` (6, 10, 15).
- [ ] **Step 4:** Commands in `Admin.COMMANDS`, all admin: `/respawn <on|off>`, `/difficulty <easy|normal|hard>`, `/keepinventory <on|off>`, `/pvp <on|off>`. One handler `_cmd_rule(args, key)`: no argument answers the current value plus the usage; a wrong one the usage; in a solo game "This setting is for local and server games.", except `/difficulty`, which works there too; else `set_rule`, reply `Rules.text(...)`, and send the same text through `_system` to every other listener.
- [ ] **Step 5:** Full tests. Commit `Change difficulty and rules in game`.

### Task 3: A solo world ends with its character

**Files:** modify `scripts/player.gd` (`_die`), `scripts/world.gd` (`save_now`, `request_respawn`), `scripts/hud.gd` (`_build_screen`, `show_death`, `_process`); test `tests/ui_test.gd`.

**Interfaces:** Consumes `Net.solo`, `SaveSystem.delete_world(seed)`. Produces `world.world_over: bool` and `world.end_world()`; in the HUD `_death_title: Label` and `_death_text(had_items: bool) -> String`.

- [ ] **Step 1:** Failing test, after the chat checks (that test already runs a solo world in `user://ui_test_saves`): `save_now()` writes the file; `p.invulnerable = false; p._die()`; the file is gone; the title is "This world is over"; the respawn button is hidden; no loot bag was made; `save_now()`, a `NOTIFICATION_APPLICATION_PAUSED` and `player.respawn()` bring neither the file nor the character back; pressing "Main menu" loads the menu and there is still no file.
- [ ] **Step 2:** In `_die`, when `Net.solo` (after leaving the vehicle and `_stand_down()`, which stay): no `request_death`, no `report_state`, call `_world().end_world()`, show the screen. `end_world` sets `world_over` and deletes the save at once, not when the button is pressed. `save_now` returns early when `world_over`. `request_respawn` ignores solo games.
- [ ] **Step 3:** Text: "You lasted until day N. The save is deleted." The only button is "Main menu".
- [ ] **Step 4:** Local and server deaths are unchanged (`tests/smoke.gd` hosts a non-solo game and must pass as it is). A solo save from 0.9.0 whose character is already dead still continues: that death happened before this rule. Full tests. Commit `End a solo world when its character dies`.

### Task 4: The same survivor after death

**Files:** modify `scripts/player.gd` (`_die`, `finish_respawn`, `load_save`, `report_state`), `scripts/world.gd` (`request_death`, `report_state`, `_client_ready`, `_init_host`, `_spawn_player`), `scripts/hud.gd` (death screen), `scripts/menu.gd` (note on the Character screen); create `tests/run_rules.ps1`, `tests/rules_client.gd`; modify `tests/run_all.ps1`, `tests/smoke.gd`, `tests/floors_game.gd`.

**Interfaces:**
- `world.request_death(pos: Vector3, state: Dictionary)`: `state` is `player.to_save()` taken before the bag is emptied. It replaces the item list and is sent on every non-solo death.
- `world.report_state(data: Dictionary)`: the uid argument goes away.
- `player.wake_up()`: full health, food, water, rest and stamina, not `exhausted`, no wounds, infection or sickness, `dead = false`, `created = true`, `_stand_down()` and `_apply_modifiers()`; when the bag is empty it adds 1 bandage, 1 water bottle and 1 crackers. Skills, look and profession are untouched, no profession items are given.
- The host's `saved_players[uid]` of a dead player has `dead == true` and the bag the player will wake up with.

- [ ] **Step 1:** Failing tests. Smoke: raise combat to level 3 before dying; after respawn the level, profession, look, carry limit (`inv.max_weight`) and `skills.xp_mult` are the same, the character screen stays closed, `created` is true, and the bag holds only the three basic items (this replaces today's check that `created` is false). New integration test: copy the structure of `tests/run_chat.ps1` and `tests/chat_client.gd` (server process, client A as admin, client B following `/say cue:` messages), port 9143, default rules, final line `RULES TEST PASSED`, added to `run_all.ps1` the same way. B gets combat 3, dies, leaves without respawning, rejoins: alive, combat 3, no character screen.
- [ ] **Step 2:** Host: `request_death` uses `_uid_of(_sender())` and ignores a sender without a uid, makes the loot bag from `state["inv"]["stacks"]` with today's cleaning, then stores the state with `dead = true` and an empty `inv`. `report_state` also uses `_uid_of(_sender())`. Update the direct call in `tests/floors_game.gd`.
- [ ] **Step 3:** Client: `_die` sends the state, then empties the bag as today. `report_state` does nothing while dead, so it cannot overwrite what the host stored. `finish_respawn` sets the position, calls `wake_up()` and `report_state()`, and no longer empties the bag or opens the character screen.
- [ ] **Step 4:** Rejoining: the saved character is also sent when it is dead, and the player is spawned at `respawn_point(uid)`. `load_save` of a dead character loads look, profession, skills and bag, keeps the spawn position, and calls `wake_up()`. The host player on Continue works the same way.
- [ ] **Step 5:** The button says "Respawn". The note in the menu becomes "This is your character on every server. You confirm it when you first join." `create_character` is unchanged and now runs only for a character that is new to the world. Full tests. Commit `Keep the character and its skills after death`.

### Task 5: Clothing durability

**Files:** modify `scripts/item_db.gd`, `scripts/inventory.gd` (`add`, `load_save`), `scripts/world.gd` (`_norm_stacks`, ground items in `_load_save`); test `tests/loot_unit.gd`, `tests/smoke.gd`.

**Interfaces:** Every clothing item gets `"durability"`: tshirt 30, beanie 30, cap 30, raincoat 50, sneakers 50, jacket 60, jeans 60, cargo_pants 70, boots 90, leather_jacket 100. Produces `ItemDB.valid_dur(id: String, dur: int) -> int`: the item's full durability when it has one and `dur_now(dur) == 0`, added to the packed value so that wear and loaded rounds stay (`dur + full`), else `dur`. A negative `dur` in `inv.add` still means a new item.

- [ ] **Step 1:** Failing tests: all clothing has durability; a new jacket has 60 of 60; a jacket with `dur` 0 in a saved bag, container or ground item loads as 60 of 60 (clothing in 0.9.0 saves has 0); `inv.add("jacket", 1, 0)` gives 60; a weapon with 20 left stays at 20; a pistol with 73085 (7 rounds, 3 repairs, 85 left) stays 73085 in all four places; a damaged jacket can be repaired with a repair kit; dropping, storing and taking a jacket with 25 left keeps 25.
- [ ] **Step 2:** Implement with `valid_dur` in the four places. The bag list, crafting list and repair code already handle any item with durability, so clothing shows "(42/60)" and can be repaired without more code; correct comments that say only weapons have durability. Clothing does not wear from bites or time: only death damages it.
- [ ] **Step 3:** Full tests. Commit `Give clothing durability`.

### Task 6: Death penalty and keep inventory

**Files:** create `scripts/death_penalty.gd`; modify `scripts/world.gd` (`request_death`), `scripts/player.gd`, `scripts/hud.gd`; test `tests/loot_unit.gd`, `tests/smoke.gd`, `tests/floors_game.gd`, `tests/chat_client.gd`, `tests/rules_client.gd`.

**Interfaces:**
- Consumes `request_death(pos, state)`, `wake_up()`, `ItemDB.valid_dur`, `Net.rules["keep_inventory"]`.
- `death_penalty.gd` (`extends RefCounted`): `const MAX_LOST := 5`, `const MAX_UNITS := 3` and `static func apply(bag: Dictionary, rng: RandomNumberGenerator) -> Dictionary`. `bag` has the shape of `inventory.to_save()`. Returns `{"bag": <same shape>, "lost": Array, "broken": Array, "damaged": int}`, where `lost` is a list of `{"id": String, "count": int}` and `broken` a list of item ids; the input is not changed.
- Produces `world.death_rng: RandomNumberGenerator` (host, randomized at start), used only for this, so tests can seed it.
- RPC `world._death_result(result: Dictionary, kept: bool)` (authority, call_local, reliable), to the player who died. With `kept == false` the `bag` in it is empty.

- [ ] **Step 1:** Failing unit tests. Loss, over 2000 seeds with a bag of 12 stacks (a weapon, a worn jacket, 6 crackers, 4 water bottles and others): the number of different stacks hit is always 0 to 5 and each of the six values occurs in 12% to 21% of the runs; a stack of 6 loses 1, 2 or 3 units and each occurs; a stack of 2 never loses more than 2; a single item disappears whole; the weapon, the jacket and a drink are each hit at least once; `lost` matches what is missing. A bag of 2 stacks never fails and loses at most those 2; an empty bag loses nothing; the same seed gives the same result. Durability, on items that were not lost: a full pipe (50) comes back with 35, a jacket (60) with 42; a pipe with 15 left or less is gone and in `broken`; a repaired weapon keeps its wear count. Guns: a pistol (full 100) with 73085 becomes 73055, still 7 loaded and 3 repairs; one with 70030 breaks and its 7 rounds are in the bag as 9mm ammo; a gun taken by the loss is gone with the rounds in it. `equipped` and `worn` still point at the same items after others were removed, and are cleared when their item is gone; unknown items and bad counts are dropped.
- [ ] **Step 2:** Implement `apply`. First the loss: `rng.randi_range(0, MAX_LOST)` different stacks (no more than there are), picked at random, each losing `rng.randi_range(1, MAX_UNITS)` units (no more than it has). Any kind counts: weapons, worn clothes and keys too (a car without its key can be hotwired). Every stack has the same chance, whatever its size. Then every remaining weapon and piece of clothing loses 30% of a new item's durability, rounded up in whole numbers (`(full * 3 + 9) / 10`), and is destroyed at zero. Compare the loss with `dur_now(dur)` and subtract it from the packed value, so rounds and wear stay. A gun destroyed this way puts its loaded rounds into the bag (`ItemDB.add_to_stacks` with the gun's `ammo`), as when a gun wears out in use.
- [ ] **Step 3:** The host applies the penalty once to every non-solo death, whatever the rule. Keep inventory off: the result goes into the loot bag (none when nothing is left), and the stored bag is empty. On: no loot bag; the result is stored in `saved_players[uid]["inv"]` and sent back, and the client loads it with `inv.load_save`, so worn clothes and the weapon in hand stay in place.
- [ ] **Step 4:** Death screen, from `_death_result`: "Your things are in a loot bag where you fell. Only you can open it for 3 days." or "You keep your things.", then for example "Lost: 3 Water bottle, Pistol, Bandage. Broken: Lead pipe. Your weapons and clothes are damaged." with only the parts that apply. An empty bag still says "You had nothing on you."
- [ ] **Step 5:** Tests in the running game. In smoke, seed `world.death_rng` before the death and compare with `apply` on the same bag and seed: with the rule on, no loot bag, and after respawn exactly that bag with no extra items; with it off, the loot bag holds those stacks. Under `/keepinventory on` B dies with 8 different stacks, waits for `_death_result`, leaves, rejoins and has the bag from that result.
- [ ] **Step 6:** Existing tests that expect a loot bag must not depend on luck, because up to 5 stacks can vanish: give the player at least 8 different stacks before dying in `tests/chat_client.gd` and in the upstairs death of `tests/floors_game.gd`, and replace the fixed "2 bandages" check in smoke with the seeded comparison. PvP and later tests that look for a loot bag do the same. Full tests. Commit `Damage and lose items on death, add keep inventory`.

### Task 7: Respawn off and /revive

**Files:** modify `scripts/world.gd` (`request_death`, `request_respawn`, `report_state`, `_client_ready`, `_init_host`, save and load), `scripts/player.gd` (`_ready`), `scripts/hud.gd` (death screen, `toggle_chat`), `scripts/chat.gd`, `scripts/chat_net.gd`, `scripts/admin.gd`; test `tests/chat_unit.gd`, `tests/rules_client.gd`.

**Interfaces:**
- Consumes `Net.rules["respawn"]`, `Net.rules_changed`, `request_death(pos, state)`, `wake_up()`, HUD `_death_title`, `_death_text`.
- Produces `world.fallen: Dictionary` (host: uid to name of dead players, saved as `"fallen"`), `world.revive(uid: String)`, `world.starts_dead: bool`.
- Produces `Chat.find_player(args: Array, known: Dictionary) -> Dictionary`: `known` is uid to name; matches the joined words against an exact uid, then a name ignoring case; returns `{uid, name}` or `{error}`; two equal names give an error that lists their ids.
- `_client_ready(uid: String, player_name: String)`.

- [ ] **Step 1:** Failing unit tests for `find_player`. Rules test, after `/respawn off`: B dies and sees no respawn button; `player.respawn()` does nothing; B leaves, rejoins and is refused with a text containing "/revive"; A stays in the world; A runs `/revive ClientB`; B rejoins with the same skills; B dies again, stays connected, and `/revive ClientB` brings B back without rejoining.
- [ ] **Step 2:** Deaths. `request_death` also stores `fallen[uid] = Chat.clean_name(display_name)`, whatever the respawn rule is, then calls `save_now()`. `report_state` ignores every report from a uid in `fallen`.
- [ ] **Step 3:** Coming back. `request_respawn` does nothing when respawn is off and the uid is in `fallen`; otherwise it erases the uid and continues. In `_client_ready`, after the ban check: respawn off and in `fallen` means, before the client gets the world or is marked ready, `Net.reject_peer(id, "You died in this world and it has no respawn. Ask an admin to run /revive <name>.")`; respawn on means erase the uid and wake the player up (Task 4).
- [ ] **Step 4:** `/revive <player>` (admin; "This setting is for local and server games." in solo) looks in `fallen` with `find_player`. `revive(uid)` erases the entry, saves, and if that player is connected and dead sends the same `_respawn_at` as a respawn. Replies: "Revived Ana." or "No dead player called Ana."
- [ ] **Step 5:** A local host who died: Continue with respawn off sets `starts_dead`; the player then loads the saved character but stays dead, with `health = 0` and the death screen, and the others can join and play. `/revive` wakes them up.
- [ ] **Step 6:** Death screen with respawn off: no respawn button; "This world has no respawn. You are out until an admin runs /revive <name>." For the host add "The game goes on for the others while you stay here. You are the admin: open Chat to revive yourself." Outside solo there is a "Chat" button: `toggle_chat` now opens while dead, and the death screen hides while chat is open and returns when it closes (the server already lets the dead run commands but not talk). On `Net.rules_changed` refresh text and button and set `player.respawning = false`.
- [ ] **Step 7:** Full tests. Commit `Keep dead players out when respawn is off`.

### Task 8: PvP

**Files:** modify `scripts/player.gd` (`_targets`, `_hit`, `_use_weapon`, `take_damage`), `scripts/world.gd`, `scripts/combat.gd`; test `tests/combat_unit.gd`, `tests/rules_client.gd`.

**Interfaces:**
- Consumes `Net.rules["pvp"]`; from `player.gd` `_targets() -> Array` (everything weapons can hit on this floor; locks, swings, shots and automatic attacks all use it) and `_hit(target: Node3D, amount: int, chance: float)`.
- Produces in `combat.gd`: `PVP_DAMAGE := 0.5`, `PVP_MAX_HIT := 170.0`, `PVP_MAX_DIST := 35.0`, `static func pvp_damage(amount: float) -> float` = `clampf(amount, 0.0, PVP_MAX_HIT) * PVP_DAMAGE`. Half damage: no single hit kills a healthy player (at top skill: sword 40, with the security guard's bonus 44, rifle 52, full shotgun blast 84).
- Produces RPC `world.request_player_hit(victim: int, amount: float)` (any_peer, call_local, reliable).

- [ ] **Step 1:** Failing tests: `pvp_damage` for 50, 168, 10000 and -5 gives 25, 84, 85, 0. Rules test, A and B 1.5 m apart on open ground, A with a machete facing B: with PvP off B is not in A's `_targets()` and B's health does not change, also not when A calls `request_player_hit` or `take_damage` on B directly. After `/pvp on` one swing lowers B's health, gives no wound and gives A no combat XP. With a loaded pistol and ATTACK dragged towards B by touch events (as in `tests/touch_unit.gd`), `locked` becomes B and B loses health. With B 0.8 m away, `_next_action` towards B is "weapon", never "shove", and `_shove()` does not move B. A B who dies this way with 8 different stacks leaves a loot bag (with `/keepinventory off`).
- [ ] **Step 2:** `_targets()` also returns, with PvP on, every other player on the same level who is not `dead` and not `in_car`. Everything else follows from that: guns lock onto players and melee swings at them by itself, with the same range, arc, walls, target count, aim settling and damage over distance, and no preference between zombies and players. The nearest target on a shot's line takes it, so a zombie shields a player.
- [ ] **Step 3:** `_hit` gets a player case: `request_player_hit.rpc_id(1, <peer id from the node name>, amount)`; `chance` is ignored. In `_use_weapon` only a hit on a zombie sets `landed`, which gives the XP. Shove, stomp and knockdown stay for zombies only; `_shove()` and `_next_action()` already filter by the group "zombies", keep that.
- [ ] **Step 4:** The host accepts a hit only when PvP is on, attacker and victim are different existing players, both alive and on the same level, and no more than `PVP_MAX_DIST` apart; then `take_damage.rpc_id(victim, Combat.pvp_damage(amount), false)`. `take_damage` ignores every remote sender except the host (sender id 0 or 1). Someone on the character screen is safe already (`created` is false).
- [ ] **Step 5:** Full tests. Commit `Let players hurt each other when PvP is on`.

### Task 9: Password

**Files:** modify `scripts/network.gd`, `scripts/server.gd`, `scripts/server_query.gd`, `scripts/menu.gd`, `scripts/world.gd` (`_save_data`); test `tests/server_unit.gd`, `tests/ui_test.gd`, `tests/run_rules.ps1`, `tests/rules_client.gd`.

**Interfaces:**
- Produces `Net.password: String` (host, "" = off, reset by `leave()`), `Net.join_password: String` (client, set before `join`), `signal Net.password_needed(wrong: bool)`, `static func Net.password_proof(password: String, nonce: String) -> String` = `(nonce + ":" + password).sha256_text()`.
- RPCs in `Net`: `_secret_ask(nonce: String)` (host to client), `_secret_answer(proof: String)` (client to host), `_secret_refused()` (host to client).
- Info query key `"locked": bool`. Save key `"password"`, local host only.
- Menu screen `"password"`; `_join(host, port, password := "")`.

- [ ] **Step 1:** Failing tests: the proof depends on the nonce; the query reply round trip carries `locked` and its bytes never contain the password; the menu has eight screens. Rules test: set `password="open sesame"` in the config and `join_password` in the existing clients; a client without a password gets `password_needed(false)` and is never verified; a wrong one gets `password_needed(true)`; the right one joins; `server.log` does not contain "open sesame"; an old-version client (`tests/mp_badclient.gd` on this port) still gets "Version mismatch".
- [ ] **Step 2:** Host: `_hello` checks the version first. Without a password it goes on as today (move that part to `_admit(id)`). With one it stores a nonce for the peer (16 bytes from `Crypto`, as hex) and sends `_secret_ask`. `_secret_answer` uses the nonce once: right means `_admit`, wrong means `_secret_refused` and a disconnect after 0.5 s as in `reject_peer`; a dedicated server logs "Peer N gave a wrong password." Forget nonces on disconnect and in `leave()`. A peer that is not verified 10 s after connecting is disconnected, so it cannot hold a slot.
- [ ] **Step 3:** Client: `_secret_ask` with an empty `join_password` emits `password_needed(false)` and leaves (deferred, like `_rejected`); otherwise it answers. `_secret_refused` emits `password_needed(true)` and leaves.
- [ ] **Step 4:** Menu: on `password_needed` show the password screen: the server's address, a text field (visible text, 32 characters, 28 px), "Join" and "Back" (to the server list; the phone's back button does the same). When wrong, say "Wrong password. Ask the host." Remember a password that worked per `host:port` until the app closes and send it on the next join. Server rows show "password" after the map name when `locked`.
- [ ] **Step 5:** `server.gd` sets `Net.password` from the config and logs only "Password: on" or "Password: off". A dedicated server never writes the password to the world save; a local host does, so Continue keeps the game closed. Full tests. Commit `Add an optional join password`.

### Task 10: Whitelist

**Files:** modify `scripts/moderation.gd`, `scripts/chat_net.gd`, `scripts/admin.gd`, `scripts/world.gd` (`_client_ready`); test `tests/chat_unit.gd`, `tests/run_rules.ps1`, `tests/rules_client.gd`.

**Interfaces:**
- Consumes `Net.rules["whitelist"]`, `Chat.find_player(args, known)`, `_client_ready(uid, player_name)`.
- `Moderation.new(dir, file := "bans.json", title := "ban list")` with `has(uid)`, `add(uid, name)`, `remove(who) -> bool`, replacing `is_banned`, `ban`, `unban`; update the callers and tests. `bans.json` keeps its format. The whitelist is `whitelist.json` in the same folder, so it belongs to the server or device, not to one world.
- Produces `chat_net.may_join(uid: String) -> bool` and `chat_net.note_refused(uid: String, name: String)`.

- [ ] **Step 1:** Failing unit tests: the two lists do not touch each other's file; a damaged `whitelist.json` gives an empty list and a warning that names the whitelist. Rules test, on a second server start with `whitelist="on"`, port 9153 and its own data folder: admin A gets in unlisted; B is refused with a text containing "/whitelist add"; `/whitelist add ClientB` works although B is not connected; B joins; `/whitelist remove ClientB` leaves B in the game but B's next join is refused.
- [ ] **Step 2:** In `_client_ready`: bans, then the whitelist, then `fallen` (Task 7), all before the client gets the world or is marked ready. `may_join` is true when the whitelist is off, for admins and for listed ids. Refusal: "This server only lets in listed players. Ask an admin to run /whitelist add <name>."
- [ ] **Step 3:** `note_refused` keeps the last 20 refused players in memory (uid cut to 64 characters and cleaned like chat, name from `Chat.clean_name`), logs "Refused Ana (<uid>): not on the whitelist.", and in a local game tells the host by `_system`: "Ana tried to join and is not on the whitelist. Let them in with /whitelist add Ana".
- [ ] **Step 4:** `/whitelist <add|remove> <player>`, admin, refused in solo like the other rules. `add` searches the connected and the refused players with `find_player`, and also takes a bare device id (16 characters, 0-9 and a-f). Not found: "No player called Ana has tried to join. Ask them to try once, then run this again." When the whitelist is off, the reply adds "The whitelist is off, so anyone can join." `remove` replies "Removed Ana. Use /kick if they should leave now."
- [ ] **Step 5:** Full tests. Commit `Add a whitelist`.

### Task 11: Host settings screen and solo difficulty

**Files:** modify `scripts/menu.gd`; test `tests/ui_test.gd`.

**Interfaces:** Consumes `Net.rules`, `Net.password`, `Rules.sanitize`, `Rules.DEFAULTS`, save keys `"rules"` and `"password"`. Produces menu screen `"host"`, `_open_host(continue_game: bool)`, `_start_host()`.

- [ ] **Step 1:** Failing tests: nine screens; "New game" on the Local screen opens `"host"` with the defaults and an empty password and starts nothing yet; Continue shows the values of the save; Continue without a save stays on the Local screen with "No saved game found."; starting puts the chosen values in `Net.rules` and `Net.password`; the Solo screen has a difficulty picker on Normal; a new solo game on Hard starts at once with Hard, every other setting at its default and no password, also right after a local game with other settings; Continue in Solo uses the difficulty of the save.
- [ ] **Step 2:** Screen "Game settings", same column style as the others, one row each with a short explanation under it:
  - Respawn (switch): "Off: a player who dies is out until you revive them."
  - Difficulty (Easy, Normal, Hard): "How many zombies there are and how hard they bite."
  - Keep inventory (switch): "Players keep their items when they die. A few may still be lost and gear is damaged."
  - PvP (switch): "Players can hurt each other."
  - Password (text, 32 characters, visible): "Empty: anyone who finds the game can join."
  - Whitelist (switch): "Only players you list can join. Add them in chat with /whitelist add <name>."
  - "Start game" and "Back" (to Local; the phone's back button does the same).
- [ ] **Step 3:** Solo screen: an `OptionButton` under the map, "Difficulty: Easy", "Difficulty: Normal", "Difficulty: Hard", for new games like the map picker. Continue takes only `difficulty` from the save's `rules` (missing means Normal); `/difficulty` in chat changes it later.
- [ ] **Step 4:** Trim the password and treat only spaces as empty. The settings chosen here win over the ones in the save. Set `Net.rules` and `Net.password` before `Net.host`; if hosting fails, reset both. Full tests.
- [ ] **Step 5:** Take a screenshot of the solo, host and password screens at 1280x720 and check that nothing is cut off and everything can be reached by scrolling. Commit `Let a local host pick the game settings`.

### Task 12: Documentation, version and final check

**Files:** modify `SERVER.md`, `README.md`, `ROADMAP.md` (the "Death" paragraph), `scripts/network.gd` (`GAME_VERSION`), this file.

- [ ] **Step 1:** `SERVER.md`: the new keys in section 3 with their defaults; the new commands in section 6; that an in-game change stays until that setting is edited in the file; `whitelist.json`; that a server with a broken file and a password does not start. Correct "There are no passwords and no IP bans" and the last point of section 7 (the dead keep their character and skills when they rejoin; with respawn off they stay out). Describe the death penalty with its numbers. Under limits: the password keeps strangers out but game traffic is not encrypted, and chat goes to `server.log`, so share the password outside the game.
- [ ] **Step 2:** `README.md`: two sentences under "Playing together" on host settings and on what death costs. `ROADMAP.md`: solo ends the world; elsewhere the same character returns with its skills and the items take the penalty; respawn depends on the setting.
- [ ] **Step 3:** `GAME_VERSION := "0.10.0"`, and check that `PROTOCOL` is 10. Leave the export and the release to the main session.
- [ ] **Step 4:** Run the released 0.9.0 (tag `v0.9.0` in a temporary git worktree outside the repository, removed afterwards) against a server from this branch with a password: it must show "Version mismatch". Record the result below.
- [ ] **Step 5:** Full tests. Commit `Document the server options and raise the version to 0.10.0`.
- [ ] **Step 6:** Phone check by the owner, with the next APK: solo death and difficulty, item penalty and skills after a normal death, hosting with a password, joining with it, dying with respawn off and `/revive`.

## Results

- Released 0.9.0 (tag `v0.9.0`, temporary worktree) against a 0.10.0 server with a password: "Version mismatch. The server runs 0.10.0 and you have 0.9.0. Install the same version to play."
