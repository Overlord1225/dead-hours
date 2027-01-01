# Multiplayer round: player colours, outlines and riding together

## Intent
Friends can tell each other apart, find each other, and travel in one vehicle. (The reason is Claude's reading; the owner approved the design.)

## Goals
- Each player has a colour, given by the server to a joiner: a random free one out of 8, first come first served, never red (red marks zombies in attack reach). The player keeps it when they rejoin.
- The colour shows as a profile badge (a circle in the player's colour with the first letter of their name) over the head, on the map and in chat, and as a thin outline on the body. In chat only the name is coloured, never the message.
- Friends are visible through walls, as a faint shape in their colour. With PvP on, this through-walls shape is off, so that it cannot expose anyone.
- Riding together works in real two-player play: every seat, getting in and out, crashes and disconnects (car 4 seats, motorcycle 2).

## Not in this round
- Choosing your own colour.
- Building anything for servers. The owner and Claude talk about servers after the two items above.

## Constraints
- A network protocol bump (`Net.PROTOCOL`) if the messages change.
- No full test suite: run only the tests that touch the change.
- Look at screenshots after the visual changes.
- No release per batch; publishing is a separate decision.

## Approaches (colour)
1. **Server assigns and saves the colour per player id** (picked): no two friends in a session share a colour, and it survives rejoining.
2. Each player picks a colour: more choice, but clashes need rules and a new menu.
3. Colour worked out from the player id: nothing to save, but two players can get the same colour.

## Left to the builder
The 8 colours, the outline and shape strength, and what happens when more than 8 players have been on a server (a server may allow more than 8, and saved colours of absent players can be reused).
