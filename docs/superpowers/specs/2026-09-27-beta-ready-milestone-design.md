# Beta-Ready Milestone — Design

**Date:** 2026-09-27
**Status:** Draft for review
**Owner:** Ronan (solo dev)

## 1. Intent

Project Contractor is heading for a real Google Play launch as a **community-first** idle game, in the spirit of Idle Obelisk Miner. Player experience comes before profit; players should want to spend because the game deserves it, not because they are pressured.

The community traits we want, in order of how they shape this milestone:

1. **Developer transparency:** open patch notes, a roadmap, direct contact.
2. **Deep theorycrafting:** exact, visible numbers that players can calculate and document.
3. **Player-driven updates:** community feedback and votes shape what gets built.
4. **Fair, generous free-to-play:** monetisation will be in-app purchases only, with no ads, pay-to-win power or real-money loot boxes. Monetisation is **not** part of this milestone.

**Approach chosen (A: early community beta):** get the existing game to a polished "beta-ready" state, release it on Google Play's open-testing track, start a Discord, and build the big features (city view, new art, supporter purchases, new content systems) afterwards, with the community involved.

The beta also satisfies Google Play's closed-testing requirement for new personal developer accounts: at least 12 testers for 14 days before a production release.

## 2. Scope

### In scope

| # | Workstream | Summary |
|---|---|---|
| 1 | Game feel | Sound effects, 2 music loops, haptics, particles, button squash |
| 2 | Settings screen | Sound, music, haptics controls; version; credits; community links; save export/import |
| 3 | Honest privacy | No analytics in the beta; consent text, privacy policy and Play data-safety form all say so |
| 4 | Community hooks | "What's New" popup, News/patch notes panel, feedback/bug report button |
| 5 | Transparency | Per-source breakdown of every multiplier; exact current/next values on upgrades, skills, blueprints |
| 6 | First 10 minutes | Gradual menu unlocks from one data table; intro tasks tuned; time-to-first-building measured |
| 7 | Save trust | Save export/import as a text code; old save versions load |
| 8 | Beta operations | Version scheme, release checklist, open-testing track, Discord; placeholder art for tiers without stage art |

### Out of scope (after the beta, shaped by community feedback)

- Living city / skyline view and build-site view
- New commissioned art (buildings, crew portraits, icon)
- In-app purchases, supporter pack, Contractor's Pass, cosmetics
- Analytics, crash reporting, remote config
- Cloud save, leaderboards, achievements (Google Play Games Services)
- New content systems: client contracts, landmarks
- Unresolved design calls from the audit (unused refined materials, general blueprints, Trade Show prestige rule, inspection fragment timing, blueprint balance)

### Engineering rule for the milestone

New screens (Settings, News, Stats breakdown) are built as **their own scene + script files**, not added to `Main.gd`. This starts splitting the 8.5k-line `Main.gd` gradually, without a big-bang refactor. Existing panels are only touched where a workstream needs them.

## 3. Design

Work proceeds in this order; each step is its own branch and PR, test-first.

### 3.1 UI kit and Settings screen (workstreams 2, part of 7)

- **`scripts/ui/UIKit.gd`**: static helpers for the patterns every panel repeats: full-screen panel frame (CanvasLayer + backdrop + card), header with gold accent bar, close button, styled label/button factories using the existing palette (`C_GOLD`, `C_ALERT`, `C_GEM`, `C_PANEL`, `C_CARD`, `C_DIM`, `C_TEXT`). Existing panels are not migrated in this milestone.
- **`scenes/ui/SettingsPanel.tscn` + `SettingsPanel.gd`**: opened from the MORE menu. Contains:
  - Sound volume, music volume (sliders, 0–100) and haptics (on/off)
  - Version string (from `ProjectSettings application/config/version`) and credits
  - Links: Discord, feedback, privacy policy
  - Save export / import (see 3.4)
- **Device preferences** live in `user://settings.cfg` (`ConfigFile`), owned by a small `Settings` autoload with typed getters/setters and a `changed` signal. They are separate from the game save so importing or resetting a save never changes them.

### 3.2 Audio and game feel (workstream 1)

