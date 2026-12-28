# Phase 7 plan: vehicles

Goal (from ROADMAP): a driver and a passenger can travel across the City map on a server.

## What exists now

- `scripts/vehicle.gd` (161 lines): one generic box car. `CharacterBody3D`, driver peer has authority, `drive(input, delta)` with a single speed/turn model, fuel 0-60, crash impact returned to the player, zombies hit above 3 m/s take 100 damage, engine sound pitched by speed. Interact verbs ENTER / REFUEL / BUSY.
- `scripts/vehicle_trunk.gd`: interaction point that opens container `<vid>_trunk` with table `trunk`.
- `world.gd` (~1080-1166): `vehicle_state[vid] = {pos, rot, fuel, driver}`, RPCs `request_enter`, `request_exit`, `request_refuel`. Saved and loaded. **Every vehicle in the map becomes a node at world start** (`_init_vehicles` then `_make_vehicle` for all).
- `player.gd` (~408-450): `enter_vehicle`, `_drive`, `exit_vehicle`, `take_crash` (health loss, 50% leg fracture above 9 m/s). `in_car` replicates. Joystick is gas and steering, USE exits.
- City chunks hold 353 vehicles (`vehicles: [{x, z, rot, fuel}]`), authored by `tools/author_city.py` (`finish()`): 35% of CBD/market/housing/civic chunks get one car, highways get wrecks and roadblocks. Cars are all the same.
- `world.noise(pos, radius)` exists and wakes zombies. Day and night exist (`GameState.is_night()`, sun in `world.gd`).
- Gas stations are buildings only. No pumps. `fuel_can` item exists (loot in garage, hardware, warehouse, trunk).

## Gaps against the roadmap

| Roadmap item | State |
|---|---|
| 5 models: sedan, pickup, jeepney, tricycle, van | 1 generic car |
| Fuel | fuel number exists, refuel from a can only, no pumps |
| Trunk or cargo space | trunk exists, same table for every car, no capacity |
| Damage from crashes | player takes damage, the vehicle takes none |
| Zombie collisions | works, but no speed-scaled damage, no slowdown by type |
| Engine noise | sound only, zombies do not hear it |
| Headlights at night | none |
| Passengers | none, one seat |
| Spawn rules by zone, fuel at gas stations | one random rule, no pumps |

## Design decisions

1. **Vehicle types are data.** New `scripts/vehicle_db.gd` holds one dict per type: `seats`, `max_fuel`, `burn`, `max_speed`, `accel`, `turn`, `hp`, `trunk_kg`, `size` (collision box), `noise`, `mass_class`. The five types: **sedan** (4 seats, fast, small trunk), **pickup** (3 seats + open bed with a big trunk), **jeepney** (up to 8 seats, slow, big, loud, long bench), **tricycle** (motorcycle with sidecar, 2 seats, very low speed, small and cheap on fuel, no trunk), **van** (5 seats, biggest trunk). `vehicle.gd` reads its stats from the table. No stat is hard-coded elsewhere.
2. **Models are built from boxes in code**, one builder function per type in `vehicle_model.gd`, original shapes with Philippine styling (the jeepney has a long open body, a chrome hood, a roof rack and a painted stripe pattern; the tricycle has a sidecar). A paint colour comes from the vehicle id hash. No imported assets, so the APK stays small.
3. **Seats are slots on the vehicle.** `vehicle_state[vid].seats` is an array of peer ids, `0` for free, seat 0 is the driver. Entering takes the nearest free seat to the player, and the label says "Drive" or "Ride". Passengers have no controls, their node follows the vehicle with a seat offset, their `in_car` flag replicates, and they can exit at any time. If the driver leaves while a passenger remains, the car stops and the driver seat stays free (a passenger who wants the wheel gets out and enters again, the driver seat is the first one offered).
4. **Authority stays with the driver.** Nothing changes in the network model. The vehicle node is driven by the driver's peer and replicated with the existing `Sync`. Passengers and bystanders get position interpolation on the vehicle so it does not jitter. If the driver disconnects, `_on_peer_left` frees all seats and parks the car where it stands (the existing code does it for the single driver).
5. **Damage model is one number plus a visible state.** `hp` per vehicle. Crash impact above a threshold and zombie hits subtract hp, and the same impact hurts every occupant by a share (drivers more than passengers, seat 0 takes the full existing `take_crash`). At 50% hp: smoke from the hood, top speed drops 25%. At 0: the engine stops and cannot start. Hp is saved. Repair uses a repair kit (Phase 6) and the Crafting skill, over a few seconds, at the vehicle. No parts, no tires.

   **Roll-over.** A vehicle flips when a hard turn at speed or a side impact passes a per-type threshold (tricycle easiest, then pickup, jeepney, van, sedan hardest). It is a state, not physics: the model rolls 90 degrees, the engine stops, occupants are thrown out and take heavy damage, and the vehicle loses hp. To right it, a player uses a pipe or crowbar on it (about 10 s, with the Crafting skill shortening it). A vehicle at 0 hp stays a wreck. The flip state is saved.
