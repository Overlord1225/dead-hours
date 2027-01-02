# Dead Hours: plan for 2027-01-02

Starting point: 0.28.0 (released 2027-01-01). Goal: 1.0 Day One Release.

Order: 1 to 4 are the 0.28.0 test feedback, then the fixes and final playtest, then the release. The two multiplayer bugs (teleporting players, attack on return) are diagnosed while section 1 is built, so any netcode rework is known before the Saves work starts.

## 1.0 release today (agreed 2027-01-02)
Order: test fixes, playtests and graphics checks (PC and phone), fix only crashes, save problems and blockers, owner's phone test and approval, build 1.0.0 signed with the release key (`C:\dhtools\release.keystore`, never in the repo), remake the 1.0 save fixture, update `main`, publish the release, then the website.
After 1.0: double-click Windows server and port opening, trailer footage, itch.io page, and the smaller open items in section 5.

### After the owner's playtest
- [ ] Final changes from the owner's playtest, then the official release. Anything not covered there goes into the next official updates.
- [ ] Candidates: pause solo games while the menu is open, respawn away from nearby zombies, the floating tricycle headlight, the "Press E Sleep" text while asleep.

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

### Found on the phone, 1.0 test build (2027-01-02, Samsung SM-A336E)
No crash seen. Ranked, worst first.
- [x] Blocker: the on-screen keyboard covers the chat input, Send and X, and the "Add by address" field. Fixed in `settings.gd` `_process`: the 2D picture moves up until the focused text box clears the keyboard. Checked on the phone: chat, address, name in Settings.
  - [ ] Slip: the password, recovery code and character name boxes use the same rule but were not opened on the phone.
- [x] High: a phone app in the background was dropped by the host, then showed a stale world. Now a client away for more than 5 s joins the same host again at once (`guard.gd`, `world.gd` `rejoin`). Checked on the phone with a PC host: 8 s and 25 s.
  - [ ] Slip: every absence over 5 s shows the loading screen, even where the link had survived. A longer host timeout would avoid that.
  - [ ] Slip: after one 8 s rejoin the chat panel was found open; not seen on two other rejoins, cause unknown.
- [ ] Medium: the solo "Menu" does not pause, and the player can die while it is open (ask whether that is intended).
- [ ] Medium: new Normal game in the suburb: two zombies killed the idle player within about 30 s, and the respawn is at the same spot.
- [ ] Medium: 30 FPS at Normal even with shadows off, view distance Near and 3D 85%, on all three maps and with a horde of 20. Low graphics gives about 45 in solo, but 30 in some multiplayer scenes. Shadows on was not measured.
- [ ] Medium: the burnt wreck (40% of wrecks, `exterior.gd` `_wreck`) reads as a flat black slab, not a car. Not a renderer fault: all parts are near black, the scorch mark is a hard 5x3 m rectangle and most wheels are left out.
- [ ] Low: the menu shows 0.28.0 while the APK is 1.0.0 (`network.gd` `GAME_VERSION`).
- [x] Low: opening Settings on Android logged "ERROR: Not supported by this display server." many times. Fixed in `settings.gd` `code_name`.
- [ ] Low: another player's name tag or speech bubble overlaps the clock at the top of the screen.

### Bugs from the 0.28.0 test
- [x] A zombie inside a house ignored the nearer player and then suddenly chased another who walked by: zombies always chase the closest player.
- [x] Returning to a local hosted game gets the player attacked: remove the character while its player is away, and give a few seconds of safety on return.
- [x] Phones drop FPS in rain: make the rain cheaper and add a low graphics setting. The cost was the building lights that rain switched on by day (not the drops): now only the building you are in is lit. Low graphics (Settings, off) measured about half the GPU time of normal on PC. Not yet measured on a phone.
- [x] Other players jump and teleport in multiplayer.
- [x] Touch dead zones at the screen edges for the movement and attack joysticks: audit every touch area.

