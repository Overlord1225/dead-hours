# Dead Hours: Roadmap for the v2 rework

This plan replaces the "next steps" part of `DESIGN.md`. It turns the prototype (procedural town, LAN play) into a mobile survival game with fixed handcrafted maps, community-hosted servers and an Android APK.

The game is an original work. It is inspired by the survival genre, not by any one game. All art, music, names, maps and code are made for this project and are generated or authored by us. The project is openly AI-assisted, and the repository credits Claude as a co-author on every commit.

## Status (2027-01-01, version 0.25.0)

- Phases 0 to 10 are built. The Phase 10 playtest is still to be done.
- City (Bayanihan Bay, 8 km) and Suburban (Villa Sampaguita, 6 km) are built. Both use OpenStreetMap data.
- Phase 11 (Banaue, 8 km) is designed, not built. Phase 12 (polish and release) is not started.
- Next: [plan for 2027-01-02](docs/superpowers/plans/2027-01-02-feedback-plan.md).

The sections below are the original plan. Where later decisions differ (XP values, professions, map sizes), the files in `docs/superpowers/` and the game itself are current.

## 1. Scope

Everything below comes from the v2 brief. Nothing else is planned. Items that were not requested are listed in section 9 and need approval before they are built.

| Area | Decision |
|---|---|
| Name | Dead Hours |
| Platform | Android first (APK), Windows build for testing and for dedicated servers |
| Engine | Godot 4.8, GDScript, Mobile renderer |
| Maps | Three fixed, handcrafted, large maps (beta): City, Suburban, Forest. Philippines-inspired, with fictional place names |
| Multiplayer | Community-hosted dedicated servers. The player picks a server from a list. No official servers |
| Progression | Five skills, levels 0 to 5, six professions |
| Characters | Name, gender, appearance, profession |
| Persistence | Server-side save and load |

## 2. Decisions made while planning

Tell me if you want any of these changed.

**Skill levels.** Six tiers: 0 untrained, 1 novice, 2 competent, 3 skilled, 4 expert, 5 master. Total XP needed: 100 for level 1, 300 for level 2, 700 for level 3, 1400 for level 4, 2500 for level 5. Each skill is trained by doing its own activity:
- Combat: hitting and killing with weapons. Raises damage and accuracy, and lowers weapon noise and sway.
- Fitness: running, sprinting, carrying. Raises stamina, stamina recovery and carry weight.
- Stealth: crouching near zombies without being noticed. Shrinks the distance zombies see and hear you from.
- Crafting: crafting, building and repairing. Unlocks recipes and makes built objects tougher.
- Survival: cooking, farming, first aid, scavenging. Better food value, faster healing, better chance of finding extra loot.

**Professions.** Each profession starts at level 1 in its own skill. Every other skill starts at 0.

| Profession | Specialization | Level 1 skill |
|---|---|---|
| Unemployed | Balance | One skill chosen by the player. No other bonus. This keeps it balanced against the others |
| Security guard | Combat | Combat |
| Athlete | Fitness | Fitness |
| Burglar | Stealth | Stealth |
| Park ranger | Survival | Survival |
| Carpenter | Carpentry | Crafting |

Breaking in (0.10.1): some buildings are locked or boarded. A crowbar, a hammer or a melee weapon gets a player in.

**Traits are removed.** The point-buy system goes away completely.

**Summer weather.** Always warm to hot. States: clear, overcast, rain shower, thunderstorm. Heat raises thirst, and rain slowly fills barrels. The cold and wet-clothing systems are removed because they do not fit a summer setting. Clothes keep their protection value against bites.

**Indefinite survival on a fixed map.** The map never changes, so the game must not run dry:
- Items do not replenish. A looted container stays empty (decision of Phase 7).
- Each map has zombie zones with a target population. Zombies respawn into a zone slowly, only out of sight.
- Food is renewable: farming, fishing-free foraging in the Forest map, rain barrels, wells.
- Fuel is scarce and finite. You can refuel at a pump until it is dry, and nothing refills it (Phase 7).

**Death.** In a solo game, death ends the world and deletes its save. In local and server games the same character comes back with its skills, and its items take the penalty: some are lost and weapons and clothes are damaged. With keep inventory off the rest drops in a loot bag at the death spot, which only that player can open for 3 in-game days; then anyone can, and later it despawns. With respawn on, the player wakes at a random starting point, or at the bed they last claimed (using a bed sets the spawn; a bed that is broken or built over no longer counts). With respawn off, the player is out until an admin revives them.

