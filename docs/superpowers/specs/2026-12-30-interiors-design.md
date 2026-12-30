# House interiors: layouts, furniture and finishes

Proposed 2026-12-30, design only. 1 cell = 1 m. Files meant: `tools/suburb_templates.py` (plans), `scripts/container.gd` (pieces), `scripts/world.gd` and `scripts/wall.gd` (finishes, cut walls).

## Why the rooms look messy

Measured on the 23 home plans with their mirrored twins (778 placed pieces):

1. **The placer moves the furniture.** 483 pieces (62%) do not stand on the cell the plan marks, 226 are 2 or more cells away, and 50 are dropped. The plans mark cells the engine cannot use, and `place()` then takes any other spot, on any wall.
2. **Wall furniture floats.** 74 pieces (not counting boxes) that belong against a wall stand free. A mark in front of an opening has no wall, so it is treated as a free piece. Examples: the stove and sink in `single_econ`, the wardrobe in the sala of `single_econ3` (visible in `suburb_inside2.png`).
3. **Pieces are in the wrong room.** `bungalow2` has a sofa and TV in the bathroom, `openmarket` a bed in the bathroom and a sink in a bedroom, `boarding_house` a fridge in the bathroom, `boarding_house2` a toilet in a bedroom. Some marks are in the wrong column; others come from the default for a missing essential.
4. **No piece can stand in a corner.** The nearest it gets is centred 1.5 m from the corner, which leaves a useless gap beside every bed and fridge.
5. **Openings are centred in the shared wall**, so they leave a stub on both sides. 38 of the 162 inner wall pieces are 1 m long and 50 are 2 m.
6. **Everything is one brown.** Floors are plain dark colours close to each other, and all inside walls are the same beige.

## What real houses do

- Typical bungalow: bedrooms along one side, sala and kitchen as one large space, the bathroom (CR) off the kitchen, a dirty kitchen at the back [1]. In two-storey homes the sala, dining, kitchen and a CR are downstairs, the bedrooms and a second CR upstairs [2].
- Homes are small: often 30-50 m², bedrooms 6-7 m², the kitchen fittings one run of about 2 m [3]. Building Code minimums, from a secondary source: habitable room 6 m² and 2 m wide, kitchen 3 m² and 1.5 m, bathroom 1.2 m² and 0.9 m [4].
- Sala: sofa, coffee table, TV, pictures, sometimes an altar. Dining: a table, a Last Supper picture. CR: toilet, pail (timba) and dipper (tabo), no bathtub. Bedroom: bed, electric fan [5].
- Clearances: main path 75-90 cm, at least 60 cm beside a bed, about 105 cm in front of a kitchen run, 35-45 cm from sofa to coffee table, 2.1-2.7 m from sofa to a 55 inch TV [6][7].
- Game interiors: give each room one purpose, keep it no larger than that needs, avoid extra corners, keep big pieces in front of walls [8]. For hidden objects, the usual answers are cutting or lowering walls and not placing things behind them [9]. I found no published interior guide for Project Zomboid; its developers describe their view as a Sims-style cutaway [10].

## Rules for every room

1. A wall piece has its back to a wall, always. If its mark does not work, the build **stops with an error** naming plan, room and cell. No moving to another wall, no silent drop, no default essential in the corner.
2. Until corners are supported (step 3 below), mark wall pieces at least 1 cell from a corner, and never on the 2 cells of an opening or beside a flight of stairs.
3. Keep a clear lane of 1 cell from every opening to every other opening, and 1 cell in front of anything the player uses. Two facing rows need a room at least 5 cells across.
4. Group pieces that are used together, with no gaps between them. Leave the middle of the room empty, except for one table.
5. Buildings are turned to face the street, so no wall is always the far one. Tall pieces (fridge, wardrobe, shelf) go against walls and never stand free, or they hide the room in some facings.
6. At most 5 pieces in a room under 20 m², 7 in a larger one. Rooms with fewer than 3 pieces are too big: shrink them.

## Rooms

