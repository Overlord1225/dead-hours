# Dead Hours: Design Document

> Historical: this describes the first prototype. See [ROADMAP.md](ROADMAP.md) and [README.md](README.md) for the current game.

Working title. All names, art, maps and audio are original.

## 1. Vision

Dead Hours is a co-op zombie survival game for Android. One to four players on the same Wi-Fi scavenge a procedurally generated town, manage hunger, thirst and fatigue, fortify a base, and survive nights that get harder every day. Each run uses a new town built from a seed. The host phone runs the world and friends join over the local network.

## 2. Pillars

1. **Every run is a new town.** The map is generated from a seed. Same seed, same town.
2. **Co-op first.** The host phone is authoritative. Friends join over LAN with no accounts or servers.
3. **Phone first.** Touch controls, saves that allow short sessions, and 30+ FPS on a mid-range Android phone.
4. **Readable low-poly 3D.** A fixed isometric camera and simple models that are cheap to render and easy to read at phone size.

## 3. Core loop

Explore, loot, manage needs, fortify the base, survive the night, repeat.

Danger rises each day: more zombies, tougher nights, and scarcer loot. The run ends when every player character is dead. Score is days survived.

## 4. Game goal and release

- **Goal:** endless sandbox. No scripted ending. Survive as long as you can.
- **Death:** a dead character stays dead. In multiplayer a dead player can respawn as a new survivor in the same world. In solo the run ends and shows a score screen.
- **Release:** free, no ads or purchases. Distribute the APK on itch.io or directly. Google Play and iOS are optional later.

## 5. Systems (target design)

### 5.1 Player
- Stats: health, hunger, thirst, fatigue.
- Injuries: bleeding, and infection from bites.
- Carry weight limit, hotbar, equipment slots.
- Controls: floating joystick, attack button, use button, inventory button. Keyboard and mouse are supported for desktop testing.

### 5.2 Zombies
- States: wander, investigate noise, chase, attack, bash door or barricade.
- Senses: a sight cone, and hearing driven by noise events (gunshots, breaking glass, running, doors).
- Hordes move between areas over time.
- Performance: roughly 80 active zombies at most. Far zombies tick slowly or sleep, and are despawned or pooled.

### 5.3 Items
- Data-driven `ItemData` resources. Categories: food, water, melee, firearms, ammo, medical, tools, materials.
- Weight-based inventory, stackable items, durability on tools and weapons.
- Item instances have host-assigned ids so all peers agree on what exists.

### 5.4 Loot
- Containers belong to room types (kitchen, bedroom, garage, and so on).
- Each container uses a loot table. Loot scarcity increases with the day count.
- Items can be dropped on the ground and picked up.

### 5.5 Crafting and building
- Recipes from ingredients.
- Barricade doors and windows.
- Build simple walls and structures.
- Utility objects: campfire, rain collector.

### 5.6 World
- Day and night cycle with a moving `DirectionalLight3D`.
- After a number of days, power and water shut off.
- Weather comes later.

## 6. Technical architecture

### 6.1 Engine
Godot 4.x, GDScript, Mobile renderer, Android first. The 2D prototype is ported to 3D in Phase 1, with an orthographic isometric `Camera3D`.

### 6.2 Networking
- Code: `scripts/network.gd` (autoload `Net`) and `scripts/menu.gd`.
- ENet on port 8910. UDP broadcast discovery on port 8911. Manual IP join stays as a fallback for routers that block broadcast.
- **Host authority:** the host owns zombies, loot, doors, time and the world. Clients send requests with `@rpc`, and the host replies with the result.
- **Player ownership:** each player node is named after its peer id, and that peer controls it. The `MultiplayerSynchronizer` authority must be set explicitly with `set_multiplayer_authority()`. A synchronizer added after `_enter_tree()` does not inherit authority, which caused the "client cannot move" bug in the prototype.
- **Action pattern:** the client calls the host (`door.gd: toggle`), the host decides, then broadcasts the result (`set_open`). Late joiners receive current state from the host when they report ready (`world.gd: _client_ready`).
- **Determinism:** the host sends the world seed. Every peer generates the same map with identical node names. Only changes (deltas) are synced. Generation uses only a seeded `RandomNumberGenerator`, never global `randf()`.

