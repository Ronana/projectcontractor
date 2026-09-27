# Beta-Ready Plan 1: Settings Foundations — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add device preferences (sound, music, haptics) stored outside the game save, audio buses they control, a shared `UIKit` for code-built panels, and a Settings screen reachable from the MORE menu.

**Architecture:** A new `Settings` autoload owns `user://settings.cfg` and applies volumes to new `SFX`/`Music` audio buses. A static `UIKit` class holds the palette and the panel-frame/label/button helpers that `Main.gd` panels repeat; `Main.gd`'s palette constants become aliases of it. The Settings screen is its own scene + script (`scenes/ui/SettingsPanel.*`), instantiated by `Main.gd`: the first step in splitting `Main.gd`.

**Tech Stack:** Godot 4.7.2, GDScript, `ConfigFile`, `AudioServer`, headless test runner `tests/test_runner.gd`.

**Spec:** `docs/superpowers/specs/2026-09-27-beta-ready-milestone-design.md` (sections 3.1, 4, 5). Plan index: `docs/superpowers/plans/2026-09-27-beta-ready-index.md`.

## Global Constraints

- Engine: Godot 4.7.2; renderer GL Compatibility; Android portrait 720 px wide, height = `SCREEN_H` (≈1544 on the S24 Ultra).
- New screens are their own scene + script files, not code added to `Main.gd` beyond the hook-up.
- Device preferences live in `user://settings.cfg` (`ConfigFile`), never in the game save.
- Defaults: sound 80, music 60, haptics on. A missing or unreadable `settings.cfg` falls back to defaults.
- Palette: gold `C_GOLD` primary, alert orange `C_ALERT`, gem cyan `C_GEM`; panels use `C_BG`, `C_CARD`, `C_BORDER`, `C_DIM`, `C_TEXT`.
- Style: typed vars, aligned `=`, `# ──` section headers, `##` doc comments, tabs.
- Every change is test-first in `tests/test_runner.gd`; the full suite must pass before each commit.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Test command (run from the repo root in WSL):
  `"/mnt/f/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe" --headless --path . -s res://tests/test_runner.gd`
  (exit 0 = pass). Below this is written as `$GODOT_TEST`.
- After creating a script with a new `class_name`, refresh Godot's global class cache before running tests, or the runner reports `Identifier "…" not declared`:
  `"/mnt/f/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import`
  Below this is written as `$GODOT_IMPORT`.
- The Godot editor may be open: after changing `.gd` files or `project.godot`, tell Ronan to choose **Reload** in the editor rather than saving over the files.

## Review Focus

1. **Corrupted `settings.cfg`** (partial write, hand edit): the game starts with defaults and never crashes. Pinned in Task 1 (`test_settings_unreadable_file_uses_defaults`).
2. **Out-of-range or wrong-type values** in `settings.cfg` (e.g. `sound_volume=250`, `haptics=3`): volumes clamp to 0–100, wrong types fall back to defaults. Pinned in Task 1 (`test_settings_clamps_and_type_checks_values`).
3. **Dragging a volume slider:** many changes in one frame write the file once with the final value, and a `load_settings()` in between discards the stale pending write. Pinned in Task 1 (`test_settings_coalesces_saves_to_last_value`).
4. **Tall phone screen (720×1544):** panel frames and the Settings screen fill the full height, and content stops above the bottom bar. Pinned in Task 2 (`test_ui_kit_panel_frame_fills_screen_and_closes`) and Task 3 (`test_settings_panel_fills_tall_screen`).
5. **A community link that can't open** (no browser, bad URL) shows its URL for copying; an empty link is disabled and says "coming soon". Pinned in Task 3 (`test_settings_link_that_fails_to_open_shows_its_url`, `test_settings_links_without_url_are_coming_soon`).

## Branch

Create `feat/settings-foundations` from `docs/beta-ready-spec` (which sits on `refactor/material-database`):

```bash
git checkout -b feat/settings-foundations docs/beta-ready-spec
```

## File Structure

| File | Status | Responsibility |
|---|---|---|
| `default_bus_layout.tres` | Create | Audio buses `Master`, `SFX`, `Music` |
| `scripts/autoload/Settings.gd` | Create | Load/save/sanitise device preferences, apply bus volumes, community link URLs |
| `scripts/ui/UIKit.gd` | Create | Palette constants; panel frame, label, button and press-animation helpers |
| `scenes/ui/SettingsPanel.tscn` | Create | Root `CanvasLayer` scene for the Settings screen |
| `scenes/ui/SettingsPanel.gd` | Create | Builds and runs the Settings screen |
| `project.godot` | Modify | Register `Settings` autoload; set `application/config/version="0.1.0"` |
| `export_presets.cfg` | Modify | `version/name="0.1.0"` |
| `scenes/main/Main.gd` | Modify | Palette aliases, `_wire_btn_anim` delegates to UIKit, Settings menu item + panel hook-up |
| `tests/test_runner.gd` | Modify | Tests for all of the above; redirect `Settings.path` |
| `docs/progress_log.md` | Modify | Session entry |

