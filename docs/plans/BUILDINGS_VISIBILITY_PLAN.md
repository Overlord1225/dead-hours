# Buildings and Visibility Implementation Plan (0.13.0)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Darken the outside while indoors, keep buildings solid while outdoors, remove the lag at the start, and rebuild Villa Sampaguita with bigger houses farther apart.

**Architecture:** Visibility is client-side only. A new helper finds the local player's building, casts sight rays through its open outer doors, and draws one dark overlay with holes. The lag is moved behind a loading screen. The map comes from the existing converter with new templates and spacing.

**Tech Stack:** Godot 4.8 (mobile renderer), GDScript, Python map tools.

**Spec:** `docs/superpowers/specs/2026-12-30-buildings-visibility-design.md`

## Global constraints

- **No new tests and no test runs** (owner's decision: they test on the phone). Do not run `tests/run_all.ps1`. The only checks are the start check below and, in Task 4, the map checker.
- **Start check** (end of every task): `& $env:GODOT --headless --path . --script res://tools/benchmark.gd -- suburb 14 1`. It must reach its report with no `SCRIPT ERROR`. `GODOT` = `C:\Users\Christian Pila\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe`.
- Existing tests that will no longer match, left as they are: the fading checks in `tests/floors_game.gd` (Task 1); `tests/test_suburb_templates.py` and possibly stair checks in `tests/floors_unit.gd` (Task 3).
- Tasks 1 and 2 do not depend on 3 and 4. Task 4 needs Task 3.
- Never stage `project.godot`. Keep the two uncommitted `@warning_ignore` lines in `scripts/network.gd` uncommitted; stage only your own line there.
- `PROTOCOL` and the save version do not change. The City layout does not change.
- Commit trailer: `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`.

## Start lag: what was measured (PC, headless, new world on `suburb`, normal view distance)

| Step | Time | Where |
|---|---|---|
| Loading `world.tscn` and every script it preloads | 533 ms, one frozen frame | `menu.gd` `_start_local`, `_on_connected` |
| World `_ready`, of which `load_map` is 71 ms | 175 ms, one frozen frame | `world.gd` `_ready` |
| 25 chunks, one per frame, with the player already in the world | 46 ms in total, 4.1 ms worst | `world.gd` `_stream_one_chunk` |

- **Proven on PC:** about 0.7 s of freeze, then 25 building frames in a row. No frame over 12 ms in the 10 s after that. The path grids cost 2.4 ms.
- **Likely on the phone:** the owner feels the 25 chunk frames after the world appears, since the same work is several times slower there. First use of materials may add to it. Headless draws nothing, so neither is proven.

---

### Task 1: Visibility

**Files:** Create `scripts/indoor_view.gd`, `scripts/indoor_dark.gdshader`. Modify `scripts/world.gd` (`_update_roofs`, `_hides`, `_fade_walls`), `scripts/chunk_builder.gd` (`_viewed` and its callers), `scripts/wall.gd`, `scripts/door.gd`, `scripts/character_model.gd`, `scripts/zombie.gd`, `scripts/player.gd`, `scripts/corpse.gd`.

**Interfaces**
- `world.building_at(pos: Vector3) -> Rect2`: the whole footprint of the building around `pos`, from the `rect` meta of group `roofs` with its 0.3 growth taken off; empty when outdoors.
- `world.can_see(pos: Vector3) -> bool`: true while the local player is outdoors or missing. Indoors, true if `pos` is in the same building, else what `indoor_view.sees(pos)` says.
- `indoor_view.gd` (Node3D, child of the world, not made on a dedicated server): `update(delta, player, building: Rect2, floor: int)`, `sees(pos: Vector3) -> bool`.
- `wall.gd` and `door.gd`: `set_cut(on: bool)` and `var cut` replace `set_faded`, `faded`, `FADE_ALPHA` and the faded material.
- `character_model.set_silhouette(on: bool)`.
- Each entry of a chunk's `view` gains `"full": Rect2` (the building's `b["full"]`).

**Constants:** `CUT_H 0.5`, `DARK_ALPHA 0.9`, `DARK_FADE 0.2` s, `SIGHT_BINS 256`, `SIGHT_RANGE 25.0` m, `SIGHT_EVERY 0.1` s, `SIGHT_EYE 1.4` m, `MAX_RAYS 128` per update.

