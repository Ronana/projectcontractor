extends SceneTree
## Headless regression tests for Project Contractor.
##
## Run from the project root:
##   godot --headless --path . -s res://tests/test_runner.gd
## Exit code 0 = all tests passed, 1 = at least one failure.
##
## The suite redirects SaveManager to its own file under user://test_run/
## before any autoload runs, so the player's real save is never read or written.
## Every test_* method starts from a fresh game state (see _fresh()).

const TEST_DIR  := "user://test_run"
const TEST_SAVE := TEST_DIR + "/save.json"
const TEST_BAK  := TEST_DIR + "/save.bak.json"
const TEST_BAD  := TEST_DIR + "/save.corrupt.json"
const TEST_SETTINGS := TEST_DIR + "/settings.cfg"

var GS: Node
var SM: Node
var BD: Node
var BPD: Node
var OPC: Node
var MM: Node
var ST: Node
var AM: Node
var _sfx_ids: Array = []  # sound effect ids played during the current test
var _main: Node

var _passed := 0
var _failed := 0
var _checks := 0
var _test_failed := false

# ── Runner ──────────────────────────────────────────────────────────────────

func _initialize() -> void:
	# Runs before the autoloads' _ready(), so SaveManager never opens the real save.
	GS  = root.get_node("GameState")
	SM  = root.get_node("SaveManager")
	BD  = root.get_node("BuildDatabase")
	BPD = root.get_node("BlueprintDatabase")
	OPC = root.get_node("OfflineProgressCalculator")
	MM  = root.get_node("MissionManager")
	ST  = root.get_node("Settings")
	ST.path = TEST_SETTINGS  # never touch the player's real settings
	AM  = root.get_node("AudioManager")
	AM.sfx_played.connect(func(id: String) -> void: _sfx_ids.append(id))
	SM.save_path = TEST_SAVE
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	_wipe_test_files()
	call_deferred("_run")

func _run() -> void:
	_main = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(_main)
	for i in 3:
		await process_frame  # Main._ready awaits a frame before building its UI

	for m: Dictionary in get_script().get_script_method_list():
		var test_name: String = m["name"]
		if not test_name.begins_with("test_"):
			continue
		_fresh()
		_checks = 0
		_test_failed = false
		await call(test_name)  # tests may await frames
		if _checks == 0:
			# A script error aborted the test before it asserted anything.
			_test_failed = true
			print("    FAIL: test aborted before making any assertion")
		if _test_failed:
			_failed += 1
			print("FAIL  %s" % test_name)
		else:
			_passed += 1
			print("ok    %s" % test_name)

	print("\n%d passed, %d failed" % [_passed, _failed])
	_wipe_test_files()
	quit(1 if _failed > 0 else 0)

# ── Helpers ─────────────────────────────────────────────────────────────────

func _fresh() -> void:
	_wipe_test_files()
	SM.load_game()  # no save file → fresh state
	ST.load_settings()  # no settings file → defaults
	_sfx_ids.clear()

func _wipe_test_files() -> void:
	for f in DirAccess.get_files_at(TEST_DIR):
		DirAccess.remove_absolute(TEST_DIR + "/" + f)

func _expect(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_test_failed = true
		print("    FAIL: %s" % what)

## Strict equality: a float 7.0 does NOT equal the int 7.
func _expect_eq(actual: Variant, expected: Variant, what: String) -> void:
	var same: bool = typeof(actual) == typeof(expected) and actual == expected
	_expect(same, "%s — expected %s (%s), got %s (%s)" % [what,
		str(expected), type_string(typeof(expected)), str(actual), type_string(typeof(actual))])

func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

func _live_children(n: Node) -> Array:
	return n.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())

func _now() -> float:
	return Time.get_unix_time_from_system()

func _old_bob(level: int) -> Dictionary:
	return {"id": "old_bob", "display_name": "Old Bob", "level": level,
		"material_type": "timber", "base_speed_bonus": 0.5, "location_id": "lumber_yard"}

# ── Save safety ─────────────────────────────────────────────────────────────

func test_save_keeps_previous_save_as_backup() -> void:
	GS.cash = 111
	SM.save_game()
	GS.cash = 222
	SM.save_game()
	_expect_eq(int(_read_json(TEST_BAK).get("cash", -1)), 111, "backup holds the previous save")
	_expect_eq(int(_read_json(TEST_SAVE).get("cash", -1)), 222, "main file holds the latest save")

