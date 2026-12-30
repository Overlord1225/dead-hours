# Finish Phase 10 (Villa Sampaguita): Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax. One implementer run per task.

**Goal:** Houses stand apart, have front yards with gates and larger, more varied interiors, and the player can always see themselves indoors.

**Architecture:** The game fades the walls between the camera and the player. The converter gets larger, mirrored and new templates, a 3 m spacing rule, and front yards it builds itself in place of the OpenStreetMap wall lines. The map is rebuilt once, in the last task.

**Tech Stack:** Godot 4.8 GDScript; Python 3 standard library only.

**Spec:** `docs/superpowers/specs/2026-12-30-phase10-map-design.md`. Evidence: `.superpowers/sdd/playtest-0.9.0-diagnosis.md` (local only). Replaces Tasks 3-6 of `docs/plans/PHASE10_VARIETY_PLAN.md`.

**Owner changes during the work (2026-12-30), already applied below:** no terraces; walls fade from outside too.

**Already done, do not redo:** map revision in saves; regions read on demand; furniture turns with its building; the checker's walk test with real furniture sizes; touch aim; reach and melee stopped by walls.

## Global Constraints

- Map stays `suburb`, 6,016 m, for a mid-range Android phone.
- At least 3 m between all buildings. Fewer buildings is accepted.
- Budgets on the owner's PC: `load_map` 150 ms, map memory held 20 MB, new world ready 3000 ms, no benchmark frame over 100 ms.
- The same `build/osm` cache gives byte-identical files. The cache is keyed by the query text: do not change `QUERY` or `SHOP_QUERY`. Never use Python's `hash()`.
- No new Python packages. The converter never reads `name`, `brand` or `operator`. The OpenStreetMap credit stays where it is.
- Town, City and Lab maps and saves keep working: do not edit `tools/city_templates.py` or `maps/city`, `maps/town`, `maps/lab`, `maps/templates`.
- Run only the tests a task names. The full `tests/run_all.ps1` runs once, in Task 5. Only Task 5 writes `maps/suburb/`.
- Never stage `project.godot`. Leave the two uncommitted `@warning_ignore` lines in `scripts/network.gd` uncommitted and in place.
- GDScript tests: `& $env:GODOT --headless --path . --script res://tests/<name>.gd`. Python tests: `python -B -m unittest discover -s tests -p "test_*.py"`.

## Review Focus

1. The player stands in a doorway or on a flight of stairs: walls do not flicker, and everything is solid again after leaving (Task 1).
2. A large building cut by a chunk border: near walls in the neighbouring chunk fade too (Task 1).
3. A mirrored two-storey house in all four facings: stairs, room doors and furniture still pass the checker (Task 2).
4. A front yard whose gate opens onto water, a tree or another fence: no yard is built there (Task 4).
5. A 0.10 `suburb` save: a new world with a warning, not loot in the wrong houses (Task 5).

---

### Task 1: Fade the near walls

**Files:** modify `scripts/building_geometry.gd`, `scripts/wall.gd`, `scripts/door.gd`, `scripts/chunk_builder.gd`, `scripts/world.gd` (`_update_roofs`); test `tests/floors_unit.gd`, `tests/floors_game.gd`.

**Interfaces:**
- `GEOM.in_view(rect: Rect2, at: Vector2, height: float) -> bool`: true if `rect` meets `Rect2(at, Vector2(height, height))`. The camera looks from +x +z, so something `height` tall hides `at` only from inside that square.
- `wall.gd` and `door.gd`: `var faded := false` and `func set_faded(on: bool) -> void`. Faded alpha is `FADE_ALPHA := 0.25`. All faded walls share one second static material, `faded_material()`; a door changes its leaf and planks materials. Use materials, not `GeometryInstance3D.transparency`, which the phone renderer ignores. Collision never changes.
- Chunk meta `"view"`: `[{node, rect: Rect2, floor: int}]`, one entry per building wall and door.

