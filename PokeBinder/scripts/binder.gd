extends Control

const Store = preload("res://scripts/store.gd")
const Dex = preload("res://scripts/tcgdex.gd")
const DexTheme = preload("res://scripts/dex_theme.gd")

const PER_PAGE := 9
const SORTS := ["BY TYPE", "BY NAME", "NEWEST FIRST"]
const PAGE_BG := Color("#1b1b2a")
const PAGE_EDGE := Color("#3b3b58")
const EMPTY_BG := Color(1, 1, 1, 0.03)

var store: Store
var dex: Dex
var describe: Callable
var group_of: Callable
var types: Array = []
var type_colors: Dictionary = {}
var phone := false
var per_spread := PER_PAGE * 2
var press_pos := Vector2.ZERO
var pressing := false

var cards: Array = []
var spread := 0
var sort_mode := 0
var load_token := 0
var pockets: Array = []
var page_labels: Array = []
var spread_box: HBoxContainer
var page_info: Label
var prev_btn: Button
var next_btn: Button
var overlay: ColorRect
var big_image: TextureRect
var big_info: Label
var big_index := -1
var big_token := 0


func _ready() -> void:
	var page_count: int = 1 if phone else 2
	per_spread = PER_PAGE * page_count
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 8)
	add_child(col)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	col.add_child(bar)
	prev_btn = Button.new()
	prev_btn.text = "◀" if phone else "◀  BACK"
	prev_btn.custom_minimum_size = Vector2(56 if phone else 130, 40)
	prev_btn.focus_mode = Control.FOCUS_NONE
	prev_btn.pressed.connect(flip.bind(-1))
	bar.add_child(prev_btn)
	page_info = Label.new()
	page_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_info.add_theme_font_size_override("font_size", 13 if phone else 17)
	page_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page_info.add_theme_color_override("font_color", DexTheme.TEXT)
	bar.add_child(page_info)
	var sort := OptionButton.new()
	for s in SORTS:
		sort.add_item(s)
	sort.focus_mode = Control.FOCUS_NONE
	sort.custom_minimum_size = Vector2(120 if phone else 170, 40)
	sort.item_selected.connect(_on_sort)
	bar.add_child(sort)
	next_btn = Button.new()
	next_btn.text = "▶" if phone else "NEXT  ▶"
	next_btn.custom_minimum_size = Vector2(56 if phone else 130, 40)
	next_btn.focus_mode = Control.FOCUS_NONE
	next_btn.pressed.connect(flip.bind(1))
	bar.add_child(next_btn)

	spread_box = HBoxContainer.new()
	spread_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread_box.add_theme_constant_override("separation", 6)
	spread_box.mouse_filter = Control.MOUSE_FILTER_STOP
	spread_box.gui_input.connect(_on_spread_input)
	col.add_child(spread_box)
	for side in page_count:
		if side == 1:
			var spine := ColorRect.new()
			spine.color = PAGE_EDGE
			spine.custom_minimum_size = Vector2(6, 0)
			spine.mouse_filter = Control.MOUSE_FILTER_PASS
			spread_box.add_child(spine)
		var page := PanelContainer.new()
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.mouse_filter = Control.MOUSE_FILTER_PASS
		page.add_theme_stylebox_override("panel", DexTheme.box(PAGE_BG, 10, PAGE_EDGE, 3, 12))
		spread_box.add_child(page)
		var inner := VBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_PASS
		inner.add_theme_constant_override("separation", 6)
		page.add_child(inner)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		inner.add_child(grid)
		for _i in PER_PAGE:
			pockets.append(_make_pocket(grid))
		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", DexTheme.TEXT_DIM)
		inner.add_child(lbl)
		page_labels.append(lbl)

	overlay = _build_overlay()
	add_child(overlay)


func _pocket_style(bg: Color, hover: bool) -> StyleBoxFlat:
	var edge: Color = DexTheme.ACCENT if hover else Color(1, 1, 1, 0.16)
	return DexTheme.box(bg, 6, edge, 2, 4)


