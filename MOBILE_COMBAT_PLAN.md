# Mobile combat: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Subagents implement, the main session reviews (owner's choice). Steps use checkbox (`- [ ]`) syntax.

**Goal:** The player holds ATTACK and drags it like a joystick, and the character attacks by itself. With a gun the drag moves a crosshair over the world; it locks onto the target it is put on and the gun shoots. With melee the drag gives the direction, and the character swings when a target is in reach. While aiming the character walks slowly. Swings cost stamina, hits can knock zombies down, and shoves and stomps happen by themselves. Guns have magazines and reload, steady while they are aimed, and do less damage far away. The camera shifts towards the crosshair, so a rifle can use its whole range.

**Architecture:** All numbers and the choice of a target are constants and pure functions in `scripts/combat.gd`. The attacking player's own device decides what it hits, as today; the host decides whether a zombie falls, and moves it. `touch_controls.gd` reports only how far and which way the thumb is dragged. `player.gd` turns that into an aim and picks one of three actions (weapon, stomp, shove) in one function. Who can be attacked and how a hit is delivered are two small functions there, so PvP can add players later.

**Tech Stack:** Godot 4.8 GDScript. No new addons, autoloads or art files.

**Spec:** `docs/superpowers/specs/2026-12-29-mobile-combat-design.md` (binding). Later sections win over earlier ones: "Gun handling" and "Guns use a crosshair" first, then "Changed again by the owner". So: no tap attack, no SHOVE button, no charge or attack on release, no preference between kinds of target; a joystick graphic is fine.

## What exists today

- Already right, do not change: weapon wear, at most 2 targets per swing (`targets` in `item_db.gd`), attacks stopped by walls, shut doors and floors (`_line_clear`, `_wall_dist`, `GEOM.same_level`), damage (Task 7 adds distance for guns), ranges, cooldowns, noise and XP per hit. Each gun already has its own range, spread, recoil and extra spread while moving.
- Missing: only sprinting uses stamina, zombies cannot be pushed or knocked down, there is no stance and no lock. Guns fire straight from the bag, without magazines. The camera is fixed on the player and shows about 12 m in each direction.
- Changes: today a tap on ATTACK attacks, holding it still repeats, and dragging attacks at an outer ring even with nothing there.

## Global Constraints

- Everything this plan tunes is a constant in `scripts/combat.gd`, a weapon value in `scripts/item_db.gd` or `AIM_TRAVEL` in `scripts/touch_controls.gd`, with exactly the values given here.
- Profession modifiers stay in force through `player._mod(key)`: `stamina_drain` on every stamina cost, `melee_damage` on swings and stomps, `run_speed` on all movement. Skill effects stay as they are.
- Locks and automatic attacks only pick targets with `visible == true` (darkness and upper floors hide them), on the same level, with no wall or shut door between.
- Zombie state (`downed`, stagger, push) changes on the host only. Existing RPCs keep their names and arguments; vehicles also use `zombie.damage(amount)`.
- Do not edit `scripts/network.gd`: `PROTOCOL` 9 is already newer than the released 0.9.0 (8), and the release task of `PHASE10_VARIETY_PLAN.md` raises `GAME_VERSION`.
- PvP and difficulty belong to `SERVER_OPTIONS_PLAN.md`, which is built after this and relies on `_attack()`, `_targets()` and `_hit()`. Build no player targets here. Shove, stomp and knockdown are for zombies only, also later.
- Do not fix other items of `FIXES_LATER.md`, and do not edit that file.
- Find code by function name; line numbers move. Declare types for values from `get_nodes_in_group()`: `var d: float = ...`, not `:=`.
- Tests write saves only to their own test folder (`SaveSystem.dir`), never the owner's saves.
- `GODOT` = `C:\Users\Christian Pila\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe`. Every task ends with `powershell -File tests/run_all.ps1` printing `ALL TESTS PASSED`.
- Branch `phase10-variety`. Commits end with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`. Stage files by name. Never stage `project.godot`, `scripts/network.gd`, `FIXES_LATER.md`, `PHASE10_MAP_PLAN.md` or `SERVER_OPTIONS_PLAN.md`.

## Review Focus

1. Aiming with nothing to hit spends no ammo, stamina or durability (Task 4).
2. Sweeping the crosshair across several zombies does not fire at each one it passes (Task 4).
3. The lock stays on the chosen target while the thumb rests, also when that target walks closer or another crosses the crosshair (Task 4).
4. Aim and stance end when a menu opens, in vehicles, while resting and on death (Task 4).
5. Shoves and pushes never go through walls, and a pushed or fallen zombie does not bite (Tasks 2, 3).
6. A client's hits, shoves and knockdowns look the same on host and client (Task 2).
7. A player out of stamina can still swing and walk, only slower (Task 3).
8. Random knockdowns must not make existing tests flaky (Task 3).
9. While aiming, also during the shift, the character never leaves the screen, and the view does not swing or shake by itself, with touch or mouse (Task 4).
10. No round is lost or created by reloading, cancelling, dropping, storing, saving, repairing or breaking a gun (Task 6).

---

### Task 1: Combat numbers

**Files:** modify `scripts/combat.gd`, `scripts/item_db.gd`; test `tests/combat_unit.gd`.

**Interfaces:** Produces in `combat.gd`:

```gdscript
const KNOCKDOWN := {"fist": 0.10, "blade": 0.12, "sword": 0.20, "blunt": 0.30, "pistol": 0.10, "rifle": 0.35, "shotgun": 0.50}
const KNOCK_PER_LEVEL := 0.03  # per combat level
const KNOCK_MAX := 0.75