---

### Task 1: Settings autoload and audio buses

**Files:**
- Create: `default_bus_layout.tres`
- Create: `scripts/autoload/Settings.gd`
- Modify: `project.godot` (`[autoload]` section)
- Test: `tests/test_runner.gd`

**Interfaces:**
- Consumes: nothing.
- Produces (autoload `Settings`):
  - `signal changed(key: String)`
  - `var path: String` (default `"user://settings.cfg"`, tests redirect it)
  - `var links: Dictionary` with keys `"discord"`, `"feedback"`, `"privacy"` → `String` URLs (empty = not set up yet)
  - `const DEFAULTS: Dictionary` (`sound_volume: 80`, `music_volume: 60`, `haptics: true`, `last_seen_version: ""`)
  - `func load_settings() -> void`
  - `func get_value(key: String) -> Variant`
  - `func set_value(key: String, value: Variant) -> void`: applies at once, saves at end of frame
  - `func sound_volume() -> int`, `func music_volume() -> int`, `func haptics_enabled() -> bool`
  - Audio buses named `"SFX"` and `"Music"`.

- [ ] **Step 1: Write the failing tests**

In `tests/test_runner.gd`:

Add a constant under the existing `TEST_BAD` line:

```gdscript
const TEST_SETTINGS := TEST_DIR + "/settings.cfg"
```

Add a node reference under `var MM: Node`:

```gdscript
var ST: Node
```

In `_initialize()`, after `MM  = root.get_node("MissionManager")`, add:

```gdscript
	ST  = root.get_node("Settings")
	ST.path = TEST_SETTINGS  # never touch the player's real settings
```

In `_fresh()`, after `SM.load_game()`, add:

```gdscript
	ST.load_settings()  # no settings file → defaults
```

Add this section immediately above `# ── Exported builds`:

```gdscript
# ── Settings ────────────────────────────────────────────────────────────────

func test_settings_default_when_file_missing() -> void:
	_expect_eq(ST.sound_volume(), 80, "default sound volume")
	_expect_eq(ST.music_volume(), 60, "default music volume")
	_expect_eq(ST.haptics_enabled(), true, "haptics on by default")

func test_settings_persist_across_reload() -> void:
	ST.set_value("sound_volume", 35)
	ST.set_value("haptics", false)
	await process_frame  # the save runs at the end of the frame
	_expect(FileAccess.file_exists(TEST_SETTINGS), "settings.cfg written")
	ST.load_settings()
	_expect_eq(ST.sound_volume(), 35, "sound volume after reload")
	_expect_eq(ST.haptics_enabled(), false, "haptics after reload")

func test_settings_unreadable_file_uses_defaults() -> void:
	_write_text(TEST_SETTINGS, "this is [not a config file = \"")
	ST.load_settings()
	_expect_eq(ST.sound_volume(), 80, "sound falls back to default")
	_expect_eq(ST.haptics_enabled(), true, "haptics falls back to default")

func test_settings_clamps_and_type_checks_values() -> void:
	_write_text(TEST_SETTINGS, "[prefs]\nsound_volume=250\nmusic_volume=\"loud\"\nhaptics=3\n")
	ST.load_settings()
	_expect_eq(ST.sound_volume(), 100, "volume clamped to 100")
	_expect_eq(ST.music_volume(), 60, "non-number volume → default")
	_expect_eq(ST.haptics_enabled(), true, "non-bool haptics → default")
	ST.set_value("music_volume", -5)
	_expect_eq(ST.music_volume(), 0, "negative volume clamped to 0")

func test_settings_coalesces_saves_to_last_value() -> void:
	for v in [10, 20, 30]:
		ST.set_value("sound_volume", v)  # e.g. a slider drag within one frame
	await process_frame
	var cfg := ConfigFile.new()
	_expect_eq(cfg.load(TEST_SETTINGS), OK, "settings.cfg readable")
	_expect_eq(cfg.get_value("prefs", "sound_volume", -1), 30, "file holds the last value")
	ST.set_value("sound_volume", 55)
	ST.load_settings()  # discards the pending save
	await process_frame
	cfg = ConfigFile.new()
	cfg.load(TEST_SETTINGS)
	_expect_eq(cfg.get_value("prefs", "sound_volume", -1), 30, "reload cancelled the stale save")

func test_audio_buses_follow_volume_settings() -> void:
	var sfx := AudioServer.get_bus_index("SFX")
	var music := AudioServer.get_bus_index("Music")
	_expect(sfx != -1 and music != -1, "SFX and Music buses exist")
	if sfx == -1 or music == -1:
		return
	ST.set_value("sound_volume", 50)
	_expect(is_equal_approx(AudioServer.get_bus_volume_db(sfx), linear_to_db(0.5)), "50% → -6 dB")
	_expect(not AudioServer.is_bus_mute(sfx), "SFX audible at 50%")
	ST.set_value("music_volume", 0)
	_expect(AudioServer.is_bus_mute(music), "music muted at 0%")
	await process_frame  # let the queued save finish inside this test
```

