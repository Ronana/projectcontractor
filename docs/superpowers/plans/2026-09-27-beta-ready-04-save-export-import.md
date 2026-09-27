# Beta-Ready Plan 4: Save Export / Import — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let players back up their progress as a text code and restore it (or move it to a new phone), from the Settings screen, with old saves guaranteed to keep loading.

**Architecture:** `SaveManager` gains `export_code()` and `import_code()`. A code is `"PC1:" + base64(gzip(JSON envelope))`, and the envelope holds the save version, a SHA-256 checksum and the save JSON. Import validates everything before touching anything, then writes through the existing crash-safe save path, so the previous save becomes `save.bak.json`. `save_game()` is split into `_build_save_data()` and `_write_save()` so export and import reuse them. The Settings screen gets a scrollable body and a SAVE BACKUP section (export, copy, paste, two-tap import). Fixture saves from the real older formats (git history) pin that old saves still load.

**Tech Stack:** Godot 4.7.2, GDScript, `Marshalls` (base64), `PackedByteArray.compress/decompress_dynamic` (gzip), `String.sha256_text()`, `DisplayServer.clipboard_*`, headless test runner `tests/test_runner.gd`.

**Spec:** `docs/superpowers/specs/2026-09-27-beta-ready-milestone-design.md` (sections 3.4, 4, 5; Settings screen from 3.1). Plan index: `docs/superpowers/plans/2026-09-27-beta-ready-index.md`. Builds on Plan 1 (`SettingsPanel`, `UIKit`) and Plan 2 (branch base).

## Global Constraints

- Engine: Godot 4.7.2; Android portrait 720 px wide, height `SCREEN_H`, UI scale `UI_SCALE` (≈1.5 on the S24).
- Code format: `"PC1:" + base64(gzip(JSON {"v": <save version>, "sum": <sha256 of save JSON>, "save": <save JSON string>}))`. Current save version is `4`.
- **An invalid code never modifies the current save or progress**; the player gets a clear message (spec §4).
- A successful import writes through the normal save path, so `save.bak.json` holds the progress that was replaced.
- The import sets `last_saved_timestamp` to now, so imported codes never grant offline earnings for the time since export.
- Import needs a second tap to confirm (no modal dialogs in this UI).
- Style: typed vars, aligned `=`, `# ──` section headers, `##` doc comments, tabs.
- Test-first in `tests/test_runner.gd`; the full suite passes (and prints no `SCRIPT ERROR`) before each commit.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Commands (from the repo root in WSL, always wrapped in `timeout`):
  - `$GODOT_TEST` = `timeout 240 "/mnt/f/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe" --headless --path . -s res://tests/test_runner.gd` (exit 0 = pass)
- The Godot editor may be open: tell Ronan to choose **Reload** after changes.

## Review Focus

