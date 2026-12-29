# Phase 10 plan: the Suburban map

Goal (from ROADMAP): a second handcrafted map that passes the map checker and is covered by a playtest.

## Why

The owner playtested the City and found it too small for a playthrough. At 5 m/s it takes 5 minutes to walk across, and under 2 minutes to drive. The new map should feel like a Project Zomboid map in scale and structure: large, with separate settlements, long roads and countryside between them, and houses that can all be entered. It takes that feel only. Layout, names, buildings and art are our own.

## What exists

- `tools/author_city.py` and `tools/city_templates.py` generate the City. `tools/check_map.gd` and `tools/render_map.gd` check and draw any map.
- Every building must fit inside one 32 m chunk (`map_data.gd`, `_check_chunk`).
- Maps have roads, water, buildings, trees and vehicles. They have no walls, fences or farm soil.
- There are no upper floors.
- Starting a new world reads every chunk to place vehicle keys (`scan_world`), so that time grows with map area.

## Approaches

1. **A new generator, `tools/author_suburb.py` (chosen).** It copies what it needs from the City generator. The City output cannot change by accident.
2. One shared generator for both maps. Less duplicated code, but a change for the suburb could alter the City.
3. Hand-written chunk files. Not practical for about 8,800 chunks.

## Design

- **Name and size:** Villa Sampaguita, 94 x 94 chunks (3,008 m square, 9 km²).
- **Patterns, from real Philippine suburbs:**
  - A national highway crossing the map, with strip shops, gas stations and waiting sheds.
  - A town centre with a plaza, church, public market and barangay hall.
  - About six walled subdivisions of different sizes, each with two guarded gates.
  - Dense barangay strips with narrow streets between the subdivisions.
  - A mall with a parking lot, two or more schools, small clinics.
  - Vacant lots, tree belts and open countryside between settlements.
  - Farm land with isolated farmhouses along the edges.
- **Mall:** a block of shop buildings in neighbouring chunks, about 5 hectares with parking. It is not one building.
- **Walls:** a new chunk entry, `walls`. Walls are solid, cannot be climbed, stop vehicles and block zombie paths.
- **Farm soil:** a new chunk entry, `soil`, drawn as tilled ground. No pre-grown crops. Players build planters as before. Farmhouses hold extra farming loot.
- **New templates:** clinic, guard house, waiting shed, mall shops, farmhouse.
- **Jeepney routes:** parked jeepneys and waiting sheds on the highway. No moving traffic.
- **Zombies:** lower density than the City, highest at the mall and town centre, very low in farm land.
- **Menu and server:** the map is selectable in the game and in the server config.
- **Release:** version 0.8.0.

## Order

1. A rough 3 km map (roads and houses only). Measure new-world time, server start, APK size and frame rate. If it is too slow, fix that before detailing.
2. Walls and soil, then templates, then districts.
3. Preview images for the owner before release.

## Done when

The checker passes, all tests pass, the benchmark has no frames over 100 ms while driving, and the owner has seen the previews and played the map.

## Not in this phase

Enlarging the City (the next step after this one), upper floors, buildings larger than a chunk, moving traffic, the Forest map.

## Left to the builder

Exact layout, wall height and look, template floor plans, vehicle count (keep the save small), zombie densities.
