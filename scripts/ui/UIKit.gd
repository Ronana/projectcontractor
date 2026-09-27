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