- [ ] **Step 2: Run the tests to verify they fail**

Run: `$GODOT_TEST`
Expected: the runner stops in `_initialize` with an error like `Node not found: "Settings"`, and the exit code is non-zero, because the autoload doesn't exist yet.

- [ ] **Step 3: Create the audio bus layout**

Create `default_bus_layout.tres` (Godot loads `res://default_bus_layout.tres` automatically):

```
[gd_resource type="AudioBusLayout" format=3]

[resource]
bus/1/name = &"SFX"
bus/1/solo = false
bus/1/mute = false
bus/1/bypass_fx = false
bus/1/volume_db = 0.0
bus/1/send = &"Master"
bus/2/name = &"Music"
bus/2/solo = false
bus/2/mute = false
bus/2/bypass_fx = false
bus/2/volume_db = 0.0
bus/2/send = &"Master"
```

- [ ] **Step 4: Create the Settings autoload**

Create `scripts/autoload/Settings.gd`:

```gdscript
extends Node
## Device preferences: sound, music, haptics and the last version seen.
## Stored in user://settings.cfg, separate from the game save, so importing
## or resetting a save never changes them.

signal changed(key: String)

const SECTION := "prefs"
## Volumes are percentages (0–100).
const DEFAULTS: Dictionary = {
	"sound_volume":      80,
	"music_volume":      60,
	"haptics":           true,
	"last_seen_version": "",
}

## Community links. Empty until the destinations exist; the Settings screen
## shows "coming soon" for an empty link.
var links: Dictionary = {
	"discord":  "",
	"feedback": "",
	"privacy":  "",
}

## Tests redirect this before _ready runs.
var path: String = "user://settings.cfg"

var _values: Dictionary = {}
var _save_queued := false

func _ready() -> void:
	load_settings()

# ── Public API ───────────────────────────────────────────────────────────────

## Reads settings.cfg. A missing or unreadable file, or a bad value, falls
## back to the default. Discards any save still waiting from set_value().
func load_settings() -> void:
	_save_queued = false
	var cfg := ConfigFile.new()
	var ok  := cfg.load(path) == OK
	_values  = {}
	for key: String in DEFAULTS:
		var v: Variant = cfg.get_value(SECTION, key, DEFAULTS[key]) if ok else DEFAULTS[key]
		_values[key]   = _sanitise(key, v)
	_apply_audio()

func get_value(key: String) -> Variant:
	return _values.get(key, DEFAULTS.get(key))

## Stores a setting and applies it at once. The file is written at the end of
## the frame, so dragging a slider saves once per frame, not once per tick.
func set_value(key: String, value: Variant) -> void:
	assert(DEFAULTS.has(key), "Unknown setting: " + key)
	_values[key] = _sanitise(key, value)
	if key == "sound_volume" or key == "music_volume":
		_apply_audio()
	if not _save_queued:
		_save_queued = true
		_save.call_deferred()
	changed.emit(key)

func sound_volume() -> int:
	return get_value("sound_volume")

func music_volume() -> int:
	return get_value("music_volume")

func haptics_enabled() -> bool:
	return get_value("haptics")

# ── Internals ────────────────────────────────────────────────────────────────

func _save() -> void:
	if not _save_queued:
		return  # load_settings() ran since set_value(); the change was discarded
	_save_queued = false
	var cfg := ConfigFile.new()
	for key: String in _values:
		cfg.set_value(SECTION, key, _values[key])
	cfg.save(path)

## Volumes clamp to 0–100; any value of the wrong type becomes the default.
func _sanitise(key: String, v: Variant) -> Variant:
	var d: Variant = DEFAULTS[key]
	if typeof(d) == TYPE_INT:
		if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
			return d
		return clampi(int(v), 0, 100)
	return v if typeof(v) == typeof(d) else d

func _apply_audio() -> void:
	_set_bus_volume("SFX",   sound_volume())
	_set_bus_volume("Music", music_volume())

func _set_bus_volume(bus_name: String, percent: int) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, percent <= 0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(percent / 100.0) if percent > 0 else -80.0)
```

- [ ] **Step 5: Register the autoload**

