# Villa Sampaguita from real geography, step 1 (6 km) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A 6 km playable map of the Imus, Cavite area built from OpenStreetMap, selectable in the game and on a server.

**Architecture:** A Python converter turns a cached OpenStreetMap copy into the game's map format, grouped into region files. The engine gains region loading, walls and soil, vehicles that appear when an area is visited, and a map checker that works in sections. 10 km and 20 km are later plans that reuse all of this.

**Tech Stack:** Godot 4.8, GDScript; Python 3 standard library only.

**Spec:** `PHASE10_OSM_DESIGN.md`.

## Global Constraints

- Map id `suburb`, name "Villa Sampaguita". 188 x 188 chunks of 32 m (6,016 m), `chunk_min` [-94, -94], `chunk_max` [93, 93].
- Centre 14.417 N, 120.940 E at world (0, 0). World x is metres east, z metres south.
- "Map data © OpenStreetMap contributors" appears on the main menu, in `README.md` and in `maps/suburb/LICENSE.txt` (ODbL).
- The converter never reads `name`, `brand` or `operator` tags.
- No new Python packages. The OpenStreetMap cache is in `build/osm/` (already ignored by git).
- Outside requests send the User-Agent `dead-hours-map-tool` and nothing about the owner.
- The City, Town and Lab data keep loading from `chunks/` with unchanged building, door and container ids.
- `PROTOCOL` 7 becomes 8 (Task 2). `GAME_VERSION` becomes `0.9.0` (Task 8).
- Every task ends with `powershell -File tests/run_all.ps1` printing `ALL TESTS PASSED` (set `GODOT` to the Windows path of the Godot exe), and no `SCRIPT ERROR` in the `.err` files of new tests. `reload client finished with no failure` is intermittent: rerun `tests/run_city_drive.ps1` alone.
- Branch `phase10-map`. Commits end with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`. Never stage `project.godot`.

## Review Focus

1. A building across a region border: one building, one set of containers, drawn once (Task 1).
2. A vehicle key whose container was opened before the vehicle appeared, and a reload afterwards: the key exists exactly once (Task 2).
3. A save from before this change (City): all its vehicles return where they were (Task 2).
4. Roads, rivers and footprints that leave the area: clipped, with nothing outside the map (Task 6).
5. A download that fails half way: not cached as complete, and the next run fetches it again (Task 6).

---

### Task 1: Region files

**Files:** modify `scripts/map_data.gd`, `scripts/zone_spawner.gd` only if `zone_at`'s signature changes (it should not); create `tests/region_unit.gd`; modify `tests/run_all.ps1`.

**Interfaces (produces):**
- `map.json` key `"region": 16` selects region storage. Files `regions/<rx>_<rz>.json`, `rx = floor(cx / 16)`: `{"chunks": {"<cx>_<cz>": <chunk dict>}, "large": [{"id": int, "template": String, "x": int, "z": int}]}`.
- A large entry is listed in every region that holds a chunk it reaches. Ids: `b_L<id>`, `d_L<id>`, `c_L<id>_<k>`.
- `map_data.gd` public API is unchanged: `plan`, `request_plan`, `drop_plan`, `data_chunks()`, `large_buildings()` (each id once). At most 32 parsed regions are cached, guarded by `_mutex`.
- `data_hash` covers `map.json`, `buildings.json` and every region file in x-then-z order, listed with `DirAccess.get_files_at`.
- `zone_at(x, z)` looks only at zones indexed for that chunk.

- [ ] **Step 1: Write the failing test** `tests/region_unit.gd` with fixtures under `user://region_maps` (writer as in `tests/map_check_unit.gd`):
  - A hut in chunk (0, 0) and one in chunk (16, 0) come from two region files with ids `b_0_0_0` and `b_16_0_0`.
  - A building at x 508, 10 wide, listed as `id` 7 in regions (0, 0) and (1, 0): `large_buildings()` has one `b_L7`; pieces appear in chunks (15, 0) and (16, 0); each container id appears once.
  - `data_chunks()` has each covered chunk once; `MapChecker.check` returns no problems.
  - Changing one byte of a region file changes `data_hash`.
  - `zone_at` returns the right zone for points in two zones, and `{}` outside.
  - A region file that is not JSON gives an error containing `region`.
  - `MapData.load_map("city").data_hash` equals the value recorded before the change.
  - Success line `region unit done: 0 failure`.
