# Running a Dead Hours server

Anyone can host a server: on a Windows PC, a spare machine, or a cheap Linux VPS. Players find it in the in-game server list (by address) or through the community list. You pay for nothing except your own machine and bandwidth.

A server is the same game, started without a window. It needs about 1 CPU core and 500 MB of RAM for a handful of players.

## 1. Get the game

Download or build the Windows or Linux export of Dead Hours. The server and every player must run the **same version** (shown at the bottom right of the main menu and printed in the server log). A player with a different version is refused with a message that names the version to install.

You can also run the server straight from the source with Godot 4.8: replace `DeadHours.exe` below with `godot --path <project folder>`.

## 2. Start it

Windows: put `start-server.bat` (in `tools/` in the source) in the same folder as `DeadHours.exe` and `DeadHours.console.exe`, and double-click it. It starts the server and asks the router to open the two UDP ports with UPnP (see section 4). The console says "The router opened UDP ports ..." or "COULD NOT OPEN PORTS: ...". Type `/stop` to save and shut down; the server then closes the ports it opened. Closing the console window or ending the process may leave them open.

The same by hand, without UPnP:

```
DeadHours.console.exe --headless -- --server --config server.cfg
```

Add `--upnp` at the end to open the ports as the start script does.

Linux:

```
./DeadHours.x86_64 --headless -- --server --config server.cfg
```

Note the lone `--`: everything after it is for the server, everything before it is for the engine.

The first start writes a default `server.cfg` next to where you started it (if the file does not exist) and creates the `server_data` folder. Stop the server (see "Admin commands"), edit the config, start again.

The server log is printed to the console and also saved to `server_data/server.log`.

## 3. The config file

```
[server]
name="A Dead Hours server"
description=""
map="suburb"
port=8910
max_players=8
admins=""
save_dir="server_data"
respawn="off"
difficulty="normal"
sight="normal"
hearing="normal"
memory="normal"
keep_inventory="off"
pvp="off"
hordes="on"
password=""
whitelist="off"
```

| Key | Meaning |
|---|---|
| `name` | Shown in the server list. 40 characters at most. |
| `description` | Short text. 120 characters at most. |
| `map` | `suburb` (Sampaguita City, 6 km, from OpenStreetMap data, default), `city` (Bayanihan Bay, 8 km, from OpenStreetMap data) or `ulap` (Hagdang Ulap, mountains, 8 km, from OpenStreetMap data). The Town map was removed: `town` starts the suburb, and an old Town save is left on disk. |
| `port` | UDP port players connect to. 1024 to 65534. Default 8910. |
| `max_players` | 1 to 32. Default 8. Each player adds network traffic and zombies, so start small. |
| `admins` | Device ids of admins, separated by commas. See below. |
| `save_dir` | Where the world save, `server.log`, `bans.json` and `whitelist.json` go. |
| `respawn` | `off` (default, permadeath): a dead player is gone for good. `on` turns permadeath off and dead players come back; the server logs a warning. Chosen when the world is created and fixed for that world: a saved world keeps its setting and the server logs a warning if this line says otherwise. |
| `difficulty` | `easy`, `normal` (default) or `hardcore`: how many zombies there are and how hard they bite. `hardcore` is always permadeath, whatever `respawn` says. The old value `hard` means `hardcore`. |
| `sight`, `hearing`, `memory` | `low`, `normal` (default) or `high`: how far zombies see and hear, and how long they search for a lost player. |
| `keep_inventory` | `off` (default): a dead player's things drop in a loot bag. `on`: they keep them. |
| `pvp` | `off` (default) or `on`: whether players can hurt each other. |
| `hordes` | `on` (default) or `off`: every two to three game days a horde of 15 to 30 zombies crosses near the players. |
| `refill` | `off` (default) or `on`: emptied containers fill up again, never while a player is near. This undermines the self-sustainability (farming and so on) planned for later. It cannot be changed in game. |
| `password` | Players must type this to join. Empty (default) means no password. 32 characters at most. |
| `whitelist` | `off` (default) or `on`: only listed players and admins can join. |