In `project.godot`, in `[autoload]`, add this line directly after `GameState="*res://scripts/autoload/GameState.gd"`:

```
Settings="*res://scripts/autoload/Settings.gd"
```

- [ ] **Step 6: Run the tests to verify they pass**

Run: `$GODOT_TEST`
Expected: all tests pass (27 existing + 6 new = `33 passed, 0 failed`), exit code 0.

- [ ] **Step 7: Commit**

```bash
git add default_bus_layout.tres scripts/autoload/Settings.gd scripts/autoload/Settings.gd.uid project.godot tests/test_runner.gd
git commit -m "Add a Settings autoload and SFX/Music audio buses

Device preferences (sound, music, haptics, last seen version) live in
user://settings.cfg, separate from the game save. Bad or missing values
fall back to defaults; volumes drive the new SFX and Music buses; saves
are coalesced to one write per frame.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

(If Godot did not generate `Settings.gd.uid`, drop it from `git add`.)

---

### Task 2: UIKit, the shared panel toolkit

**Files:**
- Create: `scripts/ui/UIKit.gd`
- Modify: `scenes/main/Main.gd` (palette constants near lines 76–81 and 148–155; `_wire_btn_anim` near line 7273)
- Test: `tests/test_runner.gd`

**Interfaces:**
- Consumes: nothing.
- Produces (global class `UIKit`, all static):
  - Constants `C_BG`, `C_PANEL`, `C_CARD`, `C_BORDER`, `C_GOLD`, `C_GEM`, `C_ALERT`, `C_TEXT`, `C_DIM` (`Color`), `HEADER_H := 60`
  - `static func build_panel_frame(layer: CanvasLayer, screen: Vector2, title: String, accent: Color = C_GOLD, bottom_inset: float = 0.0) -> Control`: adds nodes named `Background`, `Title`, `CloseButton`, `Content` to `layer`; returns `Content` (below the header, above `bottom_inset`). `CloseButton` hides `layer`.
  - `static func label(text: String, font_size: int, color: Color = C_TEXT) -> Label`
  - `static func button(text: String, font_size: int, color: Color = C_TEXT) -> Button`: already has the press animation
  - `static func wire_press_anim(btn: Button) -> void`

- [ ] **Step 1: Write the failing tests**

Add this section above `# ── Exported builds` in `tests/test_runner.gd`:

```gdscript
# ── UI kit ──────────────────────────────────────────────────────────────────

func test_ui_kit_panel_frame_fills_screen_and_closes() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var content := UIKit.build_panel_frame(layer, Vector2(720, 1544), "TEST", UIKit.C_GOLD, 100.0)
	var bg: ColorRect = layer.get_node("Background")
	_expect_eq(bg.size, Vector2(720, 1544), "background covers the whole tall screen")
	_expect_eq((layer.get_node("Title") as Label).text, "TEST", "title text")
	_expect_eq(content.position.y, float(UIKit.HEADER_H + 1), "content starts below the header")
	_expect_eq(content.position.y + content.size.y, 1544.0 - 100.0, "content stops above the bottom bar")
	layer.visible = true
	(layer.get_node("CloseButton") as Button).pressed.emit()
	_expect(not layer.visible, "close button hides the panel")
	layer.free()

func test_ui_kit_button_has_press_animation() -> void:
	var btn := UIKit.button("OK", 18)
	root.add_child(btn)
	btn.button_down.emit()
	await create_timer(0.15).timeout
	_expect(btn.scale.x < 1.0, "button squashes while held (scale %.2f)" % btn.scale.x)
	btn.button_up.emit()
	await create_timer(0.2).timeout
	_expect(is_equal_approx(btn.scale.x, 1.0), "button springs back (scale %.2f)" % btn.scale.x)
	btn.free()

func test_main_palette_comes_from_ui_kit() -> void:
	_expect_eq(_main.C_GOLD, UIKit.C_GOLD, "Main.C_GOLD aliases UIKit")
	_expect_eq(_main.C_BG, UIKit.C_BG, "Main.C_BG aliases UIKit")
```

- [ ] **Step 2: Run the tests to verify they fail**

Run: `$GODOT_TEST`
Expected: the test runner fails to parse with `Identifier "UIKit" not declared in the current scope`; non-zero exit.

- [ ] **Step 3: Create UIKit**

Create `scripts/ui/UIKit.gd`:

