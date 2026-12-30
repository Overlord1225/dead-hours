# Phase 10 plan: the Suburban map

Goal (from ROADMAP): a second handcrafted map that passes the map checker and is covered by a playtest.

## Why

The owner playtested the City and found it too small for a playthrough. At 5 m/s it takes 5 minutes to walk across, and under 2 minutes to drive. The new map should feel like a Project Zomboid map in scale and structure: large, with separate settlements, long roads and countryside between them, and houses that can all be entered. It takes that feel only. Layout, names, buildings and art are our own.

## What exists

- `tools/author_city.py` and `tools/city_templates.py` generate the City. `tools/check_map.gd` and `tools/render_map.gd` check and draw any map.
- Every building must fit inside one 32 m chunk (`map_data.gd`, `_check_chunk`).
- Maps have roads, water, buildings, trees and vehicles. They have no walls, fences or farm soil.
- There are no upper floors: players and vehicles are pinned to ground height, and zombies path on one 2D grid.
- A building has one door.
- Starting a new world reads every chunk to place vehicle keys (`scan_world`), so that time grows with map area.

## Approaches

1. **A new generator, `tools/author_suburb.py` (chosen).** It copies what it needs from the City generator. The City output cannot change by accident.
2. One shared generator for both maps. Less duplicated code, but a change for the suburb could alter the City.
3. Hand-written chunk files. Not practical for about 8,800 chunks.

## Approaches for upper floors

1. **Real stacked floors (chosen).** Stairs, hidden floors above the player, zombies that follow. Touches movement, pathfinding, combat, loot, sync and saves.
2. Separate interior screens reached by teleporting stairs. Cheaper, but zombies cannot follow, so upstairs is a free safe room.
3. Taller buildings that cannot be climbed. Looks only.

## Engine work

**Large buildings.** A building may cross chunk borders. It is cut into chunk pieces at load time, so streaming is unchanged. Ids stay stable. A building may have several entrances.

**Upper floors.**

- Up to 3 storeys: ground plus two.
- Stairs are walked, with no button and no loading.
- The floors above the local player are hidden, as roofs are now.
- Every player, zombie, container, door and dropped item has a floor. Sight, hits, loot reach and speech bubbles only work on the same floor. Noise carries between floors. Chat reaches everyone.
- Zombies follow players up and down the stairs.
- No jumping or falling from windows.
- Vehicles stay on the ground floor. Building and placing objects is ground floor only in this phase.
- Saves keep the floor. The network protocol number goes up.

The City does not change. Its buildings stay one storey until it is enlarged.

## Design

- **Name and size:** Villa Sampaguita, 94 x 94 chunks (3,008 m square, 9 km²).
- **Patterns, from real Philippine suburbs:**
  - A national highway crossing the map, with strip shops, gas stations and waiting sheds.
  - A town centre with a plaza, church, public market and barangay hall.
  - About six walled subdivisions of different sizes, each with two guarded gates.
  - Dense barangay strips with narrow streets between the subdivisions.
  - A mall with a parking lot, two or more schools, small clinics.
  - Vacant lots, tree belts and open countryside between settlements.
  - Farm land with isolated farmhouses along the edges.
- **Mall:** one large two-storey hall with shop sections and several entrances, about 5 hectares with parking.
- **Upper floors:** two-storey houses in the subdivisions, apartments and shophouses in town, upper wards and classrooms in the clinic and schools.
- **Walls:** a new chunk entry, `walls`. Walls are solid, cannot be climbed, stop vehicles and block zombie paths.
- **Farm soil:** a new chunk entry, `soil`, drawn as tilled ground. No pre-grown crops. Players build planters as before. Farmhouses hold extra farming loot.
- **New templates:** clinic, guard house, waiting shed, mall shops, farmhouse.
- **Jeepney routes:** parked jeepneys and waiting sheds on the highway. No moving traffic.
- **Zombies:** lower density than the City, highest at the mall and town centre, very low in farm land.
- **Menu and server:** the map is selectable in the game and in the server config.
- **Release:** version 0.8.0.

## Order

1. Large buildings, on a test map.
2. Upper floors, on a test map: one two-storey house first, with a frame rate check on a phone, then the rest.
3. A rough 3 km map. Measure new-world time, server start, APK size and frame rate. Fix slowness before detailing.
4. Walls and soil, then templates, then districts.
5. Preview images for the owner before release.

## Done when

