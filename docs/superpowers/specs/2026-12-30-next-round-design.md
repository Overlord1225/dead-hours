# Next round: density, furniture, apocalypse atmosphere, map edge

Proposed to the owner 2026-12-30. The owner said they will clear the conversation and then "go": treat their go as approval.

## State
Branch phase10-variety. v0.13.0 is the last release. Done since, committed, not released: exterior look (fe5c45a, 2bc2de1) and 42 building types with lots, Villa Sampaguita 6 km, 9,918 buildings (ac6dbbe, 2790338). Screenshot tool: tools/screenshot.gd.

## Work (one round)
1. Density: about 16,000 buildings, tight along main roads and near centres, open at the edges. One building per lot, at most one small extra; each keeps a yard; never crowded.
2. Furniture written into the text-grid floor plans (tools/suburb_templates.py), not auto-placed: against walls, facing inward, never blocking doors, fitting the room; clutter (shelves, rugs, boxes) so similar houses differ.
3. Zombie apocalypse atmosphere (owner: "far from a zombie apocalypse game"): duller colours, overcast sky, dead and overgrown grass, wrecked cars, debris, boarded or broken windows, bloodstains.
4. Map edge: nothing stops players or cars at the real edge. Block players, vehicles and zombies; hide it with a tree or water belt and barricade checkpoints where roads leave.

## After
Screenshots to the owner; publish a test pre-release for the phone when approved. Then City (Iloilo City from OpenStreetMap, 8 km) and Banaue (8 km).

## Owner's working rules
No writing or running tests (keep: starts with no SCRIPT ERROR, map checker passes). Subagents implement, main session reviews screenshots. Hurry and save tokens. Never stage project.godot; keep the two warning lines in scripts/network.gd uncommitted.
