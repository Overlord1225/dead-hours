# Phase 5 plan: map system and the City map

Goal (from ROADMAP): walk across the whole City map at a stable frame rate, and the map checker passes.

## What exists now (and must be replaced)

- `scripts/world_gen.gd`: seeded procedural town, 8x8 cells of 24 m. Returns `plan(seed, cell)` and `vehicles(seed)`.
- `scripts/world.gd` uses it in: `_update_chunks`, `_load_chunk`, `_build_roads`, `_build_building`, `_build_container`, `_build_tree`, `_setup_astar` (fixed region sized to the town), `_init_vehicles`, and `_build_ground` (a 400 m plane).
- Door, container and vehicle ids are derived from cell coordinates (`d_x_z`, `c_x_z_i`, `v_x_z`). Saves and the network key on them.
- `GameState.world_seed` is sent in the join handshake. With fixed maps it becomes a map name plus a data hash.

## Design decisions

1. **Chunk = 32 m** (as in the roadmap), not 24 m. Chunk key stays `Vector2i`.
2. **Map data is JSON under `maps/<name>/`**, loaded by a new `scripts/map_data.gd`:
   - `map.json`: name, size in chunks, spawn points, zones, road network, river and bridge polylines, `data_version`.
   - `chunks/<x>_<z>.json`: roads, buildings (template id, position, rotation), props, containers, vehicle spawns, zone id. A missing file means empty terrain.
   - `buildings/<id>.json`: templates (floor plan, rooms, doors, windows, container slots, loot tags, door side, footprint).
   - `props.json`: prop catalog (id, size, solid, mesh recipe).
3. **IDs become stable and map-based**: `d_<chunk>_<n>`, `c_<chunk>_<n>`, `v_<chunk>_<n>`, with `n` fixed by the data file order. Old saves from the procedural world are not migrated; a save stores the map name and refuses to load on a different map.
4. **Handshake**: the client sends the map name and a hash of `map.json` plus all chunk files. A mismatch gives the same "wrong version" refusal path as the protocol check. `PROTOCOL` bumps.
5. **Pathfinding does not scale**: a 1500 x 1500 `AStarGrid2D` is 2.25 M cells, too much memory for a phone and a slow `update()`. Change to a sliding grid: one `AStarGrid2D` per loaded chunk neighborhood, rebuilt around the players (server only; clients do not path). Zombies far from any player already sleep, so they need no path.
6. **Rendering budget**: all buildings in a chunk merge into one `ArrayMesh` per material (walls, floors, roofs) instead of one node per wall. Collision uses one `StaticBody3D` per chunk with merged boxes. Doors and containers stay as nodes because they carry state. Load radius stays a setting; chunk load is capped to 1 per frame on mobile.
7. **Ground**: one tile mesh per chunk (grass, asphalt, water), replacing the 400 m plane. The river is a water tile mesh plus a no-walk region. Bridges are walkable boxes over it. Players that fall in water are blocked at the bank (swimming is not in scope).
8. **Building catalog moves forward only as far as needed**: Phase 5 ships the templates the City needs (below). The full loot-table work stays in Phase 6.

## Work breakdown

Each step ends with tests passing (`tests/run_all.ps1`) and a commit.

### 5.1 Map format and loader
- `scripts/map_data.gd`: load and validate `map.json`, chunks, templates, props; expose `chunk(c)`, `template(id)`, `spawn_points()`, `zone_at(pos)`, `hash()`.
- `scripts/chunk_builder.gd`: build a chunk node from data (merged meshes, collision, doors, containers, vehicle spawns, trees and props). Moves the `_build_*` code out of `world.gd`.
- Replace `world_gen.gd` in `world.gd`; delete it. Keep a tiny test map `maps/test/` (3x3 chunks) so every existing test still runs without the big map.
- Tests: unit test for loader and validation errors; existing smoke, ui, multiplayer and server tests run on `maps/test/`.

### 5.2 Streaming and pathfinding
- Chunk streaming for a map of arbitrary size, bounded to the map rectangle, with the per-frame load cap.
- Sliding pathfinding grid for the host.
- Server handshake with map name and hash; `SERVER.md` and the server config get a `map` entry (default `city`).
- Tests: join with wrong map hash is refused; zombie path works across chunk borders.

### 5.3 Map checker (`tools/check_map.gd`, headless)
Exit code 1 and a readable list on any of:
- building footprints overlapping each other, props, roads or water
- a building with no door, or a door whose outside cell is not reachable from the road network (flood fill on a 1 m grid)
- spawn points inside walls, water or buildings, or not connected to the road graph
- containers outside their building, or two containers on one cell
- a chunk referenced by `map.json` but missing, or a road gap at a chunk edge where roads must continue
- zones that overlap or have no spawn cells
- connectivity: every district reachable from every other over roads, sidewalks and bridges
- Test: a deliberately broken map fixture fails each rule with the expected message.