The checker passes, all tests pass, the benchmark has no frames over 100 ms while driving, and the owner has seen the previews and played the map.

## Not in this phase

Enlarging the City (the next step after this one), more than 3 storeys, basements, building on upper floors, moving traffic, the Forest map.

## Left to the builder

Exact layout, wall height and look, template floor plans, vehicle count (keep the save small), zombie densities.

---

# Implementation plan 1 of 3: large buildings

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans or superpowers:subagent-driven-development to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax.

Plans 2 (upper floors) and 3 (the 3 km map) are written after this one is built, because they depend on its interfaces.

**Goal:** Buildings can have several entrances and can cross chunk borders.

**Architecture:** Ordinary buildings stay in chunk files. Large ones are listed in `map.json` under `large`, so loading never has to parse every chunk to find them. `map_data.gd` cuts each large building into per-chunk pieces inside `plan()`, so streaming, the worker thread and pathfinding stay as they are.

**Tech stack:** Godot 4.8, GDScript.

**Spec:** this file, "Engine work".

## Global constraints

- The City and Town data files do not change, and their building, door and container ids stay the same.
- Every task ends with `powershell -File tests/run_all.ps1` printing `ALL TESTS PASSED`. Set `GODOT` to the Windows path of the Godot exe. `reload client finished with no failure` is intermittent: rerun `tests/run_city_drive.ps1` alone before treating it as a break.
- Commits end with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`. Never stage `project.godot`.

## Review focus

1. A wall or door exactly on a multiple of 32 m: drawn once, solid, not missing (Task 2).
2. A door whose 2 m gap straddles a chunk border: one door, no wall across the gap (Task 2).
3. Negative world coordinates: pieces land in the right chunks (Task 2).
4. Bad `large` entries (unknown template, off the map, overlapping another building): reported, never a crash (Task 2).
5. Walking into another piece of the same building: the whole roof stays hidden (Task 3).

### Task 1: Several entrances

**Files:** modify `scripts/building_geometry.gd`, `scripts/map_data.gd`, `scripts/chunk_builder.gd`, `scripts/map_checker.gd`, `scripts/map_renderer.gd`; create `tests/large_building_unit.gd`; modify `tests/run_all.ps1`.

**Interfaces (produces):**
- Template key, optional: `"doors": [{"side": "n"|"s"|"w"|"e", "at": int}]`, extra to the `door_x` door. `at` is the offset from the building's min corner along that wall, `1 <= at <= length - 2`.
- Plan building key `"doors": [{"id": String, "pos": Vector2i, "side": String}]`. `pos` is the middle of the 2 m gap. The first entry is the `door_x` door (side `"s"`, id equal to `door_id`); extras are `door_id + "_1"`, `"_2"`, and so on. `door_x` and `door_id` stay.
- `GEOM.door_outside(door: Dictionary) -> Vector2i` and `GEOM.door_inside(door: Dictionary) -> Vector2i`: one cell out from, and in from, the wall line. They now take a door, not a building.
- `GEOM.wall_segments(b)` returns `b["segments"]` when present (Task 2), else computes them with a gap for every door.

- [ ] **Step 1: Write the failing test.** Fixture maps go under `user://large_maps`, written as in `tests/map_check_unit.gd`. Template `hall` is 20 x 10, `door_x` 10, doors `n@5`, `w@5`, `e@5`, at (6, 10), one chunk. Checks:
  - `plan["buildings"][0]["doors"]` has 4 entries with pos (16,20), (11,10), (6,15), (26,15) and 4 different ids.
  - `GEOM.wall_cells(b)` contains none of (10,10), (11,10), (6,14), (6,15), (26,14), (26,15), and contains (9,10) and (6,13).
  - `MapChecker.check` returns no problems.
  - A container placed to block the inside of the north door gives a problem containing `door`.
  - A template door with `side: "x"` or `at: 0` gives a load error containing `door`.
- [ ] **Step 2:** Run `godot --headless --path . --script res://tests/large_building_unit.gd`. Expected: FAIL.
- [ ] **Step 3: Implement.** Vertical gaps block neither (x, at-1) nor (x, at). `chunk_builder.gd` makes one door node per door, with `rotation.y = PI * 0.5` for `w` and `e`, and two weighted cells on the gap. The checker tests every door; the renderer draws every door (2 cells, vertical for `w`/`e`).
- [ ] **Step 4:** Add the test to `tests/run_all.ps1` (same block shape as the others, success line `large building unit done: 0 failure`). Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5:** Commit `Give buildings more than one entrance`.