1. **A code pasted from a chat app or email** often gains spaces, line breaks or leading/trailing whitespace: it must still import. Pinned in Task 2 (`test_import_accepts_whitespace_and_line_breaks`).
2. **Importing the same old code again and again** to farm offline earnings for the time since it was exported: no offline credit is given. Pinned in Task 2 (`test_import_gives_no_offline_credit`).
3. **A code made by a newer game version** (a friend on an update you don't have yet): refused with its own message, current save untouched. Pinned in Task 2 (`test_import_refuses_codes_from_newer_versions`) and Task 3 (`test_settings_import_bad_code_shows_message`).
4. **An accidental tap on Import** wiping progress: a second tap is required, and the replaced progress is kept as `save.bak.json`. Pinned in Task 2 (`test_import_keeps_previous_save_as_backup`) and Task 3 (`test_settings_import_needs_confirmation_and_restarts`).
5. **A huge or hostile paste** (megabytes of text, or a small code that inflates to gigabytes): rejected quickly without running out of memory. Input is capped at 2,000,000 characters and decompression at 16 MB. Pinned in Task 2 (`test_import_rejects_oversized_codes`).

## Branch

Create `feat/save-export-import` from `feat/audio-and-feel`:

```bash
git checkout -b feat/save-export-import feat/audio-and-feel
```

## File Structure

| File | Status | Responsibility |
|---|---|---|
| `tests/fixtures/save_v3.json` | Create | A version-3 save in the original format (first commit) |
| `tests/fixtures/save_v4_early.json` | Create | An early version-4 save with pre-utility-system fields |
| `scripts/autoload/SaveManager.gd` | Modify | `_build_save_data()`, `_write_save()`, `export_code()`, `import_code()`, `_decode_code()` |
| `scenes/ui/SettingsPanel.gd` | Modify (full rewrite shown) | Scrollable body; SAVE BACKUP section |
| `scenes/main/Main.gd` | Modify | Reload the scene after a successful import |
| `tests/test_runner.gd` | Modify | Fixture, code and Settings tests |
| `docs/progress_log.md` | Modify | Session entry |

(`tests/*` is already excluded from export, so the fixtures never ship.)

---

### Task 1: Old save formats keep loading

This pins existing behaviour before `SaveManager` is refactored, so these tests are expected to **pass immediately**. They are a safety net, not a new feature. If either fails, stop: that is a real migration bug to fix first under superpowers:systematic-debugging.

**Files:**
- Create: `tests/fixtures/save_v3.json`, `tests/fixtures/save_v4_early.json`
- Test: `tests/test_runner.gd`

**Interfaces:**
- Consumes: `SaveManager.load_game()`, `SaveManager.save_path` (existing).
- Produces: test helper `func _load_fixture(file_name: String) -> void` in `tests/test_runner.gd`.

- [ ] **Step 1: Create the version-3 fixture**

Create `tests/fixtures/save_v3.json`. Its fields are exactly those the first commit's `save_game()` wrote, with the old shapes: nodes stored as one dict per location, crew without `location_id`, and a building without `stage_started`/`stage_progress`.

```json
{
	"version": 3,
	"cash": 1234,
	"gems": 7,
	"materials": {"timber": 50, "stone": 12},
	"crew": [{"id": "old_bob", "display_name": "Old Bob", "level": 2, "material_type": "timber", "base_speed_bonus": 0.5}],
	"current_building": {"tier_id": "shed", "stage_index": 1, "build_started_at": 1700000000.0, "gem_skips_used": 0},
	"skyline": ["shed"],
	"player_level": 3,
	"player_xp": 12.5,
	"active_location_id": "lumber_yard",
	"location_nodes": {"lumber_yard": {"node_id": "sapling", "hp": 7.0}},
	"upgrades": {"sharper_tools": 1},
	"last_saved_timestamp": 1700000000.0
}
```

- [ ] **Step 2: Create the early version-4 fixture**

Create `tests/fixtures/save_v4_early.json`. It uses the early version-4 fields plus the pre-utility-system `blast_cap_count` / `blasting_cap_cooldown_until`, and lacks every field added later.

```json
{
	"version": 4,
	"cash": 5000,
	"gems": 40,
	"materials": {"timber": 300, "stone": 150, "lumber": 20},
	"crew": [{"id": "granite_pete", "display_name": "Granite Pete", "level": 4, "material_type": "stone", "base_speed_bonus": 1.0}],
	"current_building": {"tier_id": "single_house", "stage_index": 0, "stage_progress": 0.0, "stage_started": false, "build_started_at": 1700000000.0, "gem_skips_used": 0},
	"skyline": ["shed", "shed"],
	"player_level": 6,
	"player_xp": 40.0,
	"active_location_id": "stone_quarry",
	"location_nodes": {"lumber_yard": [{"node_id": "pine_log", "hp": 25.0}], "stone_quarry": [{"node_id": "pebble", "hp": 9.0}]},
	"upgrades": {"sharper_tools": 3},
	"reputation_points": 5,
	"contract_count": 1,
	"portfolio": [],
	"artifacts": {"site_reputation": 2},
	"last_saved_timestamp": 1700000000.0,
	"pinned_shortcuts": ["build", "crew", "craft", "sell"],
	"blast_cap_count": 150,
	"blasting_cap_cooldown_until": 1700000500.0
}
```

- [ ] **Step 3: Write the tests**

In `tests/test_runner.gd`, add this section immediately above `# ── Exported builds`:

```gdscript
# ── Old save formats ────────────────────────────────────────────────────────

## Loads a fixture save from tests/fixtures/ as if it were the player's save.
func _load_fixture(file_name: String) -> void:
	DirAccess.copy_absolute("res://tests/fixtures/" + file_name, TEST_SAVE)
	SM.load_game()

func test_version_3_save_still_loads() -> void:
	_load_fixture("save_v3.json")
	_expect_eq(GS.cash, 1234, "cash")
	_expect_eq(GS.materials.get("timber"), 50, "materials load as ints")
	_expect_eq(GS.skyline, ["shed"], "skyline")
	_expect_eq(GS.player_level, 3, "player level")
	_expect_eq(GS.upgrades.get("sharper_tools"), 1, "upgrades load as ints")
	var bob: Dictionary = GS.crew[0] if not GS.crew.is_empty() else {}
	_expect_eq(bob.get("location_id"), "lumber_yard", "crew gets a location from its material")
	_expect_eq(bob.get("level"), 2, "crew level is an int")
	_expect_eq(GS.current_building.get("stage_started"), false, "building gains stage_started")
	_expect_eq(GS.current_building.get("stage_progress"), 0.0, "building gains stage_progress")
	var lumber: Variant = GS.location_nodes.get("lumber_yard")
	_expect(lumber is Array and not lumber.is_empty() and lumber[0].get("node_id") == "sapling",
		"single-dict nodes migrate to an array (got %s)" % str(lumber))
	for loc: String in BD.LOCATION_ORDER:
		_expect(GS.location_nodes.has(loc), "%s gets default nodes" % loc)

func test_early_version_4_save_still_loads() -> void:
	_load_fixture("save_v4_early.json")
	_expect_eq(GS.cash, 5000, "cash")
	_expect_eq(GS.reputation_points, 5, "reputation points")
	_expect_eq(GS.artifacts.get("site_reputation"), 2, "artifacts load as ints")
	_expect_eq(GS.utility_counts.get("blast_cap"), 150, "old blast_cap_count carries over")
	_expect_eq(GS.utility_recharge_at.get("blast_cap"), 1700000500.0, "old blast cap cooldown carries over")
	_expect_eq(GS.utility_counts.get("det_chord"), 5, "utilities added later get their defaults")
	_expect_eq(GS.trade_show_state.get("claimed_rewards"), [0, 0, 0], "trade show state defaults")
	_expect_eq(GS.privacy_agreed, false, "consent defaults to not given")
	_expect_eq(GS.active_node_count, 1, "node count derived from upgrades")
```

- [ ] **Step 4: Run the tests (expected to pass immediately)**

Run: `$GODOT_TEST`
Expected: `65 passed, 0 failed` (63 + 2), exit 0, no `SCRIPT ERROR`. These pin current behaviour; if one fails, the old format has broken, and that is a real bug.

- [ ] **Step 5: Commit**

```bash
git add tests/fixtures tests/test_runner.gd
git commit -m "Pin that version-3 and early version-4 saves still load

Fixture saves reproduce the real older formats from git history
(single-dict nodes, crew without location_id, pre-utility-system blast
cap fields) so the save refactor and future changes can't silently
break players' old saves.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2: Export and import save codes

**Files:**
- Modify: `scripts/autoload/SaveManager.gd` (`save_game()` lines ~27–123)
- Test: `tests/test_runner.gd`

**Interfaces:**
- Consumes: existing `SaveManager.save_game()`, `load_game()`, `save_path`, `_backup_path()`.
- Produces (on `SaveManager`):
  - `const CODE_PREFIX := "PC1:"`, `const SAVE_VERSION := 4`, `const MAX_CODE_CHARS := 2_000_000`, `const MAX_UNPACKED_BYTES := 16 * 1024 * 1024`
  - `func export_code() -> String`
  - `func import_code(code: String) -> Error`, which returns `OK`, `ERR_INVALID_DATA` (not a save code), `ERR_FILE_CORRUPT` (damaged), `ERR_FILE_UNRECOGNIZED` (newer game version) or `ERR_CANT_CREATE` (write failed)
  - `func _build_save_data() -> Dictionary`, `func _write_save(data: Dictionary) -> bool`, `func _decode_code(code: String) -> Dictionary` (`{"save": Dictionary}` or `{"error": Error}`)

- [ ] **Step 1: Write the failing tests**

Add this section above `# ── Exported builds` in `tests/test_runner.gd`:

```gdscript
# ── Save codes ──────────────────────────────────────────────────────────────

## The whole saved state as plain data, without the timestamp (which a save
## or import always refreshes).
func _saved_state() -> Dictionary:
	var d: Dictionary = JSON.parse_string(JSON.stringify(SM._build_save_data()))
	d.erase("last_saved_timestamp")
	return d

## Some non-default progress to round-trip.
func _make_progress() -> void:
	GS.cash = 12345
	GS.gems = 67
	GS.materials = {"timber": 400, "glass": 9}
	GS.skyline = ["shed", "single_house"]
	GS.blueprints = {"bp_shed": {"level": 2, "fragments": 3}}
	GS.artifacts = {"experienced_crew": 1}
	SM.save_game()
	SM.load_game()  # normalise through the loader so before/after compare fairly

func test_export_import_round_trip() -> void:
	_make_progress()
	var before := _saved_state()
	var code: String = SM.export_code()
	_expect(code.begins_with("PC1:"), "code has the PC1 prefix")
	GS.cash = 1
	GS.skyline = []
	GS.blueprints = {}
	_expect_eq(SM.import_code(code), OK, "import succeeds")
	_expect_eq(_saved_state(), before, "import restores identical progress")

func test_import_keeps_previous_save_as_backup() -> void:
	_make_progress()
	var code: String = SM.export_code()
	GS.cash = 999
	SM.save_game()
	_expect_eq(SM.import_code(code), OK, "import succeeds")
	_expect_eq(int(_read_json(TEST_BAK).get("cash", -1)), 999, "replaced progress kept in save.bak.json")
	_expect_eq(GS.cash, 12345, "imported progress is live")

func test_import_rejects_bad_codes_without_touching_save() -> void:
	_make_progress()
	var good: String = SM.export_code()
	var mid := good.length() / 2
	var flipped := good.substr(0, mid) + ("A" if good[mid] != "A" else "B") + good.substr(mid + 1)
	var not_gzip := "PC1:" + Marshalls.raw_to_base64("not gzip data".to_utf8_buffer())
	var bad := ["", "hello", "PC1:", "PC1:!!!not base64!!!", not_gzip, good.substr(0, mid), flipped]
	var file_before := FileAccess.get_file_as_string(TEST_SAVE)
	for code: String in bad:
		var err: Error = SM.import_code(code)
		_expect(err != OK, "rejected: %s…" % code.left(24))
	_expect_eq(GS.cash, 12345, "progress untouched")
	_expect_eq(FileAccess.get_file_as_string(TEST_SAVE), file_before, "save file untouched")

func test_import_accepts_whitespace_and_line_breaks() -> void:
	_make_progress()
	var code: String = SM.export_code()
	var wrapped := "  \n"
	for i in range(0, code.length(), 60):
		wrapped += code.substr(i, 60) + "\r\n "
	GS.cash = 1
	_expect_eq(SM.import_code(wrapped + "\t "), OK, "wrapped, padded code imports")
	_expect_eq(GS.cash, 12345, "progress restored")

func test_import_refuses_codes_from_newer_versions() -> void:
	_make_progress()
	var save_json := JSON.stringify(SM._build_save_data())
	var envelope := JSON.stringify({"v": 99, "sum": save_json.sha256_text(), "save": save_json})
	var code := "PC1:" + Marshalls.raw_to_base64(envelope.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	GS.cash = 777
	_expect_eq(SM.import_code(code), ERR_FILE_UNRECOGNIZED, "newer version refused")
	_expect_eq(GS.cash, 777, "progress untouched")

func test_import_gives_no_offline_credit() -> void:
	_make_progress()
	GS.last_saved_timestamp = _now() - 3 * 86400.0  # exported three days ago
	var code: String = SM.export_code()
	_expect_eq(SM.import_code(code), OK, "import succeeds")
	_expect(absf(GS.last_saved_timestamp - _now()) < 5.0,
		"imported save is stamped now, not 3 days ago (offset %.0f s)" % (_now() - GS.last_saved_timestamp))

func test_import_rejects_oversized_codes() -> void:
	GS.cash = 555
	var huge := "PC1:" + "A".repeat(SM.MAX_CODE_CHARS)
	_expect_eq(SM.import_code(huge), ERR_INVALID_DATA, "oversized paste refused")
	_expect_eq(GS.cash, 555, "progress untouched")
```

- [ ] **Step 2: Run the tests to verify they fail**

Run: `$GODOT_TEST`
Expected: the 7 new tests FAIL with `test aborted before making any assertion` (nonexistent `_build_save_data` / `export_code` / `import_code` / `MAX_CODE_CHARS`); the other 65 pass; non-zero exit.

- [ ] **Step 3: Split `save_game()` into build + write**

In `scripts/autoload/SaveManager.gd`, replace the start of `save_game()`:

```gdscript
func save_game() -> void:
	var now := Time.get_unix_time_from_system()
	GameState.last_saved_timestamp = now

	var data := {
		"version":               4,
```

with:

```gdscript
func save_game() -> void:
	GameState.last_saved_timestamp = Time.get_unix_time_from_system()
	_write_save(_build_save_data())

## Everything a save holds, built from the current GameState.
func _build_save_data() -> Dictionary:
	return {
		"version":               SAVE_VERSION,
```

In the same dictionary, replace:

```gdscript
		"last_saved_timestamp":  now,
```

with:

```gdscript
		"last_saved_timestamp":  GameState.last_saved_timestamp,
```

Then replace the end of the dictionary and the write code that follows it:

```gdscript
		"privacy_agreed":        GameState.privacy_agreed,
	}

	# Write the new save to a temp file first, then swap it in. If the app is
	# killed mid-write only the temp file is damaged; the previous save moves
	# to the backup slot so there is always one complete save to fall back on.
	var tmp_path := save_path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if not file:
		push_error("SaveManager: could not open '%s' for writing (error %d)" \
			% [tmp_path, FileAccess.get_open_error()])
		return
	var written := file.store_string(JSON.stringify(data, "\t"))
	file.close()
	if not written:
		push_error("SaveManager: failed writing '%s' -- keeping previous save." % tmp_path)
		DirAccess.remove_absolute(tmp_path)
		return
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(_backup_path())
		DirAccess.rename_absolute(save_path, _backup_path())
	var err := DirAccess.rename_absolute(tmp_path, save_path)
	if err != OK:
		push_error("SaveManager: could not move '%s' into place (error %d)" % [tmp_path, err])
```

with:

```gdscript
		"privacy_agreed":        GameState.privacy_agreed,
	}

## Writes `data` as the save. The new save goes to a temp file first, then is
## swapped in: if the app is killed mid-write only the temp file is damaged,
## and the previous save moves to the backup slot, so there is always one
## complete save to fall back on. Returns false if nothing was written.
func _write_save(data: Dictionary) -> bool:
	var tmp_path := save_path + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if not file:
		push_error("SaveManager: could not open '%s' for writing (error %d)" \
			% [tmp_path, FileAccess.get_open_error()])
		return false
	var written := file.store_string(JSON.stringify(data, "\t"))
	file.close()
	if not written:
		push_error("SaveManager: failed writing '%s' -- keeping previous save." % tmp_path)
		DirAccess.remove_absolute(tmp_path)
		return false
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(_backup_path())
		DirAccess.rename_absolute(save_path, _backup_path())
	var err := DirAccess.rename_absolute(tmp_path, save_path)
	if err != OK:
		push_error("SaveManager: could not move '%s' into place (error %d)" % [tmp_path, err])
		return false
	return true
```

Add these constants directly under `const AUTOSAVE_INTERVAL := 30.0`:

```gdscript
const SAVE_VERSION := 4

## Save codes: "PC1:" + base64(gzip(JSON {"v", "sum", "save"})).
const CODE_PREFIX        := "PC1:"
const MAX_CODE_CHARS     := 2_000_000         # refuse absurd pastes before decoding
const MAX_UNPACKED_BYTES := 16 * 1024 * 1024  # and codes that inflate beyond any real save
```

- [ ] **Step 4: Add export and import**

Add this section to `scripts/autoload/SaveManager.gd` directly above `func _backup_path() -> String:`:

```gdscript
# ── Save codes (export / import) ─────────────────────────────────────────────

## The whole save as a text code the player can copy somewhere safe or move
## to another device. The code carries the save version and a checksum.
func export_code() -> String:
	var save_json := JSON.stringify(_build_save_data())
	var envelope  := JSON.stringify({"v": SAVE_VERSION, "sum": save_json.sha256_text(), "save": save_json})
	var packed    := envelope.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	return CODE_PREFIX + Marshalls.raw_to_base64(packed)

## Replaces the current progress with the save in `code`; the replaced
## progress becomes the backup save. Whitespace and line breaks in the code
## are ignored. The imported save is stamped with the current time, so it
## never earns offline progress for the time since it was exported.
## Returns OK, or ERR_INVALID_DATA (not a save code), ERR_FILE_CORRUPT
## (damaged code), ERR_FILE_UNRECOGNIZED (from a newer game version) or
## ERR_CANT_CREATE (could not write). On any error nothing is changed.
func import_code(code: String) -> Error:
	var decoded := _decode_code(code)
	if decoded.has("error"):
		return decoded["error"]
	var save: Dictionary = decoded["save"]
	save_game()  # the backup slot must hold the progress being replaced
	save["last_saved_timestamp"] = Time.get_unix_time_from_system()
	if not _write_save(save):
		return ERR_CANT_CREATE
	load_game()
	return OK

## {"save": Dictionary} for a valid code, else {"error": Error}.
func _decode_code(code: String) -> Dictionary:
	for ws: String in [" ", "\t", "\n", "\r"]:
		code = code.replace(ws, "")
	if code.length() > MAX_CODE_CHARS or not code.begins_with(CODE_PREFIX):
		return {"error": ERR_INVALID_DATA}
	var b64 := code.substr(CODE_PREFIX.length())
	var b64_re := RegEx.create_from_string("^[A-Za-z0-9+/]+={0,2}$")
	if b64.length() % 4 != 0 or b64_re.search(b64) == null:
		return {"error": ERR_INVALID_DATA}
	var unpacked := Marshalls.base64_to_raw(b64).decompress_dynamic(MAX_UNPACKED_BYTES, FileAccess.COMPRESSION_GZIP)
	if unpacked.is_empty():
		return {"error": ERR_FILE_CORRUPT}
	var envelope: Variant = JSON.parse_string(unpacked.get_string_from_utf8())
	if not envelope is Dictionary or not (envelope as Dictionary).get("save") is String:
		return {"error": ERR_FILE_CORRUPT}
	var env: Dictionary = envelope
	if int(env.get("v", 0)) > SAVE_VERSION:
		return {"error": ERR_FILE_UNRECOGNIZED}
	var save_json: String = env["save"]
	if save_json.sha256_text() != str(env.get("sum", "")):
		return {"error": ERR_FILE_CORRUPT}
	var save: Variant = JSON.parse_string(save_json)
	if not save is Dictionary:
		return {"error": ERR_FILE_CORRUPT}
	return {"save": save}
```

- [ ] **Step 5: Run the tests to verify they pass**

Run: `$GODOT_TEST`
Expected: `72 passed, 0 failed`, exit 0, no `SCRIPT ERROR` lines. (Engine `ERROR:` lines from decompressing deliberately broken codes are acceptable; `SCRIPT ERROR` lines are not.)

- [ ] **Step 6: Commit**

```bash
git add scripts/autoload/SaveManager.gd tests/test_runner.gd
git commit -m "Add save export and import codes

export_code() packs the save into a PC1 text code (gzip + base64) with
the save version and a SHA-256 checksum. import_code() validates the
whole code first (prefix, base64, size caps, checksum, version) and
only then writes it through the crash-safe save path, so the replaced
progress becomes save.bak.json. Pasted whitespace is ignored, codes
from newer versions are refused, and imports never earn offline
progress. save_game() is split into _build_save_data() and _write_save().

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3: SAVE BACKUP section on the Settings screen

**Files:**
- Modify: `scenes/ui/SettingsPanel.gd` (full replacement below)
- Modify: `scenes/main/Main.gd` (`_build_settings_panel()`; new `_restart_after_import()`)
- Modify: `docs/progress_log.md`
- Test: `tests/test_runner.gd`

**Interfaces:**
- Consumes: `SaveManager.export_code()`, `SaveManager.import_code(code) -> Error` and its error codes (Task 2); `UIKit.build_panel_frame/label/button/slider` (Plan 1); `Settings` (Plan 1).
- Produces (on `SettingsPanel`): `var on_imported: Callable` (called after a successful import); `const IMPORT_CONFIRM_MS := 5000`; `const IMPORT_ERRORS: Dictionary`; members tests use: `_code_box: TextEdit`, `_import_btn: Button`, `_save_status: Label`, `func _on_export_pressed() -> void`, `func _on_import_pressed() -> void`; nodes `Content/Scroll` (`ScrollContainer`) and `Content/Scroll/Body` (`Control`). In `Main.gd`: `func _restart_after_import() -> void`.

- [ ] **Step 1: Write the failing tests**

Add this section above `# ── Exported builds` in `tests/test_runner.gd`:

```gdscript
# ── Settings: save backup ───────────────────────────────────────────────────

func test_settings_export_shows_code() -> void:
	var p = _main._settings_panel
	p._on_export_pressed()
	_expect(p._code_box.text.begins_with("PC1:"), "export puts the code in the box")
	_expect("copied" in p._save_status.text.to_lower(), "status says it was copied (got %s)" % p._save_status.text)

func test_settings_import_needs_confirmation_and_restarts() -> void:
	var p = _main._settings_panel
	var restarts: Array = []
	var old_cb: Callable = p.on_imported
	p.on_imported = func() -> void: restarts.append(true)
	GS.cash = 4242
	p._code_box.text = SM.export_code()
	GS.cash = 1
	p._on_import_pressed()
	_expect(restarts.is_empty() and GS.cash == 1, "first tap only asks for confirmation")
	_expect("again" in p._import_btn.text.to_lower(), "button asks for a second tap (got %s)" % p._import_btn.text)
	p._on_import_pressed()
	_expect_eq(restarts.size(), 1, "second tap imports and restarts")
	_expect_eq(GS.cash, 4242, "imported progress is live")
	p.on_imported = old_cb

func test_settings_import_bad_code_shows_message() -> void:
	var p = _main._settings_panel
	var restarts: Array = []
	var old_cb: Callable = p.on_imported
	p.on_imported = func() -> void: restarts.append(true)
	p._code_box.text = "definitely not a save code"
	p._on_import_pressed()
	p._on_import_pressed()
	_expect(restarts.is_empty(), "no restart for a bad code")
	_expect_eq(p._save_status.text, p.IMPORT_ERRORS[ERR_INVALID_DATA], "clear message for a bad code")
	p.on_imported = old_cb

func test_settings_content_scrolls() -> void:
	var p = load("res://scenes/ui/SettingsPanel.tscn").instantiate()
	root.add_child(p)
	p.build(Vector2(720, 1280), 150.0, 1.5)
	var content: Control = p.get_node("Content")
	var scroll: ScrollContainer = p.get_node("Content/Scroll")
	var body: Control = p.get_node("Content/Scroll/Body")
	_expect_eq(scroll.size, content.size, "scroll area fills the content area")
	_expect(body.custom_minimum_size.y > scroll.size.y,
		"at 1.5× on a 1280 screen the settings are taller than the view, so they scroll (%.0f vs %.0f)"
		% [body.custom_minimum_size.y, scroll.size.y])
	_expect(p._credits_lbl.position.y < body.custom_minimum_size.y, "last item inside the scrollable body")
	p.free()
```

- [ ] **Step 2: Run the tests to verify they fail**

Run: `$GODOT_TEST`
Expected: the 4 new tests FAIL (aborted on nonexistent `_on_export_pressed` / `on_imported` / `Content/Scroll`); the other 72 pass; non-zero exit.

- [ ] **Step 3: Replace SettingsPanel.gd**

Replace the entire contents of `scenes/ui/SettingsPanel.gd` with:

```gdscript
class_name SettingsPanel
extends CanvasLayer
## Settings screen: sound, music and haptics, community links, save backup,
## version and credits. Main.gd instantiates SettingsPanel.tscn and calls
## build() once. The content scrolls, since it outgrows short screens at
## phone UI scale.

## [button label, Settings.links key]
const LINKS: Array = [
	["Join the Discord", "discord"],
	["Send feedback",    "feedback"],
	["Privacy policy",   "privacy"],
]
const ROW_H := 64.0
const PAD_X := 24.0
## Import needs a second tap within this window.
const IMPORT_CONFIRM_MS := 5000
## Player-facing messages for SaveManager.import_code() errors.
const IMPORT_ERRORS: Dictionary = {
	ERR_INVALID_DATA:      "That isn't a valid save code.",
	ERR_FILE_CORRUPT:      "That save code is damaged. Copy it again from where you saved it.",
	ERR_FILE_UNRECOGNIZED: "That code comes from a newer version of the game. Update first, then import.",
	ERR_CANT_CREATE:       "Couldn't write the save. Check your storage and try again.",
}

## Called after a successful import. Main.gd sets it to reload the game.
var on_imported: Callable = func() -> void: pass

var _sound_slider:   HSlider
var _music_slider:   HSlider
var _haptics_toggle: CheckButton
var _version_lbl:    Label
var _credits_lbl:    Label
var _link_btns:      Dictionary = {}
var _code_box:       TextEdit
var _import_btn:     Button
var _save_status:    Label

var _width: float
var _scale: float = 1.0
var _import_armed_at := -1

# ── Setup ────────────────────────────────────────────────────────────────────

## ui_scale is Main.UI_SCALE: fonts are scaled by Main's styling pass, and
## control heights and row spacing are scaled here so they stay thumb-sized.
func build(screen: Vector2, bottom_inset: float, ui_scale: float = 1.0) -> void:
	_width = screen.x
	_scale = ui_scale
	var content := UIKit.build_panel_frame(self, screen, "⚙  SETTINGS", UIKit.C_GOLD, bottom_inset)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size = content.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var body := Control.new()
	body.name = "Body"
	scroll.add_child(body)
	var y := 16.0 * _scale

	y = _add_heading(body, "AUDIO", y)
	_sound_slider = _add_slider(body, "Sound effects", y)
	_sound_slider.value_changed.connect(func(v: float): Settings.set_value("sound_volume", int(v)))
	y += ROW_H * _scale
	_music_slider = _add_slider(body, "Music", y)
	_music_slider.value_changed.connect(func(v: float): Settings.set_value("music_volume", int(v)))
	y += ROW_H * _scale
	_haptics_toggle = CheckButton.new()
	_haptics_toggle.text = "Vibration"
	_haptics_toggle.position = Vector2(PAD_X, y)
	_haptics_toggle.size = Vector2(_width - PAD_X * 2, 48 * _scale)
	_haptics_toggle.add_theme_font_size_override("font_size", 20)
	_haptics_toggle.toggled.connect(func(on: bool): Settings.set_value("haptics", on))
	body.add_child(_haptics_toggle)
	y += (ROW_H + 8) * _scale

	y = _add_heading(body, "COMMUNITY", y)
	for link: Array in LINKS:
		var url: String = Settings.links.get(link[1], "")
		var btn := UIKit.button(link[0], 20, UIKit.C_GOLD)
		btn.position = Vector2(PAD_X, y)
		btn.size = Vector2(_width - PAD_X * 2, 52 * _scale)
		if url == "":
			btn.text = "%s — coming soon" % link[0]
			btn.disabled = true
		else:
			btn.pressed.connect(func(): _open_link(url, btn))
		body.add_child(btn)
		_link_btns[link[1]] = btn
		y += ROW_H * _scale
	y += 8 * _scale

	y = _add_save_section(body, y)

	y = _add_heading(body, "ABOUT", y)
	_version_lbl = UIKit.label("Version %s" % version_string(), 20)
	_version_lbl.position = Vector2(PAD_X, y)
	body.add_child(_version_lbl)
	y += 38 * _scale
	_credits_lbl = UIKit.label("Made by Ronan Frew\nFont: Rajdhani (SIL Open Font License)", 16, UIKit.C_DIM)
	_credits_lbl.position = Vector2(PAD_X, y)
	body.add_child(_credits_lbl)
	y += 80 * _scale

	body.custom_minimum_size = Vector2(_width, y)
	refresh()

## Shows the current saved values without re-saving them.
func refresh() -> void:
	_sound_slider.set_value_no_signal(Settings.sound_volume())
	_music_slider.set_value_no_signal(Settings.music_volume())
	_haptics_toggle.set_pressed_no_signal(Settings.haptics_enabled())

static func version_string() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))

# ── Save backup ──────────────────────────────────────────────────────────────

func _add_save_section(parent: Control, y: float) -> float:
	y = _add_heading(parent, "SAVE BACKUP", y)
	var export_btn := UIKit.button("Export save code", 20, UIKit.C_GOLD)
	export_btn.position = Vector2(PAD_X, y)
	export_btn.size = Vector2(_width - PAD_X * 2, 52 * _scale)
	export_btn.pressed.connect(_on_export_pressed)
	parent.add_child(export_btn)
	y += ROW_H * _scale

	_code_box = TextEdit.new()
	_code_box.position = Vector2(PAD_X, y)
	_code_box.size = Vector2(_width - PAD_X * 2, 120 * _scale)
	_code_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_code_box.placeholder_text = "Your save code appears here. To restore a save, paste its code here and tap Import."
	_code_box.add_theme_font_size_override("font_size", 14)
	parent.add_child(_code_box)
	y += 128 * _scale

	var gap   := 8.0
	var btn_w := (_width - PAD_X * 2 - gap * 2) / 3.0
	var copy_btn := UIKit.button("Copy", 20)
	copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set(_code_box.text)
		_save_status.text = "Copied."
	)
	var paste_btn := UIKit.button("Paste", 20)
	paste_btn.pressed.connect(func(): _code_box.text = DisplayServer.clipboard_get())
	_import_btn = UIKit.button("Import", 20, UIKit.C_ALERT)
	_import_btn.pressed.connect(_on_import_pressed)
	for i in 3:
		var b: Button = [copy_btn, paste_btn, _import_btn][i]
		b.position = Vector2(PAD_X + i * (btn_w + gap), y)
		b.size = Vector2(btn_w, 52 * _scale)
		parent.add_child(b)
	y += ROW_H * _scale

	_save_status = UIKit.label("", 16, UIKit.C_DIM)
	_save_status.position = Vector2(PAD_X, y)
	_save_status.size = Vector2(_width - PAD_X * 2, 44 * _scale)
	_save_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(_save_status)
	return y + 56 * _scale

func _on_export_pressed() -> void:
	_code_box.text = SaveManager.export_code()
	DisplayServer.clipboard_set(_code_box.text)
	_save_status.text = "Save code copied. Keep it somewhere safe, like a note or an email to yourself."

## First tap arms the import and explains it; a second tap within
## IMPORT_CONFIRM_MS replaces the current progress.
func _on_import_pressed() -> void:
	var now := Time.get_ticks_msec()
	if _import_armed_at < 0 or now - _import_armed_at > IMPORT_CONFIRM_MS:
		_import_armed_at = now
		_import_btn.text = "Tap again"
		_save_status.text = "Importing replaces your current progress (it's kept as a backup). Tap again to confirm."
		return
	_import_armed_at = -1
	_import_btn.text = "Import"
	var err: Error = SaveManager.import_code(_code_box.text)
	if err == OK:
		_save_status.text = "Save imported. Reloading…"
		on_imported.call()
	else:
		_save_status.text = IMPORT_ERRORS.get(err, "Couldn't import that code.")

# ── Helpers ──────────────────────────────────────────────────────────────────

func _add_heading(parent: Control, text: String, y: float) -> float:
	var lbl := UIKit.label(text, 15, UIKit.C_DIM)
	lbl.position = Vector2(PAD_X, y)
	parent.add_child(lbl)
	return y + 30 * _scale

func _add_slider(parent: Control, text: String, y: float) -> HSlider:
	var lbl := UIKit.label(text, 20)
	lbl.position = Vector2(PAD_X, y + 8 * _scale)
	parent.add_child(lbl)
	var slider := UIKit.slider(_scale)
	slider.position = Vector2(_width * 0.42, y)
	slider.size = Vector2(_width * 0.58 - PAD_X, slider.custom_minimum_size.y)
	parent.add_child(slider)
	return slider

## Opens a community link. If the device can't open it, the button shows the
## URL so the player can copy it instead.
func _open_link(url: String, btn: Button, opener: Callable = Callable(OS, "shell_open")) -> void:
	if opener.call(url) != OK:
		btn.text = url
```

- [ ] **Step 4: Reload the game after an import**

In `scenes/main/Main.gd`, replace:

```gdscript
func _build_settings_panel() -> void:
	_settings_panel = SETTINGS_PANEL_SCENE.instantiate()
	add_child(_settings_panel)
	_settings_panel.build(Vector2(SCREEN_W, SCREEN_H), BOTTOM_BAR_H, UI_SCALE)
```

with:

```gdscript
func _build_settings_panel() -> void:
	_settings_panel = SETTINGS_PANEL_SCENE.instantiate()
	add_child(_settings_panel)
	_settings_panel.build(Vector2(SCREEN_W, SCREEN_H), BOTTOM_BAR_H, UI_SCALE)
	_settings_panel.on_imported = _restart_after_import

## After a save import every panel shows stale numbers, so rebuild the whole
## scene from the freshly loaded GameState.
func _restart_after_import() -> void:
	get_tree().reload_current_scene()
```

- [ ] **Step 5: Run the tests to verify they pass**

Run: `$GODOT_TEST`
Expected: `76 passed, 0 failed`, exit 0, no `SCRIPT ERROR` lines.

- [ ] **Step 6: Add the progress log entry**

In `docs/progress_log.md`, in the newest session entry (if the date is still 2026-09-27, Session 12; otherwise add a new session at the top), add this bullet at the end of **Completed**:

```markdown
- **Beta-ready Plan 4 (save export/import)**: Settings → SAVE BACKUP exports the whole save as a `PC1:` text code (gzip + base64, with save version and SHA-256 checksum) and copies it; Paste + two-tap Import restores one. Invalid, damaged, oversized or newer-version codes are refused with a clear message and change nothing; a successful import keeps the replaced progress as `save.bak.json`, gives no offline credit, and reloads the game. Settings content now scrolls. Fixture saves pin that version-3 and early version-4 saves still load. 76 tests.
```

- [ ] **Step 7: Commit**

```bash
git add scenes/ui/SettingsPanel.gd scenes/main/Main.gd tests/test_runner.gd docs/progress_log.md
git commit -m "Add save backup to the Settings screen

Export save code fills a box with the code and copies it; Paste and a
two-tap Import restore one, with a clear message for invalid, damaged
or newer-version codes, and the game reloads after a successful import.
The Settings content now scrolls, since it outgrows short screens at
phone UI scale.

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

- [ ] **Step 8: Manual check on device (Ronan)**

On the S24: Settings → SAVE BACKUP → Export save code; paste the code into a note app to confirm it copied. Play a little, then Paste the old code and tap Import twice; the game reloads with the older progress. Paste nonsense and tap Import twice; a clear message appears and nothing changes. Check the Settings screen scrolls to the ABOUT section.