- [ ] **Wall cutting.** Indoors, on the player's floor and in the player's building only, cut the outer walls and doors on the +x and +z edges of `full` (the camera looks from +x +z). Also cut interior walls that `_hides` says cover the player, keeping its slack. Cutting scales and lowers the mesh (door leaf and planks too) to `CUT_H`; the collision shape stays whole. Keep the "apply only changes" bookkeeping, and restore everything on leaving.
- [ ] **Outdoors stays solid.** Roofs and upper storeys hide only for the building the player is in. Remove the camera-side rule outdoors, and all fading.
- [ ] **Neighbours while indoors.** A building that would cover the lit area hides its roof and upper storeys, and cuts its ground walls. It lies in the dark, so nothing inside may be lit there. The City needs this most, with buildings 3 m apart.
- [ ] **Dark overlay.** One 120 m plane at y = 0 that follows the player. Shader: unshaded, `depth_test_disabled`, `fog_disabled`, highest render priority. No depth texture and no extra pass, because both are slow on phones. A fragment at world (x, z) is clear in two cases, else black at `DARK_ALPHA`:
  - It is inside the convex hull of `full` (grown by half a wall) and the same rect moved by (-h, -h), with h = floor height + `WALL_H`. At this camera angle a point h metres up covers the ground h metres towards -x and -z.
  - On the ground floor, its distance from the player is within the sight distance for its angle, read from a 256 x 1 `FORMAT_RF` texture with soft edges.
