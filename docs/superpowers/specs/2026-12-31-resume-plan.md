# Resume plan (saved 2026-12-30)

## State
Branch `phase10-variety`, pushed, not merged into main. Latest release: 0.16.0 pre-release (PROTOCOL 13).
Phases 0-10 done. Phase 11 (Banaue), Phase 12 (polish and release) and the City rebuild not started.
Testing was cut short: the updated tests are committed, but `tests/run_all.ps1` was not run to the end and the play-through did not finish.

## Order
First: the batches in `2026-12-31-playtest-0.16-plan.md` (owner playtest of 0.16.0, which covers step 1 below).

1. Owner tests 0.16.0 on the phone and reports.
2. Run the whole suite (`tests/run_all.ps1`, grep stderr for SCRIPT ERROR) and a play-through with collision on; fix what these and the owner find. Test fully with agents.
3. 3D pan-and-zoom viewer of Villa Sampaguita (owner asked for it; the 2D big map in game is not it).
4. Phase 11: Banaue, 8 km.
5. City rebuild (Iloilo from OpenStreetMap), 8 km.
6. Phase 12, then the owner's order: world pass, assets, bug fixes, polish, features.

## Known from this session, not verified
- Phone: pinch zoom, load time and performance never measured.
- Tyres let the player through now and then; campfire collision never tried.
- Death bag marker never tried on a remote client; wheel and Q key for weapons not tried.
- Leftovers: tank top shoulder patch looks odd; tarp tents look like small huts; tiled bathroom walls, wall colour per house and wall pictures not done.

## Working notes
`project.godot` and the two warning lines in `scripts/network.gd` stay uncommitted. `docs/design/ui-styles/` stays untracked. Show designs before building new look or UI.

## Last of all
Player guide, written after the official release (owner, 2026-12-31).
