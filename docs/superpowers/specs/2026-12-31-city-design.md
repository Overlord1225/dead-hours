# City map design: Bayanihan Bay, 8 x 8 km (2026-12-31)

For the owner to approve. Nothing in the game has changed. Pictures, drawn by `tools/city_preview.py`:
- `build/screenshots/city_plan.png`: the whole map
- `build/screenshots/city_plan_zoom1.png`: downtown and the river, 2 x 2 km
- `build/screenshots/city_plan_zoom2.png`: the old downtown on the bay, 500 x 500 m, every building and door

Bayanihan Bay grows from 1.5 km to 8 km. Roads, rivers, fishponds and coast are the real ones of Iloilo City from OpenStreetMap, chosen earlier in `2026-12-30-exterior-look-design.md`. Every name is made up.

**The pictures are not sketches.** The buildings in them were placed by the converter that made Villa Sampaguita, in a trial run of about 1.5 minutes. The trial map is in `build/osm_city/trial_map/`. It has not been through the game's map checker or opened in the game yet.

## Main choices
1. **True size.** The five old centres, the river, the ponds and the port fit in 8 km without shrinking.
2. **Several centres, not one.** One old downtown, four district centres, a port and 78 small barangay centres, with everything else mixed between.
3. **Mostly low buildings.** Ground floor plus one or two storeys, as in the real city. No towers (the engine allows three storeys) and no malls.
4. **The river divides the city.** Bridges are the places everyone must pass, 45 of them.