const STOMP_RANGE := 1.2  # m to a downed zombie
const STOMP_ARC := 0.8  # radians, half-angle
const STOMP_DAMAGE := 25.0
const STOMP_COOLDOWN := 0.7
const STOMP_STAMINA := 6.0
const STOMP_NOISE := 4.0

const PRESSED_RANGE := 0.85  # a zombie this near is pressed against the player
const SHOVE_RANGE := 1.4  # a shove reaches every zombie this near, all around
const SHOVE_PUSH := 1.2  # m
const SHOVE_KNOCK := 0.2  # chance that it falls
const SHOVE_STAMINA := 12.0
const SHOVE_COOLDOWN := 2.5  # until the next shove
const SHOVE_RECOVER := 0.5  # until the next attack
const SHOVE_NOISE := 3.0

const STANCE_SPEED := 0.35  # of walking speed: 1.75 m/s, a zombie walks 2.2
const TIRED_SPEED := 0.8  # movement while out of breath
const TIRED_COOLDOWN := 1.5  # swings, stomps and shoves while out of breath

const CROSSHAIR_MIN := 1.0  # m from the player
const LOCK_RADIUS := 1.8  # m around the crosshair in which it locks onto a target
const LOCK_HOLD := 1.5  # m the crosshair may move before the lock is looked for again
const LOCK_SECONDS := 0.35  # on the same target before the first shot
```

- `knock_chance(cls: String, level: int) -> float` = `minf(KNOCKDOWN[cls] + KNOCK_PER_LEVEL * level, KNOCK_MAX)`, 0 for an unknown class.
- `pick_target(spot: Vector3, offsets: Array, reach: float) -> int`: index of the offset (flat, from the player) nearest to `spot`, among those at most `LOCK_RADIUS` from it and at most `reach` from the player; -1 for none.
- `screen_reach(right: float, up: float, half: Vector2) -> float`: how many metres a unit direction can go before it leaves the screen: the smaller of `half.x / absf(right)` and `half.y / absf(up)`; a component below 0.001 does not count.
- `stats()` gains `"stamina": float` (0.0 when the item has none); `FIST` gains `"stamina": 5`.
- `item_db.gd` melee weapons gain `"stamina"`: knife 5, machete 7, pipe 8, sword 9, bat 10. Firearms get none.

- [ ] **Step 1:** Failing tests in `combat_unit.gd`: every melee weapon has `stamina` 5 to 10 and `targets` 1 or 2, every firearm has 0; every class in the item data has a `KNOCKDOWN` entry; `knock_chance("blunt", 0)` is 0.3, at level 5 it is 0.45, `("shotgun", 5)` is 0.65, `("nonsense", 5)` is 0. `pick_target` with the spot 6 m away: the offset nearest to the spot wins over one nearer to the player; one 2 m from the spot is ignored; one past `reach` is ignored; an empty list gives -1. `screen_reach(1, 0, Vector2(12, 7))` is 12, `(0, 0.5, ...)` is 14, `(0.8, 0.6, ...)` is `7 / 0.6`.
- [ ] **Step 2:** Implement. Full tests. Commit `Add stamina, knockdown and lock numbers for combat`.

### Task 2: Zombies that fall and stagger

**Files:** modify `scripts/zombie.gd`; create `tests/fight_unit.gd`; modify `tests/run_all.ps1`, `tests/mp_client.gd`.

**Interfaces:** Produces in `zombie.gd`:
- `const DOWN_MIN := 2.5`, `DOWN_MAX := 4.0`, `STAGGER := 0.7`, `PUSH_SECONDS := 0.3` (seconds); `var _stagger_t := 0.0`.
- `var downed := false`, added to the replicated properties beside position and rotation.
- `knock_down()` (host): lies down for a random `DOWN_MIN` to `DOWN_MAX`; does nothing when already down, so hits do not prolong it. `get_up()`: ends it at once and sets `_bite_cd = 0.5`.
- RPC `strike(amount: int, chance: float)` (any_peer, call_local, reliable): on the host calls `damage(amount)` and, if `hp > 0` and `randf() < clampf(chance, 0.0, 1.0)`, `knock_down()`.
- RPC `shove(push: Vector3, chance: float)` (same annotations): on the host; ignored when downed, dead or `push` is not finite. Moves the zombie by the flat `push` (at most 2 m) over `PUSH_SECONDS`, staggers it for `STAGGER`, and rolls `chance` as above.
- `tests/fight_unit.gd`: structure of `tests/reach_unit.gd` (lab map, `SPOT`, `EAST`, `wall()`), port 18989, save folder `user://fight_test_saves`, last line `---- fight unit done: N failure(s) ----`. Its helper `zombie(at: Vector3) -> Node3D` adds a zombie with physics off.

