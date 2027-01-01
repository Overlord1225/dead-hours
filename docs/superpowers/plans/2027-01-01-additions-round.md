# Additions Round Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:subagent-driven-development. The controller reviews each task.

**Goal:** Build section 3 of the spec.
**Spec:** `docs/superpowers/specs/2027-01-01-playtest-0.26-design.md`, section 3.
**Order:** Task 1 first. Task 2 after the running item text work is committed (shared files), alongside Task 1. Task 3 after Task 1 (shares `player.gd`, `character_model.gd`).

## Global Constraints
- Test first where behaviour can be tested headless. Run only the tests that touch the change. Never `tests/run_all.ps1`. No playtest: the bug hunt comes last.
- Saves from 0.26.0 must load. Keep existing item ids. Keep the worn look.
- Do not change the proportion of existing loot tables; new items are added to them, and the report lists every table entry added so the owner can change it.
- Never delete or shorten existing comments you were not asked to change.
- Commit only your own files, by path. Do not push, stash, reset or checkout. If `index.lock` exists, wait and retry. Scratch files carry the task's name as prefix (the scratchpad is shared).
- Works solo and multiplayer (host, client, dedicated): what one player sees happen to a body or object, the others see too.

### Task 1: Actions and bodies
Files: `scripts/player.gd`, `scripts/zombie.gd`, `scripts/character_model.gd`, `scripts/zone_spawner.gd`, `scripts/world.gd`, `scripts/hud.gd`, related tests.
- Cooking takes 20 seconds with the yellow ring used for drinking. Eating uses the ring too. Moving or being hit cancels as drinking does; nothing is consumed or lost on cancel.
- 1.5 times as many zombies (densities and caps), measured by a test.
- Zombies stand up: some lie "dead" as an ambush and rise when a player is near; knocked-down zombies get up with an animation.
- Players fall and get up: heavy or crowded zombie hits, window climbing, vehicle hit or crash, running with empty stamina. Falls are short and readable, never a stun lock (a fallen player cannot be knocked down again for a few seconds after rising).
- Stones lie on the ground with a model and can be picked up for the slingshot (extend the existing road stones so they are visible and found often enough).

### Task 2: More items
Files: `scripts/item_db.gd`, `scripts/item_text.gd`, `scripts/weapon_models.gd`, `scripts/ui.gd`, loot table files, related tests.
- Many more items: food and drinks, medical, tools and materials, clothes and bags, guns, melee weapons. Aim about 8 food and drinks, 3 medical, 6 tools and materials, 8 clothes and bags, 3 guns, 6 melee.
- Each has an icon, a model where held or dropped, exactly one short sentence of description, a weight, and places to be found.
- Reuse the existing mechanics (food values, damage, ammo types, carry bonus); no new systems.

### Task 3: Opening animations
Files: container, furniture, built object, door, window and vehicle scripts, `scripts/character_model.gd`, related tests.
- Storage furniture and car trunk: doors and lids open.
- Appliances: stove flame, sink water, pump hose.
- Built things: crate, locker, workbench, campfire, generator, barrel.
- Doors swing; windows break and shed glass.
- The character moves to match (reach, crouch, reach up).
- Things close when the player closes the screen or walks away; other players see them open.
- Opening makes a small noise that nearby zombies can notice.
