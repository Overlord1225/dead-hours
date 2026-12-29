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