func test_corrupt_save_is_recovered_from_backup() -> void:
	GS.cash = 111
	SM.save_game()
	GS.cash = 222
	SM.save_game()
	_write_text(TEST_SAVE, "{ \"cash\": 22")  # truncated mid-write
	SM.load_game()
	_expect_eq(GS.cash, 111, "cash restored from backup")

func test_missing_save_is_recovered_from_backup() -> void:
	# App killed between moving the old save aside and moving the new one in.
	GS.cash = 111
	SM.save_game()
	GS.cash = 222
	SM.save_game()
	DirAccess.remove_absolute(TEST_SAVE)
	SM.load_game()
	_expect_eq(GS.cash, 111, "cash restored from backup")

func test_unrecoverable_save_is_kept_for_inspection() -> void:
	_write_text(TEST_SAVE, "not json at all")
	SM.load_game()
	_expect_eq(GS.cash, 100, "falls back to a fresh game")
	_expect_eq(FileAccess.get_file_as_string(TEST_BAD), "not json at all",
		"corrupt file copied aside before it can be overwritten")

func test_counts_stay_integers_after_reload() -> void:
	GS.materials                = {"timber": 7}
	GS.utility_counts["blast_cap"] = 200
	GS.upgrades                 = {"sharper_tools": 2}
	GS.inventory                = {"energy_drink": 3}
	GS.artifacts                = {"veteran_foreman": 1}
	GS.location_unlock_progress = {"lumber_yard": 3}
	GS.blueprints               = {"bp_timber": {"level": 2, "fragments": 1}}
	GS.crew                     = [_old_bob(2)]
	GS.daily_missions = [{"id": "d_1_0", "type": "break_nodes", "mat": "", "target": 25,
		"progress": 5, "reward_cash": 0, "reward_gems": 1, "claimed": false}]
	GS.trade_show_state = {"event_index": 1, "expires_at": _now() + 86400.0,
		"task_progress": {"hrs_t2": 2}, "claimed_rewards": [1, 0, 0]}
	SM.save_game()
	SM.load_game()
	_expect_eq(GS.materials["timber"], 7, "materials")
	_expect_eq(GS.utility_counts["blast_cap"], 200, "utility_counts (shown on UTILS badges)")
	_expect_eq(GS.upgrades["sharper_tools"], 2, "upgrades")
	_expect_eq(GS.inventory["energy_drink"], 3, "inventory")
	_expect_eq(GS.artifacts["veteran_foreman"], 1, "artifacts")
	_expect_eq(GS.location_unlock_progress["lumber_yard"], 3, "location_unlock_progress")
	_expect_eq(GS.blueprints["bp_timber"]["level"], 2, "blueprint level")
	_expect_eq(GS.blueprints["bp_timber"]["fragments"], 1, "blueprint fragments")
	_expect_eq(GS.crew[0]["level"], 2, "crew level")
	_expect_eq(GS.daily_missions[0]["progress"], 5, "mission progress")
	_expect_eq(GS.daily_missions[0]["target"], 25, "mission target")
	_expect_eq(GS.trade_show_state["event_index"], 1, "trade show event index")
	_expect_eq(GS.trade_show_state["task_progress"]["hrs_t2"], 2, "trade show task progress")
	_expect_eq(GS.trade_show_state["claimed_rewards"], [1, 0, 0], "trade show claims")

# ── Gameplay bugs ───────────────────────────────────────────────────────────

func test_contract_panel_lists_portfolio() -> void:
	GS.portfolio = ["shed", "shed", "single_house"]
	_main._update_contract_panel()
	var rows := _live_children(_main._portfolio_list_box)
	_expect_eq(rows.size(), 2, "one row per building type")
	_expect(rows.size() > 0 and "Garden Shed" in rows[0].text and "×2" in rows[0].text,
		"first row reads 'Garden Shed ×2'")

func test_prestige_resets_extra_node_slots() -> void:
	GS.upgrades["extra_node_slot"] = 4
	GS.active_node_count = 5
	SM.prestige_reset(0)
	_expect_eq(GS.active_node_count, 1, "node count back to 1 with the upgrade")

func test_load_repairs_node_count_from_upgrade_level() -> void:
	# Saves made before the prestige fix can hold count 5 with the upgrade at level 2.
	GS.upgrades = {"extra_node_slot": 2}
	GS.active_node_count = 5
	for loc_id: String in GS.location_nodes:
		var nodes: Array = GS.location_nodes[loc_id]
		while nodes.size() < 5:
			nodes.append(nodes[0].duplicate())
	SM.save_game()
	SM.load_game()
	_expect_eq(GS.active_node_count, 3, "1 base node + 2 upgrade levels")
	_expect_eq(GS.location_nodes["lumber_yard"].size(), 3, "surplus nodes trimmed")

