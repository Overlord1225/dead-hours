# Phase 10, plan 2 of 3: upper floors

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task by task. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Buildings can have up to 3 storeys, joined by stairs that players and zombies walk, with separate rooms behind doors.

**Architecture:** A floor is a height: floor `f` is at `y = f * 2.8`. Position is already replicated and saved in 3D, so no new network or save field is needed for players, and physics keeps floors apart by itself. Stairs are enclosed flights, so the height on a flight is a pure function of the position. Pathfinding uses one 2D grid per floor, joined at the flights.

**Tech Stack:** Godot 4.8, GDScript.

**Spec:** `PHASE10_PLAN.md`, "Engine work".

## Global Constraints

- Up to 3 storeys: ground plus two.
- Stairs are walked, with no button and no loading.
- The floors above the local player are hidden, as roofs are now.
- Every player, zombie, container, door and dropped item has a floor. Sight, hits, loot reach and speech bubbles only work on the same floor. Noise carries between floors. Chat reaches everyone.
- Zombies follow players up and down the stairs.
- No jumping or falling from windows.
- Vehicles stay on the ground floor. Building and placing objects is ground floor only.
- Saves keep the floor. The network protocol number goes up (6 to 7).
- The City and Town data files do not change, and their building, door and container ids stay the same. Exception: the walls of the City templates `house_concrete` and `house_duplex`, which jammed players.
- Upper floors are divided into rooms (hall, bedrooms, bathroom and so on) with doors that open, close, can be barricaded and can be bashed, as outer doors do. Layouts are our own.
- Zombies do not spawn upstairs; they only walk up.
- Every task ends with `powershell -File tests/run_all.ps1` printing `ALL TESTS PASSED` (set `GODOT` to the Windows path of the Godot exe). `reload client finished with no failure` is intermittent: rerun `tests/run_city_drive.ps1` alone before treating it as a break.
- Commits end with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`. Never stage `project.godot`.

## Review Focus

1. A player saves or disconnects half way up the stairs, or upstairs: they come back at the same height (Task 3).
2. A saved upstairs position where the building no longer has that floor: the player is put on the ground, not left in the air (Task 3).
3. Walking into the side or the wrong end of a flight, on either floor: blocked, never a jump up or down (Task 3).
4. A fight on the stairs: a zombie half a flight away can be hit and can bite; one a full floor away cannot (Task 6).
5. A zombie that is already on the stairs when its target changes floor: it turns round or carries on, it does not stick to a side wall (Task 7).

## Shared definitions

**Template keys** (all optional; everything is relative to the building origin):

- `"floors": [{"rooms": [...], "walls": [...], "containers": [...]}]`: storeys 1 and 2, same shapes as the ground keys. At most 2 entries. Outer walls are automatic. `partition` is ground only.
- `"stairs": [{"at": [x, z], "dir": "n"|"s"|"e"|"w", "floor": 0|1}]`: a flight from `floor` to `floor + 1`. `dir` points uphill. The footprint is a `Rect2i` 3 m across and 5 m along `dir`, min corner `at`.

- `"room_doors": [{"at": [x, z], "axis": "h"|"v"}]`, on the ground keys and inside each `floors` entry: a door in an interior wall. `at` is the middle of a 2 m gap; `h` is a wall running along x, `v` along z. Both gap cells must be free and the wall must continue on both sides of them.

**A flight** has a wall along both long sides on both of its floors, a wall across the high end on the lower floor, and a wall across the low end on the upper floor. Flights in one building never share cells, and a flight is at least 2 m from every outer wall. No two parallel walls of a floor (flight, interior, partition or outer) may run 1 m apart over an overlapping stretch: walls are 0.3 thick, so that leaves 0.7 m, the width of the player, who jams there. Nor may a wall end 1 m short of another wall on its own line (a stub in a doorway): openings are 2 m. The loader rejects such templates as "narrow".

---

### Task 1: Floor data

**Files:** modify `scripts/map_data.gd`, `scripts/building_geometry.gd`; create `tests/floors_unit.gd`; modify `tests/run_all.ps1` (same block shape as the others, success line `floors unit done: 0 failure`).

**Interfaces (produces):**

- In `building_geometry.gd`:
  - `const STOREY := 2.8`
  - `floor_of(y: float) -> int` (nearest floor, 0 to 2)
  - `same_level(a: float, b: float) -> bool` (`absf(a - b) < STOREY * 0.5`)
  - `stair_walls(stair: Dictionary) -> Dictionary` (`{floor: [[Vector2i, Vector2i]]}` for both floors)
  - `stair_ends(stair: Dictionary) -> Dictionary` (`{"bottom": Vector2, "top": Vector2}`: centre of the cell just beyond the low end, and beyond the high end, on the centre line)
  - `height_at(stairs: Array, pos: Vector3) -> float`
  - `slab_rects(floor_rect: Rect2i, holes: Array) -> Array` (non-overlapping `Rect2i`s covering the floor minus the holes)
- A plan building adds `"storeys": int`, `"stairs": [{"rect": Rect2i, "dir": String, "floor": int}]` and `"upper": [{"floor": int, "rooms": [...], "segments": [[Vector2i, Vector2i]]}]`. An upper `segments` list is complete: outer walls, interior walls and flight walls. Ground flight walls go into the existing ground walls.
- A plan building adds `"room_doors": [{"id": String, "pos": Vector2i, "axis": String, "floor": int}]`, ids `door_id + "_r<floor>_<n>"`. `doors` stays the outer doors only. A large building's piece holds the room doors whose `pos` is in its chunk.
- A plan container adds `"floor": int`. Upper containers are numbered after the ground containers and pumps.
- A large building's pieces carry `upper` segments clipped like the ground ones, upper rooms clipped to the chunk, and every flight whose footprint touches the chunk.

`height_at` is the one rule the tests do not fully determine:

```gdscript
static func height_at(stairs: Array, pos: Vector3) -> float:
	for s in stairs:
		var r := Rect2(s["rect"])
		if not r.has_point(Vector2(pos.x, pos.z)):
			continue
		var t := 0.0  # 0 at the low end, 1 at the high end
		match s["dir"]:
			"n": t = (r.end.y - pos.z) / r.size.y
			"s": t = (pos.z - r.position.y) / r.size.y
			"w": t = (r.end.x - pos.x) / r.size.x
			"e": t = (pos.x - r.position.x) / r.size.x
		var h: float = (int(s["floor"]) + t) * STOREY
		if absf(h - pos.y) <= STOREY * 0.6:  # else this flight is on another floor
			return h
	return floor_of(pos.y) * STOREY