6. **Zombie collisions scale.** Damage to the zombie is `speed * k`, kills at 6 m/s or more. Every zombie hit costs the vehicle a small amount of hp and slows it, and a heavier type loses less. A pile of zombies stops a tricycle but not a jeepney. Runs over the host with `damage.rpc_id(1, ...)` as today.
7. **Engine noise is a real noise.** While the engine runs the host calls `noise(pos, radius)` once a second, where radius depends on speed and type (idle 15 m, full speed up to 60 m, jeepney louder). Starting the engine is a burst. A new Horn button is optional, see questions. This makes driving a risk, which is the point of the zombie game.
8. **Headlights.** Two `SpotLight3D` per vehicle, created only while the engine is on. They turn on automatically when `GameState.is_night()` or the player is indoors, and the driver can toggle them (small button in the vehicle HUD). Shadows are off. The renderer is mobile, so there is a cap: at most 4 lit vehicles within view at once (nearest first), the rest only draw glowing lamp meshes.
9. **Fuel is finite, and you refuel at pumps.** Driving to a gas station and filling up works. What does not happen is the pump or the world making more fuel. Gas stations get **pumps** (2 or 3 per station, placed by the template) with litres rolled once at world creation and saved. A pump fills a vehicle or an empty can, and when it is dry it stays dry. The pump shows its remaining litres before you commit. A **siphon** action on a parked vehicle moves its fuel into an empty can. `fuel_can` splits into `fuel_can_empty` and `fuel_can` (full, 10 L). The vehicle HUD shows fuel as a bar and a number in litres.

   **Fuel budget.** The pasted reference (5,000 to 25,000 L per city) fits a much larger world and slower driving. Our City is 1.5 km and a car does 13 m/s, so crossing it takes about 2 minutes. I sized from that: tank 40-80 L by type, burn about 0.5 L per 100 m at speed plus a small idle burn, so one full 50 L tank is about 10 km, or 7 City crossings. Budget for the whole City is **about 1,600 L**, split as the reference suggests: pumps 60%, about 1,000 L over the 4 gas stations (12 pumps, 40 to 120 L each, some nearly dry), parked cars 25%, about 400 L (most cars start with 0 to 10 L, a few with more), loose cans 15%, about 250 L (loot tables). That is roughly 320 km of driving, or about 200 City crossings, shared by the whole server and never replaced. All numbers live in `vehicle_db.gd` so we tune after a playtest. If a server with many players turns out to run dry too fast, the fix is a bigger budget, not replenishment.
10. **Spawns follow the zone.** `author_city.py` picks the type from a weight table by district: housing gets sedans, tricycles and the odd pickup, market and CBD get jeepneys and vans, industrial and port get pickups and vans, highways get wrecks. Each entry gets `type`, `hp` (wrecks low), `fuel` and `locked`. About the same count as now (353), a larger share working. A few cars stand at gas stations.