func test_prestige_keeps_trade_show_claims() -> void:
	GS.trade_show_state = {"event_index": 2, "expires_at": _now() + 86400.0,
		"task_progress": {"me_t1": 150}, "claimed_rewards": [1, 1, 1]}
	SM.prestige_reset(0)
	_main._ts_ensure_active()
	_expect_eq(GS.trade_show_state["claimed_rewards"], [1, 1, 1], "claimed rewards survive prestige")
	_expect_eq(GS.trade_show_state["event_index"], 2, "same event keeps running")

func test_every_mined_material_has_a_blueprint() -> void:
	for loc_id: String in BD.LOCATION_ORDER:
		var mat: String = BD.get_location(loc_id)["material"]
		_expect(not BPD.get_blueprint(BPD.mat_drop_id(mat)).is_empty(),
			"%s drops a blueprint that exists" % mat)

func test_material_blueprint_boosts_node_drops() -> void:
	GS.blueprints = {"bp_timber": {"level": 5, "fragments": 0}}
	GS.active_boosts = {"drop_bonus": {"mult": 1.0, "flat": 9, "expires_at": _now() + 600.0}}
	GS.active_location_id = "lumber_yard"
	GS.location_nodes["lumber_yard"] = [{"node_id": "sapling", "hp": 1.0, "max_hp": 10.0}]
	_main._break_node("lumber_yard", 0)
	# Sapling drops 1, Material Surge adds 9 → 10; blueprint Lv5 = +40% → 14.
	_expect_eq(int(GS.materials.get("timber", 0)), 14, "timber from one sapling")

func test_fractional_yield_bonus_pays_out_on_average() -> void:
	GS.blueprints = {"bp_timber": {"level": 5, "fragments": 0}}
	seed(1234)
	var total := 0
	for i in 2000:
		total += GS.roll_yield("timber", 1)
	var avg := total / 2000.0
	_expect(avg > 1.35 and avg < 1.45, "1 drop at +40%% averages ~1.4 (got %.3f)" % avg)

func test_refined_blueprint_boosts_crafting() -> void:
	GS.blueprints = {"bp_lumber": {"level": 5, "fragments": 0}}
	GS.materials = {"timber": 30}
	_main._on_craft_all("timber", "lumber", 3)
	_expect_eq(int(GS.materials.get("lumber", 0)), 14, "30 timber → 10 lumber, +40% → 14")

func test_offline_rate_includes_material_blueprint() -> void:
	GS.crew = [_old_bob(1)]
	var base: float = OPC._get_idle_rates().get("timber", 0.0)
	GS.blueprints = {"bp_timber": {"level": 5, "fragments": 0}}
	var boosted: float = OPC._get_idle_rates().get("timber", 0.0)
	_expect(base > 0.0 and is_equal_approx(boosted, base * 1.4),
		"offline timber rate ×1.4 (base %.4f, boosted %.4f)" % [base, boosted])

func test_experienced_crew_starts_higher() -> void:
	GS.artifacts = {"experienced_crew": 3}
	GS.cash = 1000
	_main._on_hire_pressed("old_bob")
	_expect_eq(int(GS.crew[0]["level"]) if not GS.crew.is_empty() else -1, 4,
		"Lv3 artifact → hired at level 4")

func test_inspection_fragments_granted_before_blueprints_unlock() -> void:
	GS.skyline = ["shed"]
	GS.current_building = {"tier_id": "shed", "stage_index": 0, "stage_progress": 0.0,
		"stage_started": false, "build_started_at": _now(), "gem_skips_used": 0}
	_main._check_inspections("shed")
	var entry: Dictionary = GS.blueprints.get("bp_shed", {})
	# Clean Build (5) + Fast Track (8) = 13 fragments: 3 → Lv1, 5 → Lv2, 5 left toward Lv3.
	_expect_eq(int(entry.get("level", 0)), 2, "shed blueprint level")
	_expect_eq(int(entry.get("fragments", 0)), 5, "fragments toward next level")

# ── Missions ────────────────────────────────────────────────────────────────

