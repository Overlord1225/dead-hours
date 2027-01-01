# Changes Round Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:subagent-driven-development. The controller reviews each task.

**Goal:** Build section 2 of the spec.
**Spec:** `docs/superpowers/specs/2027-01-01-playtest-0.26-design.md`, section 2.
**Order:** Tasks 1 to 5 run together (separate files). Task 6 runs after Task 4 (both use `player.gd` and `world.gd`).

## Global Constraints
- Test first where behaviour can be tested headless. Run only the tests that touch the change. Never `tests/run_all.ps1`. No playtest: the bug hunt comes last.
- Keep item ids, save keys and the worn look. Saves from 0.26.0 must load.
- Never delete or shorten existing comments you were not asked to change.
- Commit only your own files, by path. Do not push, stash, reset or checkout. If `index.lock` exists, wait and retry.
- Other agents work in this checkout. Do not edit files outside your task. A failure from their half-finished work: wait and rerun. Tests share UDP ports and `user://`; rerun a collision.
- Do not change the proportion of existing loot tables.

### Task 1: Menus and saves
Files: `scripts/menu.gd`, `scripts/save_slots.gd`, `scripts/server.gd`, `scripts/server_store.gd`, `tests/ui_test.gd`, `tests/screens_unit.gd`.
- Main menu buttons centred and stacked.
- Every pop-up and menu screen: buttons fit inside their boxes.
- Host a game: all options visible on one 1200 x 540 (and 2400 x 1080) screen, no scrollbar.
- Solo, Host and dedicated Server each have their own save slots. Existing solo saves stay in Solo; existing host saves stay in Host.

### Task 2: Character editor
Files: `scripts/character_editor.gd`, `scripts/color_wheel.gd` (or a new `scripts/color_strip.gd` replacing it), tests for the editor.
- The colour wheel becomes a horizontal strip of coloured boxes. The player slides it; the box that lands in the centred outlined frame is chosen. Use it everywhere the wheel is used. Stored colour format unchanged, and an existing colour shows as the nearest box without changing until slid.
- "Body and hair" becomes two tabs, Body and Hair. The tabs must not move the layout.

### Task 3: HUD and controls
Files: `scripts/hud.gd`, `scripts/chat_panel.gd`, `scripts/chat.gd`, `scripts/touch_controls.gd`, `scripts/minimap.gd`, `scripts/ui.gd`, `scripts/grit.gd`, `tests/touch_unit.gd`, `tests/minimap_unit.gd`.
- Chat button only in the world and only in a multiplayer game (not Solo, not menus, not full screens).
- The food, water and rest row stays directly under health and stamina; every status chip goes below it, also when the row is hidden.
- Attack button looks like a fighting game stick: solid small round grey base, knob on top that moves while dragged. Behaviour unchanged.
- The enlarged map does not rotate with the player: north stays up, the arrow turns. Check the small map too.
- Dirt on panels, buttons and item icons stays but never moves between frames or refreshes; text has no dirt and reads clearly.
- The toast "Only crates and lockers can be filled" (`_drag_store`) becomes "Nothing can be stored here".

### Task 4: Players, outlines, peek
Files: `scripts/player.gd`, `scripts/player_badge.gd`, `scripts/player_colors.gd`, `scripts/character_model.gd`, `scripts/zombie.gd`, `scripts/world.gd`, `scripts/indoor_view.gd`, `scripts/windows.gd`, related tests.
- A player's outline (own and others') shows only while a wall, door or roof hides them from the camera. It is a thin line, never a filled body.
- Remove the circle with the first letter. Keep the name in white, with health as a white number under it (full health reads 100).
- Zombies within reach of the weapon in hand are outlined.
- Remove peek completely (button, hold action, view code, hints). A whole window: tap breaks. A broken window: tap climbs.

### Task 5: Weapon names
Files: `scripts/item_db.gd`, `scripts/weapon_models.gd`, `scripts/item_text.gd`, `tests/items_unit.gd`.
- Names: arnis "Fighting stick", balisong "Butterfly knife", sibat "Spear", kampilan "Greatsword", sumpit "Blowgun", paltik "Homemade pistol", bolo "Cleaver". Ids unchanged. Also change these words in any other text the player reads.
- The cleaver gets a cleaver model (short broad rectangular blade, wooden grip) in hand, on the ground and as icon, unlike the machete.

### Task 6: Rules
Files: `scripts/player.gd`, `scripts/world.gd`, `scripts/hud.gd` (sleep screen only), `scripts/death_penalty.gd`, `scripts/built_object.gd`, `scripts/game_state.gd`, related tests.
- Sleep restores rest only, costs no food or water, never skips time or the night. A bed still sets the respawn point.
- Health comes back all the time, also while bleeding, infected or sick (their damage still counts and can kill). It does not come back while food, water or rest is 0, so each of those kills.
- The pause menu never stops the world, solo too.
- Multiplayer: the game picks one spawn point for all players, host or not; it is their start and respawn point until they have a bed. Saved with the world.
- Respawn beside a bed must land in the bed's room, not through a wall.
- On death everything carried, held and worn goes into a backpack with a model, where the player died. The existing death losses stay. "Keep items after death" still keeps them.
- A disconnected player vanishes and returns to the same place with the same items; leaving sends the final state first so nothing of the last seconds is lost.
