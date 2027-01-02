# Phone feedback after the 0.28.0 / 1.0 test build: design

## Intent
Apply the owner's phone-test feedback before the 1.0.0 release, on Android first, without breaking solo or multiplayer.

Non-goals: the discussion topics at the end, and gun, driving and multiplayer testing (the owner has not done these yet).

## Approaches
- **A. Three batches (chosen):** screens and controls, then gameplay, then maps. Each can be tried on the phone on its own.
- B. One large pass: fewer builds, but a fault is harder to trace.
- C. Bugs only now, the rest after 1.0: faster release, but the zone change would then start saved worlds over.

## Batch 1: screens and controls
- Exit button in the main menu.
- Map selection, save slots and difficulties scroll by finger drag and mouse drag or wheel.
- Joining a world gives up after 10 s with a timeout message. Cancel sits at the bottom right.
- "That is not a valid address and port" closes the add-by-address text box.
- Recovery code has a copy button.
- "My characters": smaller entries.
- Delete save: a red trash icon replaces X, in solo and multiplayer.
- The eye icon is moved clear of the status bars.
- Mobile buttons get even spacing.
- All action messages (prying, bashing, cooking and the rest) share one place and style.
- Remove the yellow progress ring over the character (eat, drink, craft, bandage, cook); the percentage stays.
- Minimap and big map: no gas station icons, no darkened zone patches, red skull back on high-value zones.

## Batch 2: gameplay
- No healing while any wound bleeds. Bleed per second: scratch 0.08, laceration 0.25, bite 0.4. Clotting times unchanged.
- A fall has a 40% chance to take 5 to 10 health and leave a bleeding scratch.
- Bashing a door is a kick only.
- Moving cancels any timed action; it restarts from zero.
- Cooking a stack runs one after another, showing "2/5", until the stack is done or the player moves.
- Eating stops when food is full, drinking when water is full, sleeping when rest is full.
- Restock: after using an item from a stack, the stack refills from other stacks of the same item, for every stackable item.
- Items in the open storage can be eaten, drunk, bandaged and so on without taking them. Weapons excluded.
- Remove the kettle: recipe, loot and actions. Dirty water bottles are the only boiling. A kettle in an old test save is dropped.
- Zombies stand up 50% slower again and can be hit while rising.
- Zombie groans and footsteps are heard only nearby (about 20 m).
- Zombie outlines: orange within about 12 m, red within attack reach. Orange is removed from player colors.

## Batch 3: maps
- High-value zones: 33 to 99 (City and Bayanihan Bay 36 each, Hagdang Ulap 27), each twice the area.
- Where that many do not fit without overlapping, place fewer and tell the owner the number.
- Every zone keeps a police station, a health center and a store (`tools/high_value.py`).
- Redo map checks, map-dependent tests and the 1.0 save fixture afterwards.

## Constraints
- Must ship before 1.0.0: map changes start saved worlds over.
- Multiplayer rules change, so the protocol number goes up.
- Check each fix with its own test; no full suite run.

## Left to the builder
Exact sizes, spacing, icon drawing, message wording, and tuning of distances after a phone try.

## To discuss after the build
Loot per building, zombie damage and statuses, zombie behavior and counts, players inside houses, crafting and bandage times (including the unfinished "when bashing" note).

## Decided in talks (built after batch 3)
### Loot (2027-01-02)
- Guns: mostly police stations and high-value zones, a rare pistol in garages, none in stores.
- Refill: a host setting, off by default, with a warning that it undermines the planned self-sustainability (farming and so on). Refill only where no player is near.
- Every house guarantees a few bandages, a few food and water items, and one antibiotic.
- Buildings get a strong identity: pharmacy gives medicine, hardware tools, school bags and clothes, with little unrelated junk.

### Zombie damage and statuses (2027-01-02)
- One hit stays at 9 damage; judge after the bleeding change.
- Infection becomes deadlier (higher chance, turns serious faster) and stays curable.
- New statuses: panic (many zombies near lowers aim), exhaustion (low stamina weakens swings and slows), pain (wounds slow actions until painkillers).

### Zombie behavior (2027-01-02)
- Far more zombies, with a way for phones to cope (cheaper distant zombies, lower limit on low graphics).
- About 1 in 20 moves near walking speed, more at night.
- Fix stuck in buildings; idle zombies gather in groups; follow noise farther and more reliably; attack doors, windows and built walls more readily.
- Idle zombies within about 40 m (my call, owner said "like 50 m, you decide") drift toward a player without chasing until they see or hear them.
- Hordes already exist (15 to 30 every 2 to 3 days, noise draws them, host can turn off).
- Panic, exhaustion and pain statuses move to 1.1.

### Houses (2027-01-02)
- Goal: a sense of isolation and dread inside a room.
- See outside through windows, and zombies notice players through them. No curtains yet.

### Dread, night attacks, actions (2027-01-02)
- Indoors: muffled outside sound, darker interiors, bangs and scratching from outside, a heartbeat when zombies are near and unseen.
- At night: more zombies, deadlier, more likely to break in, and they persist until morning.
- Bandaging takes about 4 s with a percentage. Craft time depends on the recipe: small 3 s, tools 8 s, walls and kits 15 s.
- Breaking-in times stay as they are (owner changed this 2027-01-02). Cooking stays 10 s per item.

### Multiplayer (2027-01-02)
- All play styles matter: same Wi-Fi, friends over internet, public servers.
- World stopping when a phone host leaves is acceptable.
- Server order (recommendation, not yet confirmed): double-click Windows server with automatic port opening, then invite codes, then an always-on listed server; a relay last.

### Release (2027-01-02)
Everything decided in the talks goes into 1.0, except panic, exhaustion and pain (1.1). Server order agreed.

### Release details (2027-01-02)
- Signed with the release key. The owner moves the backup copy off this PC.
- Website goes live with 1.0.0. Buttons download the APK and EXE directly (files stored on GitHub).
- The EXE is the full Windows game and also runs the server by double-click.
- Licence file: all rights reserved.

### PC controls (2027-01-02)
- Turning: character faces the cursor, camera turns by middle-drag (as now).
- Number keys 1 to 5 pick weapons; F toggles the flashlight. All rebindable.
- PC screen: clean HUD with no touch buttons; F1 toggles a panel listing the controls.

### Answers during the build (2027-01-02)
- Guaranteed house items also for rowhouses, duplexes, apartments and shacks (not farmhouses).
- Loot refill: after 7 game days, no player within 100 m.
- Zombie limit: 80.
- High-value zones: 90 zombies each. Sawed-off and double-barrel shotguns: police, zones, and rare in garages.
- Craft: weapons 20 s, other unsorted items 8 s. Use times: bandage 4 s, splint 6 s, first aid kit 10 s, trauma kit 15 s.
- About 35 nearby zombies on day 1. By day they also bash somewhat more readily and follow noise more reliably.
- Night speeds: normal zombies 5.5 m/s, fast ones 6.8 m/s. Share of fast ones: 10% day, 25% night.
- Indoor dread accepted as built, rooms a bit darker. Upper-floor window view moves to 1.1.
