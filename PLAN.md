# Dead Hours: plan for 2027-01-02

Starting point: 0.28.0 (released 2027-01-01). Goal: 1.0 Day One Release.

Order: 1 to 4 are the 0.28.0 test feedback, then the fixes and final playtest, then the release. The two multiplayer bugs (teleporting players, attack on return) are diagnosed while section 1 is built, so any netcode rework is known before the Saves work starts.

## 1. Changes
- [x] Zombie footsteps and groans about twice as loud, so zombies are noticeable. Raise sound effects and master volume.
- [x] Zombies stand up 50% slower.
- [x] Crafting, cooking, drinking, breaking windows, prying and bashing doors, and climbing 35% faster.
- [x] Every timed action (also burying, repairing, reloading, barricading) shows the same percentage style as climbing.
- [x] The "always show needs numbers" setting is on by default.
- [x] Corpse sickness lasts 90 s instead of 120 s. Other sickness times stay.
- [x] Antibiotics also cure sickness; rehydration salts and stomach pills keep working.
- [x] Dropped items get a bigger model and an outline.
- [x] Sleep: remove the "Sleep?" box, and show sleep messages as small text below the clock like the others.
- [x] Multiplayer, save slot, set up: the set up of an existing world cannot be changed, except the password and whitelist.
- [x] Solo and multiplayer: the New button is greyed out on an occupied slot until the player deletes the save.
- [x] Move zombie sight, hearing and memory below the passcode.
- [x] Redesign the map selection in solo and multiplayer as approved in `docs/mockups/2027-01-02-map-select.png`: three tall cards with a large map picture, the chosen card light, a red "Last played" tag, a short description line. Tapping a card goes to the save slots; in solo the difficulty choice moves to the save slot screen.
- [x] Rename Villa Sampaguita to Sampaguita City.

## 2. Tweaks
- [x] Passive health regeneration 3 times stronger (0.09 per second, 0.36 when well fed).
- [x] Infection, sickness, bleeding and laceration: less deadly, less frequent, shorter bleeding, more bandages and antibiotics in loot.
- [x] Check every item icon against its item and fix the wrong ones.
- [x] Always show weight in kg (0.5 kg, not 500 g).
- [x] Show "100/100 durability" instead of "100/100 left".

## 3. Additions
- [x] About 50% more vehicles in the suburb and city.
- [x] About 50% more items in buildings.
- [x] Gas stations: the owner saw none, so check every map and fix or place them.
- [x] Credits: "Christian Angelo Pila, Creator", with the public project email (pending).
- [x] Random chance to heal: add sickness and fractures, and raise the existing chances.
- [x] Hordes: 15 to 30 zombies cross the map every 2 to 3 days, noise can draw them, a short text below the clock warns, the host can turn them off.

### Before Saves (multiplayer fixes)
- [x] Rejoin jump: the host spawns a returning player at a random point; start from the saved position (small).
- [x] Attack on return: the host never hears that a player is away; mark away, add a silence check and about 5 s of safety (medium, raises PROTOCOL).
- [x] The attack report is about a joiner who exited using the phone (app sent to the background). Also give invulnerability on every join and rejoin.

## 4. Saves (crucial for multiplayer)
- [x] Record in each world that its rules were changed by an admin command, so later achievements can exclude it.
- [x] "Worlds With My Characters" list on the Join screen for joiners: each world joined, survivor name, profession, day, alive or dead, last played. Works with the host offline; shows live data when the host is online.
- [x] Deleting a world warns the host when other players have characters in it.
- [x] Recovery code: a joiner notes it and types it after a reinstall to get the character back. Anyone holding the code can take that character, so it must not carry admin rights by itself.
- [x] Saves carry over to newer versions only between official releases (1.0 onward), in solo and multiplayer: a save from an official release keeps loading after every later one, with a test for it. Builds before 1.0 give no such promise.

### After Saves: high-value zones (all maps)
- [x] 12 zones in Sampaguita City, 12 in Bayanihan Bay, 9 in Hagdang Ulap, each a group of existing buildings that fits its place; where a police station or health center is missing, a house there is converted (tools/high_value_zones.json). Every zone always contains a police station, a health center and a store (checked by tools/high_value.py).
- [x] Many more zombies, boarded or locked doors, better weapons and medicine.
- [x] No icons or labels. Distinguishable on the minimap and big map by their look: a patch of darker ground with a soft, uneven edge (no outline, icon or label). Roofs keep their normal colours on the maps and in the world.
- [x] Recognisable in the world by sight: broken perimeter fence with sandbags, quarantine signs and yellow-black barriers at the entrances, abandoned response vehicles and tents, and one tall feature per zone (floodlight mast or water tank) seen from a distance.

## 5. Bugs, fixes, final playtest and bug fixing