**Rules:** Entries on `local_floor()` fade when `in_view` with `height` 3.0, indoors and out. Scan only the chunks near that square, and remember the faded nodes so only changes are applied. A roof or upper storey is hidden when the player is in that building, or when `in_view(its rect, at, its top above the player's floor, at least 3.0)`. What is faded or hidden already comes back only 0.25 m farther off, so nothing flickers. Free standing walls do not fade.

- [ ] **Step 1:** Failing tests. `floors_unit.gd`: `in_view` is true for a wall 2 m to the east or south, false for one to the west or north and for one 4 m away. `floors_game.gd`, in a house: the wall south of the player is faded and still stops a ray; the north wall is not faded; upstairs only that floor's walls fade; after leaving, no wall is faded; outside, north of the house, its north wall fades and its roof and upper storey hide, and they come back away from it; standing in the front doorway for 30 frames never changes the set; a building across a chunk border fades walls of both chunks.
- [ ] **Step 2:** Implement.
- [ ] **Step 3:** Run both tests plus `large_building_unit.gd`, `break_in_unit.gd` (with `--fixed-fps 60`) and `walls_unit.gd`. Their stub worlds must keep working. Commit `Fade the walls between the camera and the player`.

### Task 2: Larger, mirrored and new houses

**Files:** modify `tools/suburb_templates.py`, `scripts/map_checker.gd`, `tools/check_map.gd`; test `tests/test_suburb_templates.py`, `tests/map_check_unit.gd`.

**Interfaces:**
- `mirror(t) -> template`: west and east swapped, front door stays on +z. `TEMPLATES` gets `<name>_m` for every house-like template (`kind` in house, shack, rowhouse, apartment). At least 46 house-like entries in all.
- `snug(t) -> template`: furniture with a wall one cell away moves towards it within its own cell. For a wall on line L and half-size `half` along that axis, the centre is `max(L + 1.1, L + 0.2 + half)`, and the same reversed for a wall on the far side. Between two walls, the west or north one wins. Applied to every entry of `TEMPLATES`.
- `SIZES`: footprint (x, z) per container kind, equal to `SIZES` in `scripts/container.gd`.
- `_cell_pos` for containers: a non-integer x turns to `round(w - x, 3)`; integers and pumps turn as now.
- `MapChecker.check(map, section := 32, room_share := 0.5)`: the least share of a room's free floor that must be reached. `check_map.gd` takes it as a fourth argument.

**Layout rules** for `house`, `rowhouse` and `apartment` templates:
- Bedroom, living, kitchen and hall are at least 4 m on the short side; bathroom, storage and garage at least 3 m.
- Every storey has a free 3 x 3 m square (no wall, flight or furniture cell).
- Two-storey houses are at least 9 x 10 m, with at least 4 m between the flight and one outer wall.

**Changes:**
- `house_s`: one open 6 x 6 room. `house_l`: kitchen and living become one 8 x 6 room. `house2_a`: 9 x 10. `house2_b`: the upstairs bathroom becomes about 4 x 4. `house_garage`: a suburb version with a bedroom at least 4 m deep. Move furniture in others where a rule fails. City copies are changed here, after copying.
- At least 10 new templates from 8 x 8 to 14 x 12, at least 3 two-storey, each with its own layout. At least 6 have a room of 5 m or more on the short side.

- [ ] **Step 1:** Failing Python tests: `mirror(mirror(t)) == t` for all; a mirrored container, door and flight land on the mirrored cells; four turns give the original after `snug`; `SIZES` equals the values parsed from `container.gd`; no snug furniture box overlaps a wall face (0.15 m from the line); each layout rule; the counts above. In `map_check_unit.gd`: a room 70% reachable passes at 0.5 and is reported at 0.9.
- [ ] **Step 2:** Implement. The existing `test_containers_touch_no_wall` must also hold for the new and mirrored templates.
- [ ] **Step 3:** Run `python tools/suburb_templates.py`, then `check_map.gd -- showroom_suburb res://build 32 0.9`: 0 problems. `check_map.gd -- city`: 0 problems at the default share.
- [ ] **Step 4:** Run the two tests. Commit `Add larger, mirrored and new house templates`.

### Task 3: Spacing and variety