- **Audio buses:** `Master`, `SFX`, `Music` in a new `default_bus_layout.tres` (the project has none yet). Settings sliders set bus volumes.
- **`AudioManager` autoload:**
  - `play_sfx(id: String)`: looks up `id` in a table mapping to `res://assets/audio/sfx/*.ogg`; plays on a small pool of `AudioStreamPlayer`s (so overlapping hits don't cut each other off). Unknown ids or missing files are skipped silently.
  - `play_music(id: String)`: crossfades between two players.
  - `haptic(strength: String)`: `"light"` / `"heavy"` → `Input.vibrate_handheld(ms)`; does nothing when haptics are off or unsupported.
- **SFX ids (initial set):** `mine_hit`, `node_break`, `craft`, `stage_complete`, `building_complete`, `chest_open`, `level_up`, `button`, `purchase_upgrade`, `error`.
- **Music:** `music_main`, `music_calm` (two loops).
- **Particles:** one reusable `scenes/fx/BurstFX.tscn` (`CPUParticles2D`, GL Compatibility-safe) with `burst(pos, color, amount)`. Used on node break (material colour from `MaterialDatabase`), stage complete and building complete.
- **Button squash:** a single tween helper applied to buttons created through `UIKit` and to the existing `_make_animated_btn()`.
- **Hook points:** existing game events in `Main.gd` call `AudioManager` / `BurstFX`; no game logic changes.
- **Placeholder assets:** Claude wires simple placeholder SFX so the system works end to end; Ronan replaces them with made or commissioned audio (same file names).

### 3.3 Honest privacy (workstream 3)

- The beta collects **no data**: no analytics, ads, accounts or crash reporting.
- Rewrite the consent panel text (`Main.gd` `_build_consent_panel`) to say this plainly and link the real policy.
- `docs/privacy-policy.md`, published via GitHub Pages; the in-game link points there.
- Play Console data-safety form: "No data collected or shared". Ronan fills it in.
- When analytics or purchases arrive later, all three are updated together.

### 3.4 Save export / import (workstream 7)

- **Export:** `SaveManager.export_code() -> String` = `"PC1:" + base64(gzip(save JSON))` with the save version and a checksum inside the JSON envelope. Shown in a text box with a Copy button.
- **Import:** `SaveManager.import_code(code) -> Error` checks the prefix, decodes, verifies the checksum and version, and only then writes via the normal save path (so `save.bak.json` still holds the previous save). Any failure leaves the current save untouched and shows a clear message.
- **Tests:** export → import round trip gives identical state; corrupted/truncated/foreign codes are rejected without touching the save; a stored fixture save from each older save version loads.

### 3.5 Transparency (workstream 5)

- For each multiplier (`get_mine_power`, `get_worker_rate_mult`, `get_stage_cash_mult`, `get_xp_mult`, `get_mat_yield_mult`, `get_drop_bonus`, `get_build_power`, `get_property_income_rate`), add a `*_breakdown()` function returning an ordered `Array` of `{source, kind, value}` (`kind` = `"base"`, `"add"` or `"mult"`).
- The existing getter is rewritten to **compute from its breakdown**, so the displayed number and the real number can never disagree.
- **`scenes/ui/StatsBreakdown.tscn`**: opened from the Stats panel; shows each multiplier with its sources and exact values (e.g. `Mine Power 184 = 40 base × 1.30 Upgrade Tools × 1.20 Veteran Foreman × …`).
- Upgrade, skill and blueprint cards show exact **current → next** effect values.
- **Tests:** for every breakdown, applying its entries reproduces the getter's value across a spread of game states.

### 3.6 News and feedback (workstream 4)

- **`data/changelog.json`**: bundled array of `{version, date, title, notes[]}`.
- **"What's New" popup:** shown once when `last_seen_version` (stored in `settings.cfg`) is older than the current version.
- **`scenes/ui/NewsPanel.tscn`**: lists all changelog entries, plus links to Discord and the public roadmap.
- **Feedback button** (Settings and News): `OS.shell_open(url)` to the Discord feedback channel or form; if opening fails, the URL is shown for the player to copy.
- A remote news feed is out of scope; changelog ships with each build.

### 3.7 The first 10 minutes (workstream 6)

- **Unlock table:** one data table (e.g. `scripts/data/UnlockRules.gd`) mapping each menu/feature id to its unlock condition (player level, buildings built, skyline size, intro task). All existing scattered checks (skill tree at 4 structures, blueprints at 15, etc.) move there; menus show only when unlocked, with a short "New!" highlight.
- **Intro tasks** re-ordered/tuned so the first building and first crew hire arrive early.
- **`tests/sim_new_player.gd`**: headless script that plays a simple greedy strategy from a fresh save and reports time to: first craft, first building, first crew hire, first prestige-eligible state. Ronan judges whether the numbers feel right; target is first building in under 10 minutes.

### 3.8 Beta operations (workstream 8)

- **Versioning:** set `application/config/version` (currently unset) to `0.MINOR.PATCH` for the beta and mirror it in the Android preset's `version/name` (currently empty); increment `version/code` (currently 1) on every upload; each release gets a `changelog.json` entry.
- **`docs/release-checklist.md`**: tests pass → version bump → changelog → signed release build → install on S24 → upload to open testing → post patch notes to Discord.
- **Placeholder building art:** tiers with no stage art show a simple outline silhouette with an "Artwork in progress" label instead of an empty area.
- **Ronan's tasks:** Play Console open-testing track, Discord server (channels: announcements, patch-notes, feedback, bug-reports, suggestions, roadmap), feedback/bug templates. Claude can draft the text.

## 4. Error handling

- Invalid save codes never modify the current save; the player gets a clear message.
- Missing audio files, unknown SFX ids and devices without vibration are skipped silently.
- Links that fail to open show their URL.
- A missing or unreadable `settings.cfg` falls back to defaults (sound 80, music 60, haptics on).

## 5. Testing

- **Headless tests** (`tests/test_runner.gd`, written first for each change): settings persistence and defaults, save code round trip and rejection, old-version save fixtures, breakdown/getter agreement, unlock rules, version-change detection for What's New.
- **Manual on device** (S24 Ultra): sound, music, haptics, particles, layout of new screens on a tall screen, links opening.
- **Pacing:** `sim_new_player.gd` output reviewed by Ronan.

## 6. Done criteria

The milestone is complete when:

1. All 8 workstreams are shipped and the full test suite passes.
2. The new-player simulation reaches the first completed building in under 10 minutes.
3. Every displayed bonus equals the real value (breakdown tests).
4. Save export → import restores identical progress, and saves from older versions load.
5. Consent text, privacy policy and Play data-safety form all state that no data is collected.
6. A signed release build installs and runs on the S24 with working sound, haptics and particles.
7. The build is live on the open-testing track with a Discord invite in game.

## 7. Inputs needed from Ronan

- Audio: SFX and 2 music loops (made or commissioned) to replace placeholders
- Discord invite URL and feedback destination (Discord channel or Google Form)
- Contact email for the privacy policy
- Decision on pacing numbers from the simulation
- Play Console and Discord setup