### Fixes
- [ ] Fix what the phone test finds.
- [x] Prying breaks the lock for good (it cannot be locked again). Pulling boards off returns 1 plank. Lockpicking can snap the pick (already did, 30%).
- [x] Zombies entering houses with several doors and floors get through them, with a chance to fall on the stairs and die (3% per flight, up or down; the body lies at the foot of the flight). Gaps the 1 m path grid shut are found on a 0.5 m grid. Built walls and crates are now solid in a newly made path grid. Slips below.
- [x] Stones are ranged only: never struck with, and the stance does not throw by itself with a zombie within 1.7 m.
- [x] Fists: one zombie on Normal costs about 3% of health (measured 2.8% over 20 fights).
- [x] The bare-hand protection after a punch, shove or stomp holds only against the zombie(s) hit, not all zombies.
- [x] Stones only: a standing zombie within 2 m swaps them for the last melee weapon (or fists); they return once no zombie is within 3 m. A started throw finishes first, and a weapon picked by hand while swapped stays.
- [x] Only water and dirty water leave an empty bottle; soda, juice and energy drinks leave none.
- [x] Kicking a door or a boarded window wears no weapon.
- [x] The smoke check "player moves with joystick" passes (2027-01-02 run).
- [ ] High-value zones: only checked by the map checker and screenshots. Play them: walk each new zone, sleep in a tent at night with zombies walking in, search the tent cabinet.
- [ ] Zombies cannot path back down and out of some buildings (city: 16x8 three-storey shophouse, clinic, police station, 3 of 18 templates; ulap: 16x8 shophouse): the 0.5 m grid is only used when the goal is inside a building.
- [ ] Ulap school (14x20): zombies still find no path upstairs. Suburb multi-floor buildings (4 of 11 unreachable before the fix) were not rechecked.
- [ ] `floors_game` follow checks are flaky: one run failed "follows from the ground to the third storey" and "goes round a crate at the foot of the stairs" (30 s limit), the rerun passed. A probe saw the third storey chase take about 50 s, with the zombie walking back and forth along the west side outside the building first.
- [ ] `region_unit` prints its result but the process did not exit within 400 s, and `vehicle_unit` takes about 190 s: both are over the 60 s limit in `tests/run_all.ps1`.
- [ ] The 0.5 m grid was checked by paths only, not by walking zombies: before it, one wedged between a dining table and the stair wall in a shophouse. `floors_game` passes on rerun.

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
- [x] `rules_unit`, `windows_unit`, `bugs_unit`, `touch_unit`, `suburb_unit` and `actions_unit` run and pass (2027-01-02).
- [x] `ui_test` passes after the restyle of the map cards.
- [ ] Credits: add the public project email once it exists (`CREDIT_EMAIL` in `scripts/menu.gd`).
- [x] Barricading (and barrel, wall and crate placing) is instant, so it has no percentage. Should it become a timed action (ask how long)? Barricading is a 4 s action.
- [x] Antibiotics cure sickness; penicillin does not. Should it too (ask)? Penicillin cures it too.
- [x] The host's set up screen is locked for an existing world, but in-game admin commands can still change its rules. Lock those too (ask)? Not locked: the command replies with an achievements warning.

### Open from section 2
- [x] Illness stops passive healing, so it can still kill if ignored.
- [ ] Barrel, wall, crate and other placing is still instant, with no percentage (only barricading was asked).
- [ ] Play the gentler wounds and illness on a phone to judge the numbers.
- [x] `floors_game` and `reach_unit` run and pass (2027-01-02).

### Slipped from the website work
- [ ] Releases hold only the APK: no Windows or Linux server build, so hosts run from source.
- [ ] Recheck `README.md` (was stale) and its claim that all sounds are original (`assets/audio/credits.txt` lists CC0 sounds).
- [ ] No licence file in the repo (ask the owner).
- [ ] Add real gameplay screenshots to the website after the phone test.
- [ ] Publish the website with or after the release that renames Sampaguita City; recheck the game figures on the home page.
- [ ] Server commands on the Host page are not verified.

### Multiplayer diagnosis (0.28.0)
- [x] Teleporting: remote players, zombies and cars have no smoothing; draw them about 100 ms behind, blended (medium).
- [ ] Not tested: host switching apps, attack after a full rejoin (not reproduced), Android disconnect time, car and zombie smoothness, client-to-client view.
- [ ] Smoothing (`scripts/smooth.gd`) was measured for a player on foot only: watch zombies, driven cars and seated passengers in play, and the 100 ms delay on a phone (hits are checked at the real spot, up to about 0.3 m ahead of a drawn walker).
- [ ] Optional: send rarely changing player fields only on change (about 80 KB/s to one client now).

### Open from section 3
- [ ] Phone cost of hordes and 50% more vehicles: measured on the laptop only (30 zombies in view: frame 4.9 to 12.2 ms, about 270 more draw calls). Check FPS on a phone.
- [ ] Hordes: seen in a headless check only (number, walking, next date); watch one in play, and its walk around houses and fences.
- [ ] Hordes in solo: only the chat command `/hordes off` turns them off; there is no switch on the solo screens (ask).
- [ ] The 5 s safety also applies to the host and solo on every load; tests that expect a zombie to notice a player at once may now need to wait.
- [ ] Away and rejoin: checked with two headless copies on one computer, not with a phone switching apps.
- [x] `rules_unit`, `server_unit`, `loot_unit`, `loot_rules_unit`, `vehicle_unit`, `suburb_unit`, `detection_unit`, `ui_test` run and pass (2027-01-02).
- [ ] Saves made before section 3: container loot already opened keeps its old amount, and the new vehicles have no keys hidden in areas visited before.
- [ ] Gas stations: the marks were seen on the Sampaguita City big map only; 18, 30 and 7 stations on 36 and 64 square km are still far apart (ask whether to add more).
- [ ] `tools/osm_convert.py` could not read the pickup, motorcycle and other newer vehicle entries (fixed); the shipped maps were not rebuilt with it, so check it before a rebuild.

### Controls and layout (owner approved)
- [x] Phone: the chat panel covers the health bars and status. Open it beside the status area, and make its position and size editable in the layout editor.
- [x] Phone: both joysticks sit too close to the screen edge; move them further in by default and make them editable in the layout editor.
- [x] Desktop: key rebinding for 1.0: a Controls page in settings (desktop only), every action except Esc rebindable including mouse buttons, a used key swaps with the old one, Reset to default, key hints show the chosen keys.