```

- [ ] **Step 1: Write the failing test.** Template `house2`: size 12 x 10, `door_x` 6, one ground container at (10, 8), `stairs` `[{"at": [2, 2], "dir": "n", "floor": 0}]`, one upper floor with a room and containers at (10, 2) and (10, 8). Placed at (6, 10). Checks:
  - `storeys` is 2; the flight rect is `Rect2i(8, 12, 3, 5)`; `stair_ends` gives bottom (9.5, 17.5) and top (9.5, 11.5).
  - `height_at` gives 1.4 at (9.5, 1.4, 14.5); 0.0 at (9.5, 0.0, 17.5); 2.8 at (9.5, 2.8, 11.5); 2.8 at (12.0, 2.8, 14.0); 0.0 at (9.5, 0.0, 11.0).
  - Ground wall cells contain (8, 14), (11, 14) and (9, 12), not (9, 17). Upper segment cells contain (8, 14), (11, 14) and (9, 17), not (9, 12).
  - The ground container keeps id `c_0_0_0` with `floor` 0; the upper ones are `c_0_0_1` and `c_0_0_2` with `floor` 1.
  - `slab_rects` of the building with the flight hole covers 120 - 15 cells with no overlap.
  - The same template as a `large` entry across a chunk border: the union of the pieces' upper segment cells equals the whole building's, with no duplicates.
  - With upper walls `[[7,0,7,1],[7,3,7,6],[7,8,7,10],[7,5,12,5]]` and `room_doors` at (7, 2) and (7, 7), both `v`: two room doors at (13, 12) and (13, 17) on floor 1 with different ids, and no upper wall cell in either gap.
  - A load error containing `door` for a room door on a wall, one with no wall beside its gap, and a bad `axis`.
  - Load errors containing `stair` or `floor`: three upper floors; an upper floor with no flight up to it; a flight with `floor` 1 and only one upper floor; a bad `dir`; a footprint closer than 2 m to an outer wall; two flights sharing cells.
- [ ] **Step 2:** Run `godot --headless --path . --script res://tests/floors_unit.gd`. Expected: FAIL.
- [ ] **Step 3: Implement** to the interfaces above. Bad input is reported with `_fail`, never a script error.
- [ ] **Step 4:** Add the test to `tests/run_all.ps1`, run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5:** Commit `Read storeys and stairs from building templates`.

