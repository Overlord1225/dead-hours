# Dead Hours

An original isometric zombie-survival game for Android, with community-hosted multiplayer servers, built in Godot 4.8.

**Status:** early development. This project is openly AI-assisted: the code is written by Claude (Anthropic) together with the project owner, and every commit credits Claude as a co-author. All names, art and sounds are original and generated for this project. The maps are too, except Villa Sampaguita, which is built from real geography.

- Plan and milestones: [ROADMAP.md](ROADMAP.md)
- Run your own server: [SERVER.md](SERVER.md)
- Community server list: [community/README.md](community/README.md)
- Original design notes: [DESIGN.md](DESIGN.md)

## Map data

Villa Sampaguita (`maps/suburb/`, made by `tools/osm_convert.py`): Map data © OpenStreetMap contributors, under the [Open Database License](maps/suburb/LICENSE.txt).

## Playing together

Press Chat (or Enter) to talk to everyone on the server; the text box has an emoji picker. Admins type commands into the same box, see [SERVER.md](SERVER.md#6-admin-commands).

Hosts and server owners choose respawn, difficulty, keep inventory, PvP, a password and a whitelist. Dying in a local or server game costs items and durability but not your character or skills, while a solo world ends with its character.

## Running

Open the folder in Godot 4.8 and press Play. Headless tests live in `tests/` (`tests/run_all.ps1`).

Dedicated server: `godot --headless --path . -- --server --config server.cfg`. See [SERVER.md](SERVER.md).
