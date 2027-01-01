# Guns and Balance Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:subagent-driven-development. The controller reviews each task.

**Goal:** The full gun set the owner asked for (2027-01-01, from an outside review), plus the review points worth taking.
**Spec:** `docs/superpowers/specs/2027-01-01-playtest-0.26-design.md`; the owner's pasted reviews, filtered here.

## Global Constraints
- Test first. Run only the tests that touch the change. Never `tests/run_all.ps1`. No playtest.
- Saves from 0.26.0 must load. Keep existing item ids. Keep the worn look.
- Descriptions are one short plain sentence. Plain English names, no real brands.
- Firearms stay rare: survival is the progression. New guns must not make guns much more common overall; list every loot entry changed with old and new gun odds per table.
- Commit only your own files, by path. Do not push, stash, reset or checkout.

### Task 1: Guns
- Total 26 ranged weapons. Existing 9: pistol, revolver, homemade pistol, hunting rifle, carbine, shotgun, sawed-off, slingshot, blowgun.
- Add 17: heavy pistol, compact pistol; compact, tactical and vintage SMG; standard, compact, military and improvised assault rifle; marksman rifle, bolt-action rifle; double-barrel and pump-action shotgun; light and improvised machine gun; crossbow, flare gun.
- Each has a distinct purpose (damage, speed, weight, noise, reload, range, jam), its own model, icon and sentence, and a place to be found or a recipe. Military-grade guns are very rare (police, warehouse).
- Ammo: existing 9mm, rifle and shell ammo. New only: crossbow bolt (reusable like arrows of the slingshot/blowgun if they are; craftable) and flare cartridge.
- SMGs and assault rifles fire repeatedly while the attack stick is held, if the combat code allows it with a small change.
- Attachments accept the new classes where sensible.

### Task 2: Balance and fixes
- Sawed-off text says it holds two shells.
- Shovel damage 25, range 2.0. Homemade pistol seconds per hit 0.55. Greatsword damage 68. Sledgehammer knocks zombies down.
- Rehydration salts also restore 15 thirst (antibiotics and penicillin may stay alike).
- Banana spoils in 72 h; cooked chicken and fish in 48 h; warm beans restore 10 thirst.
- Axe added to garage and hardware loot. Rare filled fuel can in garage and warehouse. Instant noodles, sardines, sando and slippers in cart and store. Wall kit craftable from planks and nails with a hammer.
- Missing `tear` on clothes is safe in code (test it).
- `repair_kit` and `crate_kit` show once in Craft.
