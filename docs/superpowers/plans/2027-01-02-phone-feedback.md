# Phone Feedback Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Apply the owner's phone-test feedback before 1.0.0.

**Architecture:** Three batches in order (screens and controls, gameplay, maps), one agent per batch, never two at once because they share `scripts/player.gd`, `scripts/world.gd` and `scripts/hud.gd`.

**Tech Stack:** Godot 4.8, GDScript, Python map tools.

**Spec:** `docs/superpowers/specs/2027-01-02-phone-feedback-design.md`

## Global Constraints
- Android first; mouse and keyboard must keep working.
- The working tree already holds uncommitted 1.0 work. Never revert, stash or commit it. No commits.
- No full test suite. For each change add an assertion to the matching `tests/*_unit.gd` (or `tests/ui_test.gd`), see it fail, fix, and run only that file.
- Godot: `$HOME/Godot_v4.8-stable_win64.exe/Godot_v4.8-stable_win64.exe --headless --path . --script res://tests/<file>.gd`.
- Report anything changed beyond this plan.

## Review Focus
- A drag that starts on a map card, save slot or difficulty button scrolls and does not select it.
- Cancel or timeout during a join leaves no live peer; joining again works.
- Moving on the same frame an action completes neither doubles nor loses the item.
- Restock never merges items that differ (durability, spoil time, loaded rounds).
- Using an item from storage that another player took first does nothing.

---

### Task 1: Menu screens (batch 1)
**Files:** `scripts/menu.gd`, `scripts/drag_scroll.gd` (existing drag scroll; reuse), `scripts/network.gd`; test `tests/ui_test.gd`.
- [ ] Exit button on the main menu (quits the app).
- [ ] Map selection, save slots, difficulties: finger drag, mouse drag and wheel scroll them.
- [ ] Join: after 10 s without a connection, drop the peer and show a timeout message. Cancel button sits bottom right.
- [ ] "That is not a valid address and port" closes the add-by-address text box.
- [ ] Recovery code: Copy button (`DisplayServer.clipboard_set`).
- [ ] "My characters": entries about half as tall.
- [ ] Delete save: red trash icon instead of X, solo and multiplayer.

### Task 2: In-game screen (batch 1)
**Files:** `scripts/hud.gd`, `scripts/touch_controls.gd`, `scripts/layout_editor.gd`, `scripts/character_model.gd`, `scripts/anim.gd`, `scripts/minimap.gd`, `scripts/map_renderer.gd`; tests `tests/touch_unit.gd`, `tests/minimap_unit.gd`.
- [ ] Detection eye (`detect_eye.gd`) clear of the status bars at every screen size.
- [ ] Even spacing between mobile buttons in the default layout; saved custom layouts unchanged.
- [ ] Every action message (pry, bash, cook, craft, repair, hotwire, sleep, window, barricade) uses one place and style, with the same "Verbing... NN%" form.
- [ ] Remove the yellow progress ring over the character (`Anim.RING`, `Fx.ring`, `fill_ring`).
- [ ] Minimap and big map: no gas station icons, no darkened zone patch (`map_renderer.gd` around line 242), red skull on each high-value zone (see git history of `minimap.gd` for the old skull).

### Task 3: Actions and items (batch 2)
**Files:** `scripts/player.gd` (`_use`, `_window_task`, `cook`, `_cooked`), `scripts/inventory.gd`, `scripts/hud.gd`, `scripts/anim.gd`, `scripts/door.gd`, `scripts/break_in.gd`; tests `tests/actions_unit.gd`, `tests/break_in_unit.gd`.
**Produces:** `Inventory.restock(stack: Dictionary) -> void`.
- [ ] Moving cancels any timed action; progress restarts from zero.
- [ ] Cooking a stack continues item by item, message "Cooking 2/5...", until done or moved.
- [ ] Bash animation is a kick only.
- [ ] Eating stops at full food, drinking at full water, sleeping at full rest.
- [ ] After using from a stack, `restock` tops it up from other stacks of the same item and freshness, removing emptied ones. Test: 9 + 1 water, drink one, result is one stack of 9.
- [ ] Items in the open storage can be used without taking them (eat, drink, medicine, read); weapons excluded.

### Task 4: Body and zombies (batch 2)
**Files:** `scripts/player.gd`, `scripts/zombie.gd`, `scripts/character_model.gd`, `scripts/sfx.gd`, `scripts/player_colors.gd`, `scripts/network.gd`; tests `tests/rules_unit.gd`, `tests/detection_unit.gd`, `tests/fight_unit.gd`.
- [ ] No healing while any wound bleeds. `WOUND_BLEED`: scratch 0.08, laceration 0.25, bite 0.4, fracture 0. `WOUND_CLOTS` unchanged. Test: well-fed player with an untreated laceration loses health.
- [ ] Fall: 40% chance of 5 to 10 damage plus a bleeding scratch on a leg.
- [ ] Zombie stand-up takes 1.5 times as long as now; hits on a rising zombie land.
- [ ] Zombie groans and footsteps silent beyond 20 m.
- [ ] Outline: orange within 12 m, red within attack reach. Replaces the amber "spotting" rim distance rule. Remove orange from `PlayerColors.COLORS`; a saved index must stay valid.
- [ ] Raise `GAME_VERSION`/protocol in `network.gd` once for this batch.

