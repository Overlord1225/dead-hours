# Worlds that survive map updates (approved and built 2027-01-02)

Code: `scripts/settle.gd`, `world.gd`, `map_data.gd`, `save_system.gd`.

## Root cause
- `world.gd` `_init_host` empties the save when `map_rev != map.rev`.
- Ids are list positions (`map_data.gd`: buildings, doors, containers, pumps, vehicles), so one inserted object shifts later ids.

## Approved choices
1. Worlds from 0.26 to 0.28 show "Old version" and cannot be continued (no converter).
2. Contents and hidden keys of removed furniture go into a permanent crate on the same spot.
3. After 1.0, maps are only patched, never regenerated.

## Design
- **Ids from map position:** building `b_<x>_<z>`, front door `d_<x>_<z>`, extra door `d_<x>_<z>_<side><at>`, room door `d_<x>_<z>_r<floor>_<x>_<z>`, container and pump `c_<x*10>_<z*10>_<floor>` (template position, not drawn pose), vehicle `v_<x*10>_<z*10>`. `BreakIn.building_of` keeps 3 parts.
- **Gate:** delete the `map_rev` check. `SAVE_VERSION` 6 to 7. `SaveSlots.old()` also true below 7, and `_init_host` uses it. Before the first save over a world with another stored `map_hash` (new field) or game version, copy the file to `<path>.bak`; remove it on delete.
- **Settle each chunk once per session** (`_settle_chunk`, host, one physics frame after `_finish_chunk`): removed containers and `key_slots` into a crate (skip `s_`, `body_`, `_trunk` ids; wreck ids come from the chunk's wreck trunks); ground items, built objects, corpses and used vehicles stuck in a static body or on a missing floor move to the nearest open cell (cars need about 2 m), with existing RPCs, keeping corpse pockets. Unmatched door and window entries stay.
- **Players never in a wall:** `load_save` and `finish_respawn` set a footing check, run on the owning peer when its chunk is built: nearest open cell, then ground floor, then start point, then `random_spawn()`. A bed that is gone loses its claim.
- **Keys:** replace `vehicle_chunks` with `keys_hidden` (vehicle id). Opening a trunk sets `touched`. No map vehicle spawns within 3 m of a saved one.
- `_norm_stacks` skips unknown item ids.

## Rules after 1.0 (document in `map_data.gd` and `save_system.gd`)
1. Never rename, move, rescale or shrink a map.
2. Unchanged things keep their exact x/z. Moving is remove plus add.
3. Patch region files; do not regenerate from OSM.
4. Never delete or rename item, vehicle or built-object ids.
5. New `tools/check_map_ids.py <release tag>` fails below 95% of ids kept.

## Test: `tests/map_update_unit.gd`
Two versions of a small map (house inserted first, house removed, container moved, wall added, upper floor removed, locked car added, bed removed). Check: same seed, day, characters; untouched house keeps its state; removed items and key are in a crate; players saved in a wall or lost floor stand in the open; built crate, item, corpse, car present; new car key exists; missing bed falls back; second load moves nothing; unchanged map moves nothing.

Also update tests with old ids (`break_in_unit`, `floors_unit`, `large_building_unit`, `region_unit`, `late_join`, `fight_unit`, `vehicle_unit`, `mp_host`, `mp_client`), remake `tests/fixtures/save_1_0.json`, add both save tests to `tests/run_all.ps1`.