## What the real place is like
| Fact | Source |
|---|---|
| Seven districts, each an old town with its own plaza. City Proper is the old commercial and civic centre, La Paz the university district, Jaro church and old mansions, Mandurriao business, Molo old houses, Lapuz the port | [Wikipedia, districts](https://en.wikipedia.org/wiki/Districts_of_Iloilo_City) |
| 180 barangays on 78 km2, so a barangay is about 0.4 km2 | [Panay News](https://www.pressreader.com/philippines/panay-news/20220513/281526524649608) (search summary) |
| The river is an estuary with 11 bridges, mangroves and a riverside park on both banks | [Wikipedia, Iloilo River](https://en.wikipedia.org/wiki/Iloilo_River) |
| The west was fishponds and salt beds, and is still being built over | search summary of [The News Today](https://thenewstoday.info/2008/04/23/new.growth.areas.to.be.identified.in.updated.clup.html) |
| About 1,000 families lived on the river banks until they were moved in 2004 | search summary, [river project](https://galingpook.org/what-we-do/awards/awardees/iloilo-batiano-river-development-project/) |
| A flood channel, finished in 2011, crosses the north; mangroves grew at its mouth | [Wikipedia](https://en.wikipedia.org/wiki/Jaro_Floodway), [NASA](https://science.nasa.gov/earth/earth-observatory/mangroves-regrow-in-iloilo-city-148354/) (search summary) |
| The old main street, about 750 m long, has shops from the early 1900s with covered sidewalks | [Wikipedia, Calle Real](https://en.wikipedia.org/wiki/Calle_Real,_Iloilo); covered sidewalks from a search summary |

Measured on our 8 km square in OpenStreetMap: 31,500 mapped buildings, 103 km of main road, 717 km of street, 41 km of river. No published land-use shares were found, so the shares below come from the map data and our own choice.

## What similar games do
- Project Zomboid's big city is its densest and most dangerous place, and guides advise bringing a vehicle and using a fire station as a base ([guide](https://www.bisecthosting.com/blog/project-zomboid-louisville-map-guide-build-42-poi-locations-bases-items-loot-tips)). So: the downtown is the hardest area, and fire stations are worth holding.
- Players find their way by landmarks at crossings, districts with their own look, and hard edges such as rivers ([open world legibility](https://gamedeveloper.com/design/realism-and-legibility-in-open-world-level-design)). So: each district centre has a church, a plaza and a market on its main crossing, and the river separates districts.

No developer documents about city layout were found.

## Patches
About 300 m wide with ragged edges, smaller than Villa's 400 m. Shares are of the land; the sea is 16% of the square.

| Patch | Share | What is there |
|---|---|---|
| Old downtown | 1% | shophouses side by side, rooms to rent, small offices; city hall, hospital, market, church, plaza |
| District centre | 2% | four, about 300 m radius: church, park, market, police, fire station, school, terminal, shops |
| Shop street | 11% | 45 m each side of the main roads: shops, eateries, fuel, rooms, some houses |
| Barangay centre | 11% | 78: school, covered court, park, barangay hall, health station, chapel, houses |
| Barangay homes, packed | 18% | mixed small houses, sari-sari stores, narrow back lanes |
| Subdivision | 18% | the Villa houses with yards |
| Riverside homes | 3% | shacks and small rowhouses beside rivers and the bay |
| Port and warehouses | 3% | warehouses, workshops, shacks, eateries, quays |
| Empty lots | 14% | open grass with a house here and there: build and farm |
| Farm plots | 7% | tilled soil |
| Fishponds and dikes | 8% | real ponds with walkable banks and a few huts |
| Mangrove, park and trees | 6% | real mangrove, small groves, camps |

How a patch gets its use: real ponds, mangrove and industry stay what they are. Land with many real houses becomes homes. Land with few becomes lots, farms or trees, or homes if streets are already there. Then every 3 x 3 patches get one barangay centre and at least one open patch.

Measured in the trial run:

| Check | Result |
|---|---|
| Land within 200 m of a building or open ground | 98% (100 m: 94%) |
| Land within 200 m of a building | 97% |
| Land within 500 m of open ground to farm or build | 94% |
| Land within 800 m of a district or barangay centre | 99.9% |

The far 2% is the middle of the ponds and the north-east mangrove.

## Places
World coordinates in metres from the middle at 10.716, 122.560; +x is east, +z is south.

| Name | World x, z | Stands on | Character |
|---|---|---|---|
| Lumang Bayan | 1100, 2480 | the old city centre | shophouses, city hall; the most dead |
| Kampanaryo | -379, -967 | Jaro plaza | bell tower, market |
| Tore Rosas | -1620, 2130 | Molo plaza | church, old streets |
| Asinan | -2550, -90 | Mandurriao plaza | beside the ponds |
| Pamantasan | 1160, 420 | La Paz plaza | schools |
| Daungan | 3000, 1750 | the port | warehouses, quays |

Rivers: Ilog Marilag, Ilog Tagak, Ilog Sampan, and the flood channel Bagong Kanal. Main roads: Abenida Marilag, Daang Habagat, Daang Amihan, Daang Asin, Daang Baybay, Kalye Rosas. Barangay names are in the script. A search of the downloaded data found none of these used for a real place there. Shop signs use the game's own words.

## Roads, water and bridges
- **Roads:** all real, widths as in Villa: 14 m for trunk and primary, 10 m secondary, 8 m streets, 5 m service roads. Concrete slabs, as approved for Villa.
- **Lanes we add:** 3 m wide. Off the main roads every 110 m, and 48 m back lanes into packed blocks, so that the inside of a block is used too.
- **Bridges:** 37 real river crossings, and 8 we add so that a crossing is never much more than 700 m away. More roads cross small creeks and ponds. The three longest get names: Tulay Marilag, Tulay Parola, Tulay Bakawan.
- **Sea:** south and east. It cannot be walked on, as with rivers now.
- **Vehicles:** about 2,560, as many per km2 as Villa: jeepneys on the main roads, tricycles in the barangays, vans and pickups at the port. A working one near every start point. Motorcycles and off-road vehicles come from the Banaue work.

## Buildings
The trial placed 47,500: about 24,800 houses, 3,400 shacks, 1,400 huts, 14,200 shops, shophouses and rooms, 700 public buildings, 80 warehouses and 2,900 camp shelters.

- **From the checked set, no work:** all the houses, `shophouse`, `sari_sari_house`, `carinderia`, `pharmacy`, `hardware_store`, `gas_station`, `public_market`, `school_2f`, `health_station`, `barangay_hall`, `covered_court`, `police_station`, `chapel`, `nipa_hut`, camps.
- **New, 13.** Ten have an old floor plan from before the checked set (`git show 41c35dd:tools/suburb_templates.py`), but must be checked again like the others:

| Building | Size | Start from |
|---|---|---|
| Shack | 5 x 5 | old plan |
| Boarding house, 2 storeys | 11 x 17 | old plan |
| Bakery | 8 x 10 | old plan |
| Water refill shop | 8 x 10 | old plan |
| Convenience store | 10 x 12 | old plan |
| Fire station | 14 x 17 | old plan |
| City hall | 22 x 19 | old plan (municipal hall) |
| Hospital | 24 x 18 | old plan |
| Parish church | 16 x 27 | old plan |
| Warehouse | 20 x 14 and 28 x 20 | old rice mill plan |
| Shophouse, 3 storeys | 8 x 16 | `shophouse` plus a floor |
| Small office, 3 storeys | 14 x 16 | new |
| Jeepney terminal | 20 x 12 | new, one open hall |

In the pictures these 13 are boxes of the planned size. A real campus or hospital is many mapped buildings; we keep one within about 140 to 220 m.

## Phone performance
| | Villa now | City trial |
|---|---|---|
| Buildings | 30,649 | 47,494 |
| Most buildings touching one 32 m chunk | 9 | 10 |
| Most buildings in 5 x 5 chunks (medium view distance) | 158 | 127 |
| Largest region file | 121 KB | 131 KB |
| Map files, packed for the APK | 2.8 MB | 4.7 MB |

Only what is near the player is loaded, so the City should cost about the same as Villa, which ran at 6.9 ms a frame on the PC without drawing. Risks, to be measured:
- Three-storey buildings side by side. Keep them to a fifth of the downtown buildings.
- More dead downtown. The limit of 80 zombies on phones stays.
- Starting a new world with 2,560 vehicles instead of 1,448. Limit: 3 s, as before.
- No real phone figures exist yet for any map.

## Engine work
No change to saves, multiplayer, combat or the building system.

| Piece | Files | Size |
|---|---|---|
| Per-map settings: centre, patches, tables, and a "map" option. The trial does this by swapping modules | `osm_convert.py`, `villa_settle.py`, new `city_patches.py` from the preview script | small |
| The sea as one closed area, the added bridges, one building per campus (written, in the preview script) | same | small |
| The 13 buildings and their outside looks | `suburb_templates.py`, `exterior.gd` | medium |
| Zombie zones for the downtown (1.6 per chunk, as in the old City) and the port | `osm_convert.py` | small |
| Concrete roads for this map, menu text, server text, licence, credits, minimap picture | `chunk_builder.gd`, `ui.gd`, `SERVER.md`, `render_minimaps.gd` | small |
| Bridge sides (low concrete walls) so that a bridge reads as one; shared with Banaue | `chunk_builder.gd` or `exterior.gd` | small |
| Tests that use fixed places in the old City: driving, zones, floors, large buildings | `tests/`, `benchmark.gd` | medium |

The old City files are replaced by the region format Villa uses, and old City saves start a new world.

## Build order
Times are for agents working without waiting; the converter runs are measured, the rest is a guess.

| Step | Time |
|---|---|
| 1. Owner approves the pictures and answers the questions below | |
| 2. Settings, sea, bridges in the converter | 10 min |
| 3. The 13 buildings, checked in all four facings, pictures | 30 min |
| 4. Build the map (1.5 min a run), map checker, fixes | 15 min |
| 5. Menu, minimap, zones, bridge sides | 15 min |
| 6. Tests moved to the new map, full run | 25 min |
| 7. Walk through every kind of patch, screenshots at several zooms to the owner's page | 20 min |
| 8. Owner's phone test | |

About 2 hours of work. Steps 3 and 5 can run beside 4. If time runs out today, the map can go out after step 4 with shophouses, `health_station` and `chapel` in place of missing buildings.

## Questions for the owner
1. **Height:** two and three storeys only? Recommended: yes. Taller buildings need engine work and cost phone speed.
2. **Open land:** 21% is lots and farm plots, more than in the real city, for building and farming. Recommended: keep.
3. **Riverside shacks:** 3% of the land, as in the real city's past. Recommended: keep, as plain homes with ordinary loot.
4. **Danger:** the downtown with the most dead, start points in the housing areas around the middle? Recommended: yes.
5. **Old saves:** City worlds saved on the 1.5 km map start again. Recommended: accept; the old map cannot be kept in the new one.
6. **Fuel:** 92 fuel stations, most of them on real station sites. Villa has 36. Recommended: keep the places, and set how much fuel each holds in the loot discussion.

## Data
Map data (c) OpenStreetMap contributors, ODbL; the finished map needs the same licence file as Villa. Downloads are kept in `build/osm_city/`.
