# Menus, controls, logo and icon

Proposed 2026-12-30, design only, waiting for the owner's approval. Mock-up: `docs/design/ui-remake/index.html` (open it in a browser). Sizes in it are the game's own pixels at 1600x720. The name stays **Dead Hours**: "Dead" white, "Hours" blood red, the O a broken clock.

## Rule

Each control and menu item has one stated job. What has none is cut or merged. An icon replaces a word when the icon is clear; an explanation goes when the label can say it.

## To decide

1. Logo: A one line, **B stacked (recommended)**, C cut through.
2. Icon: **A on black (recommended)**, B on blood red.
3. Food, water and rest: **shown when low (recommended)** or always.
4. Run: **push the stick past its ring (recommended)** or keep the button.

## In game

| Control | Job | Change |
|---|---|---|
| Stick | Walk; run past the ring | Replaces RUN |
| Attack | Hold and drag to aim | Shows the weapon and its rounds; replaces the weapon text |
| Use | The one action in reach, with its verb | Hidden when nothing is in reach; the centre prompt goes |
| Reload | Refill the gun | Only with a gun in hand, as today |
| Sneak | Walk quietly, on or off | Icon |
| Quick slots (2) | Swap weapon, use a bandage | New |
| Health, stamina | Fight or flee | Two bars, no words |
| Needs, wounds | Warn in time | Chips; a tap opens Health |
| Day, time, weather | Be home before dark | Weather is the icon |
| Bag, Pause | Items; stop | 96 px, were 70 px high |
| Chat | Talk | Multiplayer only |
| Horn, Lights, Exit | Driving | In the places of Attack, Sneak, Use |

Centres from the right and bottom edges, radius: Attack 130,130 r86; Use 310,240 r62; Reload 295,84 r52; Sneak 110,312 r52. Stick ring r100, run ring r150. Left-handed mirrors them. The tutorial line becomes a moving hand, shown once per control.

## Menus

- Main: Continue (newest save), New game, Multiplayer, Character, Settings, Quit (PC). The Play screen goes.
- New game: map cards and difficulty on one screen; choosing a map changes the moving street behind.
- Multiplayer: saved, public and Wi-Fi games in one list that refreshes itself; Host a game; Add by address.
- Bag, Health, Skills, Craft are tabs. Items are pictures in a grid with one action bar. Cooking shows in Craft beside a stove.
- Pause: Resume, Settings, Save and leave ("Leave server" for a guest).
- Settings: Sound, Graphics, Controls, Game, one page each. New: button size, move the buttons, always show needs. The keyboard list lives in Controls, on PC only.
- Character: the person stays in view; jobs flip one at a time.

The full list of cut texts is in the mock-up.

## Moving maps

The loading world cannot be shown while it is being built, so the footage is made beforehand: a strip of 2 or 3 joined screenshots per map, taken with the orthographic game camera moved by exactly one screen width, so the joints do not show. As WebP at 3600x540 a strip is 90-155 KB, the map from above 13-210 KB.

- Menu: the strip of the last played map glides slowly back and forth (70 s one way).
- Loading: about 1 s above the whole map, drop to the street, then glide. Stay until the world is ready **and** at least 3 s of glide have passed. The clock hand and the bar follow the real progress.
- A setting for less motion holds the picture still.
- The strips must be taken again when a map changes; `tools/screenshot.gd` needs a mode for it.

## Must stay

"© OpenStreetMap contributors" (map licence) on the New game and loading screens of Villa Sampaguita, and in Settings.

## Found on the way

The menu calls Villa Sampaguita 10 km; the map file is 188 x 188 chunks of 32 m, about 6 km.

## Sources

Last Day on Earth (weapon on the attack button), Project Zomboid (status icons only while they apply), LifeAfter (controls the player can move), Rules of Survival (run at the edge of the stick), Zombeast (move left, aim right), Google's Android guidance (48 dp targets). Links are in the mock-up. No source described Dysmantle's touch controls well enough to use. No artwork or layout is copied.

Fonts: Anton (logo, as outlines) and Barlow Semi Condensed (interface), both under the SIL Open Font License.

## Build order after approval

1. Name, logo, icon. 2. Touch controls and HUD. 3. Main menu, New game, loading with moving maps. 4. Bag and its tabs. 5. Settings, Character, Multiplayer, Pause, Death.

Rebuild the mock-up: `python docs/design/ui-remake/build.py`. Rebuild the logo: `python docs/design/ui-remake/logo.py <Anton-Regular.ttf> docs/design/ui-remake`.