**Files:** modify `tools/osm_convert.py` (`_candidates`, `_Ground.fits`, `_Ground.add`, `place`); test `tests/test_osm_convert.py`.

**Interfaces and constants:**
- `SPACING = 3`.
- `fits`: two buildings need a gap of at least `SPACING`. Pumps keep today's rule of at least 2 m.
- `_candidates(catalog, fp, side)` keeps its signature. `GROW = 1`: houses are scored against `(w + GROW, d + GROW)`. Among templates whose misfit is within 2 m of the best, the order is `zlib.crc32` of `"<id> <name>"`. The two-storey leads are ordered the same way. The smaller fallbacks stay, so a tight lot still gets a house.

- [ ] **Step 1:** Failing tests: two houses 0.5 m apart end at least 3 m apart or one is dropped; no pair of buildings stands nearer than 3 m; 200 footprints of 8 x 10 m with different ids get at least 6 different first choices; the same id twice gets the same one; no first choice misfits by more than 2 m over the best. Replace the "0 or 2 m" assertion in `test_two_footprints_a_meter_apart`.
- [ ] **Step 2:** Implement and run the Python tests.
- [ ] **Step 3:** Trial build outside the repository's maps: `python tools/osm_convert.py --out build/trial/suburb`. Report buildings kept, large entries and house templates used. Fewer than 57,000 kept: set `GROW = 0` and report both numbers. No single house template may exceed 12% of buildings; if one does, report it.
- [ ] **Step 4:** Commit `Keep houses 3 m apart and vary them`.

### Task 4: Front yards with gates

**Files:** modify `tools/osm_convert.py` (`terrain`, `open_up`, `chunk_terrain`, `build`), `scripts/map_data.gd` (chunk key `posts`, format comment), `scripts/chunk_builder.gd` (`_build_walls`), `scripts/map_renderer.gd`; test `tests/test_osm_convert.py`, `tests/walls_unit.gd`.

**Interfaces:**
- OpenStreetMap wall lines are no longer used. Remove `_walls`, `_wall_units`, `_trim`, `_widen`, `_openings` and their tests if nothing else uses them. The chunk key `walls` stays and now holds the yard fences.
- `yards(land, spots, size) -> (units, posts)`: `units` is a set of 1 m wall pieces as `_wall_set` makes them; `posts` is `[[x, z]]`, the two ends of each gate.
- Chunk key `posts`: `[[x, z]]`, whole metres, optional, only drawn. A post on a chunk border belongs to chunk `floor(x / 32), floor(z / 32)`.
- Free standing walls become fences: `FENCE_H := 1.2` for mesh and collision, `FENCE_COLOR := Color(0.45, 0.47, 0.42)`, posts 0.4 x 1.6 x 0.4 m in the same colour. City and Town have no free standing walls. Lab has one: it becomes a fence too, still blocking walking and shots (fired at 1.0 m). Update the 2.4 m sizes that `walls_unit.gd` expects.

**Yard rules:**
- Only for `house` templates; rowhouses, shacks and apartments get none.
- Two side fences carry on the house's side walls past the front corners, and a front fence joins them. Depth is the largest of 6, 5, 4 and 3 m that fits.
- The gate is a permanently open 2 m gap in the front fence, straight ahead of the front door, with a post at each end.
- The yard, and 2 m around its three fences, hold no road, water, other building, pump or other yard's fence. The front fence may stand 1 m from a road. The two cells outside the gate are reachable from the main area.
- Trees within 1 m of a fence or in front of a gate are removed.

**Closed ground:** before the yards, for each closed area of at least `POCKET` cells, `open_up` drops the smallest house that borders both it and another area, for at most `PASSES` passes. Areas shut in only by water or the map edge stay and are counted in `stats["closed"]`. After the yards the areas are worked out again: a building that became unreachable loses its yard and those within 8 m of it. `stats["yards"]` counts the yards.

