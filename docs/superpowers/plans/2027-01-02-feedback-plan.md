# Plan for 2027-01-02: feedback on 0.25.0, plus what is left from earlier lists

Task-level plan. Nothing here is built yet. "Now" notes come from reading the code on 2027-01-01, not from running the game.

## Rules for the work
- Build in background agents: sonnet for coding, opus for finding the cause of the stutter. Agents with separate files may run in parallel; only one runs Godot at a time.
- Run only the tests that touch the change. No full suite.
- After visual changes, take screenshots and look at them. Props go where they belong and keep the worn look.
- Release as a normal GitHub release with the APK. Bump the game version and the protocol. Say the full suite was not run.
- No review links.

## Owner's answers (2027-01-01)
- Sleeping restores rest only, no health. Health comes back slowly on its own, faster when well fed, and not at all while bleeding, infected, sick (food, water or corpses), starving, dehydrated or exhausted. Food, bandages and first aid kits give no health. Bandages still stop bleeding. Rates (our figures): 0.03 health a second, 0.12 with food at 75 or more. This replaces the healing values agreed on 2026-12-31 and the sleep-only rule.
- The tap gives nothing after 6 uses in a day.
- Learning slows more at higher levels. Total XP for levels 1 to 5: 375, 1250, 3250, 7250, 14250 (now 250, 750, 1750, 3500, 6250; figures are ours). Old saves keep their levels (`skills.gd`).
- Guns: do not cut ammo. Reduce damage, add deviation so a shot can miss or hit the wrong body part, and add recoil.
- The Burglar keeps the crowbar and also gets the lock pick.

## Gun values (our figures, tune after trying)
- Damage: pistol 45 to 35, rifle 80 to 70, shotgun pellet 22 to 18, paltik 40 to 32.
- Deviation: wider base and moving spread, so shots can miss. An aimed head shot can land on the body or a leg instead, less often with higher Combat skill and a settled aim (`combat.gd`, `zombie.gd`).
- Recoil: each shot throws the aim off more and it takes longer to settle. Guns already have a small recoil value to raise (`item_db.gd`).

## Batch 1: bugs
- **Stutter and slowness** (reported in 0.16 too): measure first, on the phone if one is connected, then fix the cause found. `world.gd` chunk streaming is the first suspect.
- **No exit when starting a new save:** add Back to the character creation screen (`hud.gd` `_build_creation`).
- **Body tab moves the layout:** the Body page is likely taller than the 290 px holder (`character_editor.gd`).
- **Corpse sickness "gone":** the code runs but costs about 1 health. Reproduce, then make it noticeable (status chip, longer sickness).
- **Seeing inside nearby houses:** a house that blocks the view loses its roof and every ground-floor wall (`world.gd` `_cut_walls`). Cut only what blocks the view and keep its inside dark.
- **Too much fading of walls and doors:** same code. Review which walls and doors need cutting.
- **Graphical issues in some houses:** the owner does not remember which. The owner will send in-game screenshots on 2027-01-02; start from those. Then walk through every building type, rotating the camera to see each one from all sides, and fix.

- **Found while building (2027-01-01):** `fight_unit` sometimes fails "the lock stays while the thumb rests" and "its first shot waits again" (gun aim lock). `anim_unit` fails "death lays the body down". A pried wreck trunk is forgotten after a restart or by other players.

## Batch 2: menu and controls
- Remove the Character entry from the main menu (the editor stays in new-game creation; check that joining a server still reaches it).
- Remove the scroll bar in the Controls settings.
- Move "© OpenStreetMap contributors" out of Solo map selection, the loading screen and the big map into one Credits place. Keep it easy to find, since the map licence requires the credit.
- Attack button becomes one joystick, not a stick over a button (also in FIXES_LATER.md).
- Remove the zoom lock setting.
- Move the detection eye beside the status bars.
- Remake and reorganize character creation. Show a picture of the layout before building.

- Remove the Town map from the game; order the maps Suburb, City, Forest (Hagdang Ulap); the suburb is the default (owner, 2027-01-01). The Town files stay for the tests and are left out of the APK; old Town saves stay on disk, hidden.

## Batch 3: professions, health and balance
| Profession | Now | New |
|---|---|---|
| Security guard | guns +20% | guns +15% |
| Athlete | stamina +15%, drain 25% slower | stamina +20%, drain 20% slower |
| Unemployed | random healing, learns 50% slower | 20% more health (replaces random healing), learns 25% slower |
| Burglar | 10% faster | 15% faster, starts with a lock pick |
| Carpenter | 20 nails | 25 nails |

