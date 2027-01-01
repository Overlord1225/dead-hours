# Maps and Interiors Round Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Named, usable containers, dark unseen rooms, zombies waiting inside houses, and no misplaced props.

**Architecture:** Container names and storage extend `scripts/container.gd` and the existing crate storage path in `scripts/world.gd`. Room darkness stays in `scripts/indoor_view.gd`. Indoor zombies are placed by the host once per chunk, like roadside stones.

**Tech Stack:** Godot 4.8, GDScript, Python map tools.

**Spec:** `docs/superpowers/specs/2027-01-01-playtest-0.26-design.md`, section 1. This is the first of five rounds (maps, changes, additions, sound, bugs). Each later round gets its own plan when it starts.

## Global Constraints
- Run only the tests that touch the change. No full suite.
- Run a unit test with `& $env:GODOT --headless --path . --script res://tests/<name>.gd`. A pass prints no `FAIL` and ends `done: 0 failure`.
- No release per round. One release after all rounds.
- Do not change loot tables until the owner has discussed loot.
- No full test suite and no playtest (owner, 2027-01-01). The owner tests in the game. Do not walk through the game or take playtest screenshots. Rendering building sheets to find misplaced props is still allowed.
- Props go where they belong and keep the worn look.
- Saves from 0.26.0 must still load.

## Review Focus
- A 0.26.0 save: loads without `haunted_chunks`, and already searched cupboards keep their contents and accept items.
- Items stored in a cupboard: still there after save, quit and continue.
- Joined client (not the host) stores into a cupboard: the host's contents win, nothing is lost or doubled.
- Zombie cap reached: indoor zombies do not go over it.
- A building that crosses two chunks: at most one indoor zombie, not one per chunk.

---

### Task 1: Container names
**Files:** Modify `scripts/container.gd`, `scripts/world.gd` (`_send_container`, `_show_container`), `scripts/hud.gd` (`show_container`, `_build_container_header`). Test `tests/loot_unit.gd`.

**Interfaces:** Produces `static func title_of(kind: String) -> String` in `container.gd`; `"" ` and unknown kinds give `"Container"`.

Names (ours): fridge "Fridge", cupboard "Cupboard", wardrobe "Wardrobe", cabinet "Medicine cabinet", toolbox "Tool chest", shelf "Shelf", gondola "Store shelf", rack "Warehouse rack", cart "Vendor cart".

- [ ] Add failing checks: `title_of("gondola") == "Store shelf"`, `title_of("cabinet") == "Medicine cabinet"`, `title_of("") == "Container"`; every kind that is not in `FURNITURE` and not `bed`, `stove`, `sink`, `pump` has a title other than "Container".
- [ ] Run `loot_unit.gd`: FAIL.
- [ ] Implement. The screen title comes from the kind (crate "Crate", locker "Locker", loot bag "Bag", body "Body", car trunk "Trunk"), and `prompt()` returns `"Search <title lowercased>"`.
- [ ] Run `loot_unit.gd`: PASS. Commit.

### Task 2: Store items in furniture
**Files:** Modify `scripts/world.gd` (`open_container`, `store_in_container`). Test `tests/loot_unit.gd`, `tests/run_mp.ps1`.

**Interfaces:** Consumes `title_of`. Produces `const FURNITURE_CAP := 40.0` (ours, same as a crate) in `container.gd`. `container_state[cid]["cap"]` is set for searchable furniture, so the existing Store button and weight line show.

- [ ] Failing test: after `open_container` on a cupboard, `container_state[cid]["cap"] == 40.0`; `store_in_container` adds the stack; a 0.26.0 style state without `cap` gets one on open and keeps its items; storing over 40 kg returns the rest.
- [ ] Run: FAIL.
- [ ] Implement. Applies to kinds listed in Task 1, not to car trunks, wrecks or bodies. A generated pool larger than the cap stays as it is. Storing clears the "known empty" mark.
- [ ] Run `loot_unit.gd` and `run_mp.ps1`: PASS. Commit.

### Task 3: Every cupboard opens
**Files:** Test `tests/map_check_unit.gd`; fix `tools/suburb_templates.py`, `tools/city_templates.py`, `tools/banaue_patches.py` if it fails.

- [ ] Add a check over `maps/{suburb,city,ulap}/buildings.json`, ground and upper floors: every Task 1 kind has a `table` that is a key of `LootTables.LOOT`.
- [ ] Run it. It is expected to pass (checked 2027-01-01: no empty table).
- [ ] Add a headless check that each Task 1 kind, ground floor and upstairs, is in the `interactables` group after `_ready()`. Fix any that is not. Commit.

