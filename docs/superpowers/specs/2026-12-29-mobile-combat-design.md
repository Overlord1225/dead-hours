# Mobile combat: design

Approved by the owner in chat on 2026-12-29.

## Intent

Combat that feels like Project Zomboid (deliberate, positional, dangerous in numbers) and can be played with two thumbs. Original implementation and art.

## Controls (touch)

| Control | Action |
|---|---|
| Left stick | Move |
| ATTACK, tap | Swing at the nearest zombie in front |
| ATTACK, hold | Ready stance: walk slowly and keep facing the threat, also while backing away |
| ATTACK, drag while held | Choose the direction or target by hand |
| Release after holding | Swing; a longer hold hits harder |
| SHOVE | Push back the zombies around the player |

On a downed zombie, ATTACK stomps; no extra button. Keyboard and mouse: right button holds the stance, left attacks, space shoves.

## Rules

- Swings cost stamina; tiredness slows the player.
- A hit can knock a zombie down.
- One swing reaches only one or two zombies.
- Weapons wear out (already true).
- Attacks do not pass through walls.

## Approaches

- Hold-to-ready with aim help (chosen).
- Two sticks, as in 0.9.0: full control, but hard to move, aim and hit with two thumbs.
- Tap a zombie to attack it: easiest, but plays itself and loses the tension.

## Left to the builder

Numbers (charge time, stamina costs, knockdown chance, shove range, stance speed), how ranged weapons use the same button, and how the stance and charge are shown. The builder checks first what stamina, knockback and weapon targets already do, and changes only what is missing.

## Order

The ATTACK button (tap to hit, drag to aim) comes first with the 0.9.0 playtest fixes. The rest of this design is built after it.

## Changed by the owner (2026-12-29): one button, automatic attack

This replaces the Controls table above where they differ.

- There is one combat button, ATTACK. There is no SHOVE button and no joystick graphic.
- Hold ATTACK to take the ready stance and aim; drag to turn the aim. The aim wedge on the ground shows where.
- While it is held, the character attacks by itself where it aims. No release or charge is needed.

Builder's calls until the owner changes them:

- Holding attacks only when a zombie is in reach along the aim, so ammo, stamina and weapon wear are not wasted. A tap attacks once even with nothing there.
- Shove happens by itself when a zombie is pressed against the player; a downed zombie is stomped.

## Changed again by the owner (2026-12-29): no tap, guns lock on

This replaces the sections above where they differ.

- No tap attack. The player holds ATTACK and drags it like a joystick to aim.
- Guns (like Mini DayZ on mobile): while held and dragged, an aim line appears, locks onto a zombie, or a player when PvP is on, and shoots by itself.
- Melee: the same hold and drag, attacking by itself when a target is in reach.

Proposed by the builder, waiting for the owner:

- The line locks only onto a target close to the dragged direction and not behind a wall, and changes look when locked.
- A short delay between locking and the first shot, so a sweep of the stick does not waste ammo.
- With PvP on, a zombie is preferred over a player when both are in the line.

## Guns use a crosshair (owner, 2026-12-29)

This replaces "an aim line" and "a zombie is preferred over a player" above.

- While ATTACK is held, dragging moves a crosshair over the world, as far as the gun reaches. The player puts it on the target they want, zombie or player (when PvP is on).
- The crosshair locks onto a target close to it and not behind a wall, changes look when locked, and after a short delay the gun shoots by itself. There is no preference between zombies and players: the player chooses.
- Melee keeps the direction drag.

## Gun handling (owner, 2026-12-29)

- Magazines and reloading. Reloading starts by itself when the gun runs dry, and a button reloads by hand. Reloading a part-full magazine keeps the unused rounds: nothing is thrown away.
- Aim settles: the longer the aim stays on a target, the tighter the shot.
- Damage drops with distance.
- No jams (offered, not chosen).

Builder's calls until the owner changes them: magazine sizes and reload times, settle time, the falloff curve. A gun remembers what is in its magazine when it is put away, dropped or saved.
- Long guns (owner): while aiming, the camera shifts smoothly toward the crosshair so the full range can be used. The player's character always stays visible on screen. It shifts back smoothly when aiming ends.
