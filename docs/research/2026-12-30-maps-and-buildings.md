# Research: maps and buildings (2026-12-30)

## How to read the tags

- **[V]** The page or file was opened and the fact read from it.
- **[S]** Taken from a search-engine summary. The page was not opened, so the fact-to-URL match is not checked.
- **[2nd]** Secondary or unofficial source (fan site, forum, Scribd, listing, news).
- **UNCONFIRMED** No source found. Do not treat as fact.
- **PROPOSAL** A design suggestion, not a researched fact.

Pages that refused automated access (403/404) and were therefore not read: pzwiki.net Mapping, projectzomboid.com blog posts, pzmap.org, DHSUD BP 220 PDF.

## 1. Project Zomboid

### Verdict on the pasted claims

| Claim | Verdict |
|---|---|
| 300x300-tile cells, 10x10 chunks (Build 41) | Supported by community sources [S][2nd] https://pzfans.com/HowBigIsProjectZomboidMap/ and https://steamcommunity.com/sharedfiles/filedetails/?id=2815966702 |
| Build 42: 8x8 chunks | Supported by community sources. Cells also changed to 256x256, which the pasted text omits. 32x32 chunks per cell. [S][2nd] https://github.com/kaatbailey/PZMapCreation , https://tools.supercraft.host/tools/project-zomboid-map-reset ; cell size [V][2nd] https://pzfans.com/HowBigIsProjectZomboidMap/ |
| BuildingEd and .tbx templates | Confirmed. The TileZed source holds `BuildingEditor/buildingwriter.cpp` and `BuildingTemplates.txt` [V] https://github.com/Unjammer/TileZed . BuildingEd is part of TileZed, not a separate program [S] https://github.com/timbaker/pzworlded |
| Camera-side walls drop to stubs | Confirmed for 42.21: south and east walls of the room you are in drop to short stubs and still block movement, sound and zombies [V][2nd] https://pzfans.com/project-zomboid-walls-not-disappearing/ . The "0.3 m" stub height is UNCONFIRMED |
| Unseen rooms are dark | **Outdated.** Build 41 darkened them. Build 42 removed most of it; it is off by default in 42.21 [V][2nd] https://pzfans.com/project-zomboid-walls-not-disappearing/ ; developer comment quoted on Steam [S][2nd] https://steamcommunity.com/app/108600/discussions/0/595155668457014812/ |
| Dark until the door is opened | UNCONFIRMED |
| Build 42 "tile rules and furniture clutter groups" randomise similar houses | UNCONFIRMED |
| Chunk streaming saves looted containers and corpses to disk | Only one-file-per-chunk saves found [S][2nd] https://tools.supercraft.host/tools/project-zomboid-map-reset |

### Tools and pipeline

- Workflow: terrain bitmaps, convert to TMX, lay cells out in WorldEd, make buildings in BuildingEd, place them in WorldEd, hand-detail in TileZed [S][2nd] https://www.brainbound.blog/pz-editor-mapping-guide
- WorldEd source [S] https://github.com/timbaker/pzworlded
- A .tbx file has: building width and height, used tiles, used furniture, rooms (Name, InternalName, Color), floors, per-floor room grid, tile layers, objects (position, direction, door frames, curtains, shutters), roofs (RoofType, Depth, cap and slope tiles) and properties. Element names read from the writer code [V] https://github.com/Unjammer/TileZed/blob/master/src/tiled/BuildingEditor/buildingwriter.cpp
- Templates map a category (walls, doors, door frames, curtains) to one tile per facing, mostly West and North [V] https://github.com/Unjammer/TileZed/blob/master/BuildingTemplates.txt
- Rooms are `RoomDef` rectangles. One room may be several adjacent rectangles. Every floor tile in a room belongs to exactly one. BuildingEd creates them automatically; elsewhere a flood fill splits rooms where floor tiles differ or walls intervene [V] https://github.com/Unjammer/TileZed/blob/master/docs/TileZed/RoomDefecator.html
- Parts of the first Muldraugh were built before the building editor existed and were later rebuilt [S] https://projectzomboid.com/blog/news/2013/11/next-steps/
- Build 42.20 reworks seven towns including Muldraugh and West Point, with unique buildings [S] https://projectzomboid.com/blog/news/2026/07/42-20-the-big-glow-up/

