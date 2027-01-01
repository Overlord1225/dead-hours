# Dead Hours

An original isometric zombie-survival game for Android, with community-hosted multiplayer servers, built in Godot 4.8.

**Status:** early development, latest version 0.25.0. Download the APK from [Releases](https://github.com/Overlord1225/dead-hours/releases/latest). This project is openly AI-assisted: the code is written by Claude (Anthropic) together with the project owner, and every commit credits Claude as a co-author. All names, art and sounds are original and generated for this project. The maps are too, except Bayanihan Bay and Villa Sampaguita, which are built from real geography.

- Plan and milestones: [ROADMAP.md](ROADMAP.md)
- Run your own server: [SERVER.md](SERVER.md)
- Community server list: [community/README.md](community/README.md)
- Original design notes: [DESIGN.md](DESIGN.md)
- Next round of work: [plan for 2027-01-02](docs/superpowers/plans/2027-01-02-feedback-plan.md)

## Maps

| Map | What it is |
|---|---|
| Town | Small, for a quick start |
| Bayanihan Bay | City, 8 km |
| Villa Sampaguita | Suburb, 6 km |

A third large map, the Banaue countryside, is designed and not built yet.

## Map data

Bayanihan Bay (`maps/city/`, [license](maps/city/LICENSE.txt)) and Villa Sampaguita (`maps/suburb/`, [license](maps/suburb/LICENSE.txt)) are made from OpenStreetMap data with `tools/`. Map data © OpenStreetMap contributors, under the Open Database License.

## Surviving

A day lasts 60 real minutes: 45 of daylight and 15 of night (22:00 to 04:00). Rain and storms last 20 minutes. Containers never refill, and the water supply fails after 6 days.

Walls between the camera and you are cut down, a building in the way loses its roof, and indoors what you cannot see is dark.

Some buildings are locked (about 1 in 3) or boarded up (about 1 in 10). Pry a lock with a crowbar, pull planks off with a hammer or a crowbar, or bash the door down with any melee weapon, which is very loud. A locked door opens by hand from inside. Windows can be broken, climbed and boarded.

Killed zombies leave bodies that rot and are gone after 3 game days. Staying by them makes you sick. Burn them with matches, which draws zombies, or bury them with a shovel, outdoors and quietly.

Each profession starts with its own items and nothing else:

| Profession | Items |
|---|---|
| Unemployed | water bottle, knife |
| Security guard | pistol with 12 rounds, boots, bandage |
| Athlete | baseball bat, 2 water bottles |
| Burglar | crowbar, 2 cloth, beanie |
| Park ranger | axe, first aid kit |
| Carpenter | hammer, 20 nails, 2 planks |

## Playing together

Press Chat (or Enter) to talk to everyone on the server; the text box has an emoji picker. Admins type commands into the same box, see [SERVER.md](SERVER.md#6-admin-commands).

Hosts and server owners choose permadeath, difficulty, keep inventory, PvP, a password and a whitelist. Local and server games start with permadeath on, and the choice is fixed once the world is created. Where death is not permanent it costs items and durability but not your character or skills. A solo game lets you respawn, except on Hardcore, where the world ends with its character.

## Running

Open the folder in Godot 4.8 and press Play. Headless tests live in `tests/` (`tests/run_all.ps1`).

Dedicated server: `godot --headless --path . -- --server --config server.cfg`. See [SERVER.md](SERVER.md).