func _make_pocket(grid: GridContainer) -> Dictionary:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(70, 98)
	if phone:
		p.custom_minimum_size = Vector2(100, 140)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_theme_stylebox_override("panel", _pocket_style(EMPTY_BG, false))
	grid.add_child(p)
	var aspect := AspectRatioContainer.new()
	aspect.ratio = 0.716
	aspect.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_child(aspect)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	aspect.add_child(holder)
	var tex := TextureRect.new()
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(tex)
	var name_lbl := Label.new()
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", Color.WHITE)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(name_lbl)
	var qty := Label.new()
	qty.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	qty.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	qty.add_theme_font_size_override("font_size", 20)
	qty.add_theme_color_override("font_color", DexTheme.ACCENT)
	qty.add_theme_color_override("font_outline_color", Color.BLACK)
	qty.add_theme_constant_override("outline_size", 8)
	qty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	qty.set_anchors_preset(Control.PRESET_FULL_RECT)
	qty.offset_right = -2
	holder.add_child(qty)
	var d := {"panel": p, "tex": tex, "name": name_lbl, "qty": qty, "index": -1, "bg": EMPTY_BG}
	p.mouse_entered.connect(_on_pocket_hover.bind(d, true))
	p.mouse_exited.connect(_on_pocket_hover.bind(d, false))
	return d


func _on_pocket_hover(d: Dictionary, hover: bool) -> void:
	var p: PanelContainer = d["panel"]
	var on := hover and int(d["index"]) >= 0
	p.add_theme_stylebox_override("panel", _pocket_style(d["bg"], on))


func _on_spread_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		flip(1)
	elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		flip(-1)
	elif mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			pressing = true
			press_pos = mb.global_position
		elif pressing:
			pressing = false
			var delta := mb.global_position - press_pos
			if absf(delta.x) > 50.0 and absf(delta.x) > absf(delta.y):
				flip(-1 if delta.x > 0.0 else 1)
			elif delta.length() < 20.0:
				_tap_at(mb.global_position)


func _tap_at(pos: Vector2) -> void:
	for d in pockets:
		var p: PanelContainer = d["panel"]
		if int(d["index"]) >= 0 and p.get_global_rect().has_point(pos):
			_open(int(d["index"]))
			return


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if key.keycode == KEY_RIGHT:
		if overlay.visible:
			_step_big(1)
		else:
			flip(1)
	elif key.keycode == KEY_LEFT:
		if overlay.visible:
			_step_big(-1)
		else:
			flip(-1)
	elif key.keycode == KEY_ESCAPE and overlay.visible:
		_close()
	else:
		return
	get_viewport().set_input_as_handled()


func _on_sort(i: int) -> void:
	sort_mode = i
	spread = 0
	refresh()


func spread_count() -> int:
	return maxi(1, ceili(float(cards.size()) / float(per_spread)))


func refresh() -> void:
	cards = store.cards.values()
	cards.sort_custom(_less)
	spread = clampi(spread, 0, spread_count() - 1)
	_render()


func _type_rank(c: Dictionary) -> int:
	var t: Array = c.get("types", [])
	if t.is_empty():
		return 99
	var i := types.find(str(t[0]))
	return 98 if i < 0 else i


func _sort_key(c: Dictionary) -> String:
	var nm := Store.norm(str(c.get("name", "")))
	if sort_mode == 1:
		return "%s|%s" % [nm, c.get("key", "")]
	var g: int = group_of.call(c)
	return "%d|%03d|%s|%s" % [g, _type_rank(c), nm, c.get("key", "")]


func _less(a: Dictionary, b: Dictionary) -> bool:
	if sort_mode == 2:
		var da := str(a.get("added", ""))
		var db := str(b.get("added", ""))
		if da != db:
			return da > db
	return _sort_key(a) < _sort_key(b)