## Material ids targeted by collect_mat missions over `days` consecutive days.
func _mission_mats(pool: Array, count: int, weekly: bool, days: int) -> Dictionary:
	var mats := {}
	var out: Array = []
	var step: float = MM.SECS_PER_WEEK if weekly else MM.SECS_PER_DAY
	for d in days:
		MM._generate_missions(out, pool, count, 1.0e9 + d * step, weekly)
		for m: Dictionary in out:
			if m["type"] == "collect_mat":
				mats[m["mat"]] = true
	return mats

func test_missions_skip_materials_from_locked_locations() -> void:
	# Fresh contract: only the Lumber Yard (timber) is unlocked.
	var daily  := _mission_mats(MM.DAILY_POOL, MM.DAILY_COUNT, false, 60)
	var weekly := _mission_mats(MM.WEEKLY_POOL, MM.WEEKLY_COUNT, true, 60)
	_expect_eq(daily.keys(), ["timber"], "daily collect targets with only Lumber Yard open")
	_expect_eq(weekly.keys(), ["timber"], "weekly collect targets with only Lumber Yard open")

func test_missions_target_newly_unlocked_materials() -> void:
	GS.location_unlock_progress = {"lumber_yard": BD.LOCATION_UNLOCK_NODES[0]}
	var daily := _mission_mats(MM.DAILY_POOL, MM.DAILY_COUNT, false, 60)
	_expect(daily.has("stone"), "stone missions appear once the Stone Quarry unlocks")
	_expect(not daily.has("sand"), "sand still locked (got %s)" % str(daily.keys()))

# ── Descriptions match effects ──────────────────────────────────────────────

func _label_texts(n: Node) -> String:
	var out := ""
	for c in n.find_children("*", "Label", true, false):
		if not c.is_queued_for_deletion():
			out += (c as Label).text + "\n"
	return out

func test_delivery_pallet_gives_toolbox_items_as_described() -> void:
	GS.pending_delivery_pallets = 1
	_main._update_delivery_pallet_panel()
	var text := _label_texts(_main._dp_content_root)
	_expect("Toolbox" in text and not "cash" in text.to_lower(),
		"pallet panel describes its real contents (got %s)" % text.strip_edges().replace("\n", " | "))
	var cash_before: int = GS.cash
	_main._on_open_delivery_pallet_btn()
	var items := 0
	for v in GS.inventory.values():
		items += int(v)
	_expect(items >= 1 and items <= 3, "opening grants 1-3 toolbox items (got %d)" % items)
	_expect_eq(GS.cash, cash_before, "opening grants no cash")

func test_site_reputation_description_matches_stage_cash_effect() -> void:
	GS.artifacts = {"site_reputation": 1}
	_expect(is_equal_approx(GS.get_stage_cash_mult(), 1.1), "Lv1 → ×1.1 stage cash")
	var desc: String = root.get_node("ArtifactDatabase").get_artifact("site_reputation")["description"]
	_expect("stage" in desc and not "all sources" in desc,
		"description names build-stage cash only (got \"%s\")" % desc)

# ── Layout on tall screens ──────────────────────────────────────────────────

## S24 Ultra in keep_width mode: the logical viewport is 720 × ~1544.
func test_stats_panel_fills_tall_screen() -> void:
	var old_panel: CanvasLayer = _main._stats_panel
	var old_rows: Array = _main._stats_rows.duplicate()
	var old_h: int = _main.SCREEN_H
	_main.SCREEN_H = 1544
	_main._build_stats_panel()
	var layer: CanvasLayer = _main._stats_panel
	var bg: ColorRect   = layer.get_child(0)
	var card: ColorRect = layer.get_child(1)
	_expect_eq(bg.size.y, 1544.0, "backdrop covers the full screen height")
	var top_gap: float    = card.position.y
	var bottom_gap: float = 1544.0 - (card.position.y + card.size.y)
	_expect(is_equal_approx(top_gap, bottom_gap),
		"panel centred vertically (top gap %.0f, bottom gap %.0f)" % [top_gap, bottom_gap])
	layer.free()
	_main._stats_panel = old_panel
	_main._stats_rows = old_rows  # drop rows that pointed at the freed labels
	_main.SCREEN_H = old_h

# ── UI built after startup ──────────────────────────────────────────────────