### Task 2: Buildings across chunk borders

**Files:** modify `scripts/map_data.gd`, `scripts/building_geometry.gd`, `scripts/map_checker.gd`, `tests/large_building_unit.gd`.

**Interfaces:**
- Consumes: the `doors` list and `GEOM.wall_segments` from Task 1.
- `map.json` key, optional: `"large": [{"template": String, "x": int, "z": int}]`.
- Ids by list index `i`: building `b_L<i>`, doors `d_L<i>`, `d_L<i>_1` and so on, containers `c_L<i>_<k>` with `k` the template order.
- `map_data.gd`: `large_buildings() -> Array` (whole buildings, unclipped); `data_chunks()` also returns chunks that only a large building covers, and `validate_all`, `all_vehicles` and `scan_world` iterate it.
- A piece in `plan(c)["buildings"]` adds `"large": true`, `"full": Rect2i` (whole building) and `"segments"` (this chunk's share of the walls). Its `rect` and `rooms` are clipped to the chunk, and `doors` holds only those whose `pos` is in the chunk. Ordinary buildings get `full == rect` and no `large`.
- `GEOM.clip_segments(segments: Array, c: Vector2i, chunk: int) -> Array`: a horizontal wall on line z belongs to chunk row `floori(z / chunk)` and is cut to that chunk's x range; vertical walls likewise. Each wall metre lands in exactly one chunk.

- [ ] **Step 1: Write the failing test.** Map of chunks (-2,-2) to (1,1). Template `mall` is 72 x 40 with doors `n@36` and `w@20`, containers at (2,2) and (70,38), placed at (-32, -16), so its west wall, north door and south-east part fall on or across borders. Checks:
  - Union of `wall_cells` over all pieces equals `wall_cells(large_buildings()[0])`, and the piece sizes add up to that count (no duplicates).
  - Union of piece `rect` areas is 72 * 40.
  - Each door id appears in exactly one piece; the north door at (4,-16) has no wall cell on (3,-16) or (4,-16).
  - Each container id appears once, in `chunk_of` its position; `scan_world` returns both.
  - `drop_plan` then `plan` gives an equal plan.
  - `MapChecker.check` returns no problems on a map with a road clear of the hall.
  - An unknown template, a hall past the map edge, and a hut overlapping the hall each give a problem (`unknown template`, `sticks out`, `overlap`).
  - `MapData.load_map("city")` door ids in chunk (-6,-6) are unchanged in form (`d_-6_-6_<n>`).
- [ ] **Step 2:** Run the test. Expected: FAIL.
- [ ] **Step 3: Implement.** Build the chunk-to-large-building index in `_load`. It is read-only afterwards, so the worker thread needs no new lock. The checker skips pieces and adds `large_buildings()` once.
- [ ] **Step 4:** Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5:** Commit `Let a building cross chunk borders`.

### Task 3: Large buildings in the running game

**Files:** modify `scripts/chunk_builder.gd`, `scripts/world.gd` (only if a check needs it), `tools/city_templates.py` (header note), `tests/large_building_unit.gd`.

**Interfaces:** consumes `full`, `segments` and `doors` from Task 2.

- [ ] **Step 1: Write the failing test.** Build every chunk of the Task 2 map with `chunk_builder.gd` and a stub world exposing `_mat`, `WALL_SCRIPT`, `WALL_T`, `WALL_H`, `DOOR_SCRIPT`, `CONTAINER_SCRIPT`, `ROOM_COLORS`, `door_state`, `door_barricade`, `container_meta`. Checks:
  - 3 door nodes in total, the west one rotated.
  - Every roof node has meta `rect` equal to `Rect2(full).grow(0.3)`.
  - Roof meshes do not overlap: their areas add up to 72.8 * 40.8.
  - A chunk holding only a wall line adds no roof and no light.
- [ ] **Step 2:** Run the test. Expected: FAIL.
- [ ] **Step 3: Implement.** The roof overhangs 0.4 m only on edges shared with `full`. Light and `rects` use the piece rect, skipped when its area is zero.
- [ ] **Step 4:** Run all tests. Expected: `ALL TESTS PASSED`. Then `godot --headless --path . --script res://tools/check_map.gd -- city` prints no problems.
- [ ] **Step 5:** Commit `Draw large buildings with one shared roof`.