- [ ] **Step 1:** Create the test and a "fight test" block in `run_all.ps1`, copied from the reach block, with `--fixed-fps 60` as in the floors game block. Failing tests: `strike(10, 1.0)` gives hp 40 and `downed`; `strike(10, 0.0)` does not knock down; `strike(60, 1.0)` removes the zombie. A downed zombie with physics on, 0.9 m from a player who is not `invulnerable`, neither moves nor bites for 2 s, and is up within 4.2 s. `shove(EAST * 1.2, 0.0)` moves it 1.0 to 1.3 m east, and it does not walk back during the first 0.7 s; with a wall 0.6 m behind it, it stays on its side. With the only player dead, a downed zombie still gets up.
- [ ] **Step 2:** Implement. In `_physics_process`, right after the server check and before the search for players, one step handles both states: move by the push with `move_and_slide()` and `height_at`, count the timers down, and return early while downed or staggered. The collider stays on, so vehicles still hit downed zombies.
- [ ] **Step 3:** Show it on every peer: keep the model in `_model`; at the top of `_process`, before the early return, turn it towards `rotation.x = -PI * 0.5` and `position.y = 0.2` while downed and back to 0 otherwise (`lerpf` with weight `1.0 - exp(-12.0 * delta)`). It falls on its back.
- [ ] **Step 4:** `mp_client.gd`, new step after "zombies replicate to client" (renumber the later ones): the client calls `strike.rpc_id(1, 0, 1.0)` on a zombie and waits up to 8 s for its own copy to be `downed`; if that zombie is removed meanwhile, it takes another.
- [ ] **Step 5:** Full tests. Commit `Let zombies stagger and fall down`.

### Task 3: Stamina, stomp and shove

**Files:** modify `scripts/player.gd` (`_tick_stance`, `_move_speed`, `_attack`); test `tests/fight_unit.gd`, `tests/reach_unit.gd`, `tests/professions_unit.gd`, `tests/smoke.gd`, `tests/floors_game.gd`.

**Interfaces:**
- Consumes `zombie.strike(amount: int, chance: float)` and `zombie.shove(push: Vector3, chance: float)` (RPCs to peer 1), `zombie.downed`, `zombie._stagger_t`, `zombie.get_up()`; from `Combat` the `STOMP_*`, `SHOVE_*`, `PRESSED_RANGE` and `TIRED_*` constants, `knock_chance(cls, level)`, `stats()["stamina"]`.
- Produces in `player.gd`:
  - `_targets() -> Array`: every node weapons can hit, on the player's level. Now the zombies. PvP will add players to the same list, with no preference.
  - `_hit(target: Node3D, amount: int, chance: float)`: delivers one weapon hit. Now `strike.rpc_id(1, amount, chance)`. PvP will add the player case.
  - `_is_down(target: Node3D) -> bool`: true for a downed zombie.
  - `_spend_stamina(amount: float)`: the formula sprinting uses today (fitness, heavy load, `_mod("stamina_drain")`), stops at 0, restarts `STAMINA_DELAY`, and at 0 sets `exhausted` with the toast "Out of breath" once. Sprinting uses it too.
  - `_weapon_target(dir: Vector3) -> Node3D`: nearest target that is not down and that the weapon would hit along `dir`, else null. Melee: `in_melee_arc` and `_line_clear`. Gun: `Combat.ray_circle` with `ZOMBIE_RADIUS` gives a distance from 0 up to the weapon's range, nearer than `_wall_dist(dir)`.
  - `_stomp_target(dir: Vector3) -> Node3D`: nearest downed zombie within `STOMP_RANGE` and `STOMP_ARC` of `dir` (any direction within `Combat.CLOSE_RANGE`), clear line, same level.
  - `_next_action(dir: Vector3) -> String`: `"shove"` when a standing zombie is within `PRESSED_RANGE` in any direction with a clear line, `_shove_cd <= 0` and not `exhausted`; else `"weapon"` when `_weapon_target(dir)` exists; else `"stomp"` when `_stomp_target(dir)` exists; else `""`.
  - `_attack()`: does `_next_action(dir)`, or a weapon attack when that is empty. `dir` is chosen as today (`aim_dir` while `aiming`, else the facing). Existing callers keep working.
  - `_shove()`, `_stomp(z: Node3D)`, `var _shove_cd := 0.0` (counts down beside `_attack_cd`).