- [ ] **Step 1:** Failing Python tests: a lone house by a road gets a closed three-sided fence with exactly one 2 m gap in front of its door; a slanted `barrier=wall` line adds no wall; no yard for each broken rule (road too near, water at the gate, neighbour's yard, rowhouse); houses ringing a 6 x 6 m court lose exactly one house; every kept building and gate is in the main area; two builds are byte-identical.
- [ ] **Step 2:** Failing `walls_unit.gd` tests: fence mesh and collision are 1.2 m high; posts load and are drawn without collision; a map without `posts` loads; a post outside its chunk is a load error; the checker finds nothing wrong with a fence that carries on a house's side wall and has a gate.
- [ ] **Step 3:** Implement. Run the Python tests, `walls_unit.gd`, `map_unit.gd`, `region_unit.gd`, `map_render_unit.gd`.
- [ ] **Step 4:** Trial build to `build/trial/suburb`, then `check_map.gd -- suburb res://build/trial 32 0.9`: 0 problems. Report yards and closed areas; under 10,000 yards, say which rule rejects most. Commit `Give houses front yards with gates`.

### Task 5: Rebuild the map, measure, 0.11.0

**Files:** `tools/osm_convert.py` (`REV = 4`); regenerate `maps/suburb/`; modify `scripts/network.gd` (`GAME_VERSION := "0.11.0"`), `tests/suburb_unit.gd`, `tests/test_osm_convert.py`, `README.md`, `ROADMAP.md`, `FIXES_LATER.md`, this file.

- [ ] **Step 1:** Tests first. `suburb_unit.gd`: revision 4, `check(map, 32, 0.9)` finds nothing. `test_osm_convert.py`, reading `maps/suburb`: no two buildings under 3 m apart; at least 30 house templates in use, not counting facings.
- [ ] **Step 2:** `python tools/osm_convert.py`, twice: the second run changes no file.
- [ ] **Step 3:** Run `check_map.gd -- suburb res://maps 32 0.9` (0 problems), `measure_map.gd -- suburb`, `benchmark.gd -- suburb 20 2 drive`, `render_map.gd -- suburb`. Look at the renders: gaps between houses, yards facing roads, no stray wall pieces. Fill in Measurements.
- [ ] **Step 4:** Over budget: if `load_map` is over 150 ms because of `buildings.json`, leave out the least used `_m` templates; otherwise report the figure and the cause. Do not raise a budget.
- [ ] **Step 5:** Start a world from a save with `map_rev` 3 (`region_unit.gd` covers the rule; confirm it once on `suburb`): a new world and a warning.
- [ ] **Step 6:** Set the version, update the documents, and take the solved items out of `FIXES_LATER.md`. Stage only the version line of `scripts/network.gd`, for example with `git apply --cached` on a one-hunk patch.
- [ ] **Step 7:** Run `powershell -File tests/run_all.ps1` once: `ALL TESTS PASSED`. After a failure, rerun only the failed test. Commit `Rebuild Villa Sampaguita with yards and wider gaps, version 0.11.0`.

No APK export, push or GitHub release in this plan.

## Measurements

Filled in by Task 5.

| Measure | Before (0.10.2) | After |
|---|---|---|
| Buildings, large entries | 78,589, 15,663 | 57,293, 13,282 |
| House templates in use, share of the most common | 13, 18.9% | 48, 8.5% |
| Yards, closed areas | none, not measured | 11,004, 6 |
| `load_map`, memory held, disk size | 119 ms, 19 MB, 11.4 MB | 116 ms, 21 MB, 10.4 MB |
| World ready, worst frame | 1,777 ms, 36.2 ms | 1,445 ms, 36.9 ms |
| Converter and checker time | not measured, 35 s (share 0.5) | 165 s, 38 s (share 0.9) |

Memory held is 1 MB over its 20 MB budget: `buildings.json` holds 737 templates instead of 583, because of the mirrored and new houses (most are warehouse halls, one per size). The budget is not raised. `load_map` was 116 ms right after the build. Later in the same session it varied between 110 and 217 ms, with the old and the new map giving the same median (162 and 164 ms), so no templates were left out for it. `GROW` is 0: with 1, fewer than 57,000 buildings were kept (53,268).

The "before" column comes from running the same tools before Step 2.