A wrong value does not stop the server: it prints a warning and uses the default for that key. A wrong `whitelist` value turns the whitelist on, so a typo cannot open the server. The one exception: if the file cannot be read and it sets a password or whitelist, or one of them is outside the `[server]` section, the server does not start.

**Changes made in game.** `difficulty`, `sight`, `hearing`, `memory`, `keep_inventory`, `pvp` and `hordes` can be changed by an admin while the server runs. The change is saved with the world and stays until you edit that setting in the file. The password and the whitelist switch can only be changed in the file (restart the server).

**Whitelist.** The list is `whitelist.json` in `save_dir`, so it belongs to the server, not to one world. To let someone in, ask them to try to join once, then run `/whitelist add <name>`. A device id works too.

**What a death costs.** The character and its skills survive; the items pay. Up to 5 kinds of item in the bag each lose 1 to 3 pieces. Every weapon and piece of clothing left then loses 30% of its full durability, and breaks if it has no more than that; rounds loaded in a gun that breaks are kept. With `keep_inventory="off"` the rest drops in a loot bag where the player died.

**Admin ids.** Every device has an id. For now it is printed in the server console as soon as a player joins (`/players` lists the ids of connected players). Copy it into `admins=`. The console you started the server from is always admin.

## 4. Let players reach it

The server uses **two UDP ports**: the game port (`port`, default 8910) and the info port, which is the game port plus one (8911). Players join on the first; the server list asks the second for the name, player count and ping. Open **both** as **UDP**.

**Same Wi-Fi or LAN.** Nothing to open. Players tap "Found on this Wi-Fi" in the server list, or add `your-pc-ip:8910`. A phone hotspot works.

**Over the internet, with a router you control (port forwarding).** The Windows start script tries this for you with UPnP. If it says it could not, do it by hand:
1. Give the server machine a fixed local address (a DHCP reservation in the router).
2. In the router's admin page, forward UDP 8910 and 8911 to that machine.
3. Allow them in the machine's firewall. Windows: `New-NetFirewallRule -DisplayName "Dead Hours" -Direction Inbound -Protocol UDP -LocalPort 8910,8911 -Action Allow`. Linux (ufw): `sudo ufw allow 8910:8911/udp`.
4. Players use your public IP (search "what is my IP"), or a dynamic DNS name if your IP changes.