- [ ] **Step 1:** Failing tests, with `p.profession = ""`, `p.skills.reset()`, `p._apply_modifiers()`, full stamina and both cooldowns at 0 before each. A pipe swing costs 8 stamina, also into empty air, a fist 5, a pistol shot 0. Three zombies 1.2 m in front of a pipe: two lose hp. A swing does not hurt a downed zombie. Downed zombie 1.0 m ahead: `_attack()` takes 25 hp and 6 stamina, and no durability or ammo, with fists, pipe and pistol. Downed at 1.0 m with a standing one at 1.2 m: the standing one is hit. Zombies at 0.8 m east and 1.2 m west: `_attack()` shoves both (`_stagger_t > 0` or `downed`), hp unchanged, stamina down 12; the next `_attack()` swings instead. While `exhausted`: no shove, a swing still hurts, its cooldown is 1.5 times longer, `_move_speed()` is 0.8 times. In `reach_unit.gd`, across a thin wall (`w.size.x` 0.1): a zombie 0.8 m away is not shoved and a downed one there is not stomped.
- [ ] **Step 2:** Implement. Melee and shots call `_hit` instead of `damage`, with `Combat.knock_chance(class, combat)`, once per victim (a shotgun rolls once, not per pellet). Shots may still hit downed zombies on their line; swings skip them. Stomp: `STOMP_DAMAGE * (1 + 0.12 * combat) * _mod("melee_damage")`, chance 0, `play_fx` "hit", 4 combat XP. Shove: every standing zombie within `SHOVE_RANGE` with a clear line gets `shove.rpc_id(1, away * SHOVE_PUSH, SHOVE_KNOCK)`, `play_fx` "swing", no damage and no XP. Both make their noise as weapons do. `TIRED_COOLDOWN` applies to swings, stomps and `SHOVE_RECOVER`, not to guns. `TIRED_SPEED` applies in `_move_speed()` while `exhausted`.
- [ ] **Step 3:** `professions_unit.gd`: a punch costs the unemployed 1.15 times and the athlete 0.75 times the baseline stamina, all with skills reset; a security guard's stomp takes 27 hp (`int(25 * 1.1)`) with skills reset.
- [ ] **Step 4:** Keep existing tests steady. `smoke.gd`: the melee test stands 0.5 m from its zombie, so set `player._shove_cd = 10.0` first. `floors_game.gd` `_check_fight`: call `zed.get_up()` before every `_attack()` and after the last one.
- [ ] **Step 5:** Full tests. Commit `Make swings cost stamina and add stomp and shove`.

### Task 4: Drag to aim, attack by itself

**Files:** modify `scripts/touch_controls.gd`, `scripts/player.gd` (`_physics_process`, `_tick_stance`, `_move_speed`, `_input`, `_read_mouse`, `_read_aim`, `_update_camera`), `scripts/combat.gd` (`aim_view`), `scripts/zombie.gd` (`_process`); test `tests/combat_unit.gd`, `tests/touch_unit.gd`, `tests/fight_unit.gd`.

**Interfaces:**
- Consumes from `player.gd`: `_targets() -> Array`, `_is_down(target) -> bool`, `_next_action(dir) -> String` (`"shove"`, `"weapon"`, `"stomp"`, `""`), `_attack()` (does that action, or a weapon attack when empty), `_shove()`, `_shove_cd`, `exhausted`; from `Combat`: `pick_target(spot, offsets, reach) -> int`, `screen_reach(right, up, half) -> float`, `CROSSHAIR_MIN`, `LOCK_HOLD`, `LOCK_SECONDS`, `STANCE_SPEED`, `ZOMBIE_RADIUS`.
- `touch_controls.gd`: `const DRAG_PIXELS := 24.0`, `const AIM_TRAVEL := 130.0` (pixels of drag for full reach, for every joystick size: ATTACK is 130 px from the screen edges). `aim_vector` is zero while the thumb is within `DRAG_PIXELS` of where it went down; else the direction of the drag times `clampf((pixels - DRAG_PIXELS) / (AIM_TRAVEL - DRAG_PIXELS), 0.05, 1.0)`. `aiming` is true while a finger is on ATTACK and `aim_vector` is not zero. `take_tap`, `fire_held`, `FIRE_AT`, `AIM_DEADZONE`, `TAP_SECONDS`, `TAP_PIXELS`, `_aim_held`, `_aim_moved` and `_tap_flag` go away.
- `player.gd` produces:
  - `readying: bool` (in the stance), `on_target: bool` (`_next_action(aim_dir)` is not empty).
  - `crosshair: Vector3`: offset from the player, flat, valid while a gun is aimed in the stance. By touch: direction of the drag (turned by `CAM_YAW` as today), distance `maxf(CROSSHAIR_MIN, aim_vector.length() * range)` with the weapon's range. By right mouse button: the cursor's spot, at most the weapon's range away.
  - `locked: Node3D`: the gun's target, or null.
  - `_stand_down()`: clears `readying`, `aiming`, `on_target`, `locked` and its time.
  - `aim_sight() -> float`: the weapon's range + 1 while `readying` with a gun, else 0.