| Room | Good size | Pieces and place | Clearance | Remove |
|---|---|---|---|---|
| Sala | 6x5 to 7x7 | Sofa on a side wall, facing the room. TV on the opposite wall, or on the wall next to it. Rug under the sofa front. Optional: altar or cabinet by the front door. | 1 cell from front door to kitchen. Sofa to TV 3-5 cells. | Beds, wardrobes, boxes, benches, second table, lone chairs |
| Kitchen | 5x4 to 7x5 | One run on the back or a side wall: fridge at the end, stove, sink, cupboard, on neighbouring cells. | 1 cell along the whole run | Free-standing stove or sink, second sink, shelf, box |
| Dining | in the kitchen or sala | One dining set in the kitchen half nearest the sala. | 1 cell on two sides at least | Tables with one chair at the side |
| Living and kitchen in one (rowhouse, apartment) | 7x6 to 8x7 | Kitchen run along one side wall, sofa on the other side wall, table between, nearer the kitchen. | 1 cell on both sides of the table | TV where it would block the lane |
| Bedroom | 4x4 to 5x5 | Headboard against a wall, not under the opening. Wardrobe on the same wall next to the bed, or on the side wall by its foot. Cabinet only if 5x5. | 1 cell on one long side of the bed and at the foot | Boxes, shelves, sinks, second cabinet |
| Shared bedroom | 5x5 | Bunk or two beds side by side, one wardrobe | 1 cell between beds | Everything else |
| Bathroom (CR) | 3x3 to 5x3 | Toilet on the wall farthest from the opening, sink beside it. Pail and dipper on the floor by the toilet. | 1 cell in front | Everything else |
| Upper landing | 4 m wide beside the stairs | Nothing, or one piece on a wall | 2 cells at both ends of the flight | Sofa, TV, cabinets |
| Garage | 5x6 | Shelf and toolbox on the back wall, boxes on one side | 3 cells free for a vehicle | Shelves on all sides |
| Sari-sari store | 5x5 | Counter across the front, 1 cell inside the door; shelves on the back and one side wall | 1 cell behind the counter | Shelves in the storage opening |
| One-room hut | 5x5, 6x6 | Bed and wardrobe on one side, stove and sink on the other, table in the middle | 1 cell round the table | Boxes in front of the door |

## Plans to fix

- **Bungalows** (`bungalow`, `bungalow2`, `openmarket`): remove the 13-14 m corridors. Bedrooms go along one side, opening straight to the sala. `bungalow` shrinks from 14x14 to 12x12.
- **`single_econ2`**: move the bathroom from the middle of the house to the kitchen side.
- **`rowhouse_social2`**: the front door now opens into a 3x4 storage room beside the bathroom, and the 6x4 sala lost its fridge, sink, table and sofa. Use the sala-in-front plan below. It grows from 6 to 7 wide, so check that it still fits its lots.
- **`house_two`, `townhouse`, `townhouse2`, `openmarket2`**: the upper hall is an empty 6-11 m wide room. Keep a landing and make a third bedroom of the rest.
- **Not redrawn here**: `rowhouse_econ2` (bedroom reached first, kitchen behind it), `single_econ`, `single_econ3`, `duplex`, `farmhouse`, `apartment_row`, the boarding houses, townhouses and `openmarket*`. Redraw them by the same rules.
- **Openings at the end of the shared wall.** Add a mark to a link (for example `LB<`, `LB>`) that puts the 2 m opening at one end, leaving one wall and no stub. Tried on all plans at once with every opening at the low end, 1 m wall pieces drop from 38 to 14. Only the old `single_econ2` then has a room that is cut off, so keep the choice per link. This trial used the Python reach check, not the Godot map checker.

### Five plans ready to paste

These work in today's format. All marks land where drawn, with nothing dropped. In all four facings and mirrored, `tools/check_map.gd` reports 0 problems. They have not been looked at in the game yet.

```python
add("rowhouse_econ", "rowhouse", ["BBBBBTTT*5", "XXXXXXXX*7"], "XB XT", "sX",
    furn=[".E.w..l.", "........", ".......k", "........", "........", "........", "........", "f......V", "v.......", "k..t...S", "u.......", "........"])
add("rowhouse_social2", "rowhouse", ["TTTBBBB*4", "XXXXXXX*8"], "XB XT", "sX",
    furn=[".l..E..", "......w", ".......", ".......", ".......", ".......", "f......", "v.....V", "k......", "u..t..S", ".......", "......."])
add("bungalow", "house", ["KKKKKKKTTTTT*3", "KKKKKKKbbbbb*2", "LLLLLLLbbbbb*2", "LLLLLLLBBBBB*5"], "LK KT Lb LB", "sL",
    furn=[".fvku....kl.", "............", "............", "....t.....E.", "............", "...........w", "............", "V...........", "..........E.", "S...........", "...........w", "............"])
add("single_econ2", "house", ["TTTTTKKKKKK*3", "BBBBBKKKKKK*2", "BBBBBLLLLLL*3", "bbbbbLLLLLL*5"], "LK KT LB Lb", "sL",
    furn=[".lk....fvk.", "...........", "...........", ".E......t.u", "...........", "w..........", "...........", "..........V", ".E.........", "..........S", "w..........", "...........", "..........."])
add("house_two", "house", ["LLLLLLLKKKKK*2", "SSSLLLLKKKKK*5", "LLLLLLLKKKKK", "LLLLLLLTTTTT*4"], "LK LT", "sL nK",
    upper=["HHHHHHHBBBBB*4", "HHHHHHHTTTTT*3", "HHHHHHHbbbbb*2", "dddddddbbbbb*3"], up_links="HB HT Hb Hd",
    furn=["............", "...........v", ".......f...k", "....t......u", "............", "............", "............", "............", ".........lk.", "S...........", "............", ".V.........."],
    up_furn=[".........E..", "...........w", "............", "............", ".........lk.", "............", "............", "..........E.", "............", ".....E......", "w..........w", "............"])
```