```gdscript
class_name UIKit
extends RefCounted
## Shared building blocks for code-built UI panels, so new screens match the
## existing ones. Main.gd's palette constants are aliases of these.

# ── Palette ──────────────────────────────────────────────────────────────────
const C_BG     := Color(0.06, 0.07, 0.10)
const C_PANEL  := Color(0.09, 0.10, 0.15, 0.98)
const C_CARD   := Color(0.13, 0.14, 0.20)
const C_BORDER := Color(0.20, 0.22, 0.32)
const C_GOLD   := Color(1.00, 0.78, 0.20)
const C_GEM    := Color(0.40, 0.85, 1.00)
const C_ALERT  := Color(1.00, 0.45, 0.15)
const C_TEXT   := Color(0.92, 0.92, 0.96)
const C_DIM    := Color(0.50, 0.52, 0.60)

const HEADER_H := 60

# ── Panels ───────────────────────────────────────────────────────────────────

## Full-screen menu panel in the layout every Main.gd panel uses: background,
## accent bar, title, close button and separator. Returns the "Content"
## Control below the header, sized to stop `bottom_inset` px above the
## bottom of the screen (pass BOTTOM_BAR_H to clear the bottom bar).
static func build_panel_frame(layer: CanvasLayer, screen: Vector2, title: String,
		accent: Color = C_GOLD, bottom_inset: float = 0.0) -> Control:
	var bg      := ColorRect.new()
	bg.name      = "Background"
	bg.color     = C_BG
	bg.size      = screen
	layer.add_child(bg)

	var bar      := ColorRect.new()
	bar.color     = accent
	bar.size      = Vector2(screen.x, 4)
	layer.add_child(bar)

	var hdr      := label(title, 28, accent)
	hdr.name      = "Title"
	hdr.position  = Vector2(20, 14)
	hdr.size      = Vector2(screen.x - 70, 40)
	layer.add_child(hdr)

	var close      := button("✕", 22, C_DIM)
	close.name      = "CloseButton"
	close.flat      = true
	close.position  = Vector2(screen.x - 52, 10)
	close.size      = Vector2(44, 44)
	close.pressed.connect(func(): layer.visible = false)
	layer.add_child(close)

	var sep      := ColorRect.new()
	sep.color     = C_BORDER
	sep.position  = Vector2(0, HEADER_H)
	sep.size      = Vector2(screen.x, 1)
	layer.add_child(sep)

	var content      := Control.new()
	content.name      = "Content"
	content.position  = Vector2(0, HEADER_H + 1)
	content.size      = Vector2(screen.x, screen.y - HEADER_H - 1 - bottom_inset)
	layer.add_child(content)
	return content

# ── Widgets ──────────────────────────────────────────────────────────────────

static func label(text: String, font_size: int, color: Color = C_TEXT) -> Label:
	var lbl  := Label.new()
	lbl.text  = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl

## Button with the standard squash-on-press animation.
static func button(text: String, font_size: int, color: Color = C_TEXT) -> Button:
	var btn  := Button.new()
	btn.text  = text
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", color)
	wire_press_anim(btn)
	return btn

## Squashes the button to 92% while held and springs it back on release.
static func wire_press_anim(btn: Button) -> void:
	btn.button_down.connect(func():
		btn.pivot_offset = btn.size / 2.0
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(0.92, 0.92), 0.07).set_trans(Tween.TRANS_SINE)
	)
	btn.button_up.connect(func():
		btn.pivot_offset = btn.size / 2.0
		var tw := btn.create_tween()
		tw.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.12)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
```

- [ ] **Step 4: Make Main.gd's palette alias UIKit**

In `scenes/main/Main.gd`, replace these constant definitions (values are identical, so nothing changes visually):

```gdscript
const C_BG       := Color(0.06, 0.07, 0.10)
const C_PANEL    := Color(0.09, 0.10, 0.15, 0.98)
const C_CARD     := Color(0.13, 0.14, 0.20)
const C_BORDER   := Color(0.20, 0.22, 0.32)
const C_GOLD     := Color(1.00, 0.78, 0.20)
const C_GEM      := Color(0.40, 0.85, 1.00)
```

with:

```gdscript
const C_BG       := UIKit.C_BG
const C_PANEL    := UIKit.C_PANEL
const C_CARD     := UIKit.C_CARD
const C_BORDER   := UIKit.C_BORDER
const C_GOLD     := UIKit.C_GOLD
const C_GEM      := UIKit.C_GEM
```

and these:

```gdscript
const C_TEXT     := Color(0.92, 0.92, 0.96)
const C_DIM      := Color(0.50, 0.52, 0.60)
```

```gdscript
const C_ALERT    := Color(1.00, 0.45, 0.15)
```

with:

```gdscript
const C_TEXT     := UIKit.C_TEXT
const C_DIM      := UIKit.C_DIM
```

```gdscript
const C_ALERT    := UIKit.C_ALERT
```

Keep any trailing comments on those lines. Leave every other `C_*` constant as it is.

- [ ] **Step 5: Make `_wire_btn_anim` delegate to UIKit**

In `scenes/main/Main.gd`, replace the whole body of `_wire_btn_anim`:

