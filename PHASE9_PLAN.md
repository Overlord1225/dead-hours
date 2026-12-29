# Phase 9 plan: chat, emoji and server commands

Goal (from ROADMAP): two phones chat at close range, nobody far away sees it, and an admin can run every command. Community servers need players to talk and owners to moderate.

## What was there

`scripts/admin.gd` parses and permission-checks every command, but most have no effect yet. Commands reach the dedicated server only through its console and `console.txt`. A phone-hosted game has no admins. There is no chat.

## Approaches

The server receives every message, checks it and sends it only to players in range. Filtering on the receiving phone was rejected: it would send far-away chat to every client.

## Decisions

1. **Chat panel.** A Chat button (Enter on a keyboard) opens a panel with recent lines and a text box. The on-screen keyboard must not hide the box.
2. **Proximity.** 25 m. A bubble shows above the speaker for about 5 s. Walls do not block chat. Dead players cannot send.
3. **Limits.** 120 characters, 5 messages per 10 s. Both are enforced by the server.
4. **Emoji.** A picker with about 24 common ones, drawn with the device's own emoji font. If a device shows blank boxes, ask the user before bundling a font.
5. **Commands.** Typed in the chat box; replies go only to the sender. `/say` reaches everyone. `/tp Ana` moves the sender to Ana, `/tp Ana Ben` moves Ana to Ben. The others are `/kick /ban /unban /save /time /weather /players /stop /help`.
6. **Admins.** On a dedicated server, the device ids in `admins=`. In a phone-hosted game, the host.
7. **Bans.** By device id, saved in the server folder.
8. **Logging.** Chat goes into `server.log` on a dedicated server.
9. **Protocol 6, version 0.7.0.**

## Known limits

Each client reports its own device id and the server trusts it. Someone who learns an admin's id can act as that admin, and a banned player can get a new id by clearing app data. A `/login` password and IP bans were proposed and dropped as beyond the roadmap.

## Not in this phase

Chat history across sessions, private messages, global player chat, voice, new maps (10, 11).

## Left to the builder

Matching player names that are duplicated or contain spaces, panel layout, the emoji list, bubble styling, message wording.
