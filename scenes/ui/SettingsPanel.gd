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