**When you cannot forward ports** (mobile data, shared flat, CGNAT). Use a VPS, or a tunnel service that supports **UDP** (for example a VPN mesh such as Tailscale or ZeroTier: everyone joins the same virtual network and uses the server's virtual address). Plain HTTP tunnels do not work, the game needs UDP.

**On a VPS.** Run the Linux build there. Open UDP 8910 and 8911 in the VPS provider's firewall as well as `ufw`.

## 5. Run it all the time

**Linux, systemd.** Save as `/etc/systemd/system/deadhours.service`:

```
[Unit]
Description=Dead Hours server
After=network.target

[Service]
WorkingDirectory=/opt/deadhours
ExecStart=/opt/deadhours/DeadHours.x86_64 --headless -- --server --config /opt/deadhours/server.cfg
Restart=on-failure
User=deadhours

[Install]
WantedBy=multi-user.target
```

Then `sudo systemctl enable --now deadhours`. `systemctl stop` sends a termination signal, and the server saves before it exits. With no console attached the admin commands are not available, which is fine for a service.

**Docker.** Any image with the Linux export and the same command works. Mount a volume at the `save_dir` and publish both ports with `-p 8910:8910/udp -p 8911:8911/udp`.

**Windows.** Make a `start-server.bat` with the command from step 2 and put a shortcut to it in the Startup folder, or run it with Task Scheduler.

## 6. Admin commands

Type them in the server console, one per line. When the server runs as a service and has no console, write the lines to `server_data/console.txt` (in your `save_dir`). The server runs them within a second, answers in `server.log` and deletes the file. Players listed in `admins=` can also type them into the in-game chat box, and the reply goes only to them. In a game hosted from a phone, the host is the admin.

| Command | Effect |
|---|---|
| `/help` | List the commands you can use. |
| `/players` | Show connected players and their ids. |
| `/kick <player>` | Remove a player. They can join again. |
| `/ban <player>` | Remove a connected player and keep them out. The list is `bans.json` in `save_dir`. |
| `/unban <player or id>` | Lift a ban, by name or device id. |
| `/whitelist <add\|remove> <player or id>` | Change who may join. `add` takes a connected player, one who was just turned away, or a device id. `remove` does not kick. |
| `/difficulty <easy\|normal\|hardcore>` | Set how hard the zombies are. Hardcore is permadeath, so a world created without permadeath cannot be switched to it. |
| `/sight`, `/hearing`, `/memory <low\|normal\|high>` | Set how sharp the zombies' senses are. |
| `/keepinventory <on\|off>` | Keep things on death, or drop them. |
| `/pvp <on\|off>` | Let players hurt each other, or not. |
| `/hordes <on\|off>` | Let zombie hordes cross the map, or not. |
| `/say <text>` | Message every player, at any distance. |
| `/time <hour>` | Set the time of day, 0 to under 24. |
| `/weather <clear\|overcast\|rain\|storm>` | Set the weather. Rain and storm last 20 minutes. |
| `/tp <player> [player]` | Move yourself to a player, or the first player to the second. From the console, name both. |
| `/save` | Save the world now. |
| `/stop` | Save the world and shut down. |

Nobody can kick or ban themselves or the host. Names with spaces work as typed; when two players share a name, kick, ban and `/tp` ask for the number shown by `/players`, for example `/kick #12345`. `/unban <name>` lifts every ban with that name.

**Chat.** Every player on the server sees every message (120 characters, 5 messages per 10 seconds). Chat is written to `server.log`, so tell your players.

**Limits of the protection.** Each game reports its own device id and the server trusts it. Someone who learns an admin's id can act as that admin, so keep ids private. A banned player can get a new id by clearing the app's data. There are no IP bans. A password keeps strangers out, but game traffic is not encrypted, and chat goes to `server.log`, so share the password outside the game.

Ctrl+C or a termination signal also saves before the server exits.

## 7. Saves, backups, updates

- The world is saved every 60 seconds, when players leave, and on shutdown, to `save_dir/world_<number>.json`. The server loads the newest one when it starts.
- **Backup:** copy the `save_dir` folder (stop the server first, or copy `world_*.json` while it is idle).
- **Reset the world:** stop the server and delete `world_*.json`.
- **Update:** stop the server, replace the game files with the new version, start it. Tell your players to update too, because mismatched versions cannot join. A save made by an older version loads in a newer one when the format is compatible; keep a backup before you update.
- **0.10.1:** 0.10.0 games cannot join a 0.10.1 server. Saves from 0.10.0 load; buildings nobody has used there may now be locked or boarded.
- A dedicated server never ends the world when everyone dies. Players who died keep their character and skills when they rejoin. With permadeath a dead character is gone for good in that world: the player cannot rejoin.

## 8. Get listed in the community list

The game fetches `community/servers.json` from this repository and shows it under "Community servers". To add yours, open a pull request that adds one entry (format in [community/README.md](community/README.md)). Your server must be reachable from the internet and answer the info query (the list shows "no answer" otherwise).

## Troubleshooting

- **"no answer" in the list:** UDP 8911 (game port + 1) is not open, or the address is wrong.
- **Joining times out:** UDP 8910 is not open, or a firewall blocks it.
- **"Version mismatch":** update the game or the server so both show the same version.
- **"Cannot listen on UDP port":** another program, or another copy of the server, already uses that port. Change `port` or stop the other one.
