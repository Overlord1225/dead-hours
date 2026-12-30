# On-demand map loading and building variety: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Subagents implement, the main session reviews (owner's choice). Steps use checkbox (`- [ ]`) syntax.

**Goal:** A region map costs the same to load whatever its size, and Villa Sampaguita has many more different houses, with its empty streets built up.

**Architecture:** The loader stops reading every region at start: a region file carries its own large buildings and zones, and `map.json` carries a ready-made data hash. The converter picks among near-fitting templates, uses mirrored and new house templates, and adds houses along streets that OpenStreetMap left empty.

**Tech Stack:** Godot 4.8 GDScript; Python 3 standard library only.

**Spec:** `PHASE10_OSM_DESIGN.md`, plus the owner's decisions of 2026-12-29 recorded here: Project Zomboid-like amount of houses and buildings to loot and build over; download size up to 2 GB is fine; mid-range Android phone.

## Global Constraints

- Map id `suburb`, name "Villa Sampaguita", still 6,016 m. The 20 km build is a later plan.
- No new Python packages. The converter never reads `name`, `brand` or `operator` tags.
- The same OpenStreetMap cache gives byte-identical map files.
- Town, City and Lab maps and their saves keep working unchanged.
- "Map data © OpenStreetMap contributors" stays on the main menu, `README.md` and `maps/suburb/LICENSE.txt`.
- Budgets for `suburb` on the owner's PC: `load_map` 150 ms, map memory held 20 MB, new world ready 3000 ms, no benchmark frame over 100 ms.
- `PROTOCOL` 8 becomes 9. `GAME_VERSION` becomes `0.10.0` (Task 6).
- Every task ends with `powershell -File tests/run_all.ps1` printing `ALL TESTS PASSED`. Branch `phase10-variety`. Never stage `project.godot`.

## Review Focus

1. A large building reaching two or four regions, loaded from any side: same ids, same containers, listed once (Task 2).
2. A `suburb` save from 0.9.0: a new world with a warning, not loot and doors on the wrong buildings (Task 1).
3. A region file that is missing (empty land) or broken (reported, no crash, also from a worker thread) (Task 2).
4. A mirrored two-storey house: stairs, room doors and containers still pass the checker in all four facings (Task 3).
5. A filled house must not land on farm land, a school ground, a cemetery or a river bank path, nor wall in a real building (Task 5).

## Not in this plan

Converter and checker memory for 20 km (they still hold the whole map), binary map files (region files average 80 KB, JSON is fast enough), new loot items, graphics.

---

### Task 1: Map revision in saves

**Files:** modify `scripts/map_data.gd`, `scripts/world.gd` (`_init_host`, save dictionary); test `tests/region_unit.gd`.

**Interfaces:** Produces `MapData.rev: int` (from `map.json` `"rev"`, default 0) and save key `"map_rev"` (missing means 0).

- [ ] **Step 1:** Failing tests: `m.rev == 0` for a map without `rev`, `== 2` with `"rev": 2`; a world hosted with a save of the same map but another `map_rev` starts a new world (containers and doors empty), and with the same `map_rev` loads it.
- [ ] **Step 2:** Implement: the mismatch is handled exactly like the existing "save is for another map" case, with its own warning.
- [ ] **Step 3:** Full tests. Commit `Start a new world when the map was rebuilt`.

### Task 2: Regions read on demand

**Files:** modify `scripts/map_data.gd`, `scripts/network.gd` (`PROTOCOL := 9`), `scripts/map_checker.gd`, `tools/osm_convert.py` (`write_map`, `_zones`, `build`); regenerate `maps/suburb/`; test `tests/region_unit.gd`, `tests/suburb_unit.gd`, `tests/test_osm_convert.py`.

**Interfaces:**
- `map.json` of a lazy map: `"region": 16, "hash": "<64 hex>", "rev": 2, "zones": [{id, density, day, night}]` (no `rects`).
- Region file: `{chunks, large, zones}`; `zones` is 16 strings of 16 characters, row = chunk z, column = chunk x, each the index into `map.json` `zones` as a digit, `.` for none. Every region of the map has a file.
- `hash` = SHA-256 over, for `buildings.json` then each region file sorted by name: file name bytes then file bytes, then `map.json` without `hash` in its written form.
- `load_map` of a map with `hash` reads only `map.json` and `buildings.json`; `data_hash` is that `hash`.
- Unchanged: `plan(c)`, `request_plan`, `zone_at(x, z)`, `data_chunks()`, `large_buildings()`, all ids. `data_chunks()` and `large_buildings()` read every region (tools only); a large building listed in several regions appears once.
- Region maps without `hash` (test fixtures) keep today's loading.

