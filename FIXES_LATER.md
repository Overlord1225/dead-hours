# Fixes for after all the phases

Owner's decision (2026-12-29): these wait for the priority list that follows the last phase (UI/UX, assets, controls, bug fixing, features, polish).

## From the 0.9.1 test

- Villa Sampaguita: map generation is still broken and houses are too close. Wanted: fewer houses with real gaps; yard walls stay and become proper yards with gates.
- Attack: a joystick appears while using the ATTACK button. Change it.

## Found earlier, not fixed

- Causes and measurements of the 0.9.0 map problems: `.superpowers/sdd/playtest-0.9.0-diagnosis.md` (local only). Includes closed yards, small interiors, near walls hiding the player and neighbours' roofs covering the house.
- Crafting at a workbench, barricade-kit door selection and zombie bites reach through walls.
- Respawn beside a bed does not check for a wall.
- Holding ATTACK still with a gun fires a round before the player can drag to aim.
- `scripts/server.gd` logs "Loaded saved world" even when the save is discarded.
- On Villa Sampaguita the map checker no longer checks that each zone has reachable open ground.

- Possibly serious, not verified on devices: a joining client may get no updates for things that already existed on the host (the first zombies, the host player, vehicles), so they look frozen. Seen in the headless multiplayer test (`Node not found: "World/Entities/Z1/Sync"`).

## Features and mechanics for after the phases

The owner wants missing features and extra mechanics filled in after all the phases.

- Flashlights, to see farther at night.
- Rifle scope, to extend sight with a long gun.

## Server password (0.10.0)

- The join password keeps an ordinary client out, not a modified one. Until it is dropped after 10 s, an unverified peer can still send world requests (`world.gd` RPCs check only `is_server`, for example `request_drop`), and it can reconnect. Fix: check `Net.is_verified` in every `any_peer` RPC.
- A PvP hit has no wall or rate check on the host.