### 6.3 Planned autoloads
`Net` (exists), `GameState` (seed, day, time), `ItemDB`, `WorldGen`, `SaveSystem`.

### 6.4 Folder layout
```
scenes/
scripts/{net,world,actors,items,ui}/
data/{items,loot,buildings}/
assets/{models,textures,audio}/
```

### 6.5 Conventions
- Type variables that come from untyped sources explicitly. Write `var d: float = node.position.distance_to(p)`, not `:=`. Nodes from `get_nodes_in_group()` are untyped.
- Network node names must be deterministic and identical on all peers.

## 7. Development phases

Each phase ends with a playable build. The next phase does not start until the "done when" criteria are met.

### Implementation status

| Phase | Status |
|---|---|
| 0 Prototype | Done and tested |
| 1 3D foundation | Done and tested on PC |
| 2 Procedural world | Written, **untested** |
| 3 Zombies v2 | Written, **untested** |
| 4 Survival core | Written, **untested** |
| 5 Items, inventory, loot | Written, **untested** |
| 6 Crafting and base building | Written, **untested** |
| 7 Save and load | Written, **untested** |
| 8 Multiplayer polish | Partly written (names, death/respawn, game over, rejoin button). No interpolation yet. |
| 9 Content and presentation | Partly written (HUD, tutorial hint). No art, audio or settings yet. |
| 10 Performance and release | Not started |

### Feature round 2 (survival-sandbox depth), all untested

Original, phone-sized takes on common survival-sandbox systems:
- **Skills and XP** (`scripts/skills.gd`): fitness, strength, melee, shooting, carpentry, cooking, farming, medicine. Skills level with use and change speed, carry weight, damage, aim, build strength, food value, harvest size and wound healing.
- **Professions and traits** (`scripts/character_data.gd`): a creation screen on spawn and respawn. Five professions with starting skills and gear. Eleven traits with a point budget: bad traits pay for good ones.
- **Cooking and farming**: campfires and powered stoves cook raw food. Perishable food spoils over game hours. Potato seeds grow into crops over about two days (`scripts/built_object.gd`).
- **Vehicles** (`scripts/vehicle.gd`): parked cars on the roads (seeded). Fuel, a searchable trunk, engine noise, and zombies take damage when hit at speed. The driver's peer owns the car while driving.
- **Clothing and weather**: four clothing slots with warmth and bite protection. Rain, fog, wetness and a cold meter. Raincoats keep you dry. Campfires and indoors are warmer.
- **Wounds**: bites and scratches roll a body part and a wound type. Clothing can block them. Bandage bleeds, splint fractures, antibiotics for infection. Wounds heal when treated.
- **Power, water, generators**: the grid fails on day 7 and the water on day 12. Generators burn fuel, power nearby buildings and are loud. Sinks give water while it lasts.
- **Atmosphere**: humanoid low-poly characters with a walk cycle, roofs that hide when you walk in, interior lights, fog, rain particles, optional shadows, and procedurally generated sound effects and ambience (`scripts/sfx.gd`).

Not done: true wall-based fog of war, campfire fuel, vehicle damage, stitching.

Deviations from the plan below, made while implementing:
- Zombie pathing uses an `AStarGrid2D` built from the same generated data as the walls, not `NavigationRegion3D` baking. Cheaper on phones and needs no runtime bake.
- Items, loot tables and recipes are plain dictionaries in `scripts/item_db.gd`, not `ItemData` resource files.
- Campfire is not implemented. Placeable objects are wall and rain barrel.
- Object pooling is not implemented. Zombies far from every player are despawned instead.
- Zombie cap is `GameState.ZOMBIE_BASE` (3) plus 1 per day, x1.5 at night, for easy testing. Raise it for normal play.