- `combat.gd` produces `const VIEW_CROSSHAIR := 0.92`, `const VIEW_SELF := 0.7` (largest share of the way from the middle to the edge of the screen for the crosshair and for the character), `const VIEW_SPEED := 5.0` (per second), and `aim_view(dist: float, edge: float) -> Vector2`: `x` = camera shift in metres = `dist * VIEW_SELF / (VIEW_SELF + VIEW_CROSSHAIR)`, `y` = zoom = `maxf(1.0, dist / (edge * (VIEW_SELF + VIEW_CROSSHAIR)))`.

Rules:

| Input | Aim | Attack |
|---|---|---|
| ATTACK touched, not dragged (or thumb back at the start) | None, no stance | None |
| ATTACK dragged, melee or fists | The dragged direction | `_attack()` whenever `on_target` and the cooldown is over |
| ATTACK dragged, gun | At `locked`, else at the crosshair | Same, but a shot needs `locked` for `LOCK_SECONDS` |
| Right mouse button | Cursor, stance | None by itself |
| Left mouse button | Cursor | `_attack()` at every cooldown while held, as today |
| Space (pressed, not held) | None | `_shove()` if `_shove_cd` and `_attack_cd` are over and not `exhausted` |

- Locking: `pick_target` around `crosshair` over `_targets()` that are `visible`, not down and not behind a wall (`_wall_dist` towards it is more than its distance minus `ZOMBIE_RADIUS`), within the weapon's range. No kind of target is preferred.
- Keeping: remember `crosshair` at the moment of locking. While it stays within `LOCK_HOLD` of that, the lock stays, wherever the target walks and whoever crosses the crosshair, as long as the target still qualifies (all rules above except the distance to the crosshair). Beyond that, pick again: the same target keeps its lock time, another starts from 0, none ends the lock.
- The mouse never locks. Shoves and stomps do not wait for a lock.
- Camera: while a gun is aimed in the stance, the wanted view is `aim_view(crosshair distance, edge)`. `edge` is `Combat.screen_reach(...)` for the crosshair's direction, from the direction's `cam.basis.x` and `.y` components, half height `CAM_SIZE / 2` and half width by the viewport's aspect ratio, always with the unzoomed `CAM_SIZE`. The camera moves by `x` along the direction of the crosshair and `cam.size` becomes `CAM_SIZE * y` (only a rifle needs it, at most about 1.25). In every other case the wanted view is no shift and zoom 1.
- Shift and zoom both move towards the wanted view each frame by the weight `1.0 - exp(-VIEW_SPEED * delta)`, so they arrive in about 0.6 s, start and end softly, and return the same way. The player's own movement is followed at once, as today. The shift follows the crosshair, not the locked target. Melee, plain left clicks and vehicles do not shift.
- Zombies are drawn up to 17 m away by day. In `zombie.gd`, the day limit becomes `maxf(17.0, lp.aim_sight())`, so a rifle can see what it can reach. The night limit stays 11 m.
- In the stance (touch drag or right mouse button): `STANCE_SPEED` instead of the sprint or crouch factor (the slower of stance and crouch), no sprinting, and the character faces `aim_dir` while it walks any way.