- [ ] **Step 1:** Failing tests: `load_map` of a lazy fixture whose one region file is invalid JSON is `ok()`, and `plan` of a chunk in it reports the error; `plan` of chunks on each side of a region border gives the same large building ids as the eager load of the same data; `zone_at` returns the zone from the grid and `{}` for `.`; `large_buildings().size()` counts a shared one once.
- [ ] **Step 2:** Implement the loader. The region cache holds the chunks, large index and zone grid of a file together, `REGION_CACHE` entries, guarded by `_mutex`; `zone_at` may load a region on the main thread.
- [ ] **Step 3:** `map_checker.check` recomputes the hash and reports `map.json: hash does not match the files`; test that editing a region byte triggers it.
- [ ] **Step 4:** Converter writes the new format (test: two runs byte-identical, hash verifies). Regenerate `maps/suburb`, run `check_map.gd -- suburb` (0 problems).
- [ ] **Step 5:** `measure_map.gd -- suburb` within budget; full tests. Commit `Read map regions only when they are needed`.

### Task 3: Mirrored and new house templates

**Files:** modify `tools/suburb_templates.py`; test `tests/test_suburb_templates.py`.

**Interfaces:** Produces `mirror(t) -> template` (west and east swapped, front door stays on +z) and, in `TEMPLATES`, a `<name>_m` entry for every house-like template (`kind` in house, shack, rowhouse, apartment), plus at least 10 new house-like templates between 5x6 and 14x12, at least 3 of them two-storey, each with its own room layout.

- [ ] **Step 1:** Failing tests: `mirror(mirror(t)) == t` for all templates; a mirrored container and door land on the mirrored cell; at least 46 house-like entries in `TEMPLATES`.
- [ ] **Step 2:** Implement. Containers keep off walls (the file header's one-sided wall rule), also after mirroring.
- [ ] **Step 3:** Run the showroom, `check_map.gd -- showroom_suburb res://build`: 0 problems. Full tests. Commit `Add mirrored and new house templates`.

### Task 4: Vary the choice

**Files:** modify `tools/osm_convert.py` (`_candidates`); test `tests/test_osm_convert.py`.

**Interfaces:** `_candidates(catalog, fp, side)` keeps its signature. Among templates whose size misfit is within 2 m of the best one, the order is a fixed hash of `fp["id"]` and the name.

- [ ] **Step 1:** Failing tests: 200 footprints of 8x10 m with different ids pick at least 6 different first candidates; the same id twice picks the same; no first candidate misfits by more than 2 m over the best.
- [ ] **Step 2:** Implement, full tests. Commit `Vary the houses placed on similar lots`.

### Task 5: Build up empty streets

**Files:** modify `tools/osm_convert.py`; test `tests/test_osm_convert.py`.

**Interfaces:** Produces `infill(elements, footprints, size) -> [footprint]` (same dicts as `footprints()`, `kind` None, negative `id`s that depend only on the way id and lot number), appended before `place`. `build` reports `filled` in its stats; `--no-fill` turns it off.

Rules: lots every 12 m on both sides of `residential`, `living_street` and `unclassified` ways, set back 3 m, footprint 8 x 9 m; only where no mapped building is within 20 m of the lot centre; never inside an area with `landuse` other than `residential`, any `natural` area, an `amenity` ground, or within 8 m of water. Real buildings are placed first.

- [ ] **Step 1:** Failing tests, one per rule, plus: a street with no buildings gets lots on both sides; the same input gives the same ids.
- [ ] **Step 2:** Implement, full tests. Commit `Add houses along streets without mapped buildings`.

### Task 6: Regenerate, measure, release

**Files:** regenerate `maps/suburb/` (`rev` 3); modify `scripts/network.gd` (version), `README.md`, this file.

- [ ] **Step 1:** Regenerate; `check_map` 0 problems; `measure_map.gd`, `benchmark.gd -- suburb 20 2 drive`, `render_map.gd`. Record below: buildings, filled, templates in use, converter time and peak memory, check time and peak memory, load, memory, worst frame, APK size.
- [ ] **Step 2:** Fix anything over budget, or report why not.
- [ ] **Step 3:** Export the APK. Send the owner previews and APK and wait for the phone test.
- [ ] **Step 4:** `GAME_VERSION := "0.10.0"`, full tests, export, commit, push, PR, `v0.10.0` pre-release.

## Measurements

Filled in by Task 6.