10b. **Keys.** Every working car has a key, unlocked cars excepted (about 1 in 5, decided by the seeded author tool). A key is an item bound to one vehicle (`key` with a `vid` field, shown as "Sedan key"). The host places each key at world creation in a container of a nearby building (within about 60 m, seeded, never in a refillable stack that could be taken before it exists). A locked vehicle shows "Locked" and cannot be entered without its key in the bag. Fallback: **hotwire**, which needs a screwdriver or pipe and Crafting level 2, takes about 15 s, and makes noise at the vehicle. The key stays with the vehicle after you take it, so another player with the key can drive too. Keys are saved with the inventory and the container.
11. **Vehicles stream with their chunk.** 353 car nodes with colliders and lights at world start is too much for a phone. The state dict stays complete on the host, but the **node** is created when a player is within the stream radius and freed when no player is near and nobody is inside. This follows the same plan as chunk streaming in Phase 5. Occupied vehicles are never freed.
12. **Trunk by type.** `trunk` table splits per type (pickup bed holds tools and materials, van holds more, tricycle none). Capacity comes from `trunk_kg`, using the same container capacity code as crates (Phase 6.6).
13. **Everything is host-validated.** Enter, seat change, exit, siphon, repair, refuel at a pump, toggle lights. The client never sets fuel or hp, apart from the driver sending position as today. Exit position is checked against the vehicle (the existing code trusts `pos`; this phase fixes it).
14. **Protocol.** New vehicle fields, new RPCs and the chunk format change, so `PROTOCOL` goes to 4 and `data_version` rises. City saves from v0.4.0 keep players and containers but vehicles reset (the vehicle ids and types change).

## Work breakdown

Each step ends with `tests/run_all.ps1` passing and a commit.

### 7.0 Remove container refill (Phase 6 change)
- Delete the refill scan from `world.gd` (`_refill_containers`, the timer, `_refill_keys`), `refill_due` and `refill_hours` from `item_db.gd`, and `REFILL_HOURS` and `REFILL_CLEAR_RADIUS` from `loot_tables.gd`. `taken_at` and the client `_empty_seen` memory go too. Containers keep their contents and an emptied container stays empty. Loot bags still despawn (that is cleanup, not replenishing).
- Old saves with `taken_at` still load, the field is ignored.
- Update `tests/loot_unit.gd` and the loop test: remove the refill tests, add one that checks an emptied container stays empty after a long clock advance.
- Check loot amounts. With one pass of loot the City must still be survivable. Run the loot-per-building count and compare with the v0.4.0 numbers. If the totals feel thin, raise the table counts, never add a refill. Report the totals to you before 7.1.
- **Result (done):** the first roll is unchanged, so totals equal v0.4.0. About 9,660 containers and 16,550 stacks in the City: food 7,000, drink 4,700, medical 1,850, ammo 3,400, firearms 108, fuel cans 439. Plenty for one pass. **Problem for 7.6:** 439 loot cans is about 4,400 L at 10 L each, far above the 250 L can budget, so 7.6 must cut the `fuel_can` weights in the loot tables (to about 25 cans), and empty cans become the common find. **Done in 7.6:** full cans now come only from car trunks (at most about 30 City-wide, 300 L if every trunk is opened), empty cans are common in garages, hardware stores, warehouses, stores and trunks.
- Update `PHASE6_PLAN.md` with a note that refill was removed in Phase 7. Update the ROADMAP line that mentions it.

### 7.1 Vehicle data and models
- `vehicle_db.gd` with the five types and the weight tables. Unit test: every type has every required key, seats at least 1, the numbers sit in range.
- `vehicle_model.gd` builds the five models. Collision box per type from `size`.
- A tool script `tools/render_vehicles.gd` renders the five models next to each other to a PNG for your review, like `render_map.gd`.

### 7.2 Driving model per type
- `vehicle.gd` reads accel, speed, turn, drag and burn from the type. Reverse and brake feel the same on all types, steering is speed-scaled.
- Ground snap stays `position.y = 0.0`: the City is flat, bridges included, so no new rule is needed (checked in 7.2).
- Unit test: the top speed, the turn rate and the fuel burn per type, in a headless physics step.

### 7.3 Seats and passengers
- Seat array in `vehicle_state`, `request_enter(vid)` returns a seat, `request_seat(vid, seat)`, `request_exit`.
- Passenger follow and look. Verbs "Drive" and "Ride" in the interact button, "Full" when no seat is free.
- Host cleanup on disconnect and on a vehicle being freed.
- Interpolation on remote vehicles.
- Tests (two-process): driver enters, passenger enters, both see each other, driver drives 40 m, passenger sees the vehicle there and exits.

