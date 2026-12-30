# Maps and buildings, step 1: the outside look

Approved by the owner on 2026-12-30. Later steps (about 40 building types as text-grid floor plans; map rebuilds) come after the owner approves screenshots of this one.

## Goals
- Buildings tell apart at a glance: pitched roofs (gable, hip, flat for large ones) in several colours and materials (corrugated red, green, blue, rust, grey), varied wall colours, windows (looks only, not openings), shop signs on shops, distinct shapes for church, school, market, mall.
- Roads that run diagonally look smooth, not saw-toothed.
- Ground near buildings has something on it: driveways or paths to the door, and simple yard items (water tank, laundry line, plants, parked bench).
- More than one tree shape and size (including coconut).

## Constraints
- No art files yet: simple meshes and colours built by code. Mid-range Android phone: share materials and meshes, keep draw calls low (measure the worst frame).
- Indoors behaviour of v0.13.0 stays: roof and upper floors hide, near walls low, outside darkened; windows go with their wall.
- Deterministic on every peer (from building id or position), no network or map-data change unless unavoidable.

## Final map sizes (for later steps)
City 8 km, built from Iloilo City in OpenStreetMap; Villa Sampaguita 6 km; Banaue 8 km. About 25,000 / 10,000 / 3,500 buildings.

Background: docs/research/2026-12-30-maps-and-buildings.md.