### Phone test (owner)
- [ ] Test 0.28.0 on a phone, with a second player if possible: speed, touch controls, two-phone play.

### Bugs from the 0.28.0 test
- [ ] A zombie inside a house ignored the nearer player and then suddenly chased another who walked by: zombies always chase the closest player.
- [ ] Returning to a local hosted game gets the player attacked: remove the character while its player is away, and give a few seconds of safety on return.
- [ ] Phones drop FPS in rain: make the rain cheaper and add a low graphics setting.
- [ ] Other players jump and teleport in multiplayer.
- [ ] Touch dead zones at the screen edges for the movement and attack joysticks: audit every touch area.

### Fixes
- [ ] Fix what the phone test finds.
- [ ] Prying with a crowbar, lockpicking and pulling planks destroy nothing: fix (ask how first).
- [ ] Zombies entering houses with several doors and floors get through them, with a chance to fall on the stairs and die.
- [ ] Stones are thrown away in close fights when no zombie is within 1.7 m (ask how first).
- [ ] Fists cost about a third of health per zombie on Normal (ask how first).
- [ ] Soda leaves an empty water bottle (ask how first).
- [ ] A knife wears when bashing a door, although the character kicks (ask how first).
- [ ] The smoke check "player moves with joystick" fails.
- [ ] High-value zones: only checked by the map checker and screenshots. Play them: walk each new zone, sleep in a tent at night with zombies walking in, search the tent cabinet.

### Final playtest, then bug fixing
Not covered so far:
- [ ] City and Banaue: stairs, upper floors, large buildings, bridges, forest camps, town centres.
- [ ] Vehicles: running over zombies, exiting, lights, horn, repair, fuel, flipping, hotwiring.
- [ ] Barricading, building, planting, workbench recipes, prying, lockpicking, burying, repairing.
- [ ] Kettle, destroyed doors and windows, climbing and falling animations, in live play.
- [ ] Multiplayer: destroyed openings for a late joiner, shared corpse looting, group fight, host death with permadeath, rejoin after a crash, whitelist from the menu.
- [ ] Night, rain, later days, settings, left-handed layout.

### Open from section 1
- [x] "Every timed action shows a percentage" (section 1): done except barricading, see below. Barricading done too (4 s).
- [ ] Hear the louder zombie sounds on a phone (checked by volume numbers only).
- [ ] `rules_unit`, `windows_unit`, `bugs_unit`, `touch_unit`, `suburb_unit` and `actions_unit` were edited for section 1 and only parse-checked, not run.
- [ ] `ui_test` passed before the last restyle of the map cards (capitals, cream chosen card, red Join button); the restyle was checked by screenshot only.
- [ ] Credits: add the public project email once it exists (`CREDIT_EMAIL` in `scripts/menu.gd`).
- [x] Barricading (and barrel, wall and crate placing) is instant, so it has no percentage. Should it become a timed action (ask how long)? Barricading is a 4 s action.
- [x] Antibiotics cure sickness; penicillin does not. Should it too (ask)? Penicillin cures it too.
- [x] The host's set up screen is locked for an existing world, but in-game admin commands can still change its rules. Lock those too (ask)? Not locked: the command replies with an achievements warning.

### Open from section 2
- [x] Illness stops passive healing, so it can still kill if ignored.
- [ ] Barrel, wall, crate and other placing is still instant, with no percentage (only barricading was asked).
- [ ] Play the gentler wounds and illness on a phone to judge the numbers.
- [ ] After the edits of section 2 only `professions_unit`, `playtest_unit` and `kettle_unit` were run; `floors_game` and `reach_unit` were edited for the timed barricade and not run.

### Slipped from the website work
- [ ] Releases hold only the APK: no Windows or Linux server build, so hosts run from source.
- [ ] Recheck `README.md` (was stale) and its claim that all sounds are original (`assets/audio/credits.txt` lists CC0 sounds).
- [ ] No licence file in the repo (ask the owner).
- [ ] Add real gameplay screenshots to the website after the phone test.
- [ ] Publish the website with or after the release that renames Sampaguita City; recheck the game figures on the home page.
- [ ] Server commands on the Host page are not verified.

### Multiplayer diagnosis (0.28.0)
- [ ] Teleporting: remote players, zombies and cars have no smoothing; draw them about 100 ms behind, blended (medium).
- [ ] Not tested: host switching apps, attack after a full rejoin (not reproduced), Android disconnect time, car and zombie smoothness, client-to-client view.
- [ ] Optional: send rarely changing player fields only on change (about 80 KB/s to one client now).