### Loot

- Loot is keyed by room name, then container type. A `procList` picks named tables with min/max values [S][2nd] https://theindiestone.com/forums/topic/38165-quick-guide-how-to-mod-the-loot-distribution-system-distributionslua-proceduraldistributionslua/
- Room names include `kitchen`, `bathroom`, `livingroom`, `bedroom` (list dated, Build 41.65) [S][2nd] https://theindiestone.com/forums/index.php?/topic/44603-comeplete-list-of-room-defintions-as-of-4165/
- One community extract counts 1418 container loot lists in 42.20 [S][2nd] https://github.com/TacoBestialIntergalactico/PZ-Loot-Containers

### Scale and density

- Unofficial reconstruction of the Build 42 vanilla map: 4,065 source cells, 9,546 building TBX files, 156,100 RoomDefs, 37,367 objects, 413 tilesets. These are reconstructions, not the original files [V][2nd] https://github.com/Unjammer/PZ_Vanilla_map_b42
- Filled cells span 78 x 63 cells; about 849 cells in that rectangle have no town map [V][2nd] https://pzfans.com/HowBigIsProjectZomboidMap/
- Muldraugh on 42.20.4: 504 buildings, 234 with kitchen, bedroom and bathroom, 5 with a basement [S][2nd] https://pzmap.org/wiki/locations/muldraugh (URL match especially uncertain)
- Older version: 342 buildings in Muldraugh, 40 of them special [S][2nd] https://pzwiki.net/wiki/Knox_County
- Muldraugh is based on the real town and the map on the Fort Knox / Louisville area [S] https://pzwiki.net/wiki/Knox_County
- Percent of land built vs open: **UNCONFIRMED**. Only a qualitative "mostly farmland, forest and road" [S][2nd] https://low.ms/knowledgebase/project-zomboid-map
- Typical PZ house plans: **UNCONFIRMED** beyond "living room, bedrooms, kitchen, bathroom" [S][2nd]

## 2a. Philippine subdivisions and houses

### BP 220 (economic / socialized) [V] https://lawphil.net/statutes/repacts/ra2008/irr_bp220_2008.html

| Item | Economic | Socialized |
|---|---|---|
| Lot, single detached | 72 m² | 64 m² |
| Lot, duplex / single attached | 54 m² | 48 m² |
| Lot, rowhouse | 36 m² | 28 m² |
| Frontage, single detached regular or corner | 8 m | 8 m |
| Frontage, duplex | 6 m | 6 m |
| Frontage, rowhouse | 4 m | 3.5 m |
| Minimum floor area | 22 m² | 18 m² |

- Setbacks: front 1.5 m, side 1.5 m, rear 2.0 m.
- Rowhouses: at most 20 units and 100 m per block.
- Block length at most 400 m; over 250 m needs a 2 m alley near the middle.
- Road right-of-way: minor 6.5 m; major 8 to 15 m by project size; collector 8 to 10 m; alley 2 m; pathwalk 3 m, at most 60 m long; motor court 6 m.
- Parks and playgrounds: 3.5% of gross area at 150 units/ha or fewer, rising to 9% above 225. Community facilities: 1.0% to 2.0%.
- Doors: 2.0 m high; widths main 0.80 m, bedroom 0.70 m, bathroom 0.60 m.
- Stairs: width at least 0.60 m, riser at most 0.25 m, tread at least 0.20 m.

### PD 957 (open market / medium cost)

- Lot, single detached: open market 120 m²; duplex 96; rowhouse 60 [S][2nd] https://www.scribd.com/document/460340845/BP-220-vs-PD-957-pdf
- Floor area: open market 42 m², medium cost 30 m² [S][2nd] https://philpropertyexpert.com/wp-content/uploads/2017/11/IRR-PD-957.pdf
- Projects of 1 ha or more: at least 30% non-saleable land [S][2nd] https://www.studocu.com/ph/document/tarlac-state-university/bs-architecture/pd-957-summarized-pd-957-summarized/126537157