**Servers.** The game runs as a dedicated server with the same project, started with the `--headless` flag. Players join by address and port. See section 5.

**Version check.** The client sends the game version and a network protocol number when it connects. The server refuses mismatches and tells the player which version to install.

**Host-only commands.** Typed in chat by admins or in the server console: `/help`, `/players`, `/kick`, `/ban`, `/unban`, `/say`, `/time`, `/weather`, `/save`, `/tp`, `/stop`. Admins are listed by player id in the server config, and the console always has admin rights.

**Chat.** Server-wide text chat with emoji (changed from 25 m proximity chat on 2026-12-29). Rate-limited per player.

**Original assets.** Models are low-poly and built in code from primitives or authored as scene files. Sounds and music are synthesized in code (`scripts/sfx.gd` already does sounds). We write the music with a small procedural synth and ship the result as audio files. Nothing is copied from other games.

## 3. Project risks

1. **Handcrafted large maps are the biggest job.** An AI cannot see a map while placing a building, so every district needs a data file, an automatic checker (overlaps, blocked doors, unreachable areas) and top-down preview images rendered by the game itself so we can review them. The Godot MCP (installed for this project) lets Claude create scenes, run the project and capture output, but it does not give Claude eyes on the map. You test and tell us what looks wrong.
2. **No Android build tools yet.** The machine has a Java runtime but no Android SDK, no export templates and no debug keystore. Phase 0 installs them.
3. **Public internet play.** Phones can join a server on the internet, but whoever hosts must open a UDP port or use a tunnel service. The server guide explains both.
4. **Mobile performance.** Large map plus vehicles plus zombies is the heaviest case. Chunk streaming, zombie caps and distance culling stay mandatory, and a phone performance pass is part of every map phase.
5. **Existing code was never tested on a phone.** The headless tests (`tests/`) cover logic and sync, not touch feel or visuals.

## 4. Architecture changes

- **Server mode.** A `Net` startup option runs the game with no window: it loads a map, listens on a UDP port, runs zombies, the economy and saves. The same `world.gd` runs on both sides, but a dedicated server has no local player.
- **Map data.** Each map is a folder `maps/<name>/` holding `map.json` (size, spawn points, zones, roads), one `chunks/x_z.json` per 32 m chunk (buildings, props, containers, zone ids) and building templates in `buildings/`. The world loader streams chunks from these files. `world_gen.gd` is removed.
- **Building catalog.** Buildings are templates (floor plan, rooms, doors, container slots, loot table, tags) so one hospital design can be placed many times and rotated.
- **Protocol.** One constant `PROTOCOL` and one `GAME_VERSION` in a single script. Both are sent in the join handshake.
- **Identity.** A per-device player id plus the server address keeps characters separate per server.
- **Authority.** Unchanged: the server owns the world, players own their movement (validated for speed), actions go through server RPCs.

## 5. Server and connection model

- **Hosting.** Anyone can run a server on a PC, a spare machine or a cheap VPS: `DeadHours.exe --headless -- --server --config server.cfg`. The config file sets the server name, map, port (default 8910, UDP), player limit, admin ids, save folder and description.
- **Joining.** The main menu has a server list. Players can add a server by address and port, and the game remembers them. Optionally the game fetches a community list (a plain JSON file kept in this GitHub repository, edited by pull request). The list shows name, map, players, version and ping, queried with a small UDP info request, so servers need no extra web service.
- **Documentation.** `SERVER.md` explains: running the server on Windows, Linux and Docker; opening the router port; using a tunnel when port forwarding is not possible; the config file; admin commands; updating; backups; and how to be listed in the community list.
- **No cost to you.** You run nothing. Players who want a server run their own.

## 6. Phases and milestones

Every phase ends with a working build, passing headless tests, and a debug APK where it applies. Each phase has a "done when" list. A phase is not closed until you have tested it, unless you tell me to continue anyway.

### Phase 0: Foundations