func test_ui_built_after_startup_gets_font_and_scale() -> void:
	var old_scale: float = _main.UI_SCALE
	_main.UI_SCALE = 1.5
	GS.pending_delivery_pallets = 1
	_main._update_delivery_pallet_panel()  # rebuilds its rows long after _ready
	await process_frame
	var lbl: Label = null
	for c in _main._dp_content_root.find_children("*", "Label", true, false):
		if not c.is_queued_for_deletion() and "Delivery Pallet" in (c as Label).text:
			lbl = c
	_main.UI_SCALE = old_scale
	_expect(lbl != null, "pallet row label exists")
	if lbl == null:
		return
	var font: Font = lbl.get_theme_font("font")
	_expect(font != null and font.resource_path.ends_with("Rajdhani-Bold.ttf"),
		"late label uses Rajdhani Bold (got %s)" % (font.resource_path if font else "none"))
	_expect_eq(lbl.get_theme_font_size("font_size"), 33, "late label font 22 × UI_SCALE 1.5")

# ── Materials ───────────────────────────────────────────────────────────────

const RAW_IDS     := ["timber", "stone", "sand", "steel_ore", "clay", "copper_ore", "limestone", "bauxite"]
const REFINED_IDS := ["lumber", "concrete", "glass", "steel_beam", "brick", "copper_pipe", "plaster", "aluminium"]

func test_every_material_has_its_own_colour() -> void:
	var missing: Array = []
	for id: String in RAW_IDS + REFINED_IDS:
		if _main._mat_color(id) == _main.C_TEXT:
			missing.append(id)
	_expect(missing.is_empty(), "materials falling back to plain text colour: %s" % str(missing))

func test_sell_all_sells_raw_materials_at_their_price() -> void:
	GS.materials = {"timber": 10, "bauxite": 4, "lumber": 5}
	var cash_before: int = GS.cash
	_main._on_sell_all_everything()
	_expect_eq(GS.cash - cash_before, 10 * 1 + 4 * 3, "timber $1 + bauxite $3 each")
	_expect_eq(int(GS.materials.get("lumber", 0)), 5, "refined materials are not sold")

func test_craft_all_turns_three_raw_into_one_refined() -> void:
	GS.materials = {"timber": 7, "bauxite": 3}
	_main._on_craft_all_everything()
	_expect_eq(int(GS.materials.get("timber", 0)), 1, "timber left over")
	_expect_eq(int(GS.materials.get("lumber", 0)), 2, "lumber made")
	_expect_eq(int(GS.materials.get("aluminium", 0)), 1, "aluminium made")

func test_material_database_matches_locations_and_recipes() -> void:
	var MD: Node = root.get_node_or_null("MaterialDatabase")
	_expect(MD != null, "MaterialDatabase autoload exists")
	if MD == null:
		return
	_expect_eq(MD.raw_ids(), RAW_IDS, "raw materials in location order")
	_expect_eq(MD.refined_ids(), REFINED_IDS, "refined materials in recipe order")
	var mined: Array = BD.LOCATION_ORDER.map(func(l: String) -> String: return BD.get_location(l)["material"])
	_expect_eq(mined, RAW_IDS, "each location mines the matching raw material")
	for r: Dictionary in MD.get_recipes():
		_expect(r["raw"] in RAW_IDS and r["refined"] in REFINED_IDS and int(r["cost"]) > 0,
			"recipe %s → %s is valid" % [r["raw"], r["refined"]])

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

# ── UI kit ──────────────────────────────────────────────────────────────────

func test_ui_kit_panel_frame_fills_screen_and_closes() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var content := UIKit.build_panel_frame(layer, Vector2(720, 1544), "TEST", UIKit.C_GOLD, 100.0)
	var bg: ColorRect = layer.get_node("Background")
	_expect_eq(bg.size, Vector2(720, 1544 - 100), "background fills the tall screen down to the bottom bar")
	_expect_eq(bg.color, UIKit.C_PANEL, "same background colour as Main's panels")
	var title: Label = layer.get_node("Title")
	_expect_eq(title.text, "TEST", "title text")
	_expect_eq(title.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "title centred like Main's panels")
	_expect_eq(UIKit.HEADER_H, 78, "same 78px header as Main's panels")
	_expect_eq(content.position.y, float(UIKit.HEADER_H), "content starts below the header")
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
	_expect_eq((p.get_node("Background") as ColorRect).size, Vector2(720, 1444), "settings fills tall screen to the bottom bar")
	var content: Control = p.get_node("Content")
	_expect_eq(content.position.y + content.size.y, 1444.0, "content stops above the bottom bar")
	p.free()

# ── Touch sizes at phone UI scale ───────────────────────────────────────────

