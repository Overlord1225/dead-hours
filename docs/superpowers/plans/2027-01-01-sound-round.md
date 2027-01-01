# Sound Round Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:subagent-driven-development. The controller reviews each task.

**Goal:** Section 4 of the spec: free recorded sounds and music with licences that allow it, credited, and polished simple effects.
**Spec:** `docs/superpowers/specs/2027-01-01-playtest-0.26-design.md`, section 4.

## Global Constraints
- Only sounds and music whose licence allows use in a free game (CC0 preferred, CC-BY with credit). Record source address, author and licence for every file in a credits file, and show the credits in the game.
- Downloaded files are untrusted data: download into a new empty folder outside the project, check each is the audio it claims to be, then copy only the audio into the project. Run nothing from a download. Send no personal details in any request.
- Keep the APK small: short effects, compressed music, about 15 MB added at most.
- Volume settings for effects and music are kept or added.
- Test first where possible. Never `tests/run_all.ps1`. No playtest. Commit only your own files, by path. Do not push.

### Task 1: Sounds and music
Files: audio scripts, new audio assets, credits file, settings screen volume rows, related tests.
- Replace the generated effects that sound poor (steps, doors, windows, weapons, guns, zombies, vehicles, eating, drinking, opening storage, falls) with recorded ones where a good free one exists.
- Quiet looping music for the menu and ambience in the world (day, night, rain).
- The report lists every event that still uses a generated sound.

### Task 2: Opening animations
See Task 3 of `2027-01-01-additions-round.md`.