### Task 5: Remove the kettle (batch 2)
**Files:** `scripts/kettle.gd` (delete), `scripts/item_db.gd`, `scripts/loot_tables.gd`, `scripts/craft_screen.gd`, `scripts/hud.gd`, `scripts/player.gd`, `scripts/item_models.gd`; tests `tests/loot_unit.gd`, `tests/saves_unit.gd`.
- [ ] No kettle in items, recipes, loot or actions.
- [ ] A save holding a kettle loads, and the kettle is dropped.

### Task 6: High-value zones (batch 3)
**Files:** `tools/high_value_zones.json`, `tools/high_value.py`, `maps/*`, `assets/map/*`; tests `tests/test_*.py`, `tests/region_unit.gd`, `tests/vehicle_unit.gd`, `tests/fixtures/save_1_0.json`.
- [ ] City (`suburb`) 36 zones, Bayanihan Bay (`city`) 36, Hagdang Ulap (`ulap`) 27, each of twice today's area (128x128 becomes 128x256 or 256x128, on 32 m chunks), no overlaps.
- [ ] Where they do not fit on built blocks, place fewer and report the number.
- [ ] Every zone keeps police, clinic and store (`python tools/high_value.py maps/<map>`).
- [ ] Run `tools/check_map.gd` on each map, `tools/render_minimaps.gd`, then update the map-dependent test values and remake the save fixture (`tests/saves_unit.gd -- write-fixture`).

---

## Talk decisions (all in 1.0), after Task 6
Values the spec does not pin are left to the builder, who reports them. One task per agent.

### Task 7: Loot
**Files:** `scripts/loot_tables.gd`, `scripts/item_db.gd`, `scripts/world.gd`, `scripts/server_config.gd`, `scripts/server_rules.gd`, `scripts/menu.gd`; tests `tests/loot_unit.gd`, `tests/loot_rules_unit.gd`.
- [ ] No guns in `store`; guns mostly in `police` and `high_value`; a rare pistol in `garage`.
- [ ] Each house holds at least 2 bandages, 2 food, 2 water and 1 antibiotic.
- [ ] Building types give their own loot (pharmacy medicine, hardware tools, school bags and clothes).
- [ ] Refill host setting, off by default, with a warning about future self-sustainability; never refills near a player.

### Task 8: Action times
**Files:** `scripts/player.gd`, `scripts/break_in.gd`, `scripts/craft_screen.gd`, `scripts/item_db.gd`; test `tests/actions_unit.gd`.
- [ ] Bandage 4 s with percentage; moving cancels and no bandage is spent.
- [ ] Craft time per recipe: small 3 s, tools 8 s, walls and kits 15 s.
- Breaking-in and cooking times stay as they are (owner, 2027-01-02).

### Task 9: Zombies and night
**Files:** `scripts/zombie.gd`, `scripts/zone_spawner.gd`, `scripts/game_state.gd`, `scripts/senses.gd`, `scripts/horde.gd`, `scripts/settings.gd`; tests `tests/detection_unit.gd`, `tests/rules_unit.gd`, `tests/floors_game.gd`.
- [ ] Far more zombies; low graphics lowers the cap and updates distant zombies less often. Measure frame time before and after.
- [ ] About 1 in 20 near walking speed, more at night.
- [ ] Night: more, deadlier, break in more, stay active until morning.
- [ ] Idle zombies gather in groups; within 40 m they drift toward a player without chasing; noise draws from farther.
- [ ] Fix zombies stuck in buildings (PLAN.md section 5 lists the cases).
- [ ] Infection: higher chance, turns serious faster, still curable.

### Task 10: Indoor dread and windows
**Files:** `scripts/indoor_view.gd`, `scripts/sfx.gd`, `scripts/windows.gd`, `scripts/zombie.gd`.
- [ ] Muffled outside sound indoors; darker interiors; bangs and scratching from zombies outside; heartbeat when zombies are near and unseen.
- [ ] Players see out through windows; zombies notice players through them.

### Task 11: Double-click server (server item 1; invite codes and listed server later)
**Files:** `scripts/server.gd`, `scripts/server_config.gd`, new `tools/` start script, `SERVER.md`.
- [ ] Windows export starts a server by double-click; opens ports with UPnP and says plainly when it could not.

## Override (owner, 2027-01-02): no testing
No test writing, test runs, screenshots or playtests. This replaces the test constraint and test steps above. Only check that scripts load without errors and the export builds. After Task 11, publish 1.0.0.

### Task 12: PC controls and screen (before publishing)
**Files:** `scripts/settings.gd` (`ACTIONS`), `scripts/player.gd`, `scripts/hud.gd`, `scripts/touch_controls.gd`.
- [ ] Rebindable actions: weapons 1 to 5 (keys 1-5), flashlight (F), controls panel (F1, toggles).
- [ ] Desktop: no touch buttons; health, needs, weapon, clock, minimap and key hints only.
- [ ] F1 panel lists every action with its current key.

### Release (after Task 12)
- [ ] Windows export preset; the EXE is the full game and runs the server by double-click (Task 11).
- [ ] Android release export signed with `C:\dhtools\release.keystore`; version 1.0.0.
- [ ] Add a LICENSE file: all rights reserved.
- [ ] Commit, push, update `main`, `gh release create v1.0.0` with APK and EXE.
- [ ] Publish `web/` to Vercel with direct APK and EXE download buttons.

## Override (owner, 2027-01-02): no own decisions
Implement only what the owner said. Where something is unspecified, do not choose: leave it and report it as a question.
