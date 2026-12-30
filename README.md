# Dead Hours

An original isometric zombie-survival game for Android, with community-hosted multiplayer servers, built in Godot 4.8.

**Status:** early development. This project is openly AI-assisted: the code is written by Claude (Anthropic) together with the project owner, and every commit credits Claude as a co-author. All names, art and sounds are original and generated for this project. The maps are too, except Villa Sampaguita, which is built from real geography.

- Plan and milestones: [ROADMAP.md](ROADMAP.md)
- Run your own server: [SERVER.md](SERVER.md)
- Community server list: [community/README.md](community/README.md)
- Original design notes: [DESIGN.md](DESIGN.md)

## Map data

Villa Sampaguita (`maps/suburb/`, 10 km, made by `tools/osm_convert.py`): Map data © OpenStreetMap contributors, under the [Open Database License](maps/suburb/LICENSE.txt).

## Surviving

A day lasts 60 real minutes: 45 of daylight and 15 of night (22:00 to 04:00). Rain and storms last 20 minutes.

Walls between the camera and you turn see-through, and a building in the way loses its roof. On Villa Sampaguita many houses have a fenced front yard with a gate.

Some buildings are locked (about 1 in 3) or boarded up (about 1 in 10). Pry a lock with a crowbar, pull planks off with a hammer or a crowbar, or bash the door down with any melee weapon, which is very loud. A locked door opens by hand from inside.

Killed zombies leave bodies that rot and are gone after 3 game days. Staying by them makes you sick. Burn them with matches, which draws zombies, or bury them with a shovel, outdoors and quietly.

Starting items: everyone gets a bandage, a water bottle and crackers, plus:

| Profession | Items |
|---|---|
| Unemployed | canned beans, water bottle, 2 bandages |
| Security guard | pistol with 9 rounds, boots, bandage |
| Athlete | baseball bat, 2 water bottles |
| Burglar | crowbar, 2 cloth, beanie |
| Park ranger | 2 canned beans, knife, 2 bandages, boots |
| Carpenter | hammer, 20 nails, 2 planks |

## Playing together

Press Chat (or Enter) to talk to everyone on the server; the text box has an emoji picker. Admins type commands into the same box, see [SERVER.md](SERVER.md#6-admin-commands).

Hosts and server owners choose respawn, difficulty, keep inventory, PvP, a password and a whitelist. Dying in a local or server game costs items and durability but not your character or skills, while a solo world ends with its character.

## Running

Open the folder in Godot 4.8 and press Play. Headless tests live in `tests/` (`tests/run_all.ps1`).

Dedicated server: `godot --headless --path . -- --server --config server.cfg`. See [SERVER.md](SERVER.md).