func test_main_panels_share_ui_kit_header() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var close: Button = _main._build_panel_header(layer, "SHARED", UIKit.C_GOLD)
	var title: Label = layer.get_node_or_null("Title")
	_expect(title != null and title.text == "SHARED", "Main's header comes from UIKit (Title node)")
	_expect_eq(close.name, &"CloseButton", "close button named like UIKit's")
	layer.free()

func test_ui_kit_slider_scales_for_touch() -> void:
	var slider := UIKit.slider(1.5)
	_expect(slider.custom_minimum_size.y >= 72.0, "slider at least 48px × 1.5 tall (got %.0f)" % slider.custom_minimum_size.y)
	var grabber: Texture2D = slider.get_theme_icon("grabber")
	_expect(grabber != null and grabber.get_width() >= 42, "grabber at least 28px × 1.5 wide")
	slider.free()

func test_settings_controls_scale_with_ui_scale() -> void:
	var p = load("res://scenes/ui/SettingsPanel.tscn").instantiate()
	root.add_child(p)
	p.build(Vector2(720, 1544), 150.0, 1.5)
	_expect(p._sound_slider.custom_minimum_size.y >= 72.0, "sound slider touch-sized at 1.5×")
	var link: Button = p._link_btns["discord"]
	_expect(link.size.y >= 78.0, "link button 52px × 1.5 tall (got %.0f)" % link.size.y)
	var gap: float = p._credits_lbl.position.y - p._version_lbl.position.y
	_expect(gap >= 38.0 * 1.5, "version and credits don't overlap at 1.5× (gap %.0f)" % gap)
	p.free()

# ── Game feel hooks ─────────────────────────────────────────────────────────

func test_game_starts_main_music() -> void:
	_expect_eq(AM.current_music, "music_main", "main music playing after startup")

func test_breaking_a_node_plays_sound_and_bursts() -> void:
	var loc: String = GS.active_location_id
	_main._spawn_wave(loc)
	AM._last_ms.clear()
	var parent: Node = _main._node_visuals[0]["container"].get_parent()
	var bursts := func() -> int: return parent.get_children().filter(func(c: Node) -> bool: return c is BurstFX).size()
	var before: int = bursts.call()
	_main._apply_node_damage(loc, 1.0e9)
	_expect("node_break" in _sfx_ids, "a player break plays node_break (got %s)" % str(_sfx_ids))
	_expect(bursts.call() > before, "particles burst at the node")
	_main._spawn_wave(loc)
	_sfx_ids.clear()
	_main._apply_node_damage(loc, 1.0e9, false)
	_expect(not "node_break" in _sfx_ids and not "mine_hit" in _sfx_ids,
		"worker breaks are silent (got %s)" % str(_sfx_ids))

func test_stage_and_building_completion_play_sounds() -> void:
	var stages: int = BD.get_tier("shed").stages.size()
	GS.current_building = {"tier_id": "shed", "stage_index": 0, "stage_progress": 0.0,
		"stage_started": true, "build_started_at": _now(), "gem_skips_used": 0}
	_main._complete_stage()
	if stages > 1:
		_expect("stage_complete" in _sfx_ids, "stage done sound (got %s)" % str(_sfx_ids))
	GS.current_building["stage_index"] = stages - 1
	GS.current_building["stage_started"] = true
	_sfx_ids.clear()
	_main._complete_stage()
	_expect("building_complete" in _sfx_ids, "building done sound (got %s)" % str(_sfx_ids))
	_expect(not "stage_complete" in _sfx_ids, "the last stage plays the building sound, not both")

func test_crafting_chests_upgrades_and_level_ups_play_sounds() -> void:
	AM._last_ms.clear()
	GS.materials = {"timber": 3}
	_main._on_craft_one("timber", "lumber", 3)
	_expect("craft" in _sfx_ids, "craft sound")
	_main._on_craft_all_everything()  # nothing left to craft
	_expect("error" in _sfx_ids, "error sound when there's nothing to craft")
	_main._open_vintage_chest()
	_expect("chest_open" in _sfx_ids, "chest sound")
	_main._on_level_up()
	_expect("level_up" in _sfx_ids, "level-up sound")
	GS.player_level = 99
	GS.cash = 1_000_000_000
	for id: String in root.get_node("MaterialDatabase").all_ids():
		GS.materials[id] = 1_000_000
	var uid: String = root.get_node("UpgradeDatabase").get_all()[0]["id"]
	_main._on_upgrade_buy(uid)
	_expect("purchase_upgrade" in _sfx_ids, "upgrade purchase sound (got %s)" % str(_sfx_ids))