```gdscript
func _wire_btn_anim(btn: Button) -> void:
	btn.button_down.connect(func():
		btn.pivot_offset = btn.size / 2.0
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2(0.92, 0.92), 0.07).set_trans(Tween.TRANS_SINE)
	)
	btn.button_up.connect(func():
		btn.pivot_offset = btn.size / 2.0
		var tw := create_tween()
		tw.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.12)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
```

with:

```gdscript
func _wire_btn_anim(btn: Button) -> void:
	UIKit.wire_press_anim(btn)
```

- [ ] **Step 6: Refresh the class cache and run the tests to verify they pass**

Run: `$GODOT_IMPORT` then `$GODOT_TEST`
Expected: `36 passed, 0 failed`, exit code 0.

- [ ] **Step 7: Commit**

```bash
git add scripts/ui/UIKit.gd scripts/ui/UIKit.gd.uid scenes/main/Main.gd tests/test_runner.gd
git commit -m "Add UIKit for shared panel building blocks

The palette, full-screen panel frame, label and button helpers and the
press animation now live in one static class. Main.gd's palette
constants alias it and _wire_btn_anim delegates to it, so new screens
built outside Main.gd look identical.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3: Settings screen

**Files:**
- Create: `scenes/ui/SettingsPanel.tscn`
- Create: `scenes/ui/SettingsPanel.gd`
- Modify: `scenes/main/Main.gd` (MORE menu `sections` "ITEMS & MORE"; `_ready()` build list; `_close_all_panels()`; new `_build_settings_panel()` and `_on_menu_settings()` next to `_on_menu_stats()`)
- Modify: `project.godot` (`[application]`), `export_presets.cfg` (`version/name`)
- Modify: `docs/progress_log.md`
- Test: `tests/test_runner.gd`

**Interfaces:**
- Consumes: `Settings` (Task 1: `sound_volume()`, `music_volume()`, `haptics_enabled()`, `set_value()`, `links`), `UIKit` (Task 2: `build_panel_frame`, `label`, `button`, `C_*`).
- Produces:
  - `class_name SettingsPanel extends CanvasLayer` with `func build(screen: Vector2, bottom_inset: float) -> void`, `func refresh() -> void`, `static func version_string() -> String`
  - Members tests use: `_sound_slider: HSlider`, `_music_slider: HSlider`, `_haptics_toggle: CheckButton`, `_version_lbl: Label`, `_link_btns: Dictionary` (link id → `Button`), `func _open_link(url: String, btn: Button, opener: Callable = Callable(OS, "shell_open")) -> void`
  - In `Main.gd`: `var _settings_panel: SettingsPanel`, `func _on_menu_settings() -> void`

- [ ] **Step 1: Write the failing tests**

Add this section above `# ── Exported builds` in `tests/test_runner.gd`:

```gdscript
# ── Settings screen ─────────────────────────────────────────────────────────

func test_settings_opens_from_menu_and_closes_other_panels() -> void:
	_main._on_menu_stats()
	_main._on_menu_settings()
	_expect(_main._settings_panel.visible, "settings panel open")
	_expect(not _main._stats_panel.visible, "stats panel closed")
	_main._settings_panel.visible = false

func test_settings_controls_change_preferences() -> void:
	var p = _main._settings_panel
	p._sound_slider.value = 25
	p._music_slider.value = 40
	p._haptics_toggle.button_pressed = false
	_expect_eq(ST.sound_volume(), 25, "sound slider → setting")
	_expect_eq(ST.music_volume(), 40, "music slider → setting")
	_expect_eq(ST.haptics_enabled(), false, "haptics toggle → setting")
	await process_frame  # let the queued save finish inside this test

func test_settings_refresh_shows_saved_values() -> void:
	ST.set_value("music_volume", 10)
	ST.set_value("haptics", false)
	var p = _main._settings_panel
	p.refresh()
	_expect_eq(p._music_slider.value, 10.0, "music slider shows saved value")
	_expect_eq(p._haptics_toggle.button_pressed, false, "haptics toggle shows saved value")
	await process_frame

func test_settings_links_without_url_are_coming_soon() -> void:
	var p = _main._settings_panel
	for id: String in ["discord", "feedback", "privacy"]:
		var btn: Button = p._link_btns[id]
		_expect(btn.disabled and "coming soon" in btn.text.to_lower(),
			"%s link disabled until a URL is set (text: %s)" % [id, btn.text])

func test_settings_link_that_fails_to_open_shows_its_url() -> void:
	var p = _main._settings_panel
	var btn := Button.new()
	btn.text = "Join the Discord"
	p._open_link("https://discord.gg/example", btn, func(_url: String) -> Error: return ERR_CANT_OPEN)
	_expect_eq(btn.text, "https://discord.gg/example", "URL shown so the player can copy it")
	btn.free()

func test_settings_shows_version() -> void:
	_expect_eq(ProjectSettings.get_setting("application/config/version", ""), "0.1.0", "project version set")
	_expect("0.1.0" in _main._settings_panel._version_lbl.text, "version label shows 0.1.0")

func test_settings_panel_fills_tall_screen() -> void:
	var p = load("res://scenes/ui/SettingsPanel.tscn").instantiate()
	root.add_child(p)
	p.build(Vector2(720, 1544), 100.0)
	_expect_eq((p.get_node("Background") as ColorRect).size, Vector2(720, 1544), "settings covers tall screen")
	var content: Control = p.get_node("Content")
	_expect_eq(content.position.y + content.size.y, 1444.0, "content stops above the bottom bar")
	p.free()
```

