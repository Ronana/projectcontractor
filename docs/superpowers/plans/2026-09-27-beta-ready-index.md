# Beta-Ready Milestone — Plan Index

**Spec:** `docs/superpowers/specs/2026-09-27-beta-ready-milestone-design.md`

The spec has 8 workstreams. Each gets its own implementation plan, written in full just before it starts, against the code as it is then. Later plans reuse the names earlier plans create (`Settings`, `UIKit`, `AudioManager` and so on). Each plan runs on its own branch and ends with a working, tested build.

| # | Plan | Spec section | Depends on | Status |
|---|---|---|---|---|
| 1 | Settings foundations: `Settings` autoload + `settings.cfg`, SFX/Music buses, `UIKit`, Settings screen, version 0.1.0 | 3.1 | — | Done on `feat/settings-foundations` (`2026-09-27-beta-ready-01-settings-foundations.md`) |
| 2 | Audio and game feel: `AudioManager` (SFX pool, music crossfade, haptics), placeholder SFX, `BurstFX` particles, hook points in `Main.gd` | 3.2 | 1 | Done on `feat/audio-and-feel` (`2026-09-27-beta-ready-02-audio-and-feel.md`) |
| 3 | Honest privacy: consent text rewrite, `docs/privacy-policy.md` + GitHub Pages, privacy link wired into `Settings.links` | 3.3 | 1 | To write (needs Ronan's contact email) |
| 4 | Save export/import: `SaveManager.export_code()` / `import_code()`, Settings screen section (wrap Settings content in a ScrollContainer: it no longer fits at UI_SCALE 1.5 once these rows land), old-version save fixtures | 3.4 | 1 | Written: `2026-09-27-beta-ready-04-save-export-import.md` |
| 5 | Transparency: `*_breakdown()` for every multiplier, getters computed from breakdowns, `StatsBreakdown` screen, exact current → next values on cards | 3.5 | 1 | To write |
| 6 | News and feedback: `data/changelog.json`, What's New popup, `NewsPanel`, feedback button | 3.6 | 1 | To write (needs Discord/feedback URLs) |
| 7 | First 10 minutes: `UnlockRules` table, menu gating + "New!" highlight, intro task tuning, `tests/sim_new_player.gd` | 3.7 | 1, 5 | To write |
| 8 | Beta operations: version scheme, `docs/release-checklist.md`, placeholder building art, Play Console + Discord setup notes | 3.8 | 1–7 | To write |

## Deferred minors from Plan 1's review

- A link that fails to open shows its URL on the button, which can't be copied on Android: copy it to the clipboard and clip long text.
- `settings.cfg` saves ignore errors and aren't atomic: write to a temp file, then rename.
- `Settings.path` comment is inaccurate: tests redirect it, then call `load_settings()`.
- Unknown setting keys are only guarded by `assert` (stripped in release builds).
- Link buttons use Godot's default grey button style: add a card style to `UIKit.button`.

## Deferred minors from Plan 2's review

- Throttles: `MINE_HOLD_INTERVAL` is 0.35 s, so the 60 ms `mine_hit` / 80 ms light-haptic throttles only catch very fast tapping; heavy haptic and `node_break` have none. Consider ≈90–100 ms / ≈150 ms / 80 ms.
- Worker-XP level-ups chime without a player action, and multi-level gains stack `level_up` sounds: play once after `_gain_xp`'s loop.
- Cap live `BurstFX` (≈12) for continuous on-screen worker breaks.
- `play_sfx` resolves paths before the throttle check: cache the resolved path per id.
- Set `edit/loop_mode=Forward` in the music `.wav.import` files (runtime looping stays as the `.ogg` fallback).
- Delete a `.wav` placeholder once its real `.ogg` is added (note it in the generator).
- UIKit buttons that play their own sound (craft, purchase) also click: suppress the click on those.
