# Weapons (discussion with the owner, 2026-12-31; proposal, not yet approved, build nothing)

Owner: add more melee weapons, all with durability 100 (our reading of "all of them are 100"); guns get attachments; add Filipino weapons, some common, such as a slingshot that uses stones and has disadvantages; the details are ours to decide.

Owner (2026-12-31): zombie health becomes 100 (today 50; 150 was considered first). Damage values below were set for 50.

Headshots (owner, 2026-12-31), by combat level 0 to 5: settled aim 5, 10, 15, 20, 25, 30%; melee 0, 5, 10, 15, 20, 25% (confirmed). No other headshot chance, so none while moving. A headshot does 2.5 times damage (proposed).

Owner: durability is randomised, values ours to decide. Proposal, not yet approved:
- Maximum condition 100. A looted weapon starts at a random 30 to 100; a crafted one at 100.
- Each hit or shot has a 1 in N chance to remove 1 condition: N = 4 for axe, bolo, crowbar, lead pipe; 3 for bat, machete, shovel, arnis stick, kampilan, guns; 2 for knife, balisong, sibat, sword.

## Filipino weapons
| Weapon | Kind | Damage | Seconds | Noise | How common | Trade-off |
|---|---|---|---|---|---|---|
| Arnis stick (baston) | blunt | 22 | 0.35 | 3 | common | fast, needs 3 hits |
| Balisong | blade | 22 | 0.35 | 2 | uncommon | very short reach |
| Bolo (itak) | blade | 40 | 0.55 | 4 | common | one target |
| Sibat (spear) | polearm | 34 | 0.80 | 3 | craftable | longest reach, weak up close |
| Kampilan | sword | 55 | 0.75 | 4 | rare | heavy, costs stamina |
| Tirador (slingshot) | ranged, stones | 14 | 0.90 | 2 | common | weak, short range, 4 hits |
| Sumpit (blowgun) | ranged, darts | 10 | 1.20 | 1 | craftable | silent, very weak, herbs can strengthen darts later |
| Paltik (homemade pistol) | firearm, 9mm | 40 | 1.20 | 30 | uncommon | 6 rounds, can jam |

Stones are picked up from the ground. A tirador does not kill from stealth; it is for drawing zombies away and for small animals later.

## Gun attachments
| Attachment | Effect | Fits |
|---|---|---|
| Suppressor (homemade) | noise halved, wears out | pistol, rifle |
| Scope | tighter aim, longer view | rifle |
| Extended magazine | +50% rounds | pistol, rifle |
| Flashlight | light at night | all |
| Sling | swap faster | rifle, shotgun |

## Related
`wip-combat-6-7` (local branch) holds unfinished magazines, reloading, aim settling and damage falloff.