### Open from section 3
- [ ] Phone cost of hordes and 50% more vehicles: measured on the laptop only (30 zombies in view: frame 4.9 to 12.2 ms, about 270 more draw calls). Check FPS on a phone.
- [ ] Hordes: seen in a headless check only (number, walking, next date); watch one in play, and its walk around houses and fences.
- [ ] Hordes in solo: only the chat command `/hordes off` turns them off; there is no switch on the solo screens (ask).
- [ ] The 5 s safety also applies to the host and solo on every load; tests that expect a zombie to notice a player at once may now need to wait.
- [ ] Away and rejoin: checked with two headless copies on one computer, not with a phone switching apps.
- [ ] Not run after section 3: `rules_unit`, `server_unit`, `loot_unit`, `loot_rules_unit`, `vehicle_unit`, `suburb_unit`, `detection_unit`, `ui_test`.
- [ ] Saves made before section 3: container loot already opened keeps its old amount, and the new vehicles have no keys hidden in areas visited before.
- [ ] Gas stations: the marks were seen on the Sampaguita City big map only; 18, 30 and 7 stations on 36 and 64 square km are still far apart (ask whether to add more).
- [ ] `tools/osm_convert.py` could not read the pickup, motorcycle and other newer vehicle entries (fixed); the shipped maps were not rebuilt with it, so check it before a rebuild.

### Controls and layout (discuss with the owner first)
- [ ] Phone: the chat panel covers the health bars and status. Open it beside the status area, and make its position and size editable in the layout editor.
- [ ] Phone: both joysticks sit too close to the screen edge; move them further in by default and make them editable in the layout editor.
- [ ] Desktop: key rebinding for 1.0: a Controls page in settings (desktop only), every action except Esc rebindable including mouse buttons, a used key swaps with the old one, Reset to default, key hints show the chosen keys.

### Open from section 4
- [ ] "Worlds With My Characters" and the recovery code: checked with headless and windowed copies on one computer only; try on a phone, including typing the code.
- [ ] The "Host offline" and "runs another world now" lines of that list were not seen on screen.
- [ ] That list finds a host by the address joined: a LAN host with a new IP shows as offline. An entry cannot be removed from the list (ask).
- [ ] After a reinstall the device has a new id: on a whitelist server an admin must add it again before the code can be used, and a dedicated server admin must be listed again.
- [ ] The recovery code is sent unencrypted like the rest of the traffic, and is stored as text in the world save and in the joiner's `worlds.json`.
- [ ] `tests/fixtures/save_1_0.json` was made by the current code and stamped 1.0.0: remake it with the real 1.0.0 build (`tests/saves_unit.gd -- write-fixture`). Both save tests are in `tests/run_all.ps1` now.
- [x] (2027-01-02, save compatibility) A save still starts a new world when its map's `rev` differs (`world.gd` `_init_host`), and the old file stays unused: after 1.0 a map's `rev` must not change, or saves need converting (ask).

### Open from save compatibility (docs/save-compat-design.md)
- [ ] `region_unit` "city hash unchanged" fails: the City map changed on 2027-01-02. Update `CITY_HASH` once the maps are final.
- [ ] `vehicle_unit` expects about 2,560 City vehicles and 3,200 L; the maps now hold 3,840 and 4,733 L.
- [ ] `break_in_unit` "prying says how far it is" fails: it reads 67% where about 50% is expected.
- [ ] Not tried on a real map update, a phone, or a joined client (a client's footing check ran in no test).
- [ ] Each chunk is settled once: something reaching into a wall of a neighbour chunk that is not built yet is missed.
- [ ] The `.bak` copy of a world is not offered in the menu; it is restored by hand.
- [ ] Noticed: player-built walls and crates that stand when a path grid is made are not marked solid in it (`world.gd` `_grid_step` marks only the chunk's own cells), so zombies may path into them after a load.

### Open from the added high-value zones (33 in all)
- [ ] The added zones were not walked in play; one converted block (Hagdang Ulap) was looked at from above.
- [ ] Converted police stations and health centers keep the rooms and most furniture of the house they were (beds, stoves).
- [ ] The darker patches are faint on the big map when it is zoomed fully out (ask before making them darker).
- [ ] Phone frame rate inside a zone is not measured.

### Graphics check
- [ ] Check for flickering and other graphical errors on every map.

### Converted buildings
- [ ] Houses converted into police stations and health centers still look like houses inside.

## 6. Release work
- [ ] Windows server started by double-click, automatic router port opening, hosting guide.
- [ ] Vercel website: download link and "Host a server" page.
- [ ] Trailer footage (owner publishes it on YouTube).
- [ ] itch.io page text and screenshots (owner publishes).
- [ ] Check Google's developer verification rules for installing outside the Play Store (owner).
- [ ] Build and publish 1.0.0 after the owner approves it; update `main`.

If time runs short, the automatic router port opening moves to after 1.0.