- [ ] **Step 1:** Rewrite the ATTACK checks in `touch_unit.gd`, all with real touch events: a tap and holding still for 120 frames make 0 attacks and no aim; dragged right, up, left and down aims there within 5 degrees, sets `readying`, and makes 0 attacks with no zombie near; bringing the thumb back to the start or lifting it ends `readying` and makes 0 attacks. A zombie 1.1 m on the dragged side is hurt while held, one on the opposite side is not. The two-finger, walking, USE, SNEAK, RUN, bag and mouse checks stay.
- [ ] **Step 2:** Failing melee tests in `fight_unit.gd`, with touch events: dragged at a zombie 3 m away does nothing, at 1.2 m it is hurt more than once; walking away while dragged towards it keeps facing it, at 0.35 of walking speed; RUN in the stance does not sprint or spend stamina.
- [ ] **Step 3:** Failing pistol tests, 5 rounds. A drag of 130 px puts the crosshair at 14 m, one of 77 px at 7 m. On empty ground for 2 s: no round spent. On a zombie 5 m away: `locked`, `aim_dir` points at it within 1 degree, first round after 0.35 s and not before. Two zombies in the same direction at 4 m and 9 m, crosshair on the far one: the far one is `locked`. Swept across three zombies, 0.1 s each: none spent. With the thumb still, the locked zombie moved to 2 m stays locked, also with another one put on the crosshair; moving the crosshair onto that other one locks it and restarts the 0.35 s. A zombie behind a wall, upstairs, downed or with `visible == false` is not locked. When the locked one is removed, the lock ends without an error.
- [ ] **Step 4:** Failing camera tests. Unit: `aim_view(8.1, 12)` is a shift of 3.5 and zoom 1; at `1.62 * edge` the shift is `0.7 * edge` and the zoom still 1; at twice that the zoom is 2. Game, with the rifle (24 m) at full drag in all 8 directions: after 90 frames `cam.unproject_position` of the crosshair, of the character's feet and of its head (1.8 m up) are inside the viewport. In every frame of the way there, of a jump from full left to full right and of the way back after letting go, feet and head stay inside, and the camera never moves more than 10% of the way between the old and the new view in one frame. 90 frames after letting go the camera is within 0.05 m of its usual place and `cam.size` within 0.05 of 14. With the right mouse button held and the cursor still, the view comes to rest. With a pipe the camera does not shift. By day a zombie 22 m away is `visible` while the rifle is aimed and not before, and it can be locked.
- [ ] **Step 5:** Implement the controls. In `_draw`, the stick circle (radius `AIM_TRAVEL`) and the knob stay while dragged, the inner trigger ring goes. Update the file's header comment.
- [ ] **Step 6:** Implement the player. Read the aim before `_tick_stance`, so stance speed counts in the same frame. Call `_stand_down()` in the driving, riding and resting branches, in `_die` and in `finish_respawn`. The camera keeps easing back in `_process` in all of them. Mouse mode ends when `controls.aiming` or the move stick is used. The right button follows the same rules as the left: real mouse only, ignored over `controls.blocked` and with a panel open, and checked with `Input.is_mouse_button_pressed`.
- [ ] **Step 7:** Test: open the bag while dragging ATTACK at a zombie in reach, wait 60 frames, close it: no attack while it is open or after, and not `readying`.
- [ ] **Step 8:** Full tests. Commit `Aim by dragging ATTACK and attack by itself`.

### Task 5: Show the aim, the lock and the moves

**Files:** modify `scripts/crosshair.gd`, `scripts/character_model.gd`, `scripts/player.gd`, `scripts/hud.gd` (tutorial text), `scripts/skills.gd` (`HINTS`); test `tests/fight_unit.gd`.

**Interfaces:**
- Consumes from `player.gd`: `readying`, `on_target`, `mouse_aim`, `crosshair: Vector3` (offset from the player), `locked: Node3D` (or null), `_stand_down()`, `_attack()`, `_stomp()`, `_shove()`.
- `character_model.gd` produces `stance: int` (0 none, 1 melee, 2 gun) and `act(kind: int)` (0 swing, 1 shot, 2 stomp, 3 shove).
- `player.gd` produces two replicated properties, added to the list in `_ready`: `stance: int` and `action: int`. Each attack sets `action = (action / 4 + 1) * 4 + kind`; every peer calls `_model.act(action % 4)` when the value changes, but not for the first value it receives.

- [ ] **Step 1:** Failing tests: `stance` is 1 while dragging with a pipe, 2 with a pistol, 0 after letting go and after `_stand_down()`; a swing, a shot, a stomp and a shove each change `action`, with `action % 4` 0, 1, 2 and 3; a model with `stance` 1 has its right arm raised after 30 frames and lowered after `stance` 0; `act(2)` lifts the right leg and it is back within 0.4 s; zombies keep their raised arms.
- [ ] **Step 2:** `crosshair.gd`, guns aimed by touch, the same for every gun. No lock: a ring of radius 0.45 m (`Combat.circle_points`) with four short ticks at `crosshair`, white, alpha 0.8, and a line from the player to it, alpha 0.25, that stops at the first wall. Locked: the ring sits on the target with radius 0.6 m, red, alpha 1.0, 3.5 px, and the line is red at alpha 0.6. The spread shape of each gun is drawn as today at half its alpha, the pistol's circle at the distance of the ring. Guns aimed by mouse draw as today.
- [ ] **Step 3:** Melee: the wedge stays; by touch, all its alphas are multiplied by 0.45 while not `on_target`.
- [ ] **Step 4:** Model poses on top of the walk cycle, blended over about 0.1 s. Melee stance: right arm `rotation.x` -2.2, left -0.9. Gun stance: both -1.4. Swing: right arm from -2.2 to -0.3 in 0.2 s. Shot: both arms to -1.7 and back in 0.15 s. Stomp: right leg to -1.0 and back in 0.3 s. Shove: both arms to -1.5 and back in 0.25 s.
- [ ] **Step 5:** Tutorial: "Left side: move.  ATTACK: hold and drag to aim, attacks by itself.  USE: doors, search, pick up, drive.  Bag: items, body, skills." `HINTS["fitness"]` becomes "Run, fight and carry: faster, slower tiring, more carry weight"; `HINTS["combat"]` becomes "Hit and kill with weapons: more damage, more knockdowns, better aim, quieter weapons".
- [ ] **Step 6:** Full tests. Commit `Show the crosshair, the lock and the fighting moves`.

