# Phase 10 plan: the Suburban map

Goal (from ROADMAP): a second handcrafted map that passes the map checker and is covered by a playtest.

## Why

The owner playtested the City and found it too small for a playthrough. At 5 m/s it takes 5 minutes to walk across, and under 2 minutes to drive. The new map should feel like a Project Zomboid map in scale and structure: large, with separate settlements, long roads and countryside between them, and houses that can all be entered. It takes that feel only. Layout, names, buildings and art are our own.

## What exists

- `tools/author_city.py` and `tools/city_templates.py` generate the City. `tools/check_map.gd` and `tools/render_map.gd` check and draw any map.
- Every building must fit inside one 32 m chunk (`map_data.gd`, `_check_chunk`).
- Maps have roads, water, buildings, trees and vehicles. They have no walls, fences or farm soil.
- There are no upper floors: players and vehicles are pinned to ground height, and zombies path on one 2D grid.
- A building has one door.
- Starting a new world reads every chunk to place vehicle keys (`scan_world`), so that time grows with map area.

## Approaches

1. **A new generator, `tools/author_suburb.py` (chosen).** It copies what it needs from the City generator. The City output cannot change by accident.
2. One shared generator for both maps. Less duplicated code, but a change for the suburb could alter the City.
3. Hand-written chunk files. Not practical for about 8,800 chunks.

## Approaches for upper floors

1. **Real stacked floors (chosen).** Stairs, hidden floors above the player, zombies that follow. Touches movement, pathfinding, combat, loot, sync and saves.
2. Separate interior screens reached by teleporting stairs. Cheaper, but zombies cannot follow, so upstairs is a free safe room.
3. Taller buildings that cannot be climbed. Looks only.

## Engine work

**Large buildings.** A building may cross chunk borders. It is cut into chunk pieces at load time, so streaming is unchanged. Ids stay stable. A building may have several entrances.

**Upper floors.**

- Up to 3 storeys: ground plus two.
- Stairs are walked, with no button and no loading.
- The floors above the local player are hidden, as roofs are now.
- Every player, zombie, container, door and dropped item has a floor. Sight, hits, loot reach and speech bubbles only work on the same floor. Noise carries between floors. Chat reaches everyone.
- Zombies follow players up and down the stairs.
- No jumping or falling from windows.
- Vehicles stay on the ground floor. Building and placing objects is ground floor only in this phase.
- Saves keep the floor. The network protocol number goes up.

The City does not change. Its buildings stay one storey until it is enlarged.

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
- **Mall:** one large two-storey hall with shop sections and several entrances, about 5 hectares with parking.
- **Upper floors:** two-storey houses in the subdivisions, apartments and shophouses in town, upper wards and classrooms in the clinic and schools.
- **Walls:** a new chunk entry, `walls`. Walls are solid, cannot be climbed, stop vehicles and block zombie paths.
- **Farm soil:** a new chunk entry, `soil`, drawn as tilled ground. No pre-grown crops. Players build planters as before. Farmhouses hold extra farming loot.
- **New templates:** clinic, guard house, waiting shed, mall shops, farmhouse.
- **Jeepney routes:** parked jeepneys and waiting sheds on the highway. No moving traffic.
- **Zombies:** lower density than the City, highest at the mall and town centre, very low in farm land.
- **Menu and server:** the map is selectable in the game and in the server config.
- **Release:** version 0.8.0.

## Order

1. Large buildings, on a test map.
2. Upper floors, on a test map: one two-storey house first, with a frame rate check on a phone, then the rest.
3. A rough 3 km map. Measure new-world time, server start, APK size and frame rate. Fix slowness before detailing.
4. Walls and soil, then templates, then districts.
5. Preview images for the owner before release.

## Done when

The checker passes, all tests pass, the benchmark has no frames over 100 ms while driving, and the owner has seen the previews and played the map.

## Not in this phase

Enlarging the City (the next step after this one), more than 3 storeys, basements, building on upper floors, moving traffic, the Forest map.

## Left to the builder

Exact layout, wall height and look, template floor plans, vehicle count (keep the save small), zombie densities.