### Open from controls and layout
- [ ] Edge touches, chat place and joystick places were checked with simulated touches on the laptop: try them on a phone (Android edge swipes can still take a touch).
- [x] The chat button sits between pause and menu on the right, so it covers no bars.
- [x] `touch_unit` passes (card wording updated).

### Open from section 4
- [ ] "Worlds With My Characters" and the recovery code: checked with headless and windowed copies on one computer only; try on a phone, including typing the code.
- [ ] The "Host offline" and "runs another world now" lines of that list were not seen on screen.
- [ ] That list finds a host by the address joined: a LAN host with a new IP shows as offline. An entry cannot be removed from the list (ask).
- [ ] After a reinstall the device has a new id: on a whitelist server an admin must add it again before the code can be used, and a dedicated server admin must be listed again.
- [ ] The recovery code is sent unencrypted like the rest of the traffic, and is stored as text in the world save and in the joiner's `worlds.json`.
- [ ] `tests/fixtures/save_1_0.json` was made by the current code and stamped 1.0.0: remake it with the real 1.0.0 build (`tests/saves_unit.gd -- write-fixture`). Both save tests are in `tests/run_all.ps1` now.
- [x] (2027-01-02, save compatibility) A save still starts a new world when its map's `rev` differs (`world.gd` `_init_host`), and the old file stays unused: after 1.0 a map's `rev` must not change, or saves need converting (ask).

### Open from save compatibility (docs/save-compat-design.md)
- [x] `region_unit` city hash updated to the 2027-01-02 City map; update it again if the map changes.
- [x] `vehicle_unit` counts updated to 3,840 City vehicles and about 4,700 L.
- [x] `break_in_unit` "prying says how far it is": stale timing, prying is 35% faster now; not a bug.
- [ ] Not tried on a real map update, a phone, or a joined client (a client's footing check ran in no test).
- [ ] Each chunk is settled once: something reaching into a wall of a neighbour chunk that is not built yet is missed.
- [ ] The `.bak` copy of a world is not offered in the menu; it is restored by hand.
- [ ] Noticed: player-built walls and crates that stand when a path grid is made are not marked solid in it (`world.gd` `_grid_step` marks only the chunk's own cells), so zombies may path into them after a load.

### Open from the added high-value zones (33 in all)
- [ ] The added zones were not walked in play; one converted block (Hagdang Ulap) was looked at from above.
- [x] Converted police stations and health centers keep the rooms and most furniture of the house they were (beds, stoves).
- [ ] The darker patches are faint on the big map when it is zoomed fully out (ask before making them darker).
- [ ] Phone frame rate inside a zone is not measured.

### Graphics check
- [ ] Check for flickering and other graphical errors on every map.

### Converted buildings
- [x] Houses converted into police stations and health centers still look like houses inside.
- [ ] Police bungalows with a small front room have the front desk against a wall, no chair behind it.
- [ ] The converted interiors were seen in a showroom only (ground floor of one police station and one health center), not walked in play; upper floors not looked at.
- [ ] The holding cell is a bench in a small room: there are no bars.
- [ ] Suburb and Hagdang Ulap `check_map` last ran before the final stairs-clearance change (the changed interiors passed it in a showroom; City passed after). The screenshots also predate it.

### PC playtest (2027-01-02, keyboard and mouse, three maps)
No crash or save fault found. Screenshots in `build/playtest_pc/`.
- [ ] Suburb school (20x14, at x -1091, z -1532): a zombie outside never gets upstairs. It stayed by the door side (about -1085, -1513) for 100 s although `find_path` returned 30 points (`suburb_probe_school.png`).
- [ ] Ulap apartment (15x13, at x 711, z 224): a zombie came down the stairs but did not reach the player outside within 60 s (`ulap_stair4_zombie_stuck_down.png`). The same happened at a City store (16x8, at x -2591, z -236; that template is already listed above).
- [ ] Suburb house (12x12, at x -1120, z -1737): a zombie outside took 22 s to reach the player upstairs once and did not within 60 s in two other tries (`suburb_stair1_zombie_stuck_up.png`). Once, walking up these stairs with W stopped half way; not reproduced.
- [ ] Tricycle: the headlight floats about 0.45 m in front of the body and front wheel (`suburb_car_drive2.png`; `vehicle_model.gd` `_tricycle` puts the lamps at z 1.4).
- [ ] The "Press E Sleep" prompt stays on screen while already asleep (`suburb_tent_sleeping_b0.png`).

## 6. Release work
- [ ] Windows server started by double-click, automatic router port opening, hosting guide.
- [ ] Vercel website: download link and "Host a server" page.
- [ ] Trailer footage (owner publishes it on YouTube).
- [ ] itch.io page text and screenshots (owner publishes).
- [ ] Check Google's developer verification rules for installing outside the Play Store (owner).
- [ ] Build and publish 1.0.0 after the owner approves it; update `main`.

If time runs short, the automatic router port opening moves to after 1.0.