## Replays a real touch: down, up, and `pressed` only if the press completed.
func _touch(btn: BaseButton, completed: bool = true) -> void:
	btn.button_down.emit()
	btn.button_up.emit()
	if completed:
		btn.pressed.emit()

func test_ui_kit_buttons_click() -> void:
	var btn := UIKit.button("OK", 18)
	root.add_child(btn)
	AM._last_ms.clear()
	_touch(btn)
	_expect("button" in _sfx_ids, "button click sound")
	btn.free()

func test_cancelled_press_doesnt_click() -> void:
	var btn := UIKit.button("OK", 18)
	root.add_child(btn)
	AM._last_ms.clear()
	_touch(btn, false)  # finger slid off, or a scroll took over the touch
	_expect(not "button" in _sfx_ids, "no click when the press is cancelled (got %s)" % str(_sfx_ids))
	btn.free()

func test_gameplay_tap_surfaces_dont_click() -> void:
	AM._last_ms.clear()
	_touch(_main._mine_tap_btn)
	_touch(_main._btn_tap_build)
	_expect(not "button" in _sfx_ids, "mine and build taps have their own sounds, no UI click (got %s)" % str(_sfx_ids))

# ── Audio ───────────────────────────────────────────────────────────────────

func test_every_sfx_and_music_track_has_a_sound() -> void:
	for id: String in AM.SFX_IDS:
		_expect(AM._stream_for(AM.sfx_dir, id) != null, "sound for %s" % id)
	for id: String in AM.MUSIC_IDS:
		_expect(AM._stream_for(AM.music_dir, id) != null, "music for %s" % id)

func test_play_sfx_uses_a_pool_player() -> void:
	AM._last_ms.clear()
	_expect(AM.play_sfx("node_break"), "known sound plays")
	_expect_eq(_sfx_ids, ["node_break"], "sfx_played reports it")
	var used: Array = AM._pool.filter(func(p: AudioStreamPlayer) -> bool:
		return p.stream != null and p.stream.resource_path.get_file().get_basename() == "node_break")
	_expect(not used.is_empty(), "a pool player holds node_break")
	_expect(AM._pool.all(func(p: AudioStreamPlayer) -> bool: return p.bus == &"SFX"), "pool plays on the SFX bus")

func test_unknown_or_missing_sfx_is_skipped() -> void:
	_expect(not AM.play_sfx("no_such_sound"), "unknown id skipped")
	var old_dir: String = AM.sfx_dir
	AM.sfx_dir = "res://no_such_dir/"
	AM._cache.clear()
	_expect(not AM.play_sfx("craft"), "missing file skipped")
	AM.sfx_dir = old_dir
	AM._cache.clear()
	_expect(_sfx_ids.is_empty(), "nothing reported as played")

func test_ogg_replaces_wav_placeholder() -> void:
	var dir := TEST_DIR + "/audio/"
	DirAccess.make_dir_recursive_absolute(dir)
	_write_text(dir + "craft.wav", "x")
	_expect(AM._resolve_path(dir, "craft").ends_with("craft.wav"), "wav used when it's the only file")
	_write_text(dir + "craft.ogg", "x")
	_expect(AM._resolve_path(dir, "craft").ends_with("craft.ogg"), "ogg preferred over wav")
	_expect_eq(AM._resolve_path(dir, "error"), "", "no file → empty path")
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + f)
	DirAccess.remove_absolute(dir)

func test_rapid_mine_hits_are_throttled() -> void:
	AM._last_ms.clear()
	_expect(AM.play_sfx("mine_hit"), "first hit plays")
	_expect(not AM.play_sfx("mine_hit"), "second hit in the same instant is skipped")
	_expect(AM.play_sfx("craft"), "other sounds aren't throttled by it")

func test_many_sounds_at_once_reuse_the_pool() -> void:
	AM._last_ms.clear()
	var ids := ["craft", "chest_open", "level_up", "stage_complete"]
	var played := 0
	for i in 20:
		if AM.play_sfx(ids[i % 4]):
			played += 1
	_expect_eq(played, 20, "every request plays (the oldest voice is reused)")
	_expect_eq(AM._pool.size(), AM.POOL_SIZE, "the pool doesn't grow")

