# Phase 8 plan: survival, weather, persistence and death

Goal (from ROADMAP): quit and restart a server and find everything where you left it, and die and recover your items.

## What was there

Hunger, thirst, fatigue, wounds, bleeding, infection, a day and night clock, rain and fog, cold and wet clothing, autosave, saved characters, a loot bag object nobody created yet, and a game over that deleted the world when everyone died.

## Decisions

1. **Summer weather.** Clear, overcast, rain, storm. Fog, cold, freezing and wet clothing are gone. Temperature runs 20 to 35 C. Above 28 C the heat raises thirst by up to 40% for anyone outdoors. Rain fills barrels at 0.5 L per tick, a storm at 1.0. A storm adds lightning flashes and thunder. Each weather picks the next from a table (`GameState.WEATHER_NEXT`).
2. **Status effects with an icon, a cause and a cure:** bleeding, broken bone, infected, sick (new), heavy load (new), hungry, thirsty, tired. The HUD draws one chip per effect, the Body tab lists cause and cure.
3. **Sick.** Rotten food always, raw food 50%, dirty water 60%. Lasts 90 to 120 s. Thirst x2, hunger x1.5, slow health drain. Cure: rehydration salts (new medical item in pharmacies, wards and bathrooms) or wait.
4. **Heavy load.** More than 75% of the bag limit: 15% slower, sprint drains stamina 40% faster.
5. **Death.** The whole bag (worn clothes and the weapon in hand too) becomes a loot bag where the player fell, owner only for 3 game days. Respawn asks the host for the place. The game over that deleted the world is removed: the world goes on, which is what persistence needs.
6. **Beds.** Sleeping in a bed claims it as the respawn point (one per player). The player wakes 1.6 m beside it. A built object within 1.6 m of the bed destroys it as a spawn point. The City beds cannot be broken, so building over them is the only way.
7. **Persistence.** The save (version 5) now holds weather, when it changes next, and the beds. Containers, built objects, vehicles, pumps, keys, characters, time and loot bags were already saved. Old saves load (a saved fog becomes clear).
8. **Protocol 5, version 0.6.0.**

## Not in this phase

Dehydration deaths are as before. No new maps. Fishing, trading and a minimap stay out (ROADMAP section 9).