- [ ] **Step 2: Run the tests to verify they fail**

Run: `$GODOT_TEST`
Expected: the 7 new tests FAIL, most reporting `test aborted before making any assertion` (invalid access to `_settings_panel` / `_on_menu_settings`), and `test_settings_panel_fills_tall_screen` fails loading the missing scene; the other 36 pass; non-zero exit.

- [ ] **Step 3: Set the version number**

In `project.godot`, in `[application]`, add after `config/name="Projectcontractor"`:

```
config/version="0.1.0"
```

In `export_presets.cfg`, change `version/name=""` to:

```
version/name="0.1.0"
```

- [ ] **Step 4: Create the scene**

Create `scenes/ui/SettingsPanel.tscn`:

```
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://scenes/ui/SettingsPanel.gd" id="1_settings"]

[node name="SettingsPanel" type="CanvasLayer"]
layer = 22
visible = false
script = ExtResource("1_settings")
```

- [ ] **Step 5: Create the Settings screen script**

Create `scenes/ui/SettingsPanel.gd`:

```gdscript
class_name SettingsPanel
extends CanvasLayer
## Settings screen: sound, music and haptics, community links, version and
## credits. Main.gd instantiates SettingsPanel.tscn and calls build() once.

## [button label, Settings.links key]
const LINKS: Array = [
	["Join the Discord", "discord"],
	["Send feedback",    "feedback"],
	["Privacy policy",   "privacy"],
]
const ROW_H := 64.0
const PAD_X := 24.0

var _sound_slider:   HSlider
var _music_slider:   HSlider
var _haptics_toggle: CheckButton
var _version_lbl:    Label
var _link_btns:      Dictionary = {}

var _width: float

# ── Setup ────────────────────────────────────────────────────────────────────

func build(screen: Vector2, bottom_inset: float) -> void:
	_width = screen.x
	var content := UIKit.build_panel_frame(self, screen, "⚙  SETTINGS", UIKit.C_GOLD, bottom_inset)
	var y := 16.0

	y = _add_heading(content, "AUDIO", y)
	_sound_slider = _add_slider(content, "Sound effects", y)
	_sound_slider.value_changed.connect(func(v: float): Settings.set_value("sound_volume", int(v)))
	y += ROW_H
	_music_slider = _add_slider(content, "Music", y)
	_music_slider.value_changed.connect(func(v: float): Settings.set_value("music_volume", int(v)))
	y += ROW_H
	_haptics_toggle = CheckButton.new()
	_haptics_toggle.text = "Vibration"
	_haptics_toggle.position = Vector2(PAD_X, y)
	_haptics_toggle.size = Vector2(_width - PAD_X * 2, 48)
	_haptics_toggle.add_theme_font_size_override("font_size", 20)
	_haptics_toggle.toggled.connect(func(on: bool): Settings.set_value("haptics", on))
	content.add_child(_haptics_toggle)
	y += ROW_H + 8

	y = _add_heading(content, "COMMUNITY", y)
	for link: Array in LINKS:
		var url: String = Settings.links.get(link[1], "")
		var btn := UIKit.button(link[0], 20, UIKit.C_GOLD)
		btn.position = Vector2(PAD_X, y)
		btn.size = Vector2(_width - PAD_X * 2, 52)
		if url == "":
			btn.text = "%s — coming soon" % link[0]
			btn.disabled = true
		else:
			btn.pressed.connect(func(): _open_link(url, btn))
		content.add_child(btn)
		_link_btns[link[1]] = btn
		y += ROW_H
	y += 8

	y = _add_heading(content, "ABOUT", y)
	_version_lbl = UIKit.label("Version %s" % version_string(), 20)
	_version_lbl.position = Vector2(PAD_X, y)
	content.add_child(_version_lbl)
	y += 36
	var credits := UIKit.label("Made by Ronan Frew\nFont: Rajdhani (SIL Open Font License)", 16, UIKit.C_DIM)
	credits.position = Vector2(PAD_X, y)
	content.add_child(credits)

	refresh()

## Shows the current saved values without re-saving them.
func refresh() -> void:
	_sound_slider.set_value_no_signal(Settings.sound_volume())
	_music_slider.set_value_no_signal(Settings.music_volume())
	_haptics_toggle.set_pressed_no_signal(Settings.haptics_enabled())

static func version_string() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))

# ── Helpers ──────────────────────────────────────────────────────────────────

func _add_heading(parent: Control, text: String, y: float) -> float:
	var lbl := UIKit.label(text, 15, UIKit.C_DIM)
	lbl.position = Vector2(PAD_X, y)
	parent.add_child(lbl)
	return y + 30

func _add_slider(parent: Control, text: String, y: float) -> HSlider:
	var lbl := UIKit.label(text, 20)
	lbl.position = Vector2(PAD_X, y + 8)
	parent.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.position = Vector2(_width * 0.42, y + 12)
	slider.size = Vector2(_width * 0.58 - PAD_X, 32)
	parent.add_child(slider)
	return slider

## Opens a community link. If the device can't open it, the button shows the
## URL so the player can copy it instead.
func _open_link(url: String, btn: Button, opener: Callable = Callable(OS, "shell_open")) -> void:
	if opener.call(url) != OK:
		btn.text = url
```