### 5.4 Preview renderer (`tools/render_map.gd`)
- Writes a top-down PNG of the full map (1 px = 1 m, so 1500 x 1500) plus district crops (500 x 500, 2 px per m), with roads, water, buildings colored by type, doors, spawn points, zone outlines and a grid with chunk labels.
- Run headless; output to `build/maps/city/*.png`. These are what you review, since I cannot see the game.

### 5.5 Building templates for the City
Authored as JSON by a small generator script `tools/author_city.gd` (so edits are reproducible and re-checked), covering: informal house (shack), concrete house, row house, sari-sari store, apartment block, market stall row, grocery store, church, school building, hospital, police station, port warehouse, barangay hall, gas station. Pharmacy, hardware store, supermarket, restaurant and the remaining Phase 6 types come in Phase 6; the City uses placeholders for those slots (a generic shop template) until then.

### 5.6 The City map (about 1.5 km x 1.5 km, 47 x 47 chunks)
Fictional name, proposed: **Bayanihan Bay**. Layout by district, authored in `tools/author_city.gd` from rectangles, road polylines and rules, then reviewed with the preview PNGs:

| District | Content |
|---|---|
| Central business district | Grid roads, apartment blocks and shops, a plaza |
| Market district | Dense stall rows, narrow roads, sari-sari stores, a church with plaza |
| Informal housing | Shacks on 1.5 m alleys, a maze of dead ends, a school nearby |
| Port | Warehouses, container stacks as props, a quay, parked trucks |
| Civic | Hospital, police station, barangay hall |
| River | Splits the city; 4 to 5 bridges; a highway bridge on the main road |
| Highway | A ring or cross road with car wrecks and roadblocks |
| Outskirts | Fields, scattered houses and trees, fence boundary |

Vehicles: parked cars on roads, wrecks on the highway, gas stations with fuel tanks (refill rule arrives with Phase 6/8).

### 5.7 Zombie zones and spawning
- Each zone: id, polygon (or rectangle list), target population, density by time of day, and spawn rules.
- Server spawns into zones that are below target, only outside any player's view (distance and line-of-sight check), at most N per tick, capped by the global zombie cap (80 on mobile).
- Despawn is not random: zombies far from players sleep (no tick); cap enforced by despawning the farthest sleeping ones.
- Tests: zone fills toward its target, never spawns within view distance of a player, respects the global cap.

### 5.8 Performance and phone pass
- Headless benchmark: load every chunk once, record time and memory; walk a scripted route across the map and log frame time on desktop.
- APK build; you walk the map on your phone and report frame rate and stutters. I tune load radius, merge settings and zombie cap from that.

## Order and sizes

| Step | Size | Risk |
|---|---|---|
| 5.1 loader + chunk builder | large (refactors `world.gd`) | medium: the ID changes touch save, network and tests |
| 5.2 streaming + pathfinding + handshake | medium | medium: the sliding A* |
| 5.3 checker | medium | low |
| 5.4 renderer | small | low |
| 5.5 templates | medium | low |
| 5.6 City map | large | high: quality depends on review loops with you |
| 5.7 zones | medium | low |
| 5.8 perf | small, then iterative | medium: needs your phone |

I would do 5.1 to 5.4 first (the machinery, with `maps/test/`), then 5.5 and 5.6 together district by district, sending you PNGs after each district so you can say what looks wrong before I build the next one.

## Decisions (confirmed)

1. City name: Bayanihan Bay.
2. Full 1.5 km x 1.5 km map, kept playable by streaming: only what is near the player exists in the scene (see below). Authoring still goes district by district.
3. Old procedural town: removed.
4. Old saves: dropped.

## Streaming and culling ("only show what is needed")

- **Chunk streaming**: only chunks within the load radius have nodes. Others exist only as data. Load/unload is incremental (one chunk per frame max), and chunk data is parsed on a worker thread so the main thread only builds nodes.
- **Hysteresis**: unload radius is larger than load radius, so walking back and forth on a border does not thrash.
- **Distance LOD**: near chunks get full detail (doors, containers, props, interior lights). Far ring chunks get a simplified mesh only: merged walls and roofs, no props, no lights, no collision. Beyond that, nothing.
- **Fog and camera far plane** hide the edge of the loaded area. Ties to the existing `Settings.load_radius()`.
- **Interiors**: roofs and interior lights only exist for chunks in the near ring; interior containers only exist when the chunk is near.
- **Server side**: the server loads chunks around every player. Zombies, containers and doors outside all players' radii are frozen data, not nodes. Zombie ticking is distance-gated (far = asleep).
- **Clients** only receive state for entities within their own radius (interest filtering), so network traffic does not grow with map size.
- **Frame budget**: merged meshes per chunk, one collision body per chunk, shared materials, a hard cap on draw calls checked in the 5.8 benchmark.

## Out of scope for Phase 5

Interiors beyond simple room layouts and container slots, the full building list, loot refill, vehicles' new behavior, weather, swimming, destructible buildings.