### Task 4: Rooms you are not in are extremely dim
**Files:** Modify `scripts/indoor_view.gd`. Test `tests/walls_unit.gd`.

- [ ] Failing checks: `DIM_ALPHA == 0.92` (ours); `sees()` is false for a point in a dark room of the player's building, and false for a point in another building out of sight.
- [ ] Run `walls_unit.gd`: FAIL on the alpha.
- [ ] Set the value. `PEEK_ALPHA` goes with peek in the changes round.
- [ ] Run: PASS.  Commit.

### Task 5: Zombies waiting inside houses
**Files:** Modify `scripts/zone_spawner.gd`, `scripts/world.gd` (beside `_drop_stones`, save and load). Test `tests/zone_unit.gd`.

**Interfaces:** Produces `static func indoor_spots(world_seed: int, buildings: Array, chunk: Vector2i, chance: float) -> Array` (Vector3, y = 0) and `world.haunted_chunks := {}` (saved, like `stone_chunks`).

Chance 0.2 per building (owner), times the difficulty's zombie multiplier. At most one per building, in a room, on a free cell. Only buildings whose `full` rect starts in that chunk. Never within 26 m (`VIEW_DIST`) of a player, never past `GameState.zombie_cap`, never in the spawn house.

- [ ] Failing tests: same seed and chunk give the same spots; `chance 1.0` gives one spot inside a room of each building; `chance 0.0` gives none; a building starting in the next chunk gives none.
- [ ] Run `zone_unit.gd`: FAIL.
- [ ] Implement; host calls it once when a chunk is first built.
- [ ] Run `zone_unit.gd` and `run_mp.ps1`: PASS.  Commit.

### Task 6: Misplaced props
**Files:** `tools/suburb_templates.py`, `tools/city_templates.py`, `tools/banaue_patches.py`, regenerated `maps/*/buildings.json`.

- [ ] Render every building type (`tools/template_sheet.gd`, then `python tools/template_sheet.py`) and the street props (basketball hoops).
- [ ] List each misplaced prop with its template and picture. Put the list in the report; the owner asked for the fix, so fix them.
- [ ] Fix the templates and regenerate as their module docstrings say. Keep the number of searchable containers.
- [ ] Run `python -B -m unittest discover -s tests -p "test_*.py"`, `templates_unit.gd`, `suburb_unit.gd`, `city_unit.gd`, `map_check_unit.gd`: PASS.  Commit.

### Task 7: Remove the rice sacks from granaries
**Files:** `tools/banaue_patches.py` or wherever `granary` is defined, `tools/suburb_templates.py` (about line 1398), regenerated `maps/*/buildings.json`. Test `tests/map_check_unit.gd`.

The owner chose "remove" (2027-01-01) knowing they are rice sacks in the `granary@*` sheds.

- [ ] Failing check: no `granary@*` template in `maps/ulap/buildings.json` holds a `sack`.
- [ ] Remove the four sacks, keep the cupboard, regenerate as the module docstrings say.
- [ ] Run `map_check_unit.gd` and the Python tests: PASS. Commit.

### Task 8: Playtest world
A small map where the owner can try every change without walking far (ours). Later rounds add to it.

**Files:** Create `tools/author_playtest.py` (reuse `tools/suburb_templates.py`, as its showroom does), `maps/playtest/`. Modify `scripts/server_config.gd` (`MAPS`), `scripts/ui.gd` (`MAPS`), and whatever the menu and `save_slots.gd` need to list it. Test `tests/map_check_unit.gd`.

Map id `playtest`, shown as "Playtest", listed last, in Solo and Host. Contents: a house with upstairs and several rooms, a granary, a store with shelves, a building with a bathroom, a clinic, a warehouse; a car and a motorcycle with keys and fuel; a crate of food, water, weapons, ammunition, medicine, tools and clothes beside the spawn; a few zombies in a far corner.

- [ ] Failing check: `ServerConfig.MAPS` holds `playtest`, the map loads, passes the map checker, and has each building kind above.
- [ ] Implement. The export must include `maps/playtest`.
- [ ] Run `map_check_unit.gd`, `screens_unit.gd`, `server_unit.gd`: PASS. Commit.

## Waiting for the owner
- **Loot.** More loot in cupboards, fitting the room, needs the loot discussion.