### Phase 0: Prototype (done)
2D LAN co-op with host/join and discovery, players with touch controls, chasing zombies, buildings with doors, synced door state.

### Phase 1: 3D foundation
- Port to `Node3D`. `CharacterBody3D` players and zombies.
- Orthographic isometric `Camera3D` that follows the local player.
- Walls and doors as 3D pieces. Camera-relative movement for the joystick.
- Reuse the networking and touch control code.
- **Done when:** all Phase 0 features work in 3D on two phones.

### Phase 2: Procedural world
- Seeded generator: road grid, lots, then buildings from room templates.
- Chunks of about 32 m streamed in and out around players.
- Navigation mesh baked per chunk at runtime (`NavigationRegion3D`).
- Host sends the seed. Clients generate locally.
- **Done when:** the same seed yields the same town on every peer, and crossing town keeps the frame rate stable on a phone.

### Phase 3: Zombies v2
- State machine, `NavigationAgent3D` pathing, noise events.
- Door and barricade bashing.
- AI level of detail, pooling, active cap of about 80.
- **Done when:** zombies path through open doors, react to noise, and break closed doors.

### Phase 4: Survival core
- Hunger, thirst and fatigue with decay. Eating, drinking, sleeping.
- Injuries: bleeding, bites, infection.
- Day and night cycle. Nights are visibly harder.
- HUD for needs and health.
- **Done when:** an idle player dies of thirst in the expected time and nights spawn more and faster threats.

### Phase 5: Items, inventory and loot
- `ItemData` resources, touch-friendly inventory UI, equipment and hotbar.
- Containers with loot tables, ground items, host-assigned item ids.
- Melee and firearms. Firearms make noise.
- **Done when:** two players can loot a house, drop and pick up items, and fight with weapons.

### Phase 6: Crafting and base building
- Recipes, barricades, buildable walls, campfire, rain collector.
- Placement UI for touch.
- **Done when:** players can fortify a house that zombies must break through.

### Phase 7: Save and load
- The host saves the seed and the changes: looted containers, doors, barricades, killed zombies and built objects. Per-player data is keyed by an id stored on the device. Files go in `user://`.
- **Done when:** quitting and reloading restores the world, and a rejoining friend keeps their character.

### Phase 8: Multiplayer polish
- Reconnect after the app is backgrounded.
- Late join, player names, interpolation of remote players, bandwidth check.
- Death, respawn and score screen.
- **Done when:** four phones play a full session with joins and leaves and no desync.

### Phase 9: Content and presentation
- CC0 low-poly assets (for example Kenney, Quaternius) or original models, animations.
- Sound and music, menus, settings, tutorial, difficulty tuning.
- **Done when:** a new player can start, learn and play without outside help.

### Phase 10: Performance and release
- Profiling on a low-end phone, LODs, culling, battery and heat check.
- Signed release APK, itch.io page.
- Optional: Google Play, iOS.
- **Done when:** the release build runs at 30+ FPS on the target low-end phone.

## 8. Risks

| Risk | Mitigation |
|---|---|
| 3D, procedural generation and mobile together are heavy | Make chunk radius and zombie cap configurable. Profile early, from Phase 2. |
| LAN broadcast blocked by some routers | Keep manual IP join. A phone hotspot works. |
| Peers generate different worlds | Seeded RNG only. Identical generation order and node names. |
| Scope creep | One phase at a time, each ending in a playable build. |
| Android backgrounding drops connections | Handle reconnect in Phase 8. |

## 9. Out of scope (for now)

Online play over the internet, vehicles, NPC survivors, mod support, iOS, monetization.

## 10. Open questions

- Final character and zombie model source: CC0 packs or original models.
- Whether solo play needs its own save slot structure separate from hosted games.
- Exact per-day difficulty curve (tuned in Phases 4 and 9).