- [ ] **Step 2:** Run `godot --headless --path . --script res://tests/region_unit.gd`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4:** Add the test to `tests/run_all.ps1`. Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5: Commit** `Load maps from region files`.

### Task 2: Vehicles appear when an area is visited

**Files:** create `scripts/vehicle_spawn.gd`; modify `scripts/world.gd`, `scripts/network.gd:14`, `tools/benchmark.gd` (drive setup), `tests/vehicle_unit.gd` and the drive tests where they expect every vehicle at world start.

**Interfaces (produces):**
- `vehicle_spawn.gd`: `static func key_container(world_seed: int, vehicle: Dictionary, containers: Array) -> String`. `vehicle` is a plan vehicle, `containers` are `{id, pos: Vector2}`. Result `""` means unlocked. It uses `VehicleDB.KEYED_SHARE`, `KEY_RADIUS`, `KEY_RADIUS_WIDE` and the authored `locked` flag, seeded from `world_seed` and the vehicle id, and sorts candidates by id.
- `world.gd`: `var vehicle_chunks := {}` (chunks whose keys were already placed, saved as `"vehicle_chunks"`); `_discover_vehicles(chunk: Vector2i)` run by the host for chunks within 5 of a player, waiting for the needed plans via `request_plan`; RPC `_add_vehicles(states: Dictionary)` to ready clients.
- Vehicle state gains `"touched": bool`, set by every change to seats, position, fuel, hp, lock or flip. Only touched vehicles are saved. Every vehicle read from a save counts as touched.
- A key goes into `key_slots`, or straight into `container_state[cid]["items"]` if that container was already opened, and only when its chunk is not in `vehicle_chunks`.

- [ ] **Step 1: Write the failing tests** in `tests/vehicle_unit.gd`:
  - `key_container` returns the same id for any order of `containers`, and `""` with no container in range.
  - Town world: after discovery, save, reload, discovery again, each key id occurs exactly once across `key_slots` and `container_state`.
  - Opening the key container first, then discovering: the key is in that container's items.
  - An untouched vehicle is absent from `_save_data()["vehicles"]` and comes back with the same type, position, fuel and lock after reload.
  - A moved vehicle is saved and returns at its new position, not a second time at its old one.
  - `_load_save` of a fixture save without `vehicle_chunks` keeps every listed vehicle and adds no key.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3: Implement.** Remove `_init_vehicles`' call to `scan_world`. The benchmark drive setup teleports to `DRIVE_START` before choosing a sedan.
- [ ] **Step 4:** Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5: Commit** `Place vehicles and keys as areas are visited`.

### Task 3: Walls and soil

**Files:** modify `scripts/map_data.gd`, `scripts/building_geometry.gd`, `scripts/chunk_builder.gd`, `scripts/map_checker.gd`, `scripts/map_renderer.gd`, `maps/lab` (one wall), `tests/floors_game.gd`, `tests/run_all.ps1`; create `tests/walls_unit.gd`.

**Interfaces:**
- Chunk keys, whole metres: `"walls": [[x0, z0, x1, z1]]` (axis-aligned, `x0 <= x1`, `z0 <= z1`, cut to the chunk by the `GEOM.clip_segments` rule) and `"soil": [[x, z, w, d]]`.
- Plan keys: `"walls": [[Vector2i, Vector2i]]`, `"soil": [Rect2i]`, always present.
- `GEOM.too_close(a: Array, b: Array) -> bool`: parallel segments 1 m apart with overlapping spans, or on one line with a 1 m opening.
- Walls use `world.WALL_SCRIPT` through `_seg`. Soil is a flat dark brown box, not solid.