- Rename the project, window title and package to Dead Hours. Keep the current working copy.
- Write `README.md`, `.gitignore`, and a public GitHub repository with every commit co-authored by Claude.
- Install the Android toolchain (see section 9, needs your approval): Android SDK with command-line tools, a JDK 17, Godot 4.8 export templates, and a debug keystore. Configure Godot's editor settings.
- Export a first debug APK of the current prototype and confirm it installs and runs.
- Keep `tests/smoke.gd` and the two-process multiplayer test; add them to a single `tests/run_all.ps1`.

Done when: a debug APK installs on your phone and the repository is public.

### Phase 1: Main menu, settings and server list shell

- New main menu: Play, Character, Settings. Quit appears only on desktop.
- Settings: master, music and effects volume; shadows on or off; view distance; render scale; joystick size and position; text chat on or off. Stored in `user://settings.cfg`.
- In-game pause menu opened from a button: Resume, Settings, Leave server. "Leave" and "Quit" are removed from the bag.
- Server list screen: saved servers, add or remove by address, status and ping fields (filled in Phase 2).
- Version constants and the join handshake with a clear error message.

Done when: all menu screens work with touch, settings persist, and the bag has no leave button.

### Phase 2: Dedicated server and server list

- `--server` mode: no window, no local player, config file, logging, graceful shutdown.
- Server info query (name, map, players, version) and a ping.
- Community list file and fetching.
- Admin command parser and permissions (the commands themselves land in Phase 9).
- `SERVER.md` with step-by-step instructions.
- Test: headless server plus two headless clients (extends the existing multiplayer test).

Done when: a server started with a config file appears in the client list with a ping, and a client on another machine can join it.

### Phase 3: Character creation, professions and skills

- Character screen: name, gender, hair style and colour, skin tone, top and bottom clothing colours, profession.
- Replicate the look to other players (reuse `character_model.gd`, add male and female body shapes and hair styles).
- Remove traits. Replace the eight skills with Combat, Fitness, Stealth, Crafting and Survival (levels 0 to 5, XP table above). Profession starts at level 1 in its skill.
- Character is created once per server, and again after death.
- Skills screen shows level names and XP.

Done when: you create a character, join, and see your look and name on a second device.

### Phase 4: Controls, stamina and weapons

- Sprint and crouch buttons. Sprint drains stamina and makes noise. Crouch is slower, quieter and harder to see.
- Stamina bar. Hunger, thirst and health bars stay.
- Right-hand aim joystick with a crosshair that depends on the weapon:
  - Melee: an arc showing the swing range, and a shorter wide arc for blunt weapons.
  - Blades and swords: a longer, narrower arc.
  - Pistols: a small circle that grows while moving.
  - Rifles and shotguns: a long line with a spread cone.
- Weapons: baseball bat, pipe, knife, machete, sword, pistol, rifle, shotgun. Each has damage, range, speed, noise, durability and ammo type where relevant.
- Firing has a hit test along the aim line, a muzzle noise event that attracts zombies, and recoil.
- The old attack button becomes the fire or swing trigger on the aim joystick.

Done when: all weapon classes can be used on zombies on a phone, and the crosshair matches how each weapon behaves.

### Phase 5: Map system and the City map

- Chunk loader reading `maps/<name>/` data files.
- Building catalog and prop catalog (see Phase 6 for the building list).
- A map checker script that fails on overlaps, buildings without reachable doors, spawn points inside walls, and chunks without roads where they are required.
- A top-down preview renderer that writes PNGs, so layouts can be reviewed without opening the game.
- City map: roughly 1.5 km by 1.5 km, fictional name, inspired by dense Philippine urban areas: a central business district, a market district, informal housing blocks with narrow alleys, a port, a hospital, a police station, a school, a church and plazas, with a river, bridges and a highway.
- Zombie zones with target populations, plus spawn rules.

Done when: you can walk across the whole City map with stable frame rate, and the checker passes.

### Phase 6: Buildings, loot, storage, crafting and quality of life

- Building types: houses (several), sari-sari store, grocery store, supermarket, pharmacy, hospital, police station, school, church, hardware store, gas station, restaurant, warehouse, barangay hall, apartment block.
- Random loot per container and per building tag, without refill (see section 2).
- Quality of life:
  - Take All in a container.
  - Loot filter: by category (food, drink, medical, weapons, tools, materials, clothing, ammo).
  - A single context-sensitive interact button that shows the action: Open, Search, Pick up, Enter vehicle, Cook, Sleep, and so on.
  - A rule so that over-weight items are refused with a clear message.
