# Hagdang Ulap, the mountain map (2026-12-31)

Second version, with the owner's answers of 2026-12-31. Nothing is built. Picture: `build/screenshots/banaue_plan.png`, drawn by `tools/banaue_preview.py`.

8 x 8 km on the real land of Banaue, Ifugao, with made-up names: a mountain road with one small town, 36 village centres, rice terraces, and forest between them. Many small patches about 340 m wide, as in Villa Sampaguita, no big regions. The real slopes and fields choose most of the uses.

## Decided by the owner
- 80% scale: 10 km of real land in 8 km, so that both the town and the great terrace bowl in the east fit. Buildings and road widths keep their game size.
- Flat ground with drawn terraces.
- Forest share stays as it was.
- More village centres, sprinkled over the map. More bridges.
- Motorcycles may use the trails, and there are off-terrain vehicles.
- All names are made up; the geometry stays real.
- No burial places and no rice god figures.

Our own choice: no blocked mountainsides. The note of 2026-12-30 had them; the later rule, something to do wherever the player is, replaces it. Only water, small rock faces and terrace walls block the way.

## What the real place is like
| Fact | Source |
|---|---|
| 18 barangays, 191 km2, 481 to 2,689 m high, about 238 rainy days a year | [Wikipedia](https://en.wikipedia.org/wiki/Banaue) |
| Largest barangays in 2020: Poblacion 2,671 people, Bocos 2,606, Amganad 1,722, Poitan 1,575, Viewpoint 1,528 | [PhilAtlas](https://www.philatlas.com/luzon/car/ifugao/banaue.html) (search summary) |
| From the top down: forest on the ridges, family woodlots (muyong, 0.5 to 2.5 ha), terraces, small patches of slope farms between | [FAO, Peñafiel](https://www.fao.org/4/a1122e/a1122e19.pdf) |
| Low terraces are wider and have stone walls. On steep land they can be under 2 m wide, without stone. Steps are 0.5 to 5 m high | same |
| Stone walls are about 2 m high on average | [UNESCO evaluation](https://webarchive.unesco.org/web/20160820131429/http://whc.unesco.org/archive/advisory_body_evaluation/722.pdf) (search summary) |
| About 540 of 1,607 ha of terraces in Banaue are abandoned | [Mongabay](https://news.mongabay.com/2021/08/sustainable-livelihood-offers-a-lifeline-to-philippines-dying-rice-terraces/) (search summary) |
| Benguet pine is common in the woodlots of Amganad and Poitan; the tallest trees are 14 to 30 m | a study of both barangays, search summary only |
| Native house (bale): one room on posts, about 16 to 20 m2, tall pyramid roof; the granary (alang) is a smaller copy | [UP study](https://journals.upd.edu.ph/index.php/muhon/article/view/9534), `docs/research/2026-12-30-maps-and-buildings.md` |

Measured on the plan area: OpenStreetMap has 29 km of national road, 29 km of village road, 32 km of trail, 34 km of river and about 3,000 buildings (in game kilometres). The land is 577 to 2,002 m high and rises 44 cm per metre on average, terraces included. Houses follow the road in a thin line; Batad and Cambulo have no road for cars to the middle. OpenStreetMap is probably incomplete between the villages.

## What similar games do
- Project Zomboid: towns joined by farmland and forest, and cabins and single farmhouses in the woods ([community map](https://map.projectzomboid.com)). Foraging depends on the land around the player; thick forest is best ([guide](https://www.bisecthosting.com/blog/project-zomboid-foraging-guide)).
- Put things in places with a reason (a river bank, the foot of a cliff) instead of spreading them evenly ([open world design](https://medium.com/my-games-company/how-to-make-an-exciting-open-world-the-pois-diversity-rule-90de6d748eac)).
- Give each area one place that marks it. Mix dead ends, places passed on the way, and crossroads. Only about 2% of the places in Skyrim and Breath of the Wild are towns ([wilderness design](https://sachagoat.blot.im/re-inventing-the-wilderness-part-3-points-of-interest)).

No reliable numbers were found for the distance between cabins in such games, so the distances below are our own choice.

## Patches
Shares are measured from the picture.

| Patch | Share | What is there |
|---|---|---|
| Town centre | 1% | Ulap town, 420 m radius: town hall, police, fire station, market, school, church, hospital, shops, lodges |
| Village centre | 4% | 36: nine on real villages (200 m radius) and 27 added (150 m) |
| Mountain road | 4% | 45 m each side of the national roads: houses, eateries, stores, lodges, fuel, view decks |
| Hamlet | 16% | about 120, with 6 to 14 houses each, native and tin-roofed, gardens, a granary |
| Rice terraces, wet | 12% | paddies, walls, steps, a few granaries |
| Old terraces, dry | 5% | the same without water, overgrown; a third of all terraces, as in real life |
| Clearing | 13% | slope farms and grass, flat and open |
| Family woodlot | 22% | open mixed forest, easy to walk |
| Deep pine forest | 18% | dense, dark, few houses |
| River bank and rock | 4% | gorge, boulders, crossings |

How a patch gets its use: mapped fields become terraces, places with real houses become hamlets, high or steep land becomes forest, the rest is drawn by share. The town and the village centres override this; the new centres took about one point each from the hamlets, clearings, woodlots and forest. In every 3 x 3 patches there is at least one hamlet and one open or terraced patch.

Measured result: 99% of the map is within 200 m of houses, a place, terraces or open land. Counting only houses and places, 91% is within 200 m, 99% within 300 m.

**Village centres:** each new one stands on the gentlest ground near the spot that was farthest from all others, until nowhere was farther than 1.2 km. Now 86% of the map is within 800 m of a centre and 98% within 1 km.
- The nine large ones have a barangay hall, school, covered court, chapel, health station and sari-sari stores.
- The 27 small ones have a barangay hall or chapel, one or two of the others in turn, a sari-sari store and 8 to 12 houses, so they do not all look the same.
- Cars reach every centre except Mangkok Palay, which can be reached only by trail, as in real life.

**Farming and building:** clearings and old terraces are for it, 18% of the map. Wet paddies cannot be built on. Hamlet gardens are small ready-made plots.

## Names and places
Only the names in the first column appear in the game: signs, menu, map. Real names stay in this table, to find the geometry again. World coordinates are metres at scale 0.8, from the middle at 16.9135, 121.0960; +x is east, +z is south.

| Game name | Stands on | Lat, lon | World x, z |
|---|---|---|---|
| Ulap town | Banaue town (Poblacion) | 16.9118, 121.0614 | -2949, 151 |
| Dungaw Ulap | Viewpoint | 16.9271, 121.0558 | -3426, -1204 |
| Lapis Bato | Bocos | 16.9150, 121.0668 | -2489, -133 |
| Himig Pino | Tam-an | 16.9067, 121.0634 | -2778, 602 |
| Tahan Sapa | Poitan | 16.9038, 121.0753 | -1764, 859 |
| Sibol Araw | Amganad | 16.8887, 121.0600 | -3068, 2196 |
| Gitna Daan | Kinakin | 16.9116, 121.1039 | 673, 168 |
| Kuna Palay | Bangaan | 16.9107, 121.1268 | 2625, 248 |
| Mangkok Palay | Batad | 16.9341, 121.1363 | 3435, -1824 |
| Dulo Ilog | Cambulo | 16.9518, 121.1278 | 2710, -3391 |
| Cloud View Deck | Main Viewpoint | 16.9355, 121.0573 | -3298, -1948 |
| Old Village Museum | Ethnic village museum | 16.9479, 121.0561 | -3401, -3046 |
| Malamig Pool | Guihob natural pool | 16.9162, 121.0870 | -767, -239 |
| Fish hatchery | Fish hatchery | 16.9126, 121.0972 | 102, 80 |
| Belo Falls | Tappiya Falls | 16.9392, 121.1365 | 3452, -2275 |
| Mangkok Trailhead | Batad trailhead, end of the road | 16.9232, 121.1267 | 2616, -859 |
| Fuel stop | Fuel stop | 16.9026, 121.0543 | -3554, 965 |

- **Map:** Hagdang Ulap ("stairs of cloud").
- **Roads:** Ulap Highway (north to south, real route 109), Palay Road (east, 224), Pino Road (west), Mangkok Road (to the trailhead).
- **Added villages:** Lilim Pino, Hangin Alto, Ambon Dahan, Bukal Puti, Tuktok Hamog, Palda Bundok, Sanga Lima, Kulog Bato, Gabay Tala, Usok Kahoy, Pugad Maya, Lambong Ulan, Tagpo Landas, Huni Gubat, Balon Lumot, Sinag Palay, Yakap Ulop, Duyan Hangin, Tangkay Ligaw, Luntian Dulo, Apoy Uling, Payong Dahon, Bakas Usa, Kubli Sapa, Tulay Baging, Damo Ginto, Silong Kawayan.

The names are common Filipino words put together. A web search for the map name and two of the villages found no such place; the others are not checked, and a small sitio could share one. Two real villages are moved up to 300 m from their map label, to stand on their houses. The converter never reads names from OpenStreetMap, so no real name can slip in.

## Places to find
No loot is set here; the owner wants to discuss loot separately.
- **On real ones:** the 17 above.
- **Small:** 168, one in each patch that has no houses and no real place, at least 330 m apart, all on a trail: trail shed, granaries, woodcutters' camp, spring and weir, evacuee camp, hunters' hut, landslide with a buried jeepney, lone farmhouse. The place must fit its patch, such as a weir above terraces.
- **Larger, one or two each:** ranger station at the edge of deep forest (asked for in `ROADMAP.md`, not a real building), army checkpoint on the national road, stranded bus at a landslide, sawmill, carving workshop, radio mast on a ridge.
- **Kept out:** burial places, and the rice god figures as loot or decoration.

## Roads and trails
| Way | Length | Width | Look |
|---|---|---|---|
| National road | 29 km, real | 8 m, not 14 m: at this scale wider hairpins would merge | concrete slabs, stone barrier on the outer side |
| Village road | 29 km, real | 5 m | concrete tracks and gravel |
| Jeep track | 40 km, added | 4 m | two earth ruts, grass between |
| Trail | 32 km real, 89 km added | 3 m clear, 2 m trodden | bare earth, stone steps at walls |

Added ways follow the easiest slope from the real network. The tracks join every village centre but one into a single road network. Trails lead to every hamlet and place.

## Bridges
83 in all, shown in pink: 15 for cars and 68 footbridges.
- One wherever a road, track or trail crosses the river or a stream.
- 15 of the footbridges are extra: wherever the river had no crossing within 450 m, with a trail on both sides.

| Bridge | Where | Look | Who can cross |
|---|---|---|---|
| Concrete | national road | 8 m, low concrete sides | all |
| Steel and planks | village road, jeep track | 5 m, steel rails | all |
| Hanging footbridge | trail over the river | 3 m, planks, cables between two posts at each end | people, the dead, motorcycles, quads |
| Log bridge | trail over a stream | 3 m, logs, no rails | the same |

Two posts 1.5 m apart at each end of a footbridge keep cars and jeeps off by themselves.

**Engine work: small.** A bridge already works today: the converter leaves out the water under a road, the ground there is walkable, the water beside it is an invisible wall, and path finding and the minimap need nothing. What is missing is the look; a crossing is now only road paint between two pieces of water.
- New map data: a list of bridges (two ends, width, kind), checked by `map_checker.gd`.
- Drawing in `chunk_builder.gd`: deck, rails, posts, cables, and a dark strip on the water beside it so that it reads as higher. The deck stays at ground height, at most 5 cm up.
- Converter: bridges are made straight, with 3 m of clear width even when slanted, because water is blocked in 1 m squares.
- The crossing must also be left out of the water for trails, which the converter does not do yet.

Not possible on flat ground: walking or driving under a bridge, falling off one.

## Vehicles off the road
**Today** any vehicle drives at full speed over any ground; only trees, walls and water stop it. So this needs a new rule: the ground under the wheels sets the top speed.

Top speed as a share of the vehicle's own best:

| Ground | Car, van, jeepney, tricycle | Pickup | Motorcycle | 4x4 jeep | Quad |
|---|---|---|---|---|---|
| Road, village road | 100% | 100% | 100% | 100% | 100% |
| Jeep track | 60% | 80% | 90% | 100% | 100% |
| Trail | 35% | 45% | 75% | 65% | 90% |
| Clearing, old terraces, grass | 35% | 50% | 60% | 85% | 90% |
| Woodlot floor | 25% | 35% | 45% | 60% | 75% |
| Deep forest floor | 20% | 25% | 30% | 40% | 60% |
| Wet paddy | 10% | 15% | 20% | 35% | 45% |
| Steps in a terrace wall, footbridge | no | no | yes | no | yes |

- Steps and footbridges leave a gap of 1.5 m, so width alone decides there; no special rule.
- Trees stand about 5 m apart in deep forest. A quad or motorcycle can weave through; a jeep fits but will hit trees.
- Rough ground burns more fuel, in the same proportion as the speed lost.

**New vehicles**

| Type | Seats | Size (w x l) | Best speed | Trunk | Character |
|---|---|---|---|---|---|
| Motorcycle | 2 | 0.8 x 2.0 m | 15 m/s | 5 kg | fast and cheap on fuel, little protection, weak in a crash |
| Quad | 2 | 1.2 x 2.0 m | 11 m/s | 20 kg | goes almost anywhere, loud |
| 4x4 jeep | 4 | 1.7 x 3.8 m | 13 m/s | 80 kg | strong, goes anywhere without steps, thirsty |

For comparison, the sedan reaches 15 m/s and carries 40 kg. Riders on open vehicles can be seen, as on the tricycle today. All numbers are first guesses, to be tuned after a playtest.

**Where they are found** (about 550 vehicles in all)

| Type | About | Where |
|---|---|---|
| Motorcycle | 220 | by houses in hamlets and villages, sari-sari stores, trailheads, lone farmhouses |
| Quad | 40 | ranger station, lodges, the view deck, sawmill |
| 4x4 jeep | 60 | ranger station, town hall, army checkpoint, health stations, a few farms |
| Pickup | 60 | villages, sawmill, along the road |
| Others | 170 | town and national road; tricycles and jeepneys mostly in town |

One working, unlocked, fuelled vehicle near every start point (batch 8 of the playtest plan); here a motorcycle. Keys and hotwiring work as they do now.

**Engine work: medium.**
| Piece | Files | Size |
|---|---|---|
| Three types with numbers and speed shares; spawn tables for this map | `vehicle_db.gd` | small |
| Three models | `vehicle_model.gd` | medium |
| Ground under the vehicle, and the speed rule | `vehicle.gd`, `vehicle_sim.gd`, `map_data.gd` | small to medium |
| Vehicles placed beside houses and places, not only on roads | converter | small |
| Tests for the speed rule; the start position must fit | tests | small |

The speed rule would also slow cars on grass in Villa and the City. We advise the same rule there, but it changes how those maps drive, so it is a question below.

## Terraces on flat ground
Every paddy lies between two lines of equal real height, so the curves are the real ones. The picture shows a 64 m square.
- Paddies are 4 to 12 m wide: brown mud, shallow water, green or ripe rice, one tone per paddy.
- **Walls tell the eye which side is higher.** The camera always looks from the south-east. Walls that face it show a stone face about 1 m high. Walls that face away show a low mud edge and a dark strip on the lower side.
- Steps through each wall about every 18 m, 1.5 m wide, always where a trail crosses. Walls stop people, the dead and cars, so terraces are a place to slow a crowd down.
- Light and dark bands across the forest floor follow the same height lines, with rocks and ferns at the steepest places, so that forest also reads as a slope.

What this cannot do: no long view down a valley, no walking uphill, no falls from height. Belo Falls would be a rock face about 6 m high with painted water.

## Slopes: what the engine does today
Height is not supported. Every chunk is a flat plane at height 0 (`chunk_builder.gd`), `position.y` means the storey of a building (`floor_of` in `building_geometry.gd`), and vehicles are set to height 0 every frame (`vehicle.gd`).

| Option | Result | Work |
|---|---|---|
| **A. Flat, drawn terraces (chosen)** | as described above | Medium. New: one kind of map data, one ground layer, one curved wall builder, their checks |
| B. Real steps of 0.5 to 1 m | the player steps up and down between paddies, vehicles tilt | Large. Ground height would have to be separated from storeys. About 57 lines in 8 scripts use storey height, and many more assume height 0: ground, doors, containers, path finding, aiming, vehicles, dropped items, saves, multiplayer, indoor view |
| C. Real mountains | true valleys | Very large. B plus buildings on slopes, a new camera and longer view distance, which costs phone speed. Not advised |

A does not block B later: the real heights can be stored with the map from the start.

### Work for option A
| Piece | Files | Size |
|---|---|---|
| Curved low walls: lines in map data, one mesh and one body per chunk, blocked cells for path finding | `map_data.gd`, `chunk_builder.gd`, `map_checker.gd` | medium |
| Ground layers for paddy and trail; the ground picture has only road, soil and water now | `ground.gd`, `map_data.gd`, `chunk_builder.gd` | medium |
| Bridges: see "Bridges" | `map_data.gd`, `chunk_builder.gd`, `map_checker.gd` | small |
| Vehicles: see "Vehicles off the road" | vehicle scripts | medium |
| Forest floor bands, ferns, rocks | `ground.gd`, `exterior.gd` | small |
| One collision body for all trees of a chunk; now each tree is its own | `chunk_builder.gd` | small |
| Tree kinds per map: pine and broadleaf here, no coconut | `exterior.gd` | small |
| Map in the menus, server list, minimap, credits | `menu.gd`, `ui.gd`, `server_config.gd`, `minimap.gd` | small |
| Converter: scale, trails, heights, patches | `osm_convert.py`, new `banaue_patches.py`, `banaue_settle.py` | medium |

Not changed: saves, multiplayer, combat, the building system.

## Buildings
About 3,500, as planned before: town 250, village centres 750, mountain road 900, hamlets 1,150, small places and lone houses 450.

- **From the checked set:** `single_econ`, `bungalow`, `house_two`, `townhouse`, `farmhouse`, `sari_sari_house`, `carinderia`, `hardware_store`, `pharmacy`, `gas_station`, `public_market`, `school_2f`, `health_station`, `barangay_hall`, `covered_court`, `police_station`, `chapel`, `camp_hut`, tents.
- **New, 9:** native house (bale), granary (alang), lodge with rooms upstairs, view deck with souvenir stall, trail shed, town hall, ranger station, carving workshop, sawmill shed.
- The bale stands on posts in real life. The engine has no low raised floors, so its room is at ground level, with drawn posts at the corners and a tall thatch or tin roof.
- Rust, green and brown tin roofs; wood and bare concrete walls. No subdivision rowhouses, no walls round the yards.
- Every house has its front door on a road or trail. Houses stand at least 2 m apart; in hamlets 4 m or more.

## Forest and phone budget
A chunk is 32 x 32 m. At the medium view distance 25 chunks are loaded.

| Land | Trees per chunk | Between trees |
|---|---|---|
| Deep pine forest | 36 to 40 | about 5 m |
| Family woodlot | 16 to 20 | about 7.5 m |
| Hamlet, clearing, road | 2 to 5 | |
| Terraces | 0 to 1 | |

- Now: Villa has 33 trees in its fullest chunk and 1.3 on average.
- Worst case, all 25 chunks deep forest: about 1,000 trees and 35,000 triangles of trees, one mesh per chunk. The likely cost is the 1,000 separate tree bodies, hence the single body per chunk.
- Ferns and grass tufts: at most 60 per chunk, no collision, in the same mesh.
- Terrace walls: at most 250 m per chunk, wall pieces of 3 to 4 m, so about 70 collision shapes.
- Trees between the camera and the player must thin out or fade, else the player cannot be seen in deep forest. Walls already do this, trees do not. Small, in `world.gd`, and needed before the forest is judged.
- Map files: about 700,000 trees, 10 to 12 MB, near the size of Villa (11 MB). If loading a region is slow on the phone, store a tree count per chunk instead and place the trees from a seed.
- Limits as before: no frame over 100 ms while driving, load 150 ms, new world 3 s. These are estimates until measured. **Measure one deep forest and one terrace area on a phone before the whole map is made.**

## Build order
1. Owner approves the new picture.
2. Mock-up in the game view, as with the Villa street: one terrace hillside with a hamlet, one deep forest trail, one hanging footbridge, the three new vehicles. Pictures to the owner.
3. Engine work: terraces, bridges, tree fading, then the vehicles and the speed rule.
4. The 9 new buildings, checked in all four facings.
5. Converter with the patches; build 1 x 1 km from the Cloud View Deck to Dungaw Ulap. Phone test for frame rate, and a ride on a trail, over a footbridge and through a clearing.
6. Whole map, map check, walk through every kind of patch, pictures.
7. Loot, after the owner's loot discussion.

## Questions for the owner
1. **Names:** is Hagdang Ulap good, and the village names in the picture?
2. **Slow ground for cars:** should cars also slow down off the road in Villa and the City, or only here?

## Data
Map data (c) OpenStreetMap contributors, ODbL; the finished map needs the same licence file as Villa. Heights: [Terrain Tiles](https://registry.opendata.aws/terrain-tiles/), which also need a credit. Downloads are kept in `build/osm_banaue/`, apart from the Villa copies.
