extends Node
## Sound effects, music and haptics. Game code calls play_sfx("node_break"),
## play_music("music_main") and haptic("light"). Volumes come from the SFX and
## Music buses, which Settings controls. Unknown ids and missing files are
## skipped silently.

signal sfx_played(id: String)

const SFX_IDS: Array[String] = [
	"mine_hit", "node_break", "craft", "stage_complete", "building_complete",
	"chest_open", "level_up", "button", "purchase_upgrade", "error",
]
const MUSIC_IDS: Array[String] = ["music_main", "music_calm"]

const POOL_SIZE := 8
## Minimum gap between plays of the same sound, so hold-to-mine doesn't machine-gun.
const MIN_INTERVAL_MS: Dictionary = {"mine_hit": 60, "button": 40}
## Random pitch spread so repeated sounds don't sound robotic.
const PITCH_JITTER: Dictionary = {"mine_hit": 0.08, "node_break": 0.05}
const HAPTIC_MS: Dictionary = {"light": 12, "heavy": 35}
## Light pulses closer together than this are dropped.
const HAPTIC_MIN_INTERVAL_MS := 80
const MUSIC_FADE_S    := 1.0
const MUSIC_SILENT_DB := -40.0

## Tests redirect these.
var sfx_dir:   String = "res://assets/audio/sfx/"
var music_dir: String = "res://assets/audio/music/"
## Tests replace this to record vibrations instead of calling the device.
var vibrate: Callable = Callable(Input, "vibrate_handheld")

var current_music: String = ""

var _pool: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _cache: Dictionary = {}    # resource path → AudioStream
var _last_ms: Dictionary = {}  # sfx id → Time.get_ticks_msec() of its last play
var _last_haptic_ms := -100000
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_active: AudioStreamPlayer
var _music_tween: Tween

func _ready() -> void:
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_pool.append(p)
	_music_a = _make_music_player()
	_music_b = _make_music_player()

# ── Public API ───────────────────────────────────────────────────────────────

## Plays a sound effect on the next pool voice (reusing the oldest when all
## are busy). Returns false if the id is unknown, its file is missing, or it
## played too recently.
func play_sfx(id: String) -> bool:
	if not id in SFX_IDS:
		return false
	var stream := _stream_for(sfx_dir, id)
	if stream == null:
		return false
	var now := Time.get_ticks_msec()
	var gap: int = MIN_INTERVAL_MS.get(id, 0)
	if gap > 0 and _last_ms.has(id) and now - int(_last_ms[id]) < gap:
		return false
	_last_ms[id] = now
	var p := _pool[_next_voice]
	_next_voice = (_next_voice + 1) % POOL_SIZE
	var jitter: float = PITCH_JITTER.get(id, 0.0)
	p.stream      = stream
	p.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	p.play()
	sfx_played.emit(id)
	return true

## Crossfades to a looping music track. Asking for the current track is a
## no-op that returns true; an unknown or missing track returns false and
## leaves the current one playing.
func play_music(id: String) -> bool:
	if id == current_music:
		return true
	if not id in MUSIC_IDS:
		return false
	var stream := _stream_for(music_dir, id)
	if stream == null:
		return false
	_set_looping(stream)
	if _music_tween:
		_music_tween.kill()  # a fade still running must not stop the new track
	var outgoing := _music_active
	var incoming := _music_b if outgoing == _music_a else _music_a
	incoming.stream    = stream
	incoming.volume_db = MUSIC_SILENT_DB
	incoming.play()
	_music_tween = create_tween().set_parallel()
	_music_tween.tween_property(incoming, "volume_db", 0.0, MUSIC_FADE_S)
	if outgoing and outgoing.playing:
		_music_tween.tween_property(outgoing, "volume_db", MUSIC_SILENT_DB, MUSIC_FADE_S)
		_music_tween.chain().tween_callback(outgoing.stop)
	_music_active = incoming
	current_music = id
	return true

## Short vibration: "light" (mining hits, throttled) or "heavy" (breaks,
## completions). Does nothing when vibration is off in Settings.
func haptic(strength: String) -> bool:
	if not Settings.haptics_enabled() or not HAPTIC_MS.has(strength):
		return false
	var now := Time.get_ticks_msec()
	if strength == "light" and now - _last_haptic_ms < HAPTIC_MIN_INTERVAL_MS:
		return false
	_last_haptic_ms = now
	vibrate.call(int(HAPTIC_MS[strength]))
	return true

# ── Internals ────────────────────────────────────────────────────────────────

## "<dir><id>.ogg" if it exists, else "<dir><id>.wav", else "". Exported
## builds only contain the .import remap, which ResourceLoader.exists sees;
## FileAccess covers loose files.
func _resolve_path(dir: String, id: String) -> String:
	for ext: String in ["ogg", "wav"]:
		var path := "%s%s.%s" % [dir, id, ext]
		if ResourceLoader.exists(path) or FileAccess.file_exists(path):
			return path
	return ""

func _stream_for(dir: String, id: String) -> AudioStream:
	var path := _resolve_path(dir, id)
	if path == "":
		return null
	if not _cache.has(path):
		_cache[path] = load(path) as AudioStream
	return _cache[path]

func _set_looping(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode  = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end   = int(wav.get_length() * wav.mix_rate)

func _make_music_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus       = &"Music"
	p.volume_db = MUSIC_SILENT_DB
	add_child(p)
	return p
