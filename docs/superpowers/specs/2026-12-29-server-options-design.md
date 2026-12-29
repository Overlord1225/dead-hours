# Death rules and server options: design

Approved by the owner in chat on 2026-12-29.

## Intent

Make death matter and let hosts run their own rules, the way Minecraft servers do. This is a survival game: resources are finite.

## What the owner decided

**Solo**
- No respawn. When the character dies, a "This world is over" screen appears, the save is deleted, and the game returns to the menu.

**Local and server games**

| Setting | Default | Effect |
|---|---|---|
| Respawn | on | Off: a dead player cannot return to that world unless an admin runs `/revive`. The world continues for the others. |
| Difficulty | Normal | Easy, Normal or Hard changes zombie numbers and damage. |
| Keep inventory | off | On: the player respawns with their items and leaves no loot bag. |
| PvP | off | On: players can hurt each other. Players cannot damage each other today, so this is new combat work. |
| Password | off | The host may set one and gives it to the people who should join. Off: anyone who can reach the server can join. |
| Whitelist | off | On: only listed players can join. |

- A local host picks the settings on a screen before the game starts.
- A server owner sets them in the server settings file.
- An admin can change them in game: `/respawn on|off`, `/difficulty easy|normal|hard`, `/keepinventory on|off`, `/pvp on|off`, `/whitelist add|remove <player>`, `/revive <player>`.

## Added by the owner after approval (2026-12-29)

- Solo games get a difficulty choice (Easy, Normal, Hard).
- Local and server games: dying does not reset skills, because levelling them again would be a chore. Items pay the penalty instead: some are lost, or armor and weapons lose durability.

Proposed numbers (builder's calls until the owner changes them):

- Weapons and clothing lose 30% of their full durability; one that reaches zero is destroyed. Clothing has no durability today, so it gets one.
- Random item loss, not punishing (owner): each death takes 0 to 5 items, picked at random from the inventory. From a stack it takes 1 to 3 units (for example 3 bottles of water, a gun, a bandage). The host rolls it.
- The penalty applies at every death: to the kept items when keep inventory is on, and to what goes into the loot bag when it is off.

## Not wanted

- No day length, loot amount or loot refill settings. Nothing refills today and that stays.
- No spectator mode: the game has no spectator camera, and it was not chosen.

## Approaches considered

- Dead players on a no-respawn server are kept out until revived (chosen): small, reuses the ban-style join check.
- Dead players become spectators, as in Minecraft Hardcore: needs a spectator camera and UI. Not chosen.
- Solo death keeps the world with a new character: offered, the owner chose that the world ends.

## Left to the builder

These are the builder's calls, not the owner's.

- Difficulty numbers. Normal must equal today's behaviour.
- The host screen's layout and how a joining player types the password.
- A setting changed by an admin command is saved with the world.
- The password is never sent to the community server list or written to the server log.
- `PROTOCOL` goes up if network messages change.
- Where the whitelist is stored; players are identified the same way bans and admins identify them.
