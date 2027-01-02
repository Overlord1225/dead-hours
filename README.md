# Dead Hours

An original isometric zombie-survival game for Android and Windows, inspired by the Philippines, with community-hosted multiplayer. Built in Godot 4.8.

**Website, with gameplay and downloads: https://dead-hours-nine.vercel.app**

**Latest version: 1.0.0, Day One.**

- Android: [DeadHours.apk](https://github.com/Overlord1225/dead-hours/releases/latest/download/DeadHours.apk)
- Windows: [DeadHours-windows.zip](https://github.com/Overlord1225/dead-hours/releases/latest/download/DeadHours-windows.zip)

This project is openly AI-assisted: the code is written by Claude (Anthropic) together with the project owner.

- Plan and milestones: [ROADMAP.md](ROADMAP.md)
- Run your own server: [SERVER.md](SERVER.md)
- Community server list: [community/README.md](community/README.md)

## Maps

| Map | What it is |
|---|---|
| Sampaguita City | Suburb, 6 km |
| Bayanihan Bay | City, 8 km |
| Hagdang Ulap | Mountains, 8 km |

The maps are built from real geography under fictional names, with 99 high-value zones: better loot, far more zombies.

## Surviving

A day lasts 60 real minutes: 45 of daylight and 15 of night (22:00 to 04:00). The water supply fails after 6 days. Looted containers stay empty unless the host turns loot refill on.

Zombies are everywhere from day 1. At night they run faster than you walk, and some cannot be outrun.

Walls between the camera and you are cut down, and indoors what you cannot see is dark. Zombies outside bang and scratch on the walls.

Some buildings are locked or boarded up. Pry a lock, pull planks off, or kick the door in, which is very loud. Windows can be seen through, broken, climbed and boarded.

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

Host from your phone or PC, or run a server. On Windows, `start-server.bat` starts one by double-click and asks the router to open its ports. Everyone needs the same version.

Hosts choose permadeath, difficulty, keep inventory, PvP, hordes, loot refill, a password and a whitelist. Admin commands are in [SERVER.md](SERVER.md#6-admin-commands).

## Running from source

Open the folder in Godot 4.8 and press Play. Headless tests are in `tests/`.

## Map data and licence

Map data © OpenStreetMap contributors, under the Open Database License. Code and assets: all rights reserved, see [LICENSE](LICENSE). Third-party material keeps its own licence.
