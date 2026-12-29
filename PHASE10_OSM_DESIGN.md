# Phase 10 redesign: the Suburban map from real Philippine geography

Replaces the "Design" and "Order" sections of `PHASE10_PLAN.md` and the whole of `PHASE10_MAP_PLAN.md`. The "Engine work" already built (large buildings, upper floors) stays.

## Intent

The owner wants maps that capture real Philippine places, at a scale close to Project Zomboid's map. The City (Bayanihan Bay) is too small, has about five trees per building and spawns players in woodland, because its script fills blocks at random. The Suburban map is built from real geography instead.

## Goals

- A map of the area around the highway crossroads in Imus, Cavite, reaching 20 x 20 km.
- Roads, rivers, bridges, farm land, walls and building positions follow the real ones.
- Buildings can be entered. Landmarks (schools, clinics, churches, gas stations, market, mall) sit where the real data marks them.
- Players spawn on residential streets. Trees are scattered greenery, denser only on land marked as planted.
- It runs well on the owner's phone.

## Not goals

- Real interiors, real business or place names, or exact building shapes.
- Better graphics or UI. Those come in later phases.
- Rebuilding Bayanihan Bay. It comes next, with the same tool.

## Constraints

- Source: OpenStreetMap. The game, `README.md` and the repository show "Map data © OpenStreetMap contributors", and the derived map files are published under the ODbL.
- Fictional names throughout. The map stays "Villa Sampaguita", id `suburb`, unless the owner renames it.
- Roads and buildings stay axis-aligned. Angled buildings are turned square; angled roads and rivers look stepped.
- Download size may reach several GB, so it is not a limit.
- The Town map stays. The City data does not change in this work.
- A tool change that needs new software on the owner's PC is asked about first.

## Approaches

1. **Real layout, our buildings (chosen by the owner).** Roads, water and land use from OpenStreetMap, our own buildings placed on the lots. Believable streets, buildings that fit our engine.
2. **Trace everything, including building shapes.** Closest to reality, but needs buildings of any shape and angle.
3. **Hand-designed from real patterns.** No outside data and no engine work, but it would not feel like a real place.

## What the data looks like

Measured on a 3 x 3 km square at 14.4050 N, 120.9400 E on 2026-12-29: 18,679 buildings, median footprint 60 m², 31% at more than 10 degrees off the grid, 63% of road length within 7.5 degrees of it. Surveyed tags include 16 schools, 16 clinics, 20 places of worship, 15 fuel stations and 6 malls.

## Parts

**Converter tool.** Downloads the area in tiles, keeps a local copy outside git, and writes the map files. Size and centre are settings. The same copy gives byte-identical output. Centre: about 14.417 N, 120.940 E, so the 6 km step already holds both the crossroads and the Imus town centre.

**Buildings.** Each footprint becomes the template that best fits its size and use. Storeys follow the data where it says, and otherwise some houses get two. A building is dropped if it cannot be placed with either no gap or at least 2 m to its neighbours (a 1 m gap traps the player), or if its door cannot be reached. The tool reports the share kept. My call: below 70% is a failure to fix.

**Roads, water, walls, soil.** Roads and rivers become small rectangles. A bridge is a road across water. Walls and farm soil are the two new map entries designed in `PHASE10_MAP_PLAN.md`, Task 3. Where a road crosses a wall there is a gate, and a walled area with no opening gets one.

**Storage.** Map blocks are grouped into region files (20 km is about 390,000 blocks). Large buildings are listed per region, not in one file for the whole map.

**New world.** Vehicle keys are decided when an area is first visited, from the world seed, not by reading the whole map at the start. Worlds still differ from each other.

**Vehicles.** Far fewer per km² than the City. My call: about 40. Only vehicles a player has touched are saved.

**Map checker.** Works through the map in sections and still proves that sections connect.

## Order

1. **6 km.** Converter, region files, walls and soil, templates, key and vehicle changes. Preview images to the owner, then a phone test.
2. **10 km.** Same tool, after step 1 runs well.
3. **20 km.** The same. If it runs badly, the largest size that runs well is kept.

Each step is released on its own.

## Done when (for each step)

The checker passes, all tests pass, there are no frames over 100 ms while driving in the PC benchmark, the owner has seen the previews, and the owner has played it on a phone.

## Risks

- Phone memory and frame rate in dense blocks. If they miss, the smallest buildings are thinned.
- Squaring and the 2 m rule may drop many buildings in packed neighbourhoods. Step 1 measures it.
- Mapping quality varies across a 20 km square. Previews show it before release.

## Left to the builder

Region size and format, how footprints are matched to templates, template list, road widths by type, zombie densities, spawn placement, and whether the network protocol number must change.
