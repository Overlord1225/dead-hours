# Handoff: bug fixing (written 2027-01-01, before the owner cleared the session)

**Owner's instruction:** when the hunters are done, the main session makes the fixes itself (no fix agents), to save context and tokens.

**Also:** do not use the full test suite; run only tests that touch each fix. Find the cause first, test first. Commit by path, do not push. No release until the owner asks.

## State
- Branch `phase10-variety`. Rounds maps, changes, additions (with guns, balance, loot, drain speeds) and sound are done.
- Ledger: `.superpowers/sdd/2027-01-01-maps-interiors-round/progress.md` (all "Carry" notes there are bug-round input).
- Spec: `docs/superpowers/specs/2027-01-01-playtest-0.26-design.md` (section 5 Bugs; Loot; Release; Future).

## Reports (same ledger folder)
- `hunt-cheater.md`: done. `hunt-impatient.md`: done.
- `hunt-wanderer.md`: done, partial (stomp misses; cars, windows, edges, consumables and 13 melee not tested).
- `hunt-weapons.md`: done. Female hurt sound: done and approved. All agents have finished.

## Other carried items
- Continue needs the exact game version: a version bump would block 0.26.0 saves. Fix before release.
- `professions_unit` 7 failures: expects no healing while infected (rule changed in 483c109).
- Joystick check fails now and then (smoke, run_mp client). Older failing tests: city driving, gun aim lock, death animation, minimap close.
- Weapon animation problems: see `hunt-weapons.md` (spear and pitchfork support hand, blowgun not at mouth, long guns at arm's length, axe one-handed). Videos are copied to `Downloads\Dead Hours videos`; refresh them there after fixing.
- Gun video findings: muzzle flash and tracer stay level while the gun kicks up; flare gun acts like a bullet gun; all guns share 3 shot samples (0 dB, may clip); slingshot, blowgun, crossbow use the melee swing sound; slingshot drops hands after a shot.
- `layout_editor.gd` and wording leftovers listed in the ledger.

## After bugs
Release: APK for the owner to test, version fix, Windows server download with one-file start, UPnP, Vercel site with hosting guide, YouTube trailers (owner publishes). Android only.

## Done 2027-01-01 (fix session)
- All hunt reports and carried items fixed on `phase10-variety`, not pushed. Regressions: `tests/bugs_unit.gd`. Contact sheets: `tools/render_poses.gd`. PROTOCOL 22.
- The old joystick flake was a real bug: players spawning on one spot could not move. They now pass through each other.
- Left: sfx `bow_1`, `sling_1`, `blow_1.ogg` files (opengameart refuses automated downloads); phone check of the new 3D resolution default; soda, juice and energy drink leave no bottle on purpose (can or box).