func flip(dir: int) -> void:
	var target := clampi(spread + dir, 0, spread_count() - 1)
	if target == spread:
		return
	spread = target
	_render()
	spread_box.modulate.a = 0.2
	spread_box.position.x += 40.0 * dir
	var tw := create_tween().set_parallel(true)
	tw.tween_property(spread_box, "modulate:a", 1.0, 0.18)
	tw.tween_property(spread_box, "position:x", spread_box.position.x - 40.0 * dir, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _render() -> void:
	load_token += 1
	var tok := load_token
	var base := spread * per_spread
	for i in pockets.size():
		var d: Dictionary = pockets[i]
		var idx := base + i
		var tex_rect: TextureRect = d["tex"]
		var name_lbl: Label = d["name"]
		var qty_lbl: Label = d["qty"]
		tex_rect.texture = null
		if idx >= cards.size():
			d["index"] = -1
			d["bg"] = EMPTY_BG
			name_lbl.text = ""
			qty_lbl.text = ""
			_on_pocket_hover(d, false)
			continue
		d["index"] = idx
		var c: Dictionary = cards[idx]
		var q := int(c.get("qty", 1))
		qty_lbl.text = "x%d" % q if q > 1 else ""
		name_lbl.text = str(c.get("name", ""))
		var bg := Color(1, 1, 1, 0.06)
		var image := str(c.get("image", ""))
		var matched: bool = c.get("matched", false)
		if not (matched and image != ""):
			var t: Array = c.get("types", [])
			if not t.is_empty() and type_colors.has(str(t[0])):
				var tc: Color = type_colors[str(t[0])]
				bg = tc.darkened(0.35)
		d["bg"] = bg
		_on_pocket_hover(d, false)
		if matched and image != "":
			_load_pocket(d, idx, str(c.get("id", "")), image, tok)
	var count := page_labels.size()
	var first := spread * count + 1
	for i in count:
		page_labels[i].text = "PAGE %d" % (first + i)
	if count == 1:
		page_info.text = "PAGE %d OF %d  ·  %d CARDS" % [first, spread_count(), cards.size()]
	else:
		page_info.text = "PAGES %d-%d OF %d   ·   %d DIFFERENT CARDS" % [first, first + 1, spread_count() * 2, cards.size()]
	prev_btn.disabled = spread == 0
	next_btn.disabled = spread >= spread_count() - 1


func _load_pocket(d: Dictionary, idx: int, id: String, image: String, tok: int) -> void:
	var tex: Texture2D = await dex.load_texture(id, image, "low")
	if tok != load_token or int(d["index"]) != idx or tex == null:
		return
	var tex_rect: TextureRect = d["tex"]
	var name_lbl: Label = d["name"]
	tex_rect.texture = tex
	name_lbl.text = ""


func _build_overlay() -> ColorRect:
	var o := ColorRect.new()
	o.color = Color(0, 0, 0, 0.8)
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	o.visible = false
	o.gui_input.connect(_on_overlay_input)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	o.add_child(center)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", DexTheme.box(DexTheme.SCREEN, 12, DexTheme.ACCENT, 3, 10 if phone else 16))
	center.add_child(panel)
	var row: BoxContainer
	if phone:
		row = VBoxContainer.new()
	else:
		row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10 if phone else 18)
	panel.add_child(row)
	big_image = TextureRect.new()
	big_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	big_image.custom_minimum_size = Vector2(280, 380) if phone else Vector2(280, 390)
	row.add_child(big_image)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(290, 0) if phone else Vector2(340, 0)
	side.add_theme_constant_override("separation", 12)
	row.add_child(side)
	big_info = Label.new()
	big_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	big_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	big_info.add_theme_font_size_override("font_size", 14 if phone else 17)
	big_info.add_theme_color_override("font_color", DexTheme.TEXT)
	side.add_child(big_info)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	side.add_child(btns)
	for spec in [["◀", -1], ["CLOSE", 0], ["▶", 1]]:
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(60, 40)
		var step: int = spec[1]
		if step == 0:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(_close)
		else:
			b.pressed.connect(_step_big.bind(step))
		btns.add_child(b)
	return o


func _on_overlay_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_close()


func _open(idx: int) -> void:
	if idx < 0 or idx >= cards.size():
		return
	big_index = idx
	overlay.visible = true
	big_token += 1
	var tok := big_token
	var c: Dictionary = cards[idx]
	big_info.text = describe.call(c, true)
	big_image.texture = null
	var image := str(c.get("image", ""))
	if c.get("matched", false) and image != "":
		var low: Texture2D = await dex.load_texture(str(c.get("id", "")), image, "low")
		if tok == big_token and low != null:
			big_image.texture = low
		var high: Texture2D = await dex.load_texture(str(c.get("id", "")), image, "high")
		if tok == big_token and high != null:
			big_image.texture = high


func _step_big(dir: int) -> void:
	var idx := clampi(big_index + dir, 0, cards.size() - 1)
	if idx == big_index:
		return
	var target_spread := floori(float(idx) / float(per_spread))
	if target_spread != spread:
		spread = target_spread
		_render()
	_open(idx)


func _close() -> void:
	overlay.visible = false
	big_token += 1