- [ ] **Step 1: Write the failing test** `tests/walls_unit.gd`:
  - `[0, 32, 8, 32]` appears once, in chunk (0, 1).
  - A diagonal wall, `x1 < x0`, and a wall crossing x = 32 each give a load error containing `wall`.
  - `too_close`: true for z = 10 and z = 11 overlapping, and for `[0,10,4,10]` with `[5,10,9,10]`; false for z = 10 and z = 12.
  - With the stub world of `tests/large_building_unit.gd`, wall cells are in `solid`; soil adds none.
  - The checker reports: wall on a road (`road`), in water (`water`), through a building (`building`), 1 m from a building wall (`narrow`), a closed ring around a container (`cannot be reached`), soil on a road (`soil`). A ring with an 8 m gap reports nothing.
  - Success line `walls unit done: 0 failure`.
- [ ] **Step 2:** In `tests/floors_game.gd` add: a sedan at full throttle for 3 s at the lab wall stays on its side (`tests/drive_helper.gd`). Run both. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4:** Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5: Commit** `Add walls and tilled soil to maps`.

### Task 4: Templates that face any street

**Files:** create `tools/suburb_templates.py`, `tests/test_suburb_templates.py`; modify `scripts/map_data.gd`, `scripts/loot_tables.gd`, `scripts/map_renderer.gd`, `tests/run_all.ps1` (run `python -m unittest discover -s tests -p "test_*.py"`).

**Interfaces (produces):**
- `map_data.gd`: a template may have `"door_x": -1`, meaning no `+z` door; it then needs a non-empty `doors`. Door ids keep their form, the first listed being `door_id`.
- `suburb_templates.py`: `TEMPLATES: dict` (all of `city_templates.T` plus those below); `rotate(t: dict, side: str) -> dict` returns the template with its front door on `side` (`"s"` is unchanged), turning size, rooms, walls, containers, doors, room_doors, floors and stair `at`/`dir`; `hall(w: int, d: int) -> dict` makes a warehouse of that size with a front door and shelves.
- `TAG_LOOT["farm"] = [["seed_potato", 6, 2, 5], ["raw_potato", 3, 1, 3], ["plank", 3, 1, 2], ["hammer", 1, 1, 1]]`.

New templates (w x d, storeys): `house_s` 6x6 (1), `house_m` 6x8 (1), `house_l` 8x10 (1), `house2_a` 8x8 (2), `house2_b` 10x10 (2), `shophouse` 8x12 (2), `clinic` 14x12 (2), `school2` 24x14 (2), `waiting_shed` 5x3 (1), `farmhouse` 12x9 (1, tag `farm`), `mall_hall` 64x48 (2, 4 doors).

- [ ] **Step 1: Write the failing tests.** Python: every template above exists with that size and storeys; `rotate` applied four times turning a quarter each time gives the original; `rotate(t, "e")` swaps w and d and puts the front door on `e`. GDScript (in `tests/large_building_unit.gd`): a `door_x: -1` template with `doors` on `n` loads with one door; with no `doors` it gives an error containing `door`.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4:** Write every template in all four facings, plus `hall(20, 16)`, to a showroom under `build/showroom_suburb/` and run `tools/check_map.gd -- showroom_suburb res://build`. Expected: 0 problems. Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5: Commit** `Add suburb templates that can face any street`.

### Task 5: Check a large map in sections

**Files:** modify `scripts/map_checker.gd`, `tools/check_map.gd`, `tests/map_check_unit.gd`.

**Interfaces:**
- `static func check(map, section: int = 32) -> Array[String]`: `section` is in chunks. Each section floods its own connected areas; areas are joined across borders by union-find; every door, container, room, vehicle and spawn must be joined to the first spawn. Messages are unchanged and not repeated. Sections run on `WorkerThreadPool`.