In `rowhouse_econ`, `rowhouse_social2` and `bungalow` the sofa and TV still share a wall because an opening or the kitchen run takes the opposite one. Step 3 gives room to put them face to face.

## Order of work, by visual effect for cost

| # | Change | Effect | Cost |
|---|---|---|---|
| 1 | Strict placer: error instead of moving; list every bad mark. Then correct the marks of all homes. | Very high | Medium: small code, many plans |
| 2 | Paste the five plans; redraw the others by the rules; openings at wall ends. | Very high | Medium |
| 3 | Corners: optional `slide` in a container, metres along its wall, so the piece touches the corner (0.85 for a fridge). Needed in `container.pose()`, `map_data.gd`, `_box()`, `_turn_container()` and `_mirror_part()`; the map checker already uses `pose()`. | High | Small to medium |
| 4 | Floor finishes in one floor shader, by room type (below). | High | Small |
| 5 | Dining set: one new kind, table with four tucked-in chairs in one mesh and one collision box, about 1.6 x 1.4 m. Replaces table and loose chair, which also stops the player snagging on chairs. | High | Small |
| 6 | Cut the inner walls on the near side (+x, +z) of the room the player is in, not only those covering the player. The near partitions now hide the kitchen in `suburb_inside0.png`. | High | Small, in `_cut_walls()` |
| 7 | Kitchen run: same worktop height, depth and colour for sink, stove and cupboard, plus a wall cupboard above. | Medium | Small |
| 8 | Colour variants for bed cover, sofa and rug, picked from the building id. | Medium | Small |
| 9 | Small Filipino pieces without collision: pail and dipper, electric fan, altar shelf, wall calendar or Last Supper picture. One per room at most. | Medium | Small each |
| 10 | Bunk bed, plastic (Monobloc) chairs, dirty kitchen lean-to behind larger houses. | Low to medium | Medium |

### Finishes

Lighter floors than now, so furniture and zombies stand out; muted to keep the mood. Lines are thin and low contrast.

| Room | Floor | Now | New colour |
|---|---|---|---|
| Sala, hall | red-brown tile, 0.5 m grid; planks in huts and upstairs | dark brown | `#8a5f4a`, planks `#7d6348` |
| Kitchen | same tile as the sala when open to it, else cream 0.4 m tile | grey-brown | `#a39a86` |
| Bedroom | blue-grey tile or vinyl, no strong pattern | dark mauve | `#6f7c86` |
| Bathroom | white 0.2 m tile, tiled wall to 1.2 m | grey-blue | `#b4c0c2` |
| Garage, storage | plain concrete with stains | dark grey | `#6c6b68` |

Walls: a 0.1 m darker skirting line on inside faces, which makes wall and floor read apart. Later, a wall colour per house (cream, pale green, pale blue) in place of the one beige.

## Clutter to remove

- All `1`-`4` marks (box and shelf) in homes. Differences between twins come from colours (step 8) and the mirrored plan.
- Surplus loot pieces must not turn into boxes: drop them. Boxes belong in garages, storage rooms and shops.
- Benches and shelves in halls. Loose chairs. Second sinks in kitchens.

Fewer cabinets change the loot. Keep at least 3 searchable pieces per home: fridge, cupboard and wardrobe.

## Done when

- The generator prints no moved or missing piece for homes, and `check_map.gd` reports 0 problems for the showroom and the rebuilt suburb map.
- Screenshots of each home type in all four facings: no floating wall piece, every bed and appliance visible or behind a cut wall, no 1 m wall stub that could be avoided.

## Sources

1. Owner-builder's Philippine bungalow plan (one person's project; also the source of the tile colours): https://www.sweethome3d.com/support/forum/printthread_thread,2667_printall,yes
2. 36 m² two-storey guide (search summary only, weak source): https://storage.googleapis.com/vgemqbohsdhqr/simple-house-design-ideas-2-storey-philippines.html
3. Philippine housing and lot sizes (author's estimates): https://www.teoalida.com/?p=720
4. BP 220 and PD 957 comparison (student compilation, search summary only): https://www.scribd.com/document/414541295/Comparative-Analysis
5. Rooms and furniture of a Filipino house: https://ling-app.com/?p=12692
6. Living room clearances: https://www.homesandgardens.com/interior-design/living-rooms/a-guide-to-living-room-clearances-measurements-and-spacing
7. Bed, dining and kitchen clearances: https://www.houzz.com/magazine/how-much-space-you-need-and-what-to-do-if-you-dont-have-it-stsetivw-vs~95713633
8. Interior mapping tutorial: https://www.rpgmakerweb.com/blog/tutorial-mapping-interior
9. Isometric walls hiding objects (search summary only): https://www.moddb.com/games/office-management-101/features/rotating-a-25d-isometric-map
10. Project Zomboid Build 41 cutaway view (search summary only): https://projectzomboid.com/blog/upcoming-features-b42/