### 7.4 Damage, roll-over, zombie collisions, repair
- `hp` with crash and zombie hits, the 50% and 0% states with smoke and engine stop, occupant damage by seat.
- Speed-scaled zombie damage and slowdown. Repair action using a repair kit. Roll-over state, ejection damage, and right-the-vehicle action.
- Tests: a crash at known speed gives the expected hp loss, a stopped engine does not start, repair restores hp and uses the kit.

### 7.5 Engine noise and headlights
- Host noise tick while the engine runs, a burst on start.
- Spotlights, night auto switch, driver toggle, the cap of 4 lit vehicles.
- Tests: noise wakes a zombie in range and not outside the range. A headless light count check.

### 7.6 Fuel: pumps, cans, siphon (done: the tank flap is its own interaction point on the vehicle, pumps are template `pumps` entries that become `pump` containers, 10 pumps in the City)
- Pump object, state, template placement in both gas stations, `fuel_can_empty` item, fill and siphon RPCs, the HUD fuel bar. Fuel is finite, no recovery.
- Pumps appear in the map checker rules (every gas station template has a pump).
- Tests: fill a can, fuel a car at the pump, siphon a parked car, a pump runs dry and stays dry.

### 7.6b Keys and hotwire  (done: keys are dynamic items `key:<type>:<vid>`, 80% of vehicles keyed, hotwire needs Crafting 2 and pipe/hammer/knife)
- `key` item bound to a vehicle id, seeded placement in nearby containers at world creation, `locked` flag, enter check on the host, hotwire action with noise.
- Tests: a locked car refuses entry, the right key opens it, the wrong key does not, hotwire needs the skill and the tool, keys survive save and load.

### 7.7 Spawn rules and streaming (done: types, hp and fuel by district; nodes streamed 140 m in, 190 m out; protocol 4, save version 4. Old saves keep their vehicles; a vehicle with no type loads as a sedan. No vehicles were added at gas stations, forecourts are kept clear for pumps.)
- `author_city.py` writes `type`, `hp`, `fuel` by district. Regenerate the City, the checker passes, preview PNGs updated.
- Vehicles stream by distance. Test that 353 vehicles do not exist as nodes at world start, and that one appears when a player nears it.
- `PROTOCOL` to 4, `data_version` up.

### 7.8 Cross-City test, performance and release (done: `tests/run_city_drive.ps1`, `tests/city_drive_client.gd`, `tests/drive_helper.gd`; `tools/benchmark.gd ... drive`; version 0.5.0. The trip is 582 m, not 800: the west bank highway from the start vehicle to the east end of the CBD. A dry-pump flake is avoided by picking the fullest pump from the world seed.)
- Scripted test: a server with two clients, driver and passenger drive from the west bank to the CBD (about 800 m), fuel up at a pump on the way, run over a few zombies, park and exit. Passes only if both players arrive and the vehicle is where they left it after a save and reload.
- Benchmark (the 5.8 tool): frame time while driving at full speed through the CBD with streaming on, and memory with 8 loaded vehicles.
- Version bump to 0.5.0, rebuild the APK, GitHub release (per the release rule).

## Order and sizes

7.0 first (small and independent). Then 7.1. 7.2 and 7.3 next, they set how it feels. 7.4 to 7.6 are independent and can go in any order. 7.7 needs 7.1 and 7.6. 7.8 closes the phase.

Rough effort: 7.0 small, 7.1 medium, 7.2 small, 7.3 large (network), 7.4 medium, 7.5 small, 7.6 medium, 7.7 medium, 7.8 small.

## Decisions confirmed

- Keys and hotwire are in this phase.
- One control scheme for all five: joystick left and right steer, up is gas, down is brake and reverse.
- Cars can flip.
- Horn is in (7.5).
- Vehicle density stays near today's count.
- Fuel is finite, no replenishing. Refuelling at pumps works until a pump is dry. Budget about 1,600 L for the City.
- Item replenishing is removed everywhere. Phase 6 container refill is taken out in step 7.0.

## Questions for you

(none open)




## Out of scope for Phase 7

Vehicle parts and tyres, towing, boats, bicycles, drive-by shooting from a seat, car radio, trunk persistence beyond what containers already do, death and respawn (Phase 8), chat (Phase 9), new maps (10, 11).
