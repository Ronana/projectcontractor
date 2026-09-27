# Project Contractor — Handoff (paused 2026-09-28)

Where the project stands and how to pick it up again. Written at the end of Sessions 10–12 (2026-09-27/28). The detailed per-session history is in `docs/progress_log.md`.

## 1. Where things stand

### Direction (decided in Session 12)
- **Goal:** a real Google Play launch as a **community-first** idle game in the spirit of *Idle Obelisk Miner*: developer transparency, deep theorycrafting, player-driven updates, fair and generous free-to-play.
- **Money:** in-app purchases only, with no ads, no pay-to-win power and no real-money loot boxes. Monetisation comes *after* the beta.
- **Approach A, early community beta:** get the current game "beta-ready", put it on Google Play's open-testing track, start a Discord, then build the big features (city/skyline view, commissioned art, supporter purchases, new content) with the community.
- **Art and audio:** Ronan makes some and commissions the hero art (buildings, crew portraits, icon).
- **Spec:** `docs/superpowers/specs/2026-09-27-beta-ready-milestone-design.md`
- **Plans:** `docs/superpowers/plans/2026-09-27-beta-ready-index.md` lists all 8 plans and their status.

### Beta-ready milestone progress
| # | Plan | Status |
|---|---|---|
| 1 | Settings foundations (Settings autoload, audio buses, UIKit, Settings screen) | **Done**, branch `feat/settings-foundations` |
| 2 | Audio and game feel (AudioManager, placeholder SFX/music, haptics, particles) | **Done**, branch `feat/audio-and-feel` |
| 4 | Save export / import (+ old-save fixtures, scrollable Settings) | **Plan written, not started.** Next up. |
| 3 | Honest privacy (consent text, privacy policy, GitHub Pages) | To write; needs Ronan's contact email |
| 5 | Transparency (per-source bonus breakdowns, Stats breakdown screen) | To write |
| 6 | News and feedback (changelog, What's New, feedback button) | To write; needs Discord / feedback URLs |
| 7 | First 10 minutes (unlock table, intro tuning, new-player simulation) | To write |
| 8 | Beta operations (versioning, release checklist, placeholder building art) | To write |

The test suite is at **63 tests, all passing** on Godot 4.7.2 (on `feat/audio-and-feel`).

## 2. Branches: a stack, nothing merged yet

Each branch is built on the one above it:

```
main                              b4737ff  (origin)
└─ chore/godot-4.7-upgrade        0f8ae25  pushed · PR #1 open
   └─ fix/save-safety-and-audit-bugs  40c31e9  pushed · PR #2 open (stacked on #1)
      └─ refactor/material-database   ea1a91b  local only
         └─ docs/beta-ready-spec      56cbf13  local only (spec + Plan 1)
            └─ feat/settings-foundations  23a7108  local only (Plan 1 + Plan 2 doc)
               └─ feat/audio-and-feel     (tip) local only (Plan 2 + Plan 4 doc + this file)
```

- **PR #1** (Godot 4.7 upgrade) → `main`: https://github.com/Ronana/projectcontractor/pull/1
- **PR #2** (crash-safe saves, audit fixes, icons, missions, descriptions, Stats panel, late-UI styling, dead code) → PR #1's branch: https://github.com/Ronana/projectcontractor/pull/2
- **Ronan's call:** update PR descriptions and open the remaining PRs **once everything on the list is done**. PR #2's description is out of date: it still says 17 tests and lacks the later fixes.
- Merge order: #1 first, then #2. If the upgrade branch is deleted on merge, GitHub retargets #2 to `main` automatically; otherwise change its base by hand. Then push and PR the local branches in stack order.
- `docs/onenote/` (private design .docx files) is deliberately untracked. Ask before committing it.

## 3. To resume

1. Check out the tip: `git checkout feat/audio-and-feel`.
2. Open the project in the Godot **4.7.2** editor. If it says files changed on disk, choose **Reload** (never save over them).
3. Run the tests (command in §6). Expect `63 passed, 0 failed`.
4. **Next task:** Plan 4 (`docs/superpowers/plans/2026-09-27-beta-ready-04-save-export-import.md`).
   - It's reviewed and ready. Its branch is `feat/save-export-import`, created from `feat/audio-and-feel`.
   - The workflow so far: "Native" execution. Claude implements task by task with TDD, keeps a ledger in `.superpowers/sdd/<plan>/progress.md`, and at the end a fresh reviewer (most capable model) checks the whole branch. Then one fix pass for Critical/Important findings, with Minors logged in the plan index.
   - With Claude Code: ask it to "execute Plan 4 natively with the executing-plans skill".
5. After Plan 4: write Plan 3 (once you have a privacy contact email), then 5, 6, 7 and 8.

## 4. Waiting on Ronan

- **Device checks on the S24** (nothing from Sessions 11–12 has been checked on a phone yet):
  - animated MORE-menu and chest icons play in an APK
  - the Stats panel fills the screen
  - fonts and sizes look right in late-built panels
  - Settings screen: sliders usable by thumb, choices remembered after a restart
  - music plays and follows the slider
  - mine taps thud with a light buzz (not constant), breaks crack with a heavier buzz and a coloured burst
  - turning Vibration off stops all buzzing
  - menus click, mining doesn't
  - a failed link shows its URL
- **Real audio:** replace the placeholders in `assets/audio/sfx/` and `assets/audio/music/` with `.ogg` files of the **same names**. They're picked up automatically; delete the matching `.wav` afterwards. Regenerate placeholders with `python3 tools/gen_placeholder_audio.py`.
- **Inputs for later plans:**
  - a privacy-policy contact email (Plan 3)
  - a Discord invite URL and a feedback destination, a Discord channel or Google Form (Plan 6); these go into `Settings.links` in `scripts/autoload/Settings.gd`
  - a Play Console open-testing track and a Discord server (Plan 8)
- **Pacing:** judge the numbers from the new-player simulation (Plan 7).

## 5. Open design decisions (left as-is for now)

- Trade Shows currently carry over across prestige, progress included. The alternative is to reset progress but keep claims.
- Inspection blueprint fragments apply before the Blueprints menu unlocks.
- Blueprints are live with up to +40% yield; they may need a balance pass.
- brick / copper_pipe / plaster / aluminium aren't used by any building.
- General blueprints (`bp_crew`, `bp_mine`, `bp_xp`) never drop and do nothing.
- Site Reputation boosts build-stage cash only; its description now says so. It could be extended to all cash instead.
- `music_calm` exists but nothing plays it yet.
- The privacy consent screen claims analytics that don't exist, and the policy URL is a placeholder. This is Plan 3, and a hard blocker before any store release.

Deferred minor review findings for Plans 1 and 2 are listed at the bottom of the plan index.

## 6. Practical notes

- **Godot:** the editor is **4.7.2**, run from `F:\Downloads\Godot_v4.7.2-stable_win64.exe\` (the WinGet install is 4.7.1). Export templates 4.6.1, 4.7.1 and 4.7.2 are installed in `%APPDATA%\Godot\export_templates\`.
- **Tests** (from WSL, repo root):
  ```
  timeout 240 "/mnt/f/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe" --headless --path . -s res://tests/test_runner.gd
  ```
  - Exit 0 means pass.
  - Always use `timeout`: an error in the runner's `_initialize` (e.g. a missing autoload) makes Godot idle forever instead of exiting.
  - The suite uses `user://test_run/` and never touches the real save or settings.
- **After adding a script with a new `class_name`, or new audio files,** refresh Godot's class cache and imports before testing, and commit the generated `.import` / `.uid` files:
  ```
  timeout 300 "…/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import
  ```
- **Global classes can't name autoloads directly.** The test runner compiles `UIKit` and similar classes before autoloads are registered, so look autoloads up at runtime there: `get_node_or_null(^"/root/AudioManager")`.
- **Other headless runs of the game** (e.g. `--quit-after`) autosave over the real save at `%APPDATA%/Godot/app_userdata/Projectcontractor/save.json`. Back it up first.
- **Settings** are stored in `user://settings.cfg`, separate from the save.
- **`--check-only`** gives false "Identifier not found" errors because it doesn't load autoloads. Ignore it.
- **GitHub:**
  - `gh` is installed on Windows; from WSL call `"/mnt/c/Program Files/GitHub CLI/gh.exe"`.
  - WSL git pushes via a global github.com credential helper that uses it.
  - The Godot editor can briefly hold `.git/index.lock`; if a commit fails on it, wait and retry.
- **Conventions:**
  - a session entry at the top of `docs/progress_log.md` after each work session
  - write a failing test in `tests/test_runner.gd` before each fix
  - typed vars, aligned `=`, `# ──` section headers
  - new screens go in their own scene/script (`scenes/ui/`), built with `UIKit`, not added to `Main.gd` (8.5k lines)
  - commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`
