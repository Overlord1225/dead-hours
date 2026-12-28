> **Update (Phase 7, step 7.0):** container refill was removed. Items do not replenish, a looted container stays empty. The refill sections below describe v0.4.0 and no longer apply.

# Phase 6 plan: buildings, loot, storage, crafting and quality of life

Goal (from ROADMAP): a full loop works. Search, filter, take all, craft, store, and the container refills after a while.

## What exists now

- `scripts/item_db.gd`: items, `LOOT` tables keyed by **room type** (kitchen, bedroom, bathroom, garage, living, store, trunk), `RECIPES` (6), `COOK` (3). `roll_loot()` gives 1-3 stacks per container, with a day-based scarcity.
- `scripts/container.gd`: furniture node (fridge, cupboard, wardrobe, cabinet, toolbox, shelf, bed, stove, sink). Interact sends `open_container(id, table)` to the host.
- `scripts/world.gd` (~609-660): host keeps `container_state[id]`, rolls it once, lazily, with a seed from the container id. It never refills. `take_from_container` takes one stack at a time. `_grant` already drops the surplus on the ground when the player is too heavy.
- `scripts/hud.gd` (~391-540): one panel with tabs (container list, craft list, cook). Each row has a single Take button.
- `scripts/player.gd`: `_update_near()` picks the closest node in group `interactables`, `prompt()` gives its text, and the interact button calls `interact()`. This is already a context button, but the prompts are plain ("Search shelf").
- `maps/city/buildings.json`: 16 templates (shack_a/b, house_concrete, rowhouse, sari_sari, market_stalls, grocery, shop_generic, gas_station, apartment_block, church, school, hospital, police_station, barangay_hall, port_warehouse). Every container has a `table` field. There are no building tags yet.
- `shop_generic` stands in for the missing pharmacy, hardware store, supermarket and restaurant.
- Containers are saved in `container_state` (`save_system.gd`). Built objects (`built_object.gd`) are saved too.

## Design decisions

1. **Loot by building tag, then by room type.** A template gets `tags` (for example `["medical"]`). A container's roll uses its own `table`, plus a tag table that adds weight to certain items. A pharmacy's shelves are full of medicine, and a hospital's wards are not. No container ever depends on its position in the world.
2. **Refill is per container and server-side.** Each container stores `emptied_at` (absolute game hours). A container refills when `now - emptied_at >= refill_hours` and no player is within 60 m. It is a check made when a chunk loads and once a minute for loaded chunks, never a per-container timer node. Refill hours depend on the container kind (a fridge refills slower than a shelf). The refill rolls a fresh table with the same scarcity rules, so the world never runs dry. Contents persist and the timer persists.
3. **Take All is one RPC.** `take_all(cid)` moves stacks in order until the weight limit stops it. Whatever does not fit stays in the container, and the player gets one message ("Too heavy: 3 items left"). This replaces the drop-on-the-ground behavior for container loot, so loot is never scattered by accident. Pickups from the ground keep the current behavior.
4. **Filter is client-side only.** Category chips (All, Food, Drink, Medical, Weapons, Tools, Materials, Clothing, Ammo) change what the list shows. The category comes from the item `type` already in `ITEMS`. A filter never changes the container contents. Take All with a filter active takes only the visible items.
5. **One interact button, with the action in the label.** Keep `prompt()`. Make every interactable return a verb that matches what it does: Open, Search, Pick up, Enter vehicle, Cook, Sleep, Drink, Craft, Store. The button shows the icon and the verb. If two things are in range, the nearest wins, and the label updates live. No new input scheme.
6. **Overweight is refused with a message.** Today `inv.add()` takes what fits. Craft, pickup, take and store each report "Too heavy" with the amount that did not fit. No silent loss.
7. **Player storage uses the existing built-object path.** A crate and a locker are `kit` items. They place like the barrel, are saved with `built_object`, and share the container UI with a Store tab (move from bag to container). A storage object has a capacity in weight, and it is not subject to refill.
8. **Loot bag.** The container type is built here (a ground bag with an owner id, an owner-only timer, then open to all, then despawn). The hook that creates it on death is Phase 8.
9. **Crafting stations.** Recipes get a `station` key: `""` (anywhere), `workbench`, `cooking`. A workbench is a placeable kit. Cooking stations are the campfire and the powered stove that already exist. The UI shows only the recipes the nearby station allows, and greys out those below the skill level, showing the level needed.
10. **Repair.** A repair action on the Craft tab. A weapon with durability below the maximum can be repaired with a repair kit or with materials. It restores a part of the durability, and the maximum drops slightly each time, so repair stays a tool and not a loop. Crafting skill raises the restored amount.
11. **Data stays data.** New loot tables, tag tables, recipes and refill hours go in `item_db.gd` (or a small `loot.json` if the file gets too big). No logic hides in the data.

## Work breakdown

Each step ends with `tests/run_all.ps1` passing and a commit.