### Task 2: Build and hide the floors

**Files:** modify `scripts/chunk_builder.gd`, `scripts/world.gd` (`_load_chunk`, `_update_roofs`), `tests/floors_unit.gd`; create `maps/lab/map.json`, `maps/lab/buildings.json`, `maps/lab/chunks/*.json`.

**Interfaces:**
- Consumes: Task 1.
- Produces: chunk meta `"stairs"` (Array of plan flights) and `"upper"` (`{floor: {"open": [Rect2i], "solid": [Vector2i]}}`, floor area and blocked cells of that floor in this chunk). The builder signature gains these two output parameters. Room doors are `door.gd` nodes at `y = floor * 2.8`, rotated for `v`, with weighted cells on their own floor (`"upper"` gains `"weighted": [Vector2i]`). Each upper storey of a building piece is one `Node3D` in group `storeys` with meta `floor: int` and `rect: Rect2` (the full building, grown 0.3); its walls, floor slab, containers and light are its children. `world.local_floor() -> int`.

- [ ] **Step 1: Write the failing test.** Build the `house2` chunk with the stub world from `tests/large_building_unit.gd`. Checks: one `storeys` node with `floor` 1; its walls sit at `y = 2.8 + 1.2`; the upper containers and both room doors are under it at `y = 2.8`; no floor slab covers the flight footprint; the roof is at `y = 2.8 + 2.4 + 0.1`; a one-storey building has its roof at 2.5 and no `storeys` node.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3: Implement.** The slab is 0.4 m thick with its top at `f * 2.8`, built from `GEOM.slab_rects`, reaching 0.15 past the outer walls' centre lines so no groove is left round a storey. Draw a flight as steps whose tops lie on the walk line (step `i` of 10 tops out at `(i + 0.5) * 0.28` above its floor), outside the storey node of its upper floor. In `_update_roofs`, a storey is hidden when the local player is inside its `rect` and `floor > local_floor()`.
- [ ] **Step 4: Make the lab map:** 4 x 4 chunks, a road, one spawn point, one two-storey house built from `house2` with loot tables set and its upper floor split into a hall, a bedroom and a bathroom (the walls and room doors of Task 1's test), one large two-storey hall crossing a chunk border, one three-storey building. Run `godot --headless --path . --script res://tools/check_map.gd -- lab`. Expected: no problems (upper floors are checked from Task 5).
- [ ] **Step 5:** Run all tests. Expected: `ALL TESTS PASSED`. Commit `Build upper floors and hide the ones above`.

### Task 3: Walk the stairs

**Files:** modify `scripts/world.gd`, `scripts/player.gd`, `scripts/zombie.gd`; create `tests/floors_game.gd`; modify `tests/run_all.ps1` (success line `floors game done: 0 failure`).

**Interfaces:**
- Consumes: chunk meta `"stairs"`, `"upper"`.
- Produces: `world.height_at(pos: Vector3) -> float`: `GEOM.height_at` over the flights of loaded chunks, then 0.0 if the result is above ground, the chunk at `pos` is loaded and it has no floor area there.

- [ ] **Step 1: Write the failing test.** Load the world on map `lab` as `tests/smoke.gd` does. Drive the local player by setting its touch move vector. Checks:
  - Walking from the bottom end up the flight ends at `y` 2.8 (within 0.05); walking back ends at 0.
  - Walking into a flight side or the high end on the ground, and into the low end upstairs, leaves `y` unchanged and the player outside the footprint.
  - `to_save` then `load_save` upstairs, and half way up, gives the same `y`.
  - A position at `y` 2.8 where no building stands comes down to 0 once the chunk is loaded.
  - With the player upstairs, a zombie node on the ground floor is visible; with the player on the ground, a zombie upstairs is not.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3: Implement.** Replace `position.y = 0.0` in `player.gd` and `zombie.gd` with `world.height_at(position)`. `load_save` keeps the saved `y`, clamped to 0..5.6. Players, zombies and ground items more than half a storey above the local player are not drawn; speech bubbles show only on the same level.
- [ ] **Step 4:** Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5:** Commit `Walk up and down stairs`.

### Task 4: Frame rate check on a phone (owner)

**Files:** none committed.

- [ ] **Step 1:** Set `GameState.map_name` to `lab` without committing, export `build/dead-hours-lab.apk` (`godot --headless --path . --export-debug Android build/dead-hours-lab.apk`), then revert that line.
- [ ] **Step 2:** **Stop and ask the owner** to install it, walk the stairs in all three buildings, and report frame rate and how the floors look. Do not start Task 5 before the answer. If it is too slow, fix that first (lights per storey are the first suspect).

### Task 5: Checker for upper floors

**Files:** modify `scripts/map_checker.gd`, `tests/floors_unit.gd`.

**Interfaces:** consumes `upper`, `stairs`, container `floor`.

- [ ] **Step 1: Write the failing test.** `MapChecker.check` returns nothing for `house2`, and one problem containing `floor` or `stair` for each of: an upper container walled in; an upper container on a wall; a container on the bottom or top cell of a flight, or inside its footprint; an upper wall across the top cell of a flight; a room with no door or gap into it.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3: Implement.** Room door gaps are walkable, and the cell on each side of a room door must be reached. The grid gets 3 layers; upper layers start solid and open only inside upper floor areas. The flood crosses between layers only from a flight's bottom cell to its top cell and back. The one-container-per-cell rule is per floor.
- [ ] **Step 4:** Run all tests, then `check_map.gd -- lab` and `-- city`. Expected: `ALL TESTS PASSED`, no problems.
- [ ] **Step 5:** Commit `Check that upper floors can be reached`.

### Task 6: Same-floor rules

**Files:** modify `scripts/player.gd`, `scripts/zombie.gd`, `scripts/world.gd`, `scripts/vehicle.gd` (run-over hits), `scripts/network.gd`, `tests/floors_game.gd`.

**Interfaces:** consumes `GEOM.same_level`, `GEOM.floor_of`. Produces `container_meta[id]["floor"]`, and bed entries `{id, x, z, floor}` (an old save without `floor` means 0). `Net.PROTOCOL` is 7.

- [ ] **Step 1: Write the failing test.** With targets placed at the same x and z on another floor:
  - A zombie does not see or bite the player; melee and a shot do not hit it. Half a flight apart, all of these still work.
  - The USE target, crafting station and barricade door ignore the other floor, including a room door directly above an outer door.
  - An item dropped and a death bag made upstairs are at `y` 2.8, on the client and after save and load.
  - Claiming an upstairs bed and respawning wakes the player at `y` 2.8.
  - Placing a wall, crate or crop upstairs shows `Only on the ground floor` and keeps the item; the host also refuses `request_place` with `pos.y > 0.1`.
  - A noise downstairs is heard by a zombie upstairs.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3: Implement.** Dropped items and bags snap to `floor_of(y) * 2.8` instead of 0.
- [ ] **Step 4:** Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5:** Commit `Keep sight, hits and reach to one floor`.

### Task 7: Zombies follow

**Files:** modify `scripts/world.gd` (grids, `find_path`, `is_solid_cell`), `scripts/zombie.gd`, `tests/floors_game.gd`.

**Interfaces:**
- Consumes: chunk meta `"upper"`, `"stairs"`, `GEOM.stair_ends`.
- Produces: `_grids[id]["astar"]` is an Array of 3 `AStarGrid2D`; `is_solid_cell(cell: Vector2i, floor: int = 0) -> bool`; `find_path(from: Vector3, to: Vector3) -> Array` takes the floors from `y`.

- [ ] **Step 1: Write the failing test.**
  - A zombie outside the front door with the player upstairs, told the player's position with `hear`, reaches `y` 2.8 and gets within 1.5 m within 30 s of physics time.
  - The same from upstairs down to the ground, and from ground to the third storey.
  - With the zombie half way up and the player back on the ground, it reaches the player.
  - A zombie upstairs bashes a closed room door open and reaches the player behind it.
  - Unloading and reloading the chunk leaves the upper grid as before.
- [ ] **Step 2:** Run it. Expected: FAIL.
- [ ] **Step 3: Implement.** Upper grids start fully solid; loading a chunk opens its `open` rects and then sets its `solid` cells. For different floors, path on the current grid to the flight end that leads towards the target floor (the flight with the smallest walk from `from` plus walk to `to`), cross to the other end, and repeat. A path that starts inside a footprint first goes to the end it needs. A zombie steers straight at a goal only when it is within 3 m and on the same level.
- [ ] **Step 4:** Run all tests. Expected: `ALL TESTS PASSED`.
- [ ] **Step 5:** Commit `Let zombies follow players up the stairs`.