func test_music_crossfades_and_ignores_repeats() -> void:
	_expect(AM.play_music("music_calm"), "calm track starts")
	var first: AudioStreamPlayer = AM._music_active
	_expect(AM.play_music("music_calm"), "repeat request succeeds")
	_expect(AM._music_active == first, "repeat doesn't restart the track")
	_expect(AM.play_music("music_main"), "switch to main")
	_expect(AM._music_active != first, "crossfade uses the other player")
	_expect(not AM.play_music("no_such_track"), "unknown track refused")
	_expect_eq(AM.current_music, "music_main", "unknown track keeps the current one")
	_expect(AM.play_music("music_calm"), "quick switch back to calm")
	await create_timer(AM.MUSIC_FADE_S + 0.3).timeout
	var active: AudioStreamPlayer = AM._music_active
	var other: AudioStreamPlayer = AM._music_a if active == AM._music_b else AM._music_b
	_expect(active.playing, "the current track is still playing after the quick switch")
	_expect(not other.playing, "the faded-out track stopped")
	_expect_eq(active.bus, &"Music", "music plays on the Music bus")
	var wav := active.stream as AudioStreamWAV
	_expect(wav == null or wav.loop_mode == AudioStreamWAV.LOOP_FORWARD, "music loops")
	AM.play_music("music_main")  # leave the game's default track playing

func test_haptics_respect_setting_and_throttle() -> void:
	var calls: Array = []
	var old_vibrate: Callable = AM.vibrate
	AM.vibrate = func(ms: int) -> void: calls.append(ms)
	AM._last_haptic_ms = -100000
	ST.set_value("haptics", false)
	_expect(not AM.haptic("heavy"), "no vibration when turned off")
	ST.set_value("haptics", true)
	_expect(AM.haptic("heavy"), "heavy vibration")
	AM._last_haptic_ms = -100000
	_expect(AM.haptic("light"), "light vibration")
	_expect(not AM.haptic("light"), "light vibration repeated at once is throttled")
	_expect(not AM.haptic("wobbly"), "unknown strength ignored")
	_expect_eq(calls, [AM.HAPTIC_MS["heavy"], AM.HAPTIC_MS["light"]], "vibrate called with the right durations")
	AM.vibrate = old_vibrate
	await process_frame  # let the queued settings save finish inside this test

func test_android_export_can_vibrate() -> void:
	var cfg := ConfigFile.new()
	_expect_eq(cfg.load("res://export_presets.cfg"), OK, "export presets readable")
	_expect_eq(cfg.get_value("preset.0.options", "permissions/vibrate", false), true, "VIBRATE permission enabled")

# ── Particles ───────────────────────────────────────────────────────────────

func test_burst_fx_spawns_and_frees_itself() -> void:
	var parent := Node2D.new()
	root.add_child(parent)
	var fx := BurstFX.spawn(parent, Vector2(10, 20), Color.RED, 12)
	_expect(fx.get_parent() == parent, "added to the parent")
	_expect(fx.emitting and fx.one_shot, "one-shot burst emitting")
	_expect_eq(fx.amount, 12, "particle count")
	_expect_eq(fx.color, Color.RED, "particle colour")
	_expect_eq(fx.position, Vector2(10, 20), "position")
	var ref: WeakRef = weakref(fx)
	await create_timer(fx.lifetime + 0.5).timeout
	_expect(ref.get_ref() == null, "burst frees itself when done")
	parent.free()

# ── Exported builds ─────────────────────────────────────────────────────────

## An exported PCK holds "frame.png.import" + the imported .ctex, but not the
## source "frame.png". Rebuild that layout under user:// and list it.
func test_anim_frames_load_without_source_pngs() -> void:
	var src   := "res://assets/sprites/ui/menu/chest/"
	var fixt  := TEST_DIR + "/anim/"
	DirAccess.make_dir_recursive_absolute(fixt)
	DirAccess.copy_absolute(src + "Metal Chest - frame  01.png.import", fixt + "b.png.import")
	DirAccess.copy_absolute(src + "Metal Chest - frame  00.png.import", fixt + "a.png.import")
	_write_text(fixt + "notes.txt", "not a frame")
	var frames: Array = _main._load_anim_frames(fixt)
	_expect_eq(frames.size(), 2, "frames found from .import files alone")
	if frames.size() == 2:
		_expect(frames[0].resource_path.ends_with("a.png"),
			"frames sorted by name (first is %s)" % frames[0].resource_path)
	for f in DirAccess.get_files_at(fixt):
		DirAccess.remove_absolute(fixt + f)
	DirAccess.remove_absolute(fixt)