- [ ] **Step 6: Hook the screen into Main.gd**

In `scenes/main/Main.gd`:

1. Next to the other panel variables (after `var _stats_panel: CanvasLayer`), add:

```gdscript
var _settings_panel: SettingsPanel
```

2. Near the top-level constants (after `const SCREEN_W     := 720`), add:

```gdscript
const SETTINGS_PANEL_SCENE := preload("res://scenes/ui/SettingsPanel.tscn")
```

3. In `_ready()`, directly after `_build_stats_panel()`, add:

```gdscript
	_build_settings_panel()
```

4. In `_close_all_panels()`, after `_stats_panel.visible           = false`, add:

```gdscript
	_settings_panel.visible        = false
```

5. In the MORE menu `sections`, in the `"ITEMS & MORE"` list, after the `"STATS"` entry, add:

```gdscript
			["SETTINGS",   "⚙",  _on_menu_settings,         Callable(), "res://assets/imported/Settings Icon.png"],
```

6. Directly after `func _on_menu_stats()` (and its body), add:

```gdscript
func _build_settings_panel() -> void:
	_settings_panel = SETTINGS_PANEL_SCENE.instantiate()
	add_child(_settings_panel)
	_settings_panel.build(Vector2(SCREEN_W, SCREEN_H), BOTTOM_BAR_H)

func _on_menu_settings() -> void:
	_close_all_panels()
	_settings_panel.refresh()
	_settings_panel.visible = true
```

- [ ] **Step 7: Refresh the class cache and run the tests to verify they pass**

Run: `$GODOT_IMPORT` then `$GODOT_TEST`
Expected: `43 passed, 0 failed`, exit code 0.

- [ ] **Step 8: Add the progress log entry**

At the top of `docs/progress_log.md` (below the `# Project Contractor — Progress Log` title), add a new session entry. Use the next session number after the newest existing one and today's date:

```markdown
## Session <N> — <YYYY-MM-DD>

### Completed
- **Beta-ready Plan 1 (settings foundations)**: `Settings` autoload storing sound, music and haptics in `user://settings.cfg` (separate from the save; bad values fall back to defaults; one write per frame). New `SFX` / `Music` audio buses follow the volume settings. `UIKit` holds the palette and shared panel/label/button helpers (Main.gd palette constants alias it). New Settings screen (`scenes/ui/SettingsPanel.*`) in the MORE menu: volume sliders, vibration toggle, community links ("coming soon" until URLs exist), version 0.1.0 and credits.

### Next Step
- Beta-ready Plan 2: audio and game feel (`AudioManager`, SFX hooks, haptics, particles).
```

- [ ] **Step 9: Commit**

```bash
git add scenes/ui/SettingsPanel.tscn scenes/ui/SettingsPanel.gd scenes/ui/SettingsPanel.gd.uid scenes/main/Main.gd project.godot export_presets.cfg tests/test_runner.gd docs/progress_log.md
git commit -m "Add the Settings screen

A new scene-based Settings screen in the MORE menu: sound and music
sliders, a vibration toggle, community links (shown as coming soon
until their URLs exist, and falling back to showing the URL if the
device can't open it), and the version (now 0.1.0) with credits.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

- [ ] **Step 10: Manual check on device (Ronan)**

Export a debug APK and on the S24 confirm: SETTINGS appears in the MORE menu; the screen fills the display; sliders and the toggle respond and are remembered after restarting the app; community buttons read "coming soon".