### Task 6: Magazines and reloading

**Files:** modify `scripts/item_db.gd`, `scripts/combat.gd` (`stats`), `scripts/player.gd` (`_attack`, `_physics_process`, `_tick_stance`), `scripts/touch_controls.gd`, `scripts/hud.gd` (`_weapon_text`, `_refresh_bag`), `scripts/sfx.gd`; test `tests/combat_unit.gd`, `tests/loot_unit.gd`, `tests/fight_unit.gd`, `tests/touch_unit.gd`, `tests/smoke.gd`, `tests/floors_game.gd`.

**Interfaces:**
- Consumes from `player.gd`: `_attack()`, `_next_action(dir) -> String`, `readying`, `locked`, `_stand_down()`. While ATTACK is dragged, `_attack()` is called by itself when `on_target` and the cooldown is over (Task 4).
- Firearms gain `"mag"` (rounds) and `"reload"` (seconds): pistol 12 and 1.6, rifle 5 and 2.4, shotgun 6 and 3.0. `Combat.stats()` passes both on (0 and 0.0 without).
- A gun's packed `"dur"` becomes `loaded * 10000 + wear * 1000 + durability left`. So the rounds travel through drops, containers, saves and the loot bag with no change there, and guns from old saves load as empty. In `item_db.gd`:
  - `const LOAD_STEP := 10000`; `loaded(v: int) -> int` = `v / LOAD_STEP`; `with_loaded(v: int, rounds: int) -> int` replaces only the rounds.
  - `wear_of(v)` becomes `(v % LOAD_STEP) / WEAR_STEP`. `repaired()` keeps the loaded rounds. Update the comment above `WEAR_STEP`.
- `player.gd`: `reloading: bool`, `reload_part: float` (0 to 1), `start_reload(by_hand: bool)`, `_cancel_reload()`.
- `touch_controls.gd`: a RELOAD button at `_reload_pos()` = `Vector2(_mx(s.x - 310), s.y - 90)`, radius `BTN_R`, shown and pressable only while `gun_mode: bool` (set by the player) and not `vehicle_mode`; `take_reload() -> bool`, once per touch; `reload_part: float`, drawn as an arc around the button.

Rules:
- A shot takes one round from the magazine, never from the bag. When a reload finishes, `mini(mag - loaded, rounds in the bag)` move from the bag into the gun, so the rounds left in a part-full magazine are kept. A cancelled reload moves nothing.
- It starts by itself when the gun in hand is empty and the bag has rounds, also right after equipping an empty gun. It starts by hand with RELOAD or the R key when the magazine is not full and the bag has rounds; otherwise a toast says "Magazine is full" or "Out of ammo". R is ignored while typing or with a panel open.
- Time: `reload * (1 - 0.06 * combat level)`. Walking, aiming, locking, shoves and stomps go on; shots wait. Sprinting, another or a dropped weapon, entering a vehicle, resting and dying cancel it. It does not start by itself while sprinting.
- With an empty gun and no rounds nothing is fired. "Out of ammo" shows once per new lock, or for left clicks at most every 0.5 s.
- When a gun wears out, its loaded rounds go to the bag, and to the ground what does not fit.

- [ ] **Step 1:** Failing unit tests. `combat_unit.gd`: every firearm has `mag` and `reload` above 0, melee has 0. `loot_unit.gd`: `with_loaded(3085, 7)` is 73085, with `loaded` 7, `wear_of` 3, `dur_now` 85; `with_loaded(73085, 0)` is 3085; an old value 100 has 0 loaded; `repaired()`, `can_repair()` and `dur_max()` treat a loaded gun like an unloaded one, and the 7 rounds stay; a loaded gun keeps its value through `add_to_stacks`, `take_fitting`, and `inventory.to_save` and `load_save`.
- [ ] **Step 2:** Failing game tests in `fight_unit.gd`, combat level 0. Pistol and 20 rounds: 12 loaded and 8 in the bag 1.6 s after equipping, not before. Fire 5 and reload by hand: 12 loaded, 3 in the bag. Fire until dry: it reloads by itself with those 3. Cancelling halfway by sprinting, and by swapping weapons, leaves gun and bag unchanged. A shove works while reloading, a shot does not. Dropping a gun with 7 loaded and picking it up keeps 7. A gun that breaks with 4 loaded returns 4 rounds.
- [ ] **Step 3:** `touch_unit.gd`: a touch on RELOAD with a part-full pistol starts a reload and makes no attack; its edge is at least 40 px from the edges of ATTACK and USE; with a pipe in hand a touch there does nothing.
- [ ] **Step 4:** Implement. One check per frame in `_physics_process` starts the automatic reload; `_attack` never does. Sound: `_streams["reload"] = _noise(0.12, 16.0, 0.7, 0.5)` in `sfx.gd`, added as the last stream so the other generated sounds do not change; `play_fx` at start and end, with `world.noise` radius 4 at the start.
- [ ] **Step 5:** HUD: weapon text "Pistol  7 / 12  (34)", the last number being the rounds in the bag, and "Pistol  Reloading" while it runs. The bag list adds "  7/12 loaded" to guns.
- [ ] **Step 6:** Existing tests that fire a gun load it first: set `inv.equipped["dur"]` to `with_loaded(<its value>, 5)`. That is `smoke.gd`, whose check becomes "4 loaded, 5 still in the bag"; `_check_fight` in `floors_game.gd`; and the pistol tests from Tasks 3 to 5 in `fight_unit.gd`, which now count loaded rounds.
- [ ] **Step 7:** Full tests. Commit `Give guns magazines and reloading`.