- [ ] **Step 1: Write the failing tests:** for every existing fixture, `check(map, 1)` returns the same set of lines as `check(map, 32)`; a path that leaves a section and comes back counts as reachable; a room closed only across a section border is reported once.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3: Implement.** Grids are per section, so memory does not grow with the map.
- [ ] **Step 4:** Run all tests. Expected: `ALL TESTS PASSED`; `check_map.gd -- city` prints 0 problems.
- [ ] **Step 5: Commit** `Check large maps section by section`.

### Task 6: Converter, terrain

**Files:** create `tools/osm_convert.py`, `tests/test_osm_convert.py`.

**Interfaces (produces):**
- `python tools/osm_convert.py --size 6016 --centre 14.417 120.940`
- `project(lat: float, lon: float) -> tuple[float, float]` (world x, z)
- `fetch(bbox, cache_dir, get=urlopen) -> list` of OSM elements: 1.5 km tiles, each cached only after a complete, parsable reply, duplicates removed by id
- `rasterize(points, width) -> list` of `[x, z, w, d]`; `terrain(elements, size) -> dict` with `roads`, `water`, `walls`, `soil`, `trees`
- `write_map(out_dir, chunks, large, meta, templates)` in the Task 1 format, keys sorted

Road widths: trunk and primary 14, secondary 10, tertiary 8, residential, unclassified, living_street and service 5; others skipped. Water: river 16, canal and stream 6, plus `natural=water` areas. A road crossing water cuts the water (a bridge). `barrier=wall` becomes walls, with a gap wherever a road crosses. `landuse` farmland and farmyard become soil. Trees: on orchard and wood areas 6 per chunk, elsewhere at most 1 per chunk of free ground.

- [ ] **Step 1: Write the failing tests** on hand-made elements: `project` of the centre is (0, 0) and 0.001° north gives z about -111; a 45° road gives axis-aligned rects that stay connected; a road past the edge is clipped to ±3008; a road over a river leaves no water under it; a wall crossed by a road has a gap at least the road's width; a `name` tag changes nothing in the output; a `get` that raises leaves no cache file, and the next call requests that tile again.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3: Implement.** Pause 2 s between real requests.
- [ ] **Step 4:** Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5: Commit** `Convert OpenStreetMap terrain into map files`.

### Task 7: Converter, buildings and the playable map

**Files:** modify `tools/osm_convert.py`, `tests/test_osm_convert.py`, `scripts/menu.gd` (map picker and credit), `scripts/server_config.gd:4`, `SERVER.md`, `README.md`, `tests/run_all.ps1`; create `tests/suburb_unit.gd`, `maps/suburb/` (generated, with `LICENSE.txt`).

**Interfaces:**
- Consumes: `TEMPLATES`, `rotate`, `hall` (Task 4); `terrain`, `write_map` (Task 6).
- Produces: `place(footprints, terrain) -> tuple[list, dict]` (placements `(template_id, x, z)` and stats `total`, `kept`, `dropped_by_reason`). Rotated variants are written to `buildings.json` as `<id>@<side>`.

Rules:
- Footprint to template: the axis-aligned box of the footprint turned to the grid; the template of a fitting kind with the nearest size; front door on the side nearest a road. Over 400 m² with no match: `hall`. Kind from tags (school, clinic, hospital, place_of_worship, fuel, marketplace, mall, townhall), else house.
- Two storeys when `building:levels` is 2 or more, else for a fixed 30% of houses.
- Between two buildings the gap is 0 or at least 2 m, on both axes; same for a building and a wall. None on a road or water. A building may move up to 3 m or take a smaller template before it is dropped.
- A building crossing a chunk border is a `large` entry.
- A door that cannot be reached gets an 8 m gap in the blocking wall, else the building is dropped.
- Vehicles: 40 per km² on roads, types by `SPAWN_WEIGHTS` districts, fuel and hp as `_vehicle_details` in `tools/author_city.py`. Jeepneys on the widest roads.
- Zones `dense`, `housing`, `open`, `farm` by buildings per chunk: densities 1.0, 0.6, 0.15, 0.05; day 0.7, night 1.4.
- 8 spawn points on residential roads with at least 6 buildings within 50 m.