- Starting weapons are already equipped.
- Health comes back slowly on its own (faster well fed, not while bleeding, infected or sick); sleep restores rest only.
- Tap water: hard stop after 6 uses a day.
- Slower learning: the new XP table above.
- Gun damage, deviation and recoil as above. Loot distribution and chances reviewed with batch 5, without cutting ammo.

## Batch 4: doors, windows and combat
- Pry or bash windows and doors, locked or boarded, with no tool, with a chance of injury. Slower than with a tool.
- Lock doors: lock and unlock from inside; a locked door must be picked, pried or bashed from outside.
- Lock pick item: opens locked doors and can break.
- Outline zombies in attack range.

## Batch 5: items and loot
- Rename Tirador to Slingshot (name only, so saves keep working).
- More ways to get stones: in loot and visible on the ground, besides the USE gathering that exists.
- Stack compatible clothes (same item and same condition).
- Tear clothes into cloth.
- Drag items between bag and container.
- Models for dropped items other than weapons and attachments (now colored boxes).
- Item descriptions.
- Loot on zombie bodies (our design: a chance of a few small things by zombie type, rarely ammo).
- Loot in street car wrecks (our design: the trunk can be searched once, some need prying). Drivable car trunks already have loot.

## Left over from earlier lists
Checked against `2026-12-31-playtest-0.16-plan.md`, `2026-12-31-playtest-0.20-list.md`, `2026-12-31-resume-plan.md`, the notes and ROADMAP.md. Most of the two playtest lists is built. The check was quick: confirm each item below before building it.

### Tomorrow, after batches 1-5 if time allows
- Save and quit can lose up to 10 seconds of position and inventory.
- City drive test fails (since 0.23.1 or earlier).
- A joining client may not get updates for things already on the host (seen in the headless test, not on devices).
- Barricade kit reaches doors through walls; respawn beside a bed ignores walls.
- Holding attack still with a gun fires before the player can aim.
- Two unclear items from the 0.20 list: "commands still in solo when pausing", and an unfinished sentence about the Bayanihan Bay map in map selection. Ask.

### Waiting for their own day
- Banaue map (`2026-12-31-banaue-design.md`); it was planned for 2027-01-01 and is not built.
- Phone performance check.
- Release work: changelog, known issues, SERVER.md update, licence choice, signed release, then the player guide.
- Server safety: the password does not stop a modified client; PvP hits have no wall or rate check.

### Future features (not scheduled)
- Fishing, river water, foraging, portable stove, more crops, chickens and traps (`2026-12-31-survival-future-plan.md`).
- Animals and predators, hordes, ambushes, military encampments, more base building, 3D view toggle, boats and ships.
- Flashlights for seeing farther at night (only a gun flashlight exists).

## Order (owner, 2027-01-01, replaces the earlier order)
1. Banaue map (`2026-12-31-banaue-design.md`).
2. Batch 5, then 4, 3, 2, 1. Bugs come last so that anything broken along the way is fixed there.
3. A round of its own for the maps, houses and interior design, after the bug fixes (owner, 2027-01-01). Includes props placed where they do not belong, such as basketball hoops, and the loot of all maps, the Forest map's places included (discuss loot with the owner first).
4. A round of its own for multiplayer: assign each player a colour and outline players in it (owner, 2027-01-01). Also: players ride vehicles together up to the seat count (car 4, motorcycle 2; passenger code exists, check it in real two-player play), and a talk with the owner about servers.
5. A round of its own for sound: music, sound effects and ambience (owner, 2027-01-01). Now: all effects are generated in code (`scripts/sfx.gd`); there is no music. Owner, 2027-01-01: use free recorded sounds and music (licences that allow it, credited), polish the simple effects too, and start after the owner has tested the release.
6. Leftovers, on their own day: save-and-quit loses up to 10 s, city drive test fails, join-client updates, barricade and bed ignore walls, gun fires before aim, the two unclear 0.20 items (ask).

The round of additional features and changes was removed by the owner (2027-01-01).

Owner, 2027-01-01: do the multiplayer round first, before the maps round.

## Testing and release (owner, 2027-01-01)
- No full test suite. Run only the tests that touch the change.
- No release per batch. One big release at the end for the owner to test.
- Claude playtests the game before that release. This replaces "release after each finished batch" and the release rule above.