- [ ] **Sight through doors.** Every `SIGHT_EVERY`, and at once when a door changes, clear all bins to 0. Then cast rays only in the bins that an open outer door of this building covers, nearest door first, from `SIGHT_EYE` above the floor. Only bodies in group `barriers` stop a ray; exclude others and continue, at most 4 times. A shut door blocks, a barricaded one too. Fences (1.2 m) do not. Upstairs there is no view out.
- [ ] **Who shows.** `zombie.gd`, `player.gd` (others only) and `corpse.gd` add `and world.can_see(position)` to their `visible` line. `world.gd` does the same for ground items and built objects. Names and speech bubbles vanish with their owner. The local player's own name and bubble get a render priority above the overlay. Host logic, zombie senses and sounds do not change.
- [ ] **Silhouette.** `set_silhouette` puts one shared `material_overlay` on the body meshes: unshaded flat colour, transparent queue, `depth_test = DEPTH_TEST_INVERTED`. Every 0.1 s, turn it on for a character only if the local player is outdoors, the character is outdoors too, and a building covers it (`GEOM.in_view` with the building's full height). Never for someone inside a building, since that would reveal the interior.
- [ ] Search for `faded`, `FADE_` and `set_faded` in `scripts/`: no hits. Start check, then commit `Darken the outside while indoors and keep buildings solid outdoors`.

### Task 2: Start lag

**Files:** Modify `scripts/menu.gd`, `scripts/world.gd`, `scripts/player.gd`. Create `scripts/loading_screen.gd`.

**Interfaces:** `menu._enter_world()` replaces both `change_scene_to_file` calls; `world.loading: bool`; `loading_screen.gd` (CanvasLayer above the HUD): `set_progress(share: float)`, `finish()`.

**Constants:** `LOAD_BUDGET_USEC 25000` per frame, `SETTLE_FRAMES 10`, `LOADING_MAX 15.0` s.

- [ ] The menu asks for `world.tscn` with `ResourceLoader.load_threaded_request` once it is on screen. `_enter_world()` shows "Loading...", waits two frames so that it is drawn, takes the scene with `load_threaded_get` and changes to it. If the request failed, fall back to `change_scene_to_file`.
- [ ] The world starts with `loading = true` and the loading screen up. While loading, build ready chunks until `LOAD_BUDGET_USEC` is used instead of one per frame. Finish when `_wanted` is empty after at least one `_update_chunks` and `SETTLE_FRAMES` more frames have been drawn, so first-use costs stay hidden. `LOADING_MAX` ends it in any case.
- [ ] While loading, the local player takes no movement or action input and cannot be hurt, and the zombie `_spawn_timer` waits. Both end with `loading`. In multiplayer only the joining player's own input waits; the host's world never pauses for a client.
- [ ] A dedicated server starts with `loading = false` and makes no loading screen.
- [ ] After loading, streaming stays at one chunk per frame.
- [ ] Start check: "new world ready" stays under 3000 ms. Commit `Hide the start of a world behind a loading screen`.

### Task 3: Larger templates and furniture

**Files:** Modify `tools/suburb_templates.py`, `scripts/container.gd`, `scripts/map_data.gd` (`_check_stairs`, header comment), `scripts/chunk_builder.gd` (`_build_storey`). Do not touch `tools/city_templates.py`: the City uses it.

**Now:** houses are 6 x 6 to 14 x 12 with many 4 m rooms, and two-storey ones start at 9 x 10.

- [ ] **Furniture that is only furniture:** kinds `table` 1.4 x 0.75 x 0.8, `sofa` 1.8 x 0.8 x 0.8, `chair` 0.5 x 0.9 x 0.5, `toilet` 0.5 x 0.8 x 0.7, `tv` 1.2 x 1.0 x 0.4 (x, height, z) in `SIZES` and `COLORS` of `container.gd`, and in `SIZES` of the Python file. They use table `""`, are not in group `interactables`, and cannot hold keys. Check every use of `containers` in `world.gd` and `vehicle_spawn.gd` for that.
- [ ] **Houses:** in the suburb's catalogue, replace every `house`, `rowhouse` and `apartment` template, City ones included. Aim for 12 layouts plus their mirrors:

| Group | Count | Size | Rooms |
|---|---|---|---|
| Small, one storey | 3 | 10 x 11 to 12 x 12 | living with kitchen, bedroom, bathroom |
| Typical, one storey | 4 | 13 x 13 to 15 x 14 | living, kitchen, 1-2 bedrooms, bathroom |
| Two storeys | 3 | 14 x 14 to 16 x 15 | the same below, 2 bedrooms and bathroom above |
| Rowhouse, apartment | 2 | 10 x 14, 20 x 16 | one home; four homes on one floor |

- [ ] **Rules for rooms:** the short side is at least 5 m, a bathroom at least 3 m. Each room has 3-6 pieces (a bathroom 2-3) with a clear way from every door. Shacks grow to 7 x 7 and 8 x 6, one room each.
- [ ] **Loot:** at most 6 searchable pieces per house, so that bigger houses do not mean much more loot.
- [ ] **Other buildings:** scale stores, clinic, police station, barangay hall, church, schools, hospital and farmhouse by about 1.3 in the suburb's catalogue, with no room under 5 m except storerooms and bathrooms (3 m). The mall, halls, gas stations and waiting shed stay.
- [ ] **Stairs against an outer wall:** `_check_stairs` accepts a flight whose long side lies on an outer wall (gap 0) or is at least `STAIR_MARGIN` from it. Its two ends keep the margin. The slab hole then reaches the edge, so `_build_storey` adds a slab strip under the wall there, else a groove shows from outside. Two-storey houses use gap 0.
- [ ] Run `python tools/suburb_templates.py`, then `check_map.gd -- showroom_suburb res://build`: 0 problems. This is a tool check of the map data in all four facings and catches mistakes before the long build.
- [ ] Start check, then commit `Add bigger houses with real rooms and furniture`.

### Task 4: Spacing, rebuild and version 0.13.0

**Files:** Modify `tools/osm_convert.py`, `maps/suburb/*` (generated), `scripts/network.gd` (`GAME_VERSION` only), `ROADMAP.md`.

**Constants in `osm_convert.py`:** `SPACING` 3 to 6, `MOVE` 3 to 6, `YARD_DEPTHS` (6, 5, 4, 3) to (8, 7, 6, 5, 4), `TWO_STOREY_SHARE` stays 30, `REV` 5 to 6 (old suburb saves then start a new world).

- [ ] Two-storey candidates must still fit the footprint within `MOVE`. The extra distance must not put a house on a road, which `fits` already refuses.
- [ ] Build with `python tools/osm_convert.py`, using the cache in `build/osm`. Note the printed counts: kept, dropped by reason, large entries, yards.
- [ ] Expect 50,000-60,000 buildings. Fewer is accepted: report the number and do not shrink houses to reach it. If more are kept, leave them.
- [ ] `check_map.gd -- suburb`: 0 problems. Fix the converter or templates and rebuild; never edit the map files by hand.
- [ ] Run `tools/benchmark.gd -- suburb 14 2 drive` and `tools/measure_map.gd` for `suburb`. Report `load_map` (budget 150 ms), new world ready (3000 ms), worst frame (100 ms), map memory (20 MB, may grow with a reason) and folder size. Most 14 m houses cross a chunk border and become large entries, so watch `load_map` and memory. If over budget, report it with the cause before changing the design.
- [ ] Set `GAME_VERSION` to `0.13.0` and update the status line in `ROADMAP.md`. Commit `Rebuild Villa Sampaguita with bigger buildings, version 0.13.0`.

The coordinator exports the APK and publishes the release after Task 4.

## For the owner's phone test

- Indoors: the outside is dark, open doors give a view, zombies out of sight do not show, near walls are knee high.
- Outdoors: no interior is ever visible through a wall or roof; hidden characters show as a silhouette.
- Start: loading screen, then no stutter. If it still stutters, note how many seconds after the loading screen.
- New houses: room size, furniture, stairs, yards. A quick look at the City too.