- [ ] **Step 1: Write the failing tests.** Python: two footprints 1 m apart end with a gap of 0 or at least 2; a footprint on a road moves or is dropped; a school footprint gets `school2`; a footprint across x = 32 is a `large` entry; two runs on the same input give byte-identical files. GDScript `tests/suburb_unit.gd`: loads; `world_rect().size == Vector2(6016, 6016)`; `MapChecker.check` returns no problems; every spawn has at least 6 buildings and fewer trees than buildings within 50 m; the whole map has fewer trees than buildings; `ServerConfig.parse` accepts `map="suburb"`. Success line `suburb unit done: 0 failure`, timeout 1800000 ms.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3: Implement**, then run the converter.
- [ ] **Step 4:** If `kept / total` is under 0.70, look at `dropped_by_reason`, fix the largest cause, and re-run. If it still is, report the numbers to the owner.
- [ ] **Step 5:** Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 6: Commit** `Add Villa Sampaguita from OpenStreetMap data`.

### Task 8: Measure, preview, release

**Files:** create `tools/measure_map.gd`; modify `tools/benchmark.gd` (route per map), `scripts/network.gd:13`, `README.md`, this file.

Budgets on this PC: `load_map` 2000 ms, new world ready 3000 ms, no benchmark frame over 100 ms.

- [ ] **Step 1:** `measure_map.gd -- <map>` prints load ms, chunks, buildings, disk MB. Run it, `render_map.gd -- suburb`, and `benchmark.gd -- suburb 20 2 drive` along the widest road. Record the numbers below.
- [ ] **Step 2:** Fix anything over budget, re-run until within it or report why not.
- [ ] **Step 3:** Export the APK. Send the owner the previews and the APK, and wait for their answer after a phone test.
- [ ] **Step 4:** Set `GAME_VERSION := "0.9.0"`, run all tests, export.
- [ ] **Step 5: Commit** `Bump version to 0.9.0`, push, open a PR, publish a `v0.9.0` pre-release.

## Measurements

Taken on the owner's PC (8 GB RAM, Intel UHD Graphics), Godot 4.8 debug, maps/suburb, view distance 2. Memory is
Godot's static memory (it does not count GPU memory or the program itself). No phone was measured.

| | Before | After | Budget |
| --- | --- | --- | --- |
| `load_map` | 1967 ms | 709 ms | 2000 ms |
| Memory held by the map after loading | 385 MB | 32 MB | none |
| Memory peak while loading | 419 MB | 53 MB | none |
| New world: player in it | 2487 ms | 1158 ms | none |
| New world ready (every chunk around built) | 2949 ms | 1537 ms | 3000 ms |
| Worst frame, 198 s drive down the highway | 37.3 ms | 25.3 ms | 100 ms |
| Frames over 33 ms / over 100 ms | 2 / 0 | 0 / 0 | - / 0 |
| Frame time p50 / p99 (capped by vsync) | 6.9 / 8.3 ms | 6.9 / 8.4 ms | none |
| Chunk build, main thread, average / worst | 2.7 / 8.9 ms | 2.5 / 8.6 ms | none |
| Memory peak / at the end, in the game | 686 / 667 MB | 323 / 304 MB | none |
| Peak nodes / draw calls | 17853 / 182 | 16642 / 180 | none |
| Buildings (large, of those) | 78688 (30294) | 78589 (15663) | - |
| Map files on disk | 11.7 MB | 11.5 MB | - |

APK (debug, arm64): 30.5 MB, against 28.2 MB for 0.8.0; the suburb files are 12.1 MB, 2.7 MB packed.

What changed:

- Only the place of a large building is kept in memory; `map_data.gd` makes it again from its template when a chunk
  plan needs it. Ids did not change.
- The converter takes a spot inside one chunk when there is one within reach, so half as many buildings are large.
  The map was made again (`check_map` 0 problems).
- Roads, water, soil and free standing walls are one mesh per chunk each, and water and walls one body each, with the
  same boxes as before.
- The export leaves out `build/`: the rendered previews had made the APK 52 MB.
