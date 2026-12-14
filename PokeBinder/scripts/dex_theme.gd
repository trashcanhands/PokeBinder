extends RefCounted

const RED := Color("#d32f2f")
const RED_DARK := Color("#8e1616")
const BEZEL := Color("#e0e0e0")
const BEZEL_DARK := Color("#9e9e9e")
const SCREEN := Color("#13221b")
const SCREEN_LIGHT := Color("#1a2f25")
const SCREEN_LINE := Color("#2f5442")
const SELECT := Color("#2f6b4c")
const TEXT := Color("#c8f7d2")
const TEXT_DIM := Color("#73a183")
const ACCENT := Color("#ffcb05")
const BTN := Color("#2b2b2b")
const BTN_HOVER := Color("#454545")
const BTN_DOWN := Color("#1a75bb")
const LCD := Color("#9bbc0f")
const LCD_TEXT := Color("#0f380f")
const INK := Color("#111111")


static func box(bg: Color, radius: int = 6, border: Color = Color.TRANSPARENT, border_w: int = 0, pad: float = 6.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s


static func outline(color: Color, radius: int = 6, width: int = 2) -> StyleBoxFlat:
	var s := box(Color.TRANSPARENT, radius, color, width, 8)
	s.draw_center = false
	return s


static func build() -> Theme:
	var t := Theme.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "Lucida Console", "Courier New", "monospace"])
	f.font_weight = 600
	t.default_font = f
	t.default_font_size = 16

	t.set_stylebox("normal", "Button", box(BTN, 8, INK, 2, 8))
	t.set_stylebox("hover", "Button", box(BTN_HOVER, 8, INK, 2, 8))
	t.set_stylebox("pressed", "Button", box(BTN_DOWN, 8, INK, 2, 8))
	t.set_stylebox("hover_pressed", "Button", box(BTN_DOWN, 8, ACCENT, 2, 8))
	t.set_stylebox("disabled", "Button", box(Color("#3a3a3a"), 8, Color("#222222"), 2, 8))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color("#8a8a8a"))

	for s in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		t.set_stylebox(s, "CheckBox", StyleBoxEmpty.new())
	for c in ["font_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", ACCENT)
	t.set_color("font_hover_pressed_color", "CheckBox", ACCENT)

	for type_name in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type_name, box(SCREEN_LIGHT, 6, SCREEN_LINE, 2, 8))
		t.set_stylebox("read_only", type_name, box(SCREEN_LIGHT, 6, SCREEN_LINE, 2, 8))
		t.set_stylebox("focus", type_name, outline(ACCENT, 6, 2))
		t.set_color("font_color", type_name, TEXT)
		t.set_color("font_placeholder_color", type_name, TEXT_DIM)
		t.set_color("caret_color", type_name, ACCENT)
		t.set_color("selection_color", type_name, SELECT)

	t.set_stylebox("panel", "Tree", box(SCREEN_LIGHT, 6, SCREEN_LINE, 2, 4))
	t.set_stylebox("focus", "Tree", StyleBoxEmpty.new())
	t.set_stylebox("selected", "Tree", box(SELECT, 4, Color.TRANSPARENT, 0, 2))
	t.set_stylebox("selected_focus", "Tree", box(SELECT, 4, Color.TRANSPARENT, 0, 2))
	t.set_stylebox("hovered", "Tree", box(Color("#22402f"), 4, Color.TRANSPARENT, 0, 2))
	t.set_stylebox("cursor", "Tree", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "Tree", StyleBoxEmpty.new())
	for s in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		t.set_stylebox(s, "Tree", box(Color("#0b1510"), 0, SCREEN_LINE, 0, 6))
	t.set_color("font_color", "Tree", TEXT)
	t.set_color("font_selected_color", "Tree", Color.WHITE)
	t.set_color("title_button_color", "Tree", ACCENT)
	t.set_color("guide_color", "Tree", Color.TRANSPARENT)
	t.set_color("relationship_line_color", "Tree", Color.TRANSPARENT)
	t.set_constant("v_separation", "Tree", 6)

	t.set_color("font_color", "Label", TEXT)

	t.set_stylebox("panel", "PopupMenu", box(Color("#1f1f1f"), 6, ACCENT, 2, 6))
	t.set_stylebox("hover", "PopupMenu", box(BTN_DOWN, 4))
	t.set_color("font_color", "PopupMenu", Color.WHITE)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)

	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	for bar in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", bar, box(Color("#0b1510"), 4, Color.TRANSPARENT, 0, 2))
		t.set_stylebox("grabber", bar, box(SCREEN_LINE, 4))
		t.set_stylebox("grabber_highlight", bar, box(TEXT_DIM, 4))
		t.set_stylebox("grabber_pressed", bar, box(ACCENT, 4))

	return t
