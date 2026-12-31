# Villa Sampaguita regions (2026-12-31)

Owner: divide the map into regions, designer's choice; look at how Project Zomboid and similar games do it. Once Villa is right, City and Banaue get the same treatment. Size stays 6 x 6 km. Street look: `tools/mockup_street.gd` (approved).

## From research
Fan and community guides only (no developer design documents found), so secondhand.
- Project Zomboid: one hand-made map of connected towns, each with its own character, farmland and forest between, rich loot in a few places, dense city as the hardest area. https://low.ms/knowledgebase/project-zomboid-map , https://xgamingserver.com/blog/project-zomboid-map-guide/
- General open-world design: tie resources to places, group places into small clusters instead of spreading them evenly, plan the places first. https://medium.com/my-games-company/how-to-make-an-exciting-open-world-the-pois-diversity-rule-90de6d748eac

## Patches (owner: the five big regions were too large and rigid)
`tools/villa_patches.py` (preview `build/screenshots/villa_patches.png`): irregular patches about 400 m wide, mixed over the whole map. Subdivision, scattered houses, farm land and groves by share; one civic cluster in every 3 x 3 patches; three town centres form a triangle, each on a real hall (Old Imus City Hall, Bucandala II and Buhay na Tubig barangay halls); highways are all the real trunk, primary and secondary roads, with shops along them; narrow alleys leave them about every 150 m into the subdivisions.

## Rules
- Everywhere: houses or a small shop, open ground to build on, within about 200 m.
- Big places come in clusters: a school beside a covered court and a park; police beside the barangay or municipal hall.
- A civic cluster (school or health centre) and farm land are never far.
- No large malls.
- Every house has its front door on a street.

## Build order
1. `use_at` from `tools/villa_patches.py` in `tools/osm_convert.py` (what each patch places).
2. Street look: lot spacing, concrete roads, walls and gates, poles and wires.
3. Parks and empty farm lots.
4. One subdivision neighbourhood, screenshots to the owner.
5. Whole map, walk through every region. Villa saves reset.