### Task 7: Aim settling and damage over distance

**Files:** modify `scripts/item_db.gd`, `scripts/combat.gd` (`stats`, `spread_now`), `scripts/player.gd` (`_attack`, `current_spread`); test `tests/combat_unit.gd`, `tests/fight_unit.gd`, `tests/smoke.gd`.

**Interfaces:**
- Consumes from `player.gd`: `locked: Node3D`, `_weapon_target(dir) -> Node3D`, `_hit(target, amount, chance)`, `aiming`, `aim_dir`, `_stand_down()`.
- Firearms gain these fields, and `Combat.stats()` passes the first four on (defaults 0.0, 0.0, 0.0, 1.0):

| Gun | `settle_spread` (rad) | `settle` (s) | `full_to` (m) | `far_damage` | `range` (m, unchanged) |
|---|---|---|---|---|---|
| Pistol | 0.10 | 0.9 | 5 | 0.5 | 14 |
| Rifle | 0.12 | 1.4 | 12 | 0.7 | 24 |
| Shotgun | 0.06 | 0.7 | 3 | 0.3 | 9 |

- `Combat.spread_now(st, moving, recoil, steady, settled: float = 1.0) -> float`: adds `settle_spread * (1 - settled)` to the base spread, then today's formula. The default keeps other callers unchanged.
- `Combat.falloff(st: Dictionary, dist: float) -> float`: 1.0 up to `full_to`, then a straight line down to `far_damage` at `range`, and `far_damage` beyond (the combat skill stretches the reach). Always 1.0 for melee.
- `player.gd`: `_settle_t: float` (0 up to the gun's `settle`), `settled() -> float` = `_settle_t / settle` clamped to 0..1, and 1.0 for melee.

Rules:
- `_settle_t` counts up while the gun is aimed at the same target: `locked` by touch, `_weapon_target(aim_dir)` by mouse. Another target sets it to 0. With no target it runs down at twice the speed, so a short gap costs little. `_stand_down()` and changing weapon set it to 0. Shots do not reset it; recoil already widens the aim.
- It starts with the lock. The first automatic shot at 0.35 s (`LOCK_SECONDS`) is therefore looser than the next ones.
- Damage of each victim: `int(damage with skill * falloff(st, distance))`, times the pellets that hit it. The knockdown chance does not change with distance.

- [ ] **Step 1:** Failing unit tests: `falloff` for the pistol is 1.0 at 0 and 5 m, 0.75 at 9.5 m, 0.5 at 14 and 20 m; for the rifle 0.7 at 24 m; for a pipe 1.0. `spread_now` for a still pistol is 0.04 settled, 0.14 at `settled` 0, 0.09 at 0.5, the same without the argument as with 1.0, and never above `MAX_SPREAD`. A rifle hit at 24 m still takes more than 50 hp.
- [ ] **Step 2:** Failing game tests in `fight_unit.gd`: with a zombie locked and the player still, `current_spread()` of a pistol falls from 0.14 to 0.04 in 0.9 s and never rises; locking another zombie starts at 0.14 again; losing the target for 0.2 s after settling leaves at least half. With `_recoil` 0 and settled aim, a zombie with 1000 hp loses 45 at 4 m and 22 at 13.9 m.
- [ ] **Step 3:** Implement. `current_spread()` passes `settled()`, and shots use the same value, so the shapes from Task 5 shrink on the screen by themselves. In `smoke.gd` set `player._settle_t` to the pistol's `settle` right before the shot at 5 m, which would now sometimes miss.
- [ ] **Step 4:** Full tests. Commit `Let aim settle and damage drop with distance`.

After Task 7 the main session builds an APK for the owner's phone test. Feedback on feel changes the constants, not the structure.
