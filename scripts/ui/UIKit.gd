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

const C_HEADER := Color(0.07, 0.08, 0.13)
const PANEL_TEX_PATH := "res://assets/sprites/ui/panel_grey_bolts_detail_a.svg"

const HEADER_H := 78

# ── Panels ───────────────────────────────────────────────────────────────────

## The standard panel header used by every full-screen panel: faint bolt
## texture over the whole panel, dark header, accent top strip and separator,
## centred title and close button. Adds nodes named "Title" and "CloseButton";
## returns the close button for the caller to connect.
static func build_panel_header(parent: Node, width: float, height: float,
		title_text: String, accent: Color) -> Button:
	var tex := load(PANEL_TEX_PATH) as Texture2D
	if tex:
		var np := NinePatchRect.new()
		np.texture             = tex
		np.size                = Vector2(width, height)
		np.patch_margin_left   = 16
		np.patch_margin_right  = 16
		np.patch_margin_top    = 16
		np.patch_margin_bottom = 16
		np.modulate            = Color(0.65, 0.70, 0.78, 0.14)
		parent.add_child(np)

	var header      := ColorRect.new()
	header.color     = C_HEADER
	header.size      = Vector2(width, HEADER_H)
	parent.add_child(header)

	var top_strip      := ColorRect.new()
	top_strip.color     = accent
	top_strip.size      = Vector2(width, 4)
	parent.add_child(top_strip)

	var sep      := ColorRect.new()
	sep.color     = accent.darkened(0.25)
	sep.position  = Vector2(0, HEADER_H - 2)
	sep.size      = Vector2(width, 2)
	parent.add_child(sep)

	var title      := label(title_text, 28, Color.WHITE)
	title.name      = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	title.position  = Vector2(60, 4)
	title.size      = Vector2(width - 120, HEADER_H - 6)
	parent.add_child(title)

	var close      := button("✕", 21, Color(0.55, 0.57, 0.70))
	close.name      = "CloseButton"
	close.flat      = true
	close.position  = Vector2(width - 68, 12)
	close.size      = Vector2(52, 52)
	parent.add_child(close)
	return close

## Full-screen menu panel: C_PANEL background down to the bottom bar plus the
## standard header. Returns the "Content" Control below the header, which
## stops `bottom_inset` px above the bottom of the screen (pass BOTTOM_BAR_H).
## The close button hides `layer`.
static func build_panel_frame(layer: CanvasLayer, screen: Vector2, title: String,
		accent: Color = C_GOLD, bottom_inset: float = 0.0) -> Control:
	var bg      := ColorRect.new()
	bg.name      = "Background"
	bg.color     = C_PANEL
	bg.size      = Vector2(screen.x, screen.y - bottom_inset)
	layer.add_child(bg)

	var close := build_panel_header(layer, screen.x, screen.y, title, accent)
	close.pressed.connect(func(): layer.visible = false)

	var content      := Control.new()
	content.name      = "Content"
	content.position  = Vector2(0, HEADER_H)
	content.size      = Vector2(screen.x, screen.y - HEADER_H - bottom_inset)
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

## 0–100 slider sized for thumbs: 48px tall and a 28px gold grabber, both
## multiplied by ui_scale (pass Main.UI_SCALE).
static func slider(ui_scale: float = 1.0) -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0
	sl.max_value = 100
	sl.step      = 1
	sl.custom_minimum_size = Vector2(0, 48 * ui_scale)
	var track := StyleBoxFlat.new()
	track.bg_color = C_BORDER
	track.set_corner_radius_all(roundi(4 * ui_scale))
	track.content_margin_top    = 4 * ui_scale
	track.content_margin_bottom = 4 * ui_scale
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = C_GOLD
	sl.add_theme_stylebox_override("slider", track)
	sl.add_theme_stylebox_override("grabber_area", fill)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := _circle_texture(roundi(28 * ui_scale), C_GOLD)
	sl.add_theme_icon_override("grabber", knob)
	sl.add_theme_icon_override("grabber_highlight", knob)
	return sl

## Squashes the button to 92% while held and springs it back on release.
## With `click`, a completed press also plays the UI "button" sound; it hangs
## off `pressed`, so a press cancelled by sliding off or scrolling is silent.
## Gameplay tap surfaces pass click = false: they have their own sounds.
static func wire_press_anim(btn: Button, click: bool = true) -> void:
	if click:
		btn.pressed.connect(func():
			# Looked up at runtime: UIKit can be compiled before autoloads exist
			# (e.g. by the headless test runner), so it can't name AudioManager.
			var audio := btn.get_node_or_null(^"/root/AudioManager")
			if audio:
				audio.play_sfx("button")
		)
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

static func _circle_texture(diameter: int, color: Color) -> ImageTexture:
	var img := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	var r   := diameter / 2.0
	for y in diameter:
		for x in diameter:
			if Vector2(x + 0.5 - r, y + 0.5 - r).length() <= r:
				img.set_pixel(x, y, color)
	return ImageTexture.create_from_image(img)
