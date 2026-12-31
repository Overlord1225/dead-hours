# Animations and effects: task list

Spec: 2026-12-31-animations-design.md. Look: tools/mockup_animations.gd.

1. `scripts/anim.gd`: the mock-up's poses and timings as pure functions, plus the animation state selection.
2. `scripts/character_model.gd`: elbows and knees, pose driver, fewer updates and unjointed limbs when far.
3. `scripts/fx.gd`: muzzle flash, tracer, blood, stains, dust, wall impact, progress ring.
4. Game hooks: player, zombie, corpse, world, doors, containers, vehicles, rain splashes.
5. Blood setting (off / reduced / full, default reduced).
6. Crawling zombies, decided and moved by the host, replicated. PROTOCOL 20.
7. Unit tests (tests/anim_unit.gd), the tests that touch the change, in-game screenshots (tools/anim_shots.gd).

Multiplayer: everything replicated for animation is looks only. A client can at most show a move or an effect;
damage, noise and the crawler are still decided as before or by the host.
