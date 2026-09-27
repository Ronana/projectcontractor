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