### National Building Code (PD 1096 IRR) [V] https://iibh.org/kijun/pdf/Philippines_02_IRR_of_NBC_of_the_Philippines.pdf

- Room minimums: habitable 6.00 m² (least side 2.00 m); kitchen 3.00 m² (1.50 m); bath and toilet 1.20 m² (0.90 m).
- Ceiling: 2.40 m with artificial ventilation, 2.70 m with natural ventilation.
- R-1 setbacks (new subdivisions): front 4.50 m, side 2.00 m, rear 2.00 m. R-2 basic: 3.00 / 2.00 / 2.00. R-1 has no walls on property lines.
- Commercial and institutional front setback: 5 to 8 m depending on road width.
- Fences over 1.80 m count as an accessory structure; at or below 1.80 m is minor work.
- Residential front fence height limit: **UNCONFIRMED** (secondary sources disagree: https://www.respicio.ph/commentaries/setbacks-fence-height-fire-exits-and-egress-key-rules-under-the-national-building-code-philippines ).

### Real house examples

- 82 m² 3-bedroom bungalow: living 10.5 m², dining 10.9, kitchen 7.8, rear door to a dirty kitchen and laundry [S][2nd] https://pinoyhousedesigns.com/simple-3-bedroom-bungalow-house-design/
- 82 m² 3-bedroom, 2-bath with dirty kitchen and front porch, 167 m² lot [S][2nd] https://www.pinoyeplans.com/listing/three-bedroom-bungalow-house-plan-shd-2017032/
- 2-storey townhouse, 2 bedrooms: about 35 to 44 m² floor on a 35 to 40 m² lot (listings disagree) [S][2nd] https://www.zipmatch.com/house-and-lot/lumina-homes-tanza
- Dirty kitchen is an outdoor second kitchen [S] https://en.wikipedia.org/wiki/Dirty_kitchen

## 2b. Philippine towns and blocks

- Poblacion: central plaza bounded by church and convento, town hall and prominent houses, on a grid [S][2nd] https://www.batangashistory.date/2025/12/churchplazaheritage-colonial-urban.html
- Plaza sizes: Dauin about 0.75 ha; Zamboanguita over 1 ha [S][2nd] https://www.philstar.com/lifestyle/modern-living/2016/04/22/1575677/unique-character-negros-town-plazas
- Town block dimensions: **UNCONFIRMED**.
- Public market floor split: stalls about 60%, circulation 35%, offices and toilets 5%. Stalls 2 to 4 m² (wet goods, produce), 5 to 9 m² (shops) [S] https://bir-cdn.bir.gov.ph/BIR/pdf/RMC%20No%2064-2014.pdf

## 2c. Forest and rural

- Lowland dipterocarp layers: understory 10 to 20 m, canopy 20 to 30 m, emergents above 30 m [S] https://davaoresearchjournal.ph/index.php/main/article/download/500/269 (URL match uncertain; also check https://www.researchgate.net/publication/370369897_Tree_diversity_composition_and_stand_structure_of_lowland_tropical_forest_in_Prosperidad_Agusan_del_Sur_Philippines )
- Dipterocarp stands reach 45 to 65 m with a dense three-layered canopy [S] https://www.oneearth.org/ecoregions/mindanao-eastern-visayas-rainforests/
- Another scheme (Mt. Makiling): understorey 1.5 to 2 m, sub-canopy 2 to 6 m, canopy 6 to 15 m [S] https://www.ncbi.nlm.nih.gov/pmc/articles/PMC7655786/
- Wild forest tree spacing or stems per hectare: **UNCONFIRMED**.
- Coconut planting: 8 to 10 m apart [S] https://nast.dost.gov.ph/images/pdf%20files/Publications/Bulletins/NAST%20Bulletin%20no.%208%20-%20Modernization%20of%20the%20Coconut%20Industry.pdf ; dwarf 7 to 8 m, tall 9 to 10 m [S] https://coconuthandbook.tetrapak.com/chapter/plantation
- Bahay kubo: raised on stilts, usually one room, space underneath is the silong [S] https://en.wikipedia.org/wiki/Bahay_kubo
- Ifugao house on stilts: about 16 to 20 m² [S] https://downloads.unido.org/ot/48/10/4810240/15001-20000_15600.pdf
- Ifugao terraces: some paddies under 2 m wide, not all stone-walled [S] https://www.fao.org/4/a1122e/a1122e19.pdf . Wall heights: **UNCONFIRMED**.
- Rice paddy parcel size: **UNCONFIRMED**.

## 3. Building types

Footprint and source columns are research. "Rooms" is **PROPOSAL** for every row unless the note says otherwise. Areas are floor or lot areas as the source states them, which is not always the ground footprint. Where only an area is known, pick the metre dimensions in design.

| # | Type | Sourced size | Source | Rooms (PROPOSAL) |
|---|---|---|---|---|
| 1 | Socialized rowhouse | floor 18 m² min, lot 28 m², frontage 3.5 m [V] | BP 220 (lawphil) | sala-kitchen, bath, sleeping area |
| 2 | Economic rowhouse | floor 22 m² min, lot 36 m², frontage 4 m [V] | BP 220 | sala, kitchen, bath, bedroom |
| 3 | Economic duplex | lot 54 m², frontage 6 m [V] | BP 220 | two mirrored units |
| 4 | Economic single detached | lot 72 m², frontage 8 m [V] | BP 220 | sala, kitchen, bath, 2 bedrooms |
| 5 | Townhouse, 2 storey | 35 to 44 m² floor [S][2nd] | zipmatch (2a) | sala, kitchen, bath; 2 bedrooms up |
| 6 | Bungalow, 3 bedroom | 82 m² floor [S][2nd] | pinoyeplans (2a) | porch, sala, dining, kitchen, 3 bedrooms, 2 baths, dirty kitchen (from the plans) |
| 7 | Open-market house | lot 120 m² [S][2nd] | PD 957 (2a) | garage, sala, dining, kitchen, 3 bedrooms, 2 baths, maid's room |
| 8 | Bahay kubo / nipa hut | UNCONFIRMED (Ifugao variant below) | Wikipedia (2c) | one room, silong |
| 9 | Ifugao house | 16 to 20 m² [S] | UNIDO (2c) | one room on stilts |
| 10 | Sari-sari store | about 2 x 4 m [S] | https://scispace.com/papers/the-sari-sari-store-informal-retailing-in-the-philippines-5d2sc56ajx | counter, stock shelves, attached to a house |
| 11 | Carinderia | 15 to 18 m² (plumbing table, not a survey) [S] | BIR RMC 64-2014 (2b) | counter, tables, kitchen |
| 12 | Market stall | 2 to 4 m² or 5 to 9 m² [S] | BIR RMC 64-2014 | single stall |
| 13 | Public market hall | total UNCONFIRMED | BIR RMC 64-2014 | stall rows, aisles, office, toilets |
| 14 | Convenience store | about 120 m² [S][2nd] | https://businesstips.ph/how-to-get-7-eleven-franchise-in-the-philippines/ | sales floor, counter, stockroom |
| 15 | Fast food | 200 to 500 m² [S][2nd] | https://www.pfa.org.ph/phbrands-page/jollibee | dining, counter, kitchen, storage, toilets |
| 16 | Gas station | lot 100 m² min [S] | https://legacy.doe.gov.ph/sites/default/files/pdf/issuances/dc_2003-11-010.pdf | pump canopy, cashier, store |
| 17 | Branded gas station | lot 1,000 m², frontage 35 m [S][2nd] | https://www.pinoymoneytalk.com/how-to-franchise-total-gas-service-station-philippines/ | pumps, store, office, toilets |
| 18 | Pharmacy | 15 m² min [S][2nd] | https://pinoynegosyo.net/pharmacy-business-1237.html | counter, stockroom |
| 19 | Bakery | 9.3 m² min floor [S] | https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/10/39219 | counter, oven room, flour store |
| 20 | Water refilling station | refilling room 9.5 m² min [S] | https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/10/48321 | filling room, washing area, counter |
| 21 | Classroom block | classroom 7 x 9 m [S] | https://www.dpwh.gov.ph/DPWH/sites/default/files/issuances/DO_182_S2004.pdf | row of classrooms, corridor, toilets |
| 22 | Day care center | room about 48 m² for 20 children [S] | https://openjicareport.jica.go.jp/pdf/11641115_08.pdf | playroom, toilet |
| 23 | Barangay health station | 70 m² model [S] | https://www.washinhcf.org/wp-content/uploads/2025/04/DOH_PHILIPPINE-HEALTH-FACILITY-DEVELOPMENT-PLAN-2020_2040.pdf | waiting, consult, treatment, pharmacy, toilet |
| 24 | Barangay hall | UNCONFIRMED (health room about 24 m² inside one) | JICA (row 22) | office, session hall, lockup, toilet |
| 25 | Covered court | 16 x 30 m [S] | https://negrosnowdaily.com/p5-25-m-covered-court-offers-new-space-for-farthest-barangay-in-e-b-magalona/ | court, stage, toilets |
| 26 | Police station | 288 m² floor, 2 storey [S] | https://pro8.pnp.gov.ph/2019/04/01/pro8-pushes-100-two-storey-standard-type-building-police-stations-in-ev/ | desk, offices, cell, armory |
| 27 | Barangay evacuation center | 144 m² floor, 2 storey [S] | https://pia.gov.ph/news/dpwh-completes-new-barangay-evacuation-center-in-maria-aurora/ | halls, kitchen, toilets |
| 28 | Large evacuation center | 543.2 m², 2 storey, 60 double-deck beds [S] | https://punto.com.ph/dpwh-completes-modern-evacuation-center-in-baler/ | dormitory, clinic, kitchen, toilets |
| 29 | Parish church, small | about 59 x 14 m [S][2nd] | https://www.flickr.com/photos/reynaldnunez/5158191336 | nave, altar, sacristy, choir loft |
| 30 | Parish church, large | about 70 x 25 m [S] | https://en.wikipedia.org/wiki/San_Bartolome_Church_(Malabon) | nave, sacristy, belfry, convento |
| 31 | Grain warehouse | about 10 x 30 m for 10,000 bags [S] | https://amtec.ceat.uplb.edu.ph/wp-content/uploads/2019/07/PNS-PAES-419-2015-Agricultural-Structures-Warehouse-for-Bag-Type-Storage-of-Grains.pdf | stack floor, office, loading door |
| 32 | Municipal hall | UNCONFIRMED | | lobby, offices, session hall, records |
| 33 | Elementary school compound | UNCONFIRMED (see row 21) | | classroom blocks, office, flag ground |
| 34 | Shophouse | UNCONFIRMED | | shop below, home above |
| 35 | Apartment row | UNCONFIRMED | | repeated units, shared wall |
| 36 | Boarding house | UNCONFIRMED | | bed rooms, shared bath and kitchen |
| 37 | Mall / supermarket | UNCONFIRMED | | sales floor, stalls, stockroom |
| 38 | Hardware store | UNCONFIRMED | | sales floor, yard |
| 39 | Fire station | UNCONFIRMED | | truck bay, bunk room |
| 40 | Hospital / rural health unit | UNCONFIRMED | | wards, ER, pharmacy |

Sourced size: rows 1 to 7, 9 to 12, 14 to 23 and 25 to 31. No sourced size: rows 8, 13, 24 and 32 to 40.

## 4. What this means for the game (PROPOSAL)

- Draw templates on a 1 m grid and check each room against the Building Code minimums in 2a.
- Residential variety comes first from types 1 to 9, which have different frontages and lot sizes.
- Use lots, not bare buildings: the gap between house and lot line (setbacks, dirty kitchen, fence) is what makes a suburb read as open.
- Town centre: plaza, church, municipal hall and market around it, shops on the streets behind.
- Tag rooms and key loot by (room type, furniture type).
- Cut away only the south and east walls of the current room.