### 6.1 Loot model and refill (server)
- Add the tag table and `roll_loot(table, tags, rng, scarcity)`. The current room-type tables stay as they are.
- New tables: `pharmacy`, `hardware`, `restaurant`, `supermarket`, `office`, `classroom`, `ward`, `warehouse`, `police`, `church`. Some existing tables are reused.
- `container_state[id]` becomes `{items, emptied_at}`. The old format loads as `{items, emptied_at: now}`.
- Refill check on chunk load and on a one-minute host tick, with the 60 m player-distance rule.
- Tests: unit test for rolls per tag, a refill test (empty a container, advance the clock, confirm it refills only when no player is near), a save and load round trip.

### 6.2 Loot UI: Take All, filter, weight refusal
- Take All button, category chips, "Too heavy" messages for container take and craft.
- Container panel shows capacity and bag weight, so the player sees why something does not fit.
- Touch size check: every new control is at least 48 px.
- Tests: Take All with a full bag leaves the rest, the filter takes only visible items, the two-process test checks that two players cannot take the same stack.

### 6.3 Interact button polish
- Verb and icon per interactable (see decision 5), a shorter list of prompts.
- Nearest interactable wins and the prompt follows it. Containers that are empty show "Empty" in grey, so the player does not search them again.
- Tests: prompt text per kind, and the closest one is chosen.

### 6.4 Building templates for the remaining Phase 6 types
- New: pharmacy, hardware store, supermarket, restaurant, plus extra house variants (at least 3 more) and a second gas station layout. This closes the roadmap list: houses, sari-sari store, grocery, supermarket, pharmacy, hospital, police station, school, church, hardware store, gas station, restaurant, warehouse, barangay hall, apartment block.
- Authored through the same generator as the City templates. The template format gains `tags`.
- Add `tags` to the 16 existing templates.
- The map checker gains a rule: every template has at least one container, every container table exists, and every tag exists.

### 6.5 Put the new buildings in the City
- Replace the `shop_generic` placeholders in `maps/city` with the real types, by district: the market and CBD get pharmacies, supermarket and restaurants, the port and industrial strip get hardware stores.
- The City builder keeps chunk files stable, so container ids that did not change keep their ids. The map hash changes, so `PROTOCOL` and `data_version` bump. Old saves of City are dropped, as agreed in Phase 5.
- Review with the preview PNGs before moving on. Checker must pass.

### 6.6 Player storage and the loot bag
- Crate (small) and locker (large) kits, a recipe for each, placement through the existing built-object code, saved.
- Store tab in the container panel: move a stack from the bag to the container, and Take All from the container.
- Loot bag object with owner-only lock, a timer in in-game days, and despawn. Not created by death yet.
- Tests: place a crate, store, leave and rejoin, the items are there.

### 6.7 Crafting stations, recipes and repair
- Workbench kit and a `station` key on recipes.
- New recipes, gated by Crafting and Survival: crate, locker, workbench, repair kit. Survival recipes: purify water, cook (the existing COOK list moves into the same UI as the "cooking" station), basic first aid items. The list is short and based on items that already exist. No new weapon recipes.
- Skill gate display and XP for each recipe (the `xp` key already exists).
- Weapon repair.
- Tests: a recipe is refused without the station, without the skill, without the tool, and works with all three. Repair restores durability and lowers the maximum.

### 6.8 Loop test, performance and release
- A scripted test of the whole loop: enter a building, search, filter, take all, craft at a workbench, store in a crate, wait for the refill, find new loot.
- Container nodes are cheap, but the City will now have far more of them. Check the benchmark (`5.8` tool) for frame time and memory, and for the refill tick cost. A refill tick must stay well under 2 ms on the host.
- Version bump, rebuild the APK, GitHub release (per the release rule).

## Order and sizes

6.1 first (everything else reads the new container format). 6.2 and 6.3 next, they are small and change what you feel the most. 6.4 and 6.5 are the large content step, and they need your review of the preview PNGs. 6.6 and 6.7 are independent of 6.4 and 6.5 and could run in either order. 6.8 closes the phase.

Rough effort: 6.1 medium, 6.2 medium, 6.3 small, 6.4 large, 6.5 medium, 6.6 medium, 6.7 medium, 6.8 small.

## Questions for you

1. **Refill times.** Proposal: shelves and cupboards 3 in-game days, fridges 5, store shelves 2, hospital cabinets 4. A day is the current day length. Too fast makes looting trivial, too slow makes the world feel empty. Tell me if you want different numbers, they are one table.
2. **Weapon repair.** The roadmap says "repair of weapons". My proposal lowers the maximum durability on each repair. If you prefer unlimited repair with a cost, say so.
3. **Crate and locker capacity.** Proposal: crate 40 kg, locker 100 kg. The bag is 25 kg.
4. **Extra house variants.** The roadmap says "houses (several)". I plan 3 more to reach 6 in total, plus a second gas station. Do you want more, or fewer?

## Out of scope for Phase 6

Vehicles trunks (Phase 7), death and respawn hookup for the loot bag, status effects and persistence of characters (Phase 8), chat (Phase 9), new maps (10, 11), fishing, trading, a minimap and any other item from section 9 of the roadmap.