- Storage: placeable crates and lockers (player built, saved) and a loot bag from death.
- Crafting that matters: workbench and cooking stations, recipes gated by Crafting and Survival levels, and repair of weapons.

Done when: a full loop works: search, filter, take all, craft, store.

### Phase 7: Vehicles

- Drivable vehicles for the Philippine setting: sedan, pickup, jeepney, tricycle, van. All original models.
- Fuel, a trunk or cargo space, damage from crashes, zombie collisions, engine noise, headlights at night.
- Seats for passengers (the driver plus passengers).
- Spawn rules by zone, plus fuel at gas stations.

Done when: a driver and a passenger can travel across the City map on a server.

### Phase 8: Survival, weather, persistence and death

- Status effects: bleeding, infected, sick (food poisoning, dirty water), overencumbered. Each has an icon, a cause and a cure. Health, stamina, hunger and thirst bars.
- Day and night cycle with a clock, lighting that fits a tropical setting. A day is 60 real minutes, 15 of them night.
- Zombie bodies rot, sicken those who stay by them, and can be burned or buried.
- Summer weather states and their effects (section 2).
- World persistence on the server: containers, built objects, vehicles, characters, time, weather, loot timers. Autosave and a save on stop.
- Death and respawn: the loot bag, random start point or bed, and the respawn screen.

Done when: you can quit and restart a server and find everything where you left it, and die and recover your items.

### Phase 9: Chat, emoji and server commands

- Text chat panel and an on-screen keyboard friendly input, with emoji picker and speech bubbles above heads.
- Chat rate limit and a length limit.
- Admin commands from the list in section 2, with permission checks and feedback messages.
- Kick and ban list stored in the server folder.

Done when: two phones chat from anywhere on the map, and an admin can run every command.

### Phase 10: Suburban map

- Same pipeline as the City map. Wide residential streets, gated subdivisions, a mall, schools, small clinics, jeepney routes, vacant lots and a few farm plots at the edge.

Done when: the map checker passes and a playtest covers the whole map.

Status (0.13.0): bigger houses with furniture and 6 m between buildings; darkened outside indoors and a loading screen. The playtest is still to be done.

### Phase 11: Forest map

- Same pipeline. Dense tropical forest, rice terraces, coconut groves, a few villages with nipa-style houses, a ranger station, a river and a mountain road. Foraging and farming are strongest here.

Done when: the map checker passes and a playtest covers the whole map.

### Phase 12: Beta polish and release

- Phone performance pass: profile, set chunk and zombie budgets, and fix hitches.
- Final APK build signed with a release keystore (you keep the keystore), a GitHub release with the APK, and updated `README.md` and `SERVER.md`.
- Write the changelog and a known-issues list.

Done when: someone can download the APK from GitHub, install it, join a community server and play.

## 7. Testing

- Every phase adds headless tests to `tests/`, run by `tests/run_all.ps1`: logic (smoke), two-process multiplayer, server mode, the map checker, and save-and-load round trips.
- A debug APK is built at the end of every phase so you can test on a phone.
- Things only you can judge: touch feel, how things look, balance, and sound. You report; we adjust.

## 8. Order of work and dependencies

Phase 0 first. Phases 1 and 2 give the menu and the server. Phase 3 and 4 give the character and combat. Phase 5 is the long one and blocks 6 to 8. Phase 9 can run any time after 2. Phases 10 and 11 reuse everything from 5 to 8 and run last.

## Order after this round (owner, 2026-12-30)

1. All remaining phases.
2. World pass: map generation, buildings, vehicles and the like.
3. Assets: graphics, music and the like.
4. Bug fixes.
5. Polishing.
6. Additional features.

## 9. Needs your approval before I do it

These are outside the brief, or change your machine:

1. Installing the Android toolchain on this PC: a JDK 17, Android SDK command-line tools with platform and build-tools, and the Godot 4.8 export templates, which are large downloads. I would also generate a debug keystore.
2. Choosing an open-source licence for the public repository. Without a licence, others cannot legally reuse the code. MIT is the common choice. I have not added one.
3. GitHub Actions to build the APK automatically. Not requested, so not planned.
4. Anything not in the brief that I may find useful along the way (for example fishing, a map screen, a minimap, a friends list, passwords on servers). None of these are planned.
