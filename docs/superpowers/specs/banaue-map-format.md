# Map data added for the mountain map (engine stage)

For the converter. Source of truth once committed: the header of `scripts/map_data.gd`. Everything is optional, in world metres (+x east, +z south). Chunk keys go in the chunk dict (same in region files).

## map.json
- `"theme": "mountain"`: pine and broadleaf trees (no coconut), concrete slab roads, no rubbish or blood far from roads and houses. Set it for Hagdang Ulap.

## Chunk keys
| Key | Shape | Meaning |
|---|---|---|
| `forest` | `0`, `1` or `2` | Floor of the whole chunk: none, family woodlot, deep pine forest. Sets floor paint, tree kinds, ferns (30 or 60), speed off-road. |
| `paddy` | `[[x, z, w, d, tone]]`, whole m | Rice paddy. tone `0` flooded, `1` green, `2` ripe, `3` old and dry. 0 to 2 are wet (slowest ground, no building). Never under a building. |
| `trails` | `[[x, z, w, d]]`, whole m | Foot trail cells, make them 3 m wide. |
| `tracks` | `[[x, z, w, d]]`, whole m | Jeep track cells, make them 4 m wide. |
| `roads` | unchanged | National and village roads, and the deck of concrete and steel bridges. |
| `terraces` | `[[x0, z0, x1, z1]]`, floats | One straight piece of stone wall, at most 12 m (use 3 to 4 m), any angle. Listed in the chunk that holds its **middle**. Curves are several pieces sharing end points. |
| `steps` | `[[x, z, nx, nz]]`, floats | Middle of a 1.5 m gap left between two wall pieces, and the unit vector towards the **high** side. Same chunk as the neighbouring walls. Without this entry path finding may treat the gap as closed. Keep steps 2 m or more from chunk borders (x or z a multiple of 32), so that the walls on both sides are in the same chunk. |
| `contours` | `[[x0, z0, x1, z1, steep]]` | Forest height lines, shading only. `steep` 1 adds rocks and ferns. Chunk of the middle. |
| `bridges` | `[{"a": [x, z], "b": [x, z], "w": m, "kind": k}]` | `k` is `concrete` (w 8), `steel` (w 5), `hanging` (w 3) or `log` (w 3). `a` and `b` on land, about 1 m past each bank. Chunk of the middle. |

## Rules
- **High side of walls and contours:** walking from (x0, z0) to (x1, z1) on the map, north up, the high ground is on your **left**. So a wall drawn west to east has its high side north (-z).
- **Bridges** are only drawn (plus the footbridge posts). The converter must also leave the water out under them (at least 3 m clear, also when slanted) and lay a `roads` rect (concrete, steel) or `trails` rect (hanging, log) over the gap. `hanging` and `log` get two posts at each end, 1.5 m apart, which stop cars, tricycles and jeeps.
- Rects of `paddy`, `trails`, `tracks` are painted from a 1 m mask, so runs of 1 m rows are fine.
- No trees on trails, tracks, roads, paddies' walls or water. Deep forest trees about 5 m apart, woodlot about 7.5 m.
- Buildings, as before, lie inside one chunk (or in `large`).
- Ground under a vehicle is decided in this order: roads, tracks, trails, paddy, then `forest`, else grass. `soil` counts as grass.

## Vehicle types and spawn rows
Types for `vehicles[].type`: `sedan`, `pickup`, `jeepney`, `tricycle`, `van`, `motorcycle`, `quad`, `jeep`.
Spawn weight rows in `scripts/vehicle_db.gd`: `mountain_home`, `mountain_town`, `mountain_station`, `mountain_road`.

## Example and checking
`tools/author_banaue_test.py` writes `maps/banaue_test/` with every key. Check a map with `godot --headless --path . --script res://tools/check_map.gd -- <map>` (terrace walls block the reachability fill).
