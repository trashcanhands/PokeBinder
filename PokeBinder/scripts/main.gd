extends Control

const Store = preload("res://scripts/store.gd")
const Dex = preload("res://scripts/tcgdex.gd")
const ListParser = preload("res://scripts/list_parser.gd")
const AppLog = preload("res://scripts/applog.gd")
const Header = preload("res://scripts/header.gd")
const Sync = preload("res://scripts/sync.gd")
const Binder = preload("res://scripts/binder.gd")
const DexTheme = preload("res://scripts/dex_theme.gd")
const Planner = preload("res://scripts/deck_planner.gd")
const Builder = preload("res://scripts/deck_builder.gd")

const TYPES := ["Grass", "Fire", "Water", "Lightning", "Psychic", "Fighting", "Darkness", "Metal", "Fairy", "Dragon", "Colorless"]
const TYPE_COLORS := {
	"Grass": Color("#7ac74c"),
	"Fire": Color("#ee8130"),
	"Water": Color("#6390f0"),
	"Lightning": Color("#f7d02c"),
	"Psychic": Color("#c66fd8"),
	"Fighting": Color("#c9774a"),
	"Darkness": Color("#a08e7e"),
	"Metal": Color("#b7b7ce"),
	"Fairy": Color("#f4a6d7"),
	"Dragon": Color("#c9a227"),
	"Colorless": Color("#e0e0d0"),
}
const MAX_RESULTS := 60
const GROUPS := ["POKéMON", "SUPPORTERS", "ITEMS", "TOOLS", "STADIUMS", "ENERGY", "NOT LOOKED UP YET"]
const COL_TITLES := ["CARD", "TYPE", "KIND", "SET", "QTY"]
const WANT_TITLES := ["", "CARD", "FOUND", "WANT", "DECK"]
const PHONE_WIDTH := 420.0
const TEXT := Color("#c8f7d2")
const TEXT_DIM := Color("#73a183")
const ACCENT := Color("#ffcb05")
const DONE := Color("#5f8f6e")

var store: Store
var dex: Dex
var header: Header
var binder: Binder
var phone := false
var tile_w := 124
var sheets: Dictionary = {}
var col_cols: Array = [0, 1, 2, 3, 4]
var pages: Array = []
var tab_buttons: Array = []
var stats_label: Label
var status_label: Label

var col_search: LineEdit
var col_cat: OptionButton
var col_type: OptionButton
var col_tree: Tree
var col_summary: Label
var det_image: TextureRect
var det_info: Label
var det_minus: Button
var det_plus: Button
var det_match: Button
var det_delete: Button
var selected_key := ""
var detail_token := 0

var add_name: LineEdit
var era_check: CheckBox
var match_bar: HBoxContainer
var match_label: Label
var results_grid: GridContainer
var paste_box: TextEdit
var import_label: Label
var prev_image: TextureRect
var prev_info: Label
var add_qty: SpinBox
var add_btn: Button
var preview_info: Dictionary = {}
var match_key := ""
var search_token := 0
var preview_token := 0
var tiles: Array = []
var all_results: Array = []
var shown_count := 0
var results_filter: LineEdit
var more_btn: Button
var detail_blobs: Dictionary = {}
var details_for_token := -1
var details_pending := 0
var details_total := 0
var collapsed_groups: Dictionary = {}
var sort_col := 0
var sort_asc := true
var want_sort_col := 1
var want_sort_asc := true

var want_tree: Tree
var deck_box: VBoxContainer
var deck_plan: Dictionary = {}
var deck_lists: Array = []
var want_progress: Label
var want_hide: CheckBox
var want_name: LineEdit
var want_qty: SpinBox
var want_deck: LineEdit
var want_sel := -1
var touch_drag: Dictionary = {}
var fling_tween: Tween
var tap_key := ""
var sync: Sync
var tap_time := 0


func _ready() -> void:
	AppLog.write("Silas's Pokedex started on Godot %s" % Engine.get_version_info()["string"])
	phone = OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--phone")
	if phone:
		_setup_phone()
	elif not Engine.is_embedded_in_editor():
		DisplayServer.window_set_min_size(Vector2i(1100, 720))
	theme = DexTheme.build()
	if phone:
		for bar in ["VScrollBar", "HScrollBar"]:
			theme.set_stylebox("scroll", bar, DexTheme.box(Color("#0b1510"), 6, Color.TRANSPARENT, 0, 9))
			theme.set_stylebox("grabber", bar, DexTheme.box(DexTheme.SCREEN_LINE, 6, Color.TRANSPARENT, 0, 9))
			theme.set_stylebox("grabber_highlight", bar, DexTheme.box(DexTheme.TEXT_DIM, 6, Color.TRANSPARENT, 0, 9))
			theme.set_stylebox("grabber_pressed", bar, DexTheme.box(DexTheme.ACCENT, 6, Color.TRANSPARENT, 0, 9))
	store = Store.new()
	dex = Dex.new()
	add_child(dex)
	_build_ui()
	store.changed.connect(_refresh_all)
	dex.busy_changed.connect(_on_busy)
	_refresh_all()
	_show_page(0)
	_status("Ready. %d cards in the binder." % store.total_cards())
	sync = Sync.new()
	add_child(sync)
	sync.merged.connect(_backfill_details)
	sync.notice.connect(_status)
	sync.setup(store)
	_backfill_details()


func _setup_phone() -> void:
	tile_w = 112
	col_cols = [0, 1, 4]
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
		var screen := DisplayServer.screen_get_size()
		var px := float(mini(screen.x, screen.y))
		get_window().content_scale_factor = maxf(1.0, px / PHONE_WIDTH)
	elif not Engine.is_embedded_in_editor():
		get_window().size = Vector2i(430, 900)


func _fit_phone_frame(margin: MarginContainer) -> void:
	var side := maxi(6, int((margin.size.x - PHONE_WIDTH) / 2.0))
	margin.add_theme_constant_override("margin_left", side)
	margin.add_theme_constant_override("margin_right", side)


func _backfill_details() -> void:
	var todo: Array = []
	for c in store.cards.values():
		if c.get("matched", false) and (not c.has("attacks") or str(c.get("image", "")) == "" or str(c.get("category", "")) == ""):
			todo.append(str(c["key"]))
	if todo.is_empty():
		return
	var updated := 0
	for key in todo:
		if not store.cards.has(key):
			continue
		var full: Dictionary = await dex.get_card(str(store.cards[key].get("id", "")))
		if full.is_empty() or not store.cards.has(key):
			continue
		var info := Dex.card_info(full)
		for f in info.keys():
			store.cards[key][f] = info[f]
		updated += 1
	if updated > 0:
		store.notify()
		AppLog.write("Filled in details for %d cards" % updated)


func _label(text: String, font_size: int = 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _two_pane(left: Control, right: Control, sheet_name: String) -> Control:
	if not phone:
		var page := HBoxContainer.new()
		page.add_theme_constant_override("separation", 16)
		page.add_child(left)
		page.add_child(right)
		return page
	var root := Control.new()
	left.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(left)
	var sheet := PanelContainer.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.add_theme_stylebox_override("panel", DexTheme.box(DexTheme.SCREEN, 0, Color.TRANSPARENT, 0, 2))
	sheet.visible = false
	root.add_child(sheet)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	sheet.add_child(v)
	var back := _button("◀  BACK", func() -> void: sheet.visible = false)
	back.custom_minimum_size = Vector2(0, 42)
	v.add_child(back)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	right.custom_minimum_size = Vector2.ZERO
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(right)
	sheets[sheet_name] = sheet
	return root


func _show_sheet(sheet_name: String) -> void:
	if sheets.has(sheet_name):
		sheets[sheet_name].visible = true


func _hide_sheet(sheet_name: String) -> void:
	if sheets.has(sheet_name):
		sheets[sheet_name].visible = false


func _card_rect() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(0, 470) if phone else Vector2(240, 300)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return r


func _status(text: String) -> void:
	status_label.text = "> " + text


func _on_busy(is_busy: bool) -> void:
	header.busy = is_busy


func _build_ui() -> void:
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", DexTheme.box(DexTheme.RED, 0))
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6 if phone else 16)
	add_child(margin)
	if phone and not OS.has_feature("mobile"):
		margin.resized.connect(_fit_phone_frame.bind(margin))
		_fit_phone_frame(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	header = Header.new()
	header.compact = phone
	col.add_child(header)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4 if phone else 10)
	col.add_child(tab_row)
	var group := ButtonGroup.new()
	var names := ["BINDER", "MY CARDS", "ADD CARDS", "WANT LIST", "DECKS"]
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(0, 44) if phone else Vector2(170, 44)
		if phone:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 13 if phone else 18)
		b.add_theme_stylebox_override("pressed", DexTheme.box(DexTheme.ACCENT, 8, DexTheme.INK, 2, 8))
		b.add_theme_stylebox_override("hover_pressed", DexTheme.box(DexTheme.ACCENT, 8, DexTheme.INK, 2, 8))
		b.add_theme_color_override("font_pressed_color", DexTheme.INK)
		b.add_theme_color_override("font_hover_pressed_color", DexTheme.INK)
		b.pressed.connect(_show_page.bind(i))
		tab_row.add_child(b)
		tab_buttons.append(b)
	stats_label = _label("", 20, Color.WHITE)
	stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tab_row.add_child(stats_label)
	stats_label.visible = not phone

	var bezel := PanelContainer.new()
	bezel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bezel.add_theme_stylebox_override("panel", DexTheme.box(DexTheme.BEZEL, 16, DexTheme.BEZEL_DARK, 3, 6 if phone else 14))
	col.add_child(bezel)
	var bezel_col := VBoxContainer.new()
	bezel_col.add_theme_constant_override("separation", 10)
	bezel.add_child(bezel_col)

	var screen := PanelContainer.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.add_theme_stylebox_override("panel", DexTheme.box(DexTheme.SCREEN, 8, Color("#0a120e"), 4, 6 if phone else 14))
	bezel_col.add_child(screen)
	binder = Binder.new()
	binder.store = store
	binder.dex = dex
	binder.describe = _describe
	binder.group_of = _group_of
	binder.types = TYPES
	binder.type_colors = TYPE_COLORS
	binder.phone = phone
	pages = [binder, _build_collection_page(), _build_add_page(), _build_want_page(), _build_deck_page()]
	for p in pages:
		screen.add_child(p)

	var lcd := PanelContainer.new()
	lcd.add_theme_stylebox_override("panel", DexTheme.box(DexTheme.LCD, 6, Color("#556b0a"), 2, 6))
	bezel_col.add_child(lcd)
	status_label = _label("", 15, DexTheme.LCD_TEXT)
	status_label.clip_text = not phone
	if phone:
		status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		status_label.max_lines_visible = 2
		status_label.add_theme_font_size_override("font_size", 13)
	lcd.add_child(status_label)


func _show_page(i: int) -> void:
	for sh in sheets.values():
		sh.visible = false
	for p in pages.size():
		pages[p].visible = p == i
	tab_buttons[i].set_pressed_no_signal(true)


func _refresh_all() -> void:
	stats_label.text = "%d CARDS" % store.total_cards()
	_refresh_collection()
	_refresh_wants()
	binder.refresh()
	if not preview_info.is_empty():
		prev_info.text = _describe(preview_info, false)


func _build_collection_page() -> Control:
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	left.add_child(bar)
	col_search = LineEdit.new()
	col_search.placeholder_text = "Search your cards or moves..."
	col_search.clear_button_enabled = true
	col_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_search.text_changed.connect(func(_t: String) -> void: _refresh_collection())
	bar.add_child(col_search)
	if phone:
		bar = HBoxContainer.new()
		bar.add_theme_constant_override("separation", 8)
		left.add_child(bar)
	col_cat = OptionButton.new()
	col_cat.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else Control.SIZE_FILL
	for t in ["All cards", "Pokémon", "Trainers", "Energy", "Not matched yet"]:
		col_cat.add_item(t)
	col_cat.item_selected.connect(func(_i: int) -> void: _refresh_collection())
	bar.add_child(col_cat)
	col_type = OptionButton.new()
	col_type.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else Control.SIZE_FILL
	col_type.add_item("Any type")
	for t in TYPES:
		col_type.add_item(t)
	col_type.item_selected.connect(func(_i: int) -> void: _refresh_collection())
	bar.add_child(col_type)

	col_tree = Tree.new()
	col_tree.columns = col_cols.size()
	col_tree.hide_root = true
	col_tree.column_titles_visible = true
	col_tree.select_mode = Tree.SELECT_ROW
	col_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col_tree.column_title_clicked.connect(_on_col_title_clicked)
	col_tree.set_column_expand_ratio(0, 3)
	var set_i := col_cols.find(3)
	if set_i >= 0:
		col_tree.set_column_expand_ratio(set_i, 2)
	var qty_i := col_cols.find(4)
	col_tree.set_column_expand(qty_i, false)
	col_tree.set_column_custom_minimum_width(qty_i, 56 if phone else 70)
	col_tree.item_selected.connect(_on_col_selected)
	col_tree.item_mouse_selected.connect(func(_pos: Vector2, _mb: int) -> void: _show_sheet("cards"))
	col_tree.item_collapsed.connect(_on_group_collapsed)
	left.add_child(col_tree)
	_thumb_scroll(col_tree)
	col_summary = _label("", 13 if phone else 14, TEXT_DIM)
	col_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(col_summary)
	var share := HBoxContainer.new()
	share.add_theme_constant_override("separation", 8)
	left.add_child(share)
	var copy_btn := _button("COPY" if phone else "COPY CARDS", _on_copy_collection)
	var sync_btn := _button("SYNC", _open_sync)
	copy_btn.tooltip_text = "Copy the whole binder as text, to keep as a backup"
	sync_btn.tooltip_text = "Keep this binder in step with the other devices over the internet"
	for b in [copy_btn, sync_btn]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else Control.SIZE_FILL
		share.add_child(b)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(340, 0)
	right.add_theme_constant_override("separation", 8)
	det_image = _card_rect()
	right.add_child(det_image)
	det_info = _label("Pick a card from the list.", 15)
	det_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	det_info.custom_minimum_size = Vector2.ZERO if phone else Vector2(340, 0)
	right.add_child(det_info)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 6)
	right.add_child(btns)
	det_minus = _button("  -  ", func() -> void: store.change_qty(selected_key, -1))
	det_plus = _button("  +  ", func() -> void: store.change_qty(selected_key, 1))
	det_match = _button("FIND PRINTING", func() -> void: _start_match(selected_key))
	det_delete = _button("DELETE", _confirm_delete)
	for b in [det_minus, det_plus, det_match, det_delete]:
		btns.add_child(b)
	if phone:
		det_match.text = "PRINTING"
	return _two_pane(left, right, "cards")


func _on_copy_collection() -> void:
	DisplayServer.clipboard_set(store.export_text())
	_status("Copied %d cards as text. Paste them into a note or file to keep as a backup." % store.total_cards())


func _refresh_collection() -> void:
	col_tree.clear()
	var root := col_tree.create_item()
	var q := Store.norm(col_search.text)
	var cat := col_cat.selected
	var tsel := ""
	if col_type.selected > 0:
		tsel = TYPES[col_type.selected - 1]
	var shown := 0
	var keep: TreeItem = null
	var shown_titles: Array = []
	for lc in col_cols:
		shown_titles.append(COL_TITLES[lc])
	_update_titles(col_tree, shown_titles, col_cols.find(sort_col), sort_asc)
	var list := store.sorted_cards()
	if sort_col != 0 or not sort_asc:
		list.sort_custom(_col_less)
	var buckets: Array = []
	for _g in GROUPS:
		buckets.append([])
	for c in list:
		if not _passes(c, q, cat, tsel):
			continue
		buckets[_group_of(c)].append(c)
	for gi in GROUPS.size():
		var bucket: Array = buckets[gi]
		if bucket.is_empty():
			continue
		var group_name: String = GROUPS[gi]
		var head := col_tree.create_item(root)
		var copies := 0
		for c in bucket:
			copies += int(c["qty"])
		head.set_text(0, "%s  (%d)" % [group_name, bucket.size()])
		_cell(head, 4, "x%d" % copies)
		head.set_metadata(0, "group:" + group_name)
		for col in col_cols.size():
			head.set_selectable(col, false)
			head.set_custom_bg_color(col, Color(ACCENT, 0.18))
			head.set_custom_color(col, ACCENT)
		for c in bucket:
			shown += 1
			var it := col_tree.create_item(head)
			var matched: bool = c.get("matched", false)
			var nm := str(c["name"])
			if not matched:
				nm += "  ?"
			it.set_text(0, nm)
			var types: Array = c.get("types", [])
			_cell(it, 1, _join(types))
			if not types.is_empty() and TYPE_COLORS.has(str(types[0])):
				it.set_custom_color(col_cols.find(1), TYPE_COLORS[str(types[0])])
			_cell(it, 2, _kind_text(c))
			_cell(it, 3, str(c.get("set_name", "")))
			_cell(it, 4, "x%d" % int(c["qty"]))
			it.set_metadata(0, str(c["key"]))
			if not matched:
				it.set_custom_color(0, TEXT_DIM)
			if str(c["key"]) == selected_key:
				keep = it
		head.collapsed = collapsed_groups.get(group_name, false) and keep == null
	col_summary.text = "%d cards  ·  %d different  ·  %d not matched yet  ·  showing %d" % [store.total_cards(), store.cards.size(), store.unmatched_count(), shown]
	if keep != null:
		keep.select(0)
		col_tree.scroll_to_item(keep)
		_show_card_detail(selected_key)
	elif not store.cards.has(selected_key):
		_show_card_detail("")


func _cell(it: TreeItem, logical: int, text: String) -> void:
	var i := col_cols.find(logical)
	if i < 0:
		return
	it.set_text(i, text)
	if logical == 4:
		it.set_text_alignment(i, HORIZONTAL_ALIGNMENT_RIGHT)


func _group_of(c: Dictionary) -> int:
	var category := str(c.get("category", ""))
	if category == "Pokemon":
		return 0
	if category == "Energy":
		return 5
	if category == "Trainer":
		var tt := str(c.get("trainer_type", "")).to_lower()
		if tt.contains("supporter"):
			return 1
		if tt.contains("tool"):
			return 3
		if tt.contains("stadium"):
			return 4
		return 2
	return 6


func _thumb_scroll(tree: Tree) -> void:
	if phone:
		tree.gui_input.connect(_on_tree_touch.bind(tree))


func _tree_vbar(tree: Tree) -> VScrollBar:
	for ch in tree.get_children(true):
		if ch is VScrollBar:
			return ch as VScrollBar
	return null


func _on_tree_touch(event: InputEvent, tree: Tree) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			if tree.get_item_at_position(mb.position) == null:
				touch_drag = {}
				return
			if fling_tween != null:
				fling_tween.kill()
			touch_drag = {"tree": tree, "start": mb.position, "last": mb.position, "moved": false, "vel": 0.0, "t": Time.get_ticks_msec()}
			tree.accept_event()
		elif touch_drag.get("tree") == tree:
			var info := touch_drag
			touch_drag = {}
			tree.accept_event()
			if info["moved"]:
				var since: int = Time.get_ticks_msec() - int(info["t"])
				var vel: float = info["vel"] if since < 120 else 0.0
				_fling(tree, vel)
			else:
				_tree_tap(tree, mb.position)
		return
	var mm := event as InputEventMouseMotion
	if mm == null or touch_drag.get("tree") != tree:
		return
	tree.accept_event()
	var start: Vector2 = touch_drag["start"]
	var last: Vector2 = touch_drag["last"]
	var now := Time.get_ticks_msec()
	if not touch_drag["moved"] and absf(mm.position.y - start.y) > 14.0:
		touch_drag["moved"] = true
	if touch_drag["moved"]:
		var dy := mm.position.y - last.y
		var bar := _tree_vbar(tree)
		if bar != null:
			bar.value -= dy
		var dt: float = maxf(1.0, float(now - int(touch_drag["t"])))
		var inst := dy / dt * 1000.0
		touch_drag["vel"] = lerpf(float(touch_drag["vel"]), inst, 0.6)
	touch_drag["last"] = mm.position
	touch_drag["t"] = now


func _fling(tree: Tree, vel: float) -> void:
	if absf(vel) < 250.0:
		return
	var bar := _tree_vbar(tree)
	if bar == null:
		return
	var target := clampf(bar.value - vel * 0.35, bar.min_value, maxf(bar.min_value, bar.max_value - bar.page))
	fling_tween = create_tween()
	fling_tween.tween_property(bar, "value", target, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _tree_tap(tree: Tree, pos: Vector2) -> void:
	var it := tree.get_item_at_position(pos)
	if it == null:
		return
	if not it.is_selectable(0):
		it.collapsed = not it.collapsed
		return
	var key := str(it.get_metadata(0))
	var now := Time.get_ticks_msec()
	var double := key == tap_key and now - tap_time < 450
	tap_key = key
	tap_time = now
	it.select(0)
	if tree == col_tree:
		_on_col_selected()
		_show_sheet("cards")
	elif tree == want_tree:
		_on_want_selected()
		if double:
			_on_want_activated()


func _on_group_collapsed(item: TreeItem) -> void:
	var meta := str(item.get_metadata(0))
	if meta.begins_with("group:"):
		collapsed_groups[meta.substr(6)] = item.collapsed


func _update_titles(tree: Tree, titles: Array, col: int, asc: bool) -> void:
	for i in titles.size():
		var t: String = titles[i]
		if i == col:
			t += " ▲" if asc else " ▼"
		tree.set_column_title(i, t)


func _on_col_title_clicked(tree_column: int, _mouse_button: int) -> void:
	var column: int = col_cols[tree_column]
	if column == sort_col:
		sort_asc = not sort_asc
	else:
		sort_col = column
		sort_asc = column != 4
	_refresh_collection()


func _sort_value(c: Dictionary, col: int) -> Variant:
	match col:
		1:
			var types: Array = c.get("types", [])
			return "~" if types.is_empty() else _join(types).to_lower()
		2:
			var category := str(c.get("category", ""))
			var rank: int = {"Pokemon": 0, "Trainer": 1, "Energy": 2}.get(category, 3)
			var sub: String = str(c.get("stage", "")) if category == "Pokemon" else str(c.get("trainer_type", ""))
			sub = {"Basic": "0", "Stage1": "1", "Stage2": "2"}.get(sub, "3" + sub.to_lower())
			return "%d|%s" % [rank, sub]
		3:
			var sn := str(c.get("set_name", "")).to_lower()
			return "~" if sn == "" else sn
		4:
			return int(c.get("qty", 0))
	return Store.norm(str(c.get("name", "")))


func _col_less(a: Dictionary, b: Dictionary) -> bool:
	var va: Variant = _sort_value(a, sort_col)
	var vb: Variant = _sort_value(b, sort_col)
	if va != vb:
		return va < vb if sort_asc else va > vb
	return Store.norm(str(a["name"])) < Store.norm(str(b["name"]))


func _move_blob(c: Dictionary) -> String:
	var parts := PackedStringArray([str(c.get("name", ""))])
	for n in c.get("attacks", []):
		parts.append(str(n))
	for n in c.get("abilities", []):
		parts.append(str(n))
	return Store.norm(" | ".join(parts))


func _passes(c: Dictionary, q: String, cat: int, tsel: String) -> bool:
	if q != "" and not _move_blob(c).contains(q):
		return false
	var category := str(c.get("category", ""))
	var matched: bool = c.get("matched", false)
	if cat == 1 and category != "Pokemon":
		return false
	if cat == 2 and category != "Trainer":
		return false
	if cat == 3 and category != "Energy":
		return false
	if cat == 4 and matched:
		return false
	if tsel != "":
		var types: Array = c.get("types", [])
		if not types.has(tsel):
			return false
	return true


func _join(arr: Array) -> String:
	var ps := PackedStringArray()
	for a in arr:
		ps.append(str(a))
	return ", ".join(ps)


func _stage_text(stage: String) -> String:
	match stage:
		"Stage1":
			return "Stage 1"
		"Stage2":
			return "Stage 2"
	return stage


func _kind_text(c: Dictionary) -> String:
	var category := str(c.get("category", ""))
	if category == "Pokemon":
		var st := _stage_text(str(c.get("stage", "")))
		return st if st != "" else "Pokémon"
	if category == "Trainer":
		var tt := str(c.get("trainer_type", ""))
		return tt if tt != "" else "Trainer"
	if category == "Energy":
		return "Energy"
	return "?"


func _describe(c: Dictionary, in_binder: bool) -> String:
	var lines := PackedStringArray()
	var card_name := str(c.get("name", ""))
	lines.append(card_name.to_upper())
	var parts := PackedStringArray()
	var category := str(c.get("category", ""))
	if category == "Pokemon":
		parts.append("Pokémon")
		var st := _stage_text(str(c.get("stage", "")))
		if st != "":
			parts.append(st)
	elif category != "":
		parts.append(category)
		var tt := str(c.get("trainer_type", ""))
		if tt != "":
			parts.append(tt)
	var types: Array = c.get("types", [])
	if not types.is_empty():
		parts.append(_join(types))
	var hp := int(c.get("hp", 0))
	if hp > 0:
		parts.append("HP %d" % hp)
	if not parts.is_empty():
		lines.append("  ·  ".join(parts))
	var abilities: Array = c.get("abilities", [])
	if not abilities.is_empty():
		lines.append("Ability: %s" % _join(abilities))
	var attacks: Array = c.get("attacks", [])
	if not attacks.is_empty():
		lines.append("Moves: %s" % _join(attacks))
	var evo := str(c.get("evolve_from", ""))
	if evo != "":
		lines.append("Evolves from %s (you have %d)" % [evo, store.owned_by_name(evo)])
	var matched: bool = c.get("matched", true)
	if matched and str(c.get("set_name", "")) != "":
		lines.append("%s  #%s" % [c.get("set_name", ""), c.get("local_id", "")])
		var extra := PackedStringArray()
		if str(c.get("rarity", "")) != "":
			extra.append(str(c["rarity"]))
		if str(c.get("reg_mark", "")) != "":
			extra.append("Mark %s" % c["reg_mark"])
		if not extra.is_empty():
			lines.append("  ·  ".join(extra))
	elif not matched:
		lines.append("Not matched to a printing yet. Press FIND PRINTING to pick it.")
	var notes: Array = c.get("notes", [])
	if not notes.is_empty():
		lines.append("Notes: %s" % _join(notes))
	var owned := store.owned_by_name(card_name)
	if in_binder:
		lines.append("In binder: x%d   (x%d total named %s)" % [int(c.get("qty", 0)), owned, card_name])
	else:
		var exact := 0
		var k := "id:" + str(c.get("id", ""))
		if store.cards.has(k):
			exact = int(store.cards[k]["qty"])
		lines.append("You have x%d of this printing, x%d total named %s." % [exact, owned, card_name])
	var w := store.want_for_name(card_name)
	if not w.is_empty():
		lines.append("Want list: found %d of %d  (deck %s)" % [store.want_have(w), int(w["target"]), w.get("deck", "")])
	return "\n".join(lines)


func _on_col_selected() -> void:
	var it := col_tree.get_selected()
	if it != null and not str(it.get_metadata(0)).begins_with("group:"):
		_show_card_detail(str(it.get_metadata(0)))


func _show_card_detail(key: String) -> void:
	selected_key = key
	var has := store.cards.has(key)
	for b in [det_minus, det_plus, det_delete]:
		b.disabled = not has
	det_match.disabled = true
	detail_token += 1
	var tok := detail_token
	if not has:
		det_image.texture = null
		det_info.text = "Pick a card from the list."
		return
	var c: Dictionary = store.cards[key]
	det_info.text = _describe(c, true)
	var matched: bool = c.get("matched", false)
	det_match.disabled = false
	if phone:
		det_match.text = "PRINTING"
	else:
		det_match.text = "CHANGE PRINTING" if matched else "FIND PRINTING"
	var tex: Texture2D = null
	if matched:
		tex = await dex.load_texture(str(c.get("id", "")), str(c.get("image", "")), "high")
	if tok == detail_token:
		det_image.texture = tex


func _confirm_delete() -> void:
	if not store.cards.has(selected_key):
		return
	var key := selected_key
	var c: Dictionary = store.cards[key]
	_confirm("Remove every %s (x%d) from the binder?" % [c["name"], int(c["qty"])], func() -> void: _remove_card(key))


func _remove_card(key: String) -> void:
	store.remove(key)
	_hide_sheet("cards")


func _open_sync() -> void:
	var d := AcceptDialog.new()
	d.title = "SYNC"
	d.ok_button_text = "CLOSE"
	var w: int = 340 if phone else 500
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(w, 0)
	v.add_theme_constant_override("separation", 10)
	d.add_child(v)
	var state := _label(sync.status_text, 15, ACCENT)
	state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(state)
	sync.status_changed.connect(state.set_text)
	var help := _label("First device: paste the Firebase database address and tap CONNECT. That makes a shared binder.\nThen tap COPY LINK and send the link to the other devices (a text message is fine, it's short). Paste it there and tap CONNECT. After that everything syncs by itself.", 13, TEXT_DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(help)
	var edit := LineEdit.new()
	edit.placeholder_text = "Firebase address or sync link"
	edit.text = sync.link
	v.add_child(edit)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	v.add_child(row1)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	v.add_child(row2)
	var paste := _button("PASTE", func() -> void: edit.text = DisplayServer.clipboard_get().strip_edges())
	var connect_btn := _button("CONNECT", func() -> void:
		var err := sync.connect_to(edit.text)
		if err != "":
			state.text = err
		else:
			edit.text = sync.link)
	var copy := _button("COPY LINK", func() -> void:
		if sync.link == "":
			state.text = "Connect first, then copy the link."
			return
		DisplayServer.clipboard_set(sync.link)
		state.text = "Link copied. Send it to the other device, paste it there and tap CONNECT.")
	var now := _button("SYNC NOW", sync.sync_now)
	var off := _button("TURN OFF", func() -> void:
		sync.turn_off()
		edit.text = "")
	for b in [paste, connect_btn]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row1.add_child(b)
	for b in [copy, now, off]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(b)
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered(Vector2i(w + 30, 0))


func _notice(text: String) -> void:
	var d := AcceptDialog.new()
	d.dialog_text = text
	d.dialog_autowrap = true
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered(Vector2i(360, 0) if phone else Vector2i(480, 0))


func _confirm(text: String, on_yes: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = text
	d.dialog_autowrap = true
	d.confirmed.connect(on_yes)
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered(Vector2i(360, 0) if phone else Vector2i(480, 0))


func _build_add_page() -> Control:
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	left.add_child(bar)
	add_name = LineEdit.new()
	add_name.placeholder_text = "Card name, e.g. Litwick"
	add_name.clear_button_enabled = true
	add_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_name.text_submitted.connect(func(_t: String) -> void: _do_search())
	bar.add_child(add_name)
	bar.add_child(_button("SEARCH", _do_search))
	era_check = CheckBox.new()
	era_check.text = "Scarlet & Violet era only"
	era_check.toggled.connect(func(_on: bool) -> void: _rerun_search())
	if phone:
		left.add_child(era_check)
	else:
		bar.add_child(era_check)

	match_bar = HBoxContainer.new()
	match_bar.visible = false
	match_bar.add_theme_constant_override("separation", 8)
	match_label = _label("", 15, ACCENT)
	match_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	match_bar.add_child(match_label)
	match_bar.add_child(_button("STOP", _end_match))
	left.add_child(match_bar)

	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 8)
	left.add_child(frow)
	results_filter = LineEdit.new()
	results_filter.placeholder_text = "Narrow: number, set or move" if phone else "Narrow results: number on the card, set, or a move (e.g. 63, Surging, Thunderbolt)"
	results_filter.clear_button_enabled = true
	results_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results_filter.text_changed.connect(_on_filter_changed)
	frow.add_child(results_filter)
	more_btn = _button("SHOW MORE", _show_more)
	more_btn.visible = false
	frow.add_child(more_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	results_grid = GridContainer.new()
	results_grid.columns = 5
	results_grid.add_theme_constant_override("h_separation", 10)
	results_grid.add_theme_constant_override("v_separation", 10)
	results_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(results_grid)
	scroll.resized.connect(func() -> void: results_grid.columns = maxi(1, int(scroll.size.x / (tile_w + 14))))

	var paste_help := _label("PASTE A TYPED LIST  -  one card per line" if phone else "PASTE A TYPED LIST  -  one card per line, amounts like \"x2\", \"2 weedle\" or \"psychic - 9\"", 14, TEXT_DIM)
	paste_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(paste_help)
	paste_box = TextEdit.new()
	paste_box.custom_minimum_size = Vector2(0, 80 if phone else 130)
	paste_box.placeholder_text = "weedle\ngrubbin x2\nexcadrill ex\n\nenergy\npsychic - 9"
	left.add_child(paste_box)
	var irow := HBoxContainer.new()
	irow.add_theme_constant_override("separation", 10)
	irow.add_child(_button("IMPORT LIST", _on_import))
	import_label = _label("", 14, TEXT_DIM)
	import_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	irow.add_child(import_label)
	left.add_child(irow)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(340, 0)
	right.add_theme_constant_override("separation", 8)
	prev_image = _card_rect()
	right.add_child(prev_image)
	prev_info = _label("Search for a card, then click a picture to see it here.", 15)
	prev_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prev_info.custom_minimum_size = Vector2.ZERO if phone else Vector2(340, 0)
	right.add_child(prev_info)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 8)
	arow.add_child(_label("QTY", 16))
	add_qty = SpinBox.new()
	add_qty.min_value = 1
	add_qty.max_value = 99
	add_qty.value = 1
	arow.add_child(add_qty)
	add_btn = _button("ADD TO BINDER", _on_add_pressed)
	add_btn.disabled = true
	add_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arow.add_child(add_btn)
	right.add_child(arow)
	right.add_child(_button("ADD BY NAME ONLY (NO PICTURE)", _on_add_name_only))
	return _two_pane(left, right, "add")


func _rerun_search() -> void:
	if add_name.text.strip_edges().length() >= 2:
		_do_search()


func _clear_results() -> void:
	for c in results_grid.get_children():
		c.queue_free()
	tiles.clear()


func _do_search() -> void:
	var q := add_name.text.strip_edges()
	if q.length() < 2:
		_status("Type at least 2 letters of the card name.")
		return
	search_token += 1
	var tok := search_token
	all_results = []
	_clear_results()
	more_btn.visible = false
	_status("Searching for \"%s\"..." % q)
	var results: Array = await dex.search(q)
	if tok != search_token:
		return
	if era_check.button_pressed:
		results = results.filter(func(r: Dictionary) -> bool: return Dex.is_modern(str(r.get("id", ""))))
	if results.is_empty():
		if dex.last_error != "":
			_status("Couldn't reach the card database (%s). Try again in a moment." % dex.last_error)
		else:
			_status("No cards found for \"%s\". Check the spelling, or use ADD BY NAME ONLY." % q)
		return
	all_results = results
	_render_results()
	if results_filter.text.strip_edges() != "":
		_ensure_details()


func _result_matches(r: Dictionary, f: String) -> bool:
	var id := str(r.get("id", ""))
	var parts := Dex.split_id(id)
	var set_id := parts[0].to_lower()
	var local := parts[1].to_lower()
	if dex.set_name_for(parts[0]).to_lower().contains(f) or set_id.contains(f):
		return true
	if f.is_valid_int() and local.lstrip("0") == f.lstrip("0"):
		return true
	if local == f:
		return true
	if str(detail_blobs.get(id, "")).contains(f):
		return true
	return str(r.get("name", "")).to_lower().contains(f)


func _on_filter_changed(_t: String) -> void:
	_render_results()
	if results_filter.text.strip_edges() != "":
		_ensure_details()


func _ensure_details() -> void:
	if details_for_token == search_token or all_results.is_empty():
		return
	details_for_token = search_token
	var todo: Array = []
	for r in all_results:
		var id := str(r.get("id", ""))
		if not detail_blobs.has(id):
			todo.append(id)
	if todo.is_empty():
		return
	details_pending = todo.size()
	details_total = todo.size()
	_status("Checking moves on %d printings..." % details_total)
	for id in todo:
		_fetch_detail(id, search_token)


func _fetch_detail(id: String, tok: int) -> void:
	var full: Dictionary = await dex.get_card(id)
	if not full.is_empty():
		detail_blobs[id] = Dex.search_blob(full)
	if tok != search_token:
		return
	details_pending -= 1
	if details_pending <= 0:
		if results_filter.text.strip_edges() != "":
			_render_results()
	elif details_pending % 40 == 0:
		_status("Checking moves on %d printings... %d left" % [details_total, details_pending])


func _filtered_results() -> Array:
	var f := results_filter.text.strip_edges().to_lower()
	if f == "":
		return all_results
	return all_results.filter(func(r: Dictionary) -> bool: return _result_matches(r, f))


func _render_results() -> void:
	_clear_results()
	shown_count = 0
	_show_more()


func _show_more() -> void:
	var list := _filtered_results()
	var stop := mini(shown_count + MAX_RESULTS, list.size())
	for i in range(shown_count, stop):
		results_grid.add_child(_make_tile(list[i]))
	shown_count = stop
	var left := list.size() - shown_count
	more_btn.visible = left > 0
	more_btn.text = "SHOW MORE (%d)" % left
	var q := add_name.text.strip_edges()
	if all_results.is_empty():
		return
	if list.is_empty():
		_status("None of the %d printings of \"%s\" match \"%s\"." % [all_results.size(), q, results_filter.text.strip_edges()])
	elif list.size() < all_results.size():
		_status("%d of %d printings of \"%s\" match the filter. Showing %d." % [list.size(), all_results.size(), q, shown_count])
	else:
		_status("Found %d printings of \"%s\". Showing %d. Type the number from the card in the filter box to narrow it down." % [list.size(), q, shown_count])


func _tile_style(selected: bool) -> StyleBoxFlat:
	if selected:
		return DexTheme.box(Color("#0b1510"), 6, ACCENT, 3, 3)
	return DexTheme.box(Color("#0b1510"), 6, DexTheme.SCREEN_LINE, 2, 3)


func _make_tile(brief: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _tile_style(false))
	box.add_child(frame)
	var btn := TextureButton.new()
	btn.custom_minimum_size = Vector2(tile_w, int(tile_w * 1.395))
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	btn.tooltip_text = "%s\n%s  #%s" % [brief.get("name", ""), dex.set_name_for(Dex.split_id(str(brief.get("id", "")))[0]), Dex.split_id(str(brief.get("id", "")))[1]]
	btn.pressed.connect(_on_result_pressed.bind(brief, frame))
	frame.add_child(btn)
	var image := str(brief.get("image", ""))
	if image == "":
		var none := _label("%s\n(no picture)" % brief.get("name", ""), 13, TEXT_DIM)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.set_anchors_preset(Control.PRESET_FULL_RECT)
		none.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(none)
	var parts := Dex.split_id(str(brief.get("id", "")))
	var lbl := _label("%s\n#%s" % [dex.set_name_for(parts[0]), parts[1]], 12, TEXT_DIM)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.custom_minimum_size = Vector2(tile_w, 0)
	lbl.clip_text = true
	box.add_child(lbl)
	tiles.append(frame)
	if image != "":
		_load_tile_texture(btn, str(brief.get("id", "")), image)
	return box


func _load_tile_texture(btn: TextureButton, id: String, image: String) -> void:
	var tex: Texture2D = await dex.load_texture(id, image, "low")
	if is_instance_valid(btn) and tex != null:
		btn.texture_normal = tex


func _on_result_pressed(brief: Dictionary, frame: PanelContainer) -> void:
	for f in tiles:
		if is_instance_valid(f):
			f.add_theme_stylebox_override("panel", _tile_style(f == frame))
	preview_token += 1
	var tok := preview_token
	preview_info = {}
	add_btn.disabled = true
	prev_image.texture = null
	_show_sheet("add")
	prev_info.text = "Loading %s..." % brief.get("name", "")
	var full: Dictionary = await dex.get_card(str(brief.get("id", "")))
	if tok != preview_token:
		return
	if full.is_empty():
		prev_info.text = "Couldn't load that card. Try again or pick another."
		return
	preview_info = Dex.card_info(full)
	prev_info.text = _describe(preview_info, false)
	add_btn.disabled = false
	var tex: Texture2D = await dex.load_texture(str(preview_info["id"]), str(preview_info["image"]), "high")
	if tok == preview_token:
		prev_image.texture = tex


func _on_add_pressed() -> void:
	if preview_info.is_empty():
		return
	var qty := int(add_qty.value)
	var nm := str(preview_info["name"])
	var set_label := str(preview_info.get("set_name", ""))
	if match_key != "" and store.cards.has(match_key):
		if match_key == "id:" + str(preview_info["id"]):
			_status("That's the printing it already has. Pick a different one, or press STOP.")
			return
		var left := store.match_unresolved(match_key, preview_info, qty)
		if left > 0:
			add_qty.value = left
			_set_match_label(left)
			_status("Matched %d. %d more still to match - pick the next printing." % [qty, left])
		else:
			_end_match()
			_hide_sheet("add")
			_status("Matched %s x%d to %s." % [nm, qty, set_label])
	else:
		var hit := store.bump_found(nm, qty, false)
		store.add_card(preview_info, qty)
		_hide_sheet("add")
		if hit != "":
			_status("Added %s x%d (%s) and ticked it off the want list." % [nm, qty, set_label])
		else:
			_status("Added %s x%d (%s)." % [nm, qty, set_label])


func _on_add_name_only() -> void:
	var nm := ListParser.clean_name(add_name.text, false)
	if nm == "":
		_status("Type a card name first.")
		return
	var qty := int(add_qty.value)
	store.add_unresolved(nm, qty)
	_status("Added %s x%d without a picture. Match it later with FIND PRINTING." % [nm, qty])


func _start_match(key: String) -> void:
	if not store.cards.has(key):
		return
	var c: Dictionary = store.cards[key]
	match_key = key
	_show_page(2)
	add_name.text = str(c["name"])
	add_qty.value = int(c["qty"])
	_set_match_label(int(c["qty"]))
	match_bar.visible = true
	_do_search()


func _set_match_label(left: int) -> void:
	if not store.cards.has(match_key):
		return
	var c: Dictionary = store.cards[match_key]
	if c.get("matched", false):
		match_label.text = "CHANGING PRINTING of \"%s\" (now %s #%s), x%d: click the right picture, set QTY, then press ADD." % [c["name"], c.get("set_name", ""), c.get("local_id", ""), left]
	else:
		match_label.text = "MATCHING \"%s\" x%d: click the picture that looks like the card in your hand, then press ADD." % [c["name"], left]


func _end_match() -> void:
	match_key = ""
	match_bar.visible = false


func _on_import() -> void:
	var text := paste_box.text
	var items: Array = ListParser.parse(text)
	if items.is_empty():
		import_label.text = "Nothing to import. Type or paste one card per line."
		return
	store.save_import_text(text)
	var total := 0
	for it in items:
		store.add_unresolved(str(it["name"]), int(it["qty"]), false, str(it.get("note", "")))
		total += int(it["qty"])
	store.notify()
	paste_box.text = ""
	import_label.text = "Imported %d cards from %d lines. They show a ? in MY CARDS until matched to a printing." % [total, items.size()]
	_status("Imported %d cards." % total)


func _build_deck_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	var intro := _label("Picks the types for 3 decks (no more than 2 each) and sorts your Pokémon into them so the weakest deck is as strong as possible, builds a 40-card list for each, and lists what is missing.", 14, TEXT_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(intro)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	deck_box = VBoxContainer.new()
	deck_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_box.add_theme_constant_override("separation", 6)
	scroll.add_child(deck_box)
	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 8)
	page.add_child(act)
	var plan_btn := _button("PLAN DECKS", _on_plan_decks)
	plan_btn.custom_minimum_size = Vector2(0, 44)
	plan_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.add_child(plan_btn)
	var copy_lists := _button("COPY LISTS", _on_copy_lists)
	copy_lists.custom_minimum_size = Vector2(0, 44)
	copy_lists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.add_child(copy_lists)
	var apply_btn := _button("USE THIS PLAN", _on_apply_plan)
	apply_btn.custom_minimum_size = Vector2(0, 44)
	apply_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act.add_child(apply_btn)
	return page


func _on_plan_decks() -> void:
	var cfg := Planner.default_config()
	var first_plan: bool = not store.plan_adopted()
	var basis: Array = []
	if not first_plan:
		basis = store.wants
	deck_plan = Planner.plan(store.cards.values(), basis, store.deck_home, cfg, store.deck_types)
	deck_plan["first"] = first_plan
	for ch in deck_box.get_children():
		ch.queue_free()
	var undone := 0
	for c in store.cards.values():
		if c.get("matched", false) and str(c.get("category", "")) == "":
			undone += 1
	if undone > 0:
		var warn := _label("%d cards have no details yet (the card database could not be reached). They are left out until their details load." % undone, 14, ACCENT)
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		deck_box.add_child(warn)
	for d in deck_plan["decks"]:
		var type_text: String = " + ".join(PackedStringArray(d["types"]))
		if type_text == "":
			type_text = "Colorless only"
		var head := "DECK %s  %s  %s" % [d["id"], type_text, "READY" if d["ok"] else "NEEDS WORK"]
		deck_box.add_child(_label(head, 16 if phone else 18, ACCENT if d["ok"] else Color.WHITE))
		var body := "%d Pokémon (%d Basic), first-hand Basic chance %d%%, %d Energy, %d Trainers.\n%s" % [
			d["playable"], d["basics"], int(float(d["opening"]) * 100.0), d["energy_have"], d["trainer_have"],
			", ".join(PackedStringArray(d["lines"]))]
		if not d["ok"]:
			body += "\nNeeds: " + "; ".join(PackedStringArray(d["problems"]))
		var lab := _label(body, 13 if phone else 15, TEXT)
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		deck_box.add_child(lab)
	deck_lists = Builder.build(store.cards.values(), deck_plan, cfg)
	deck_plan["wants"] = Builder.wants(deck_lists, deck_plan, store.cards.values(), basis, cfg)
	for dl in deck_lists:
		var lh := "DECK %s LIST: %d of %d cards, %d Pokémon (%d Basic), %d Energy, %d Trainers" % [dl["id"], dl["total"], int(cfg["deck_size"]), dl["n_pokemon"], dl["n_basics"], dl["n_energy"], dl["n_trainers"]]
		deck_box.add_child(_label(lh, 15 if phone else 16, ACCENT))
		var rows: PackedStringArray = PackedStringArray()
		for sect in ["pokemon", "energy", "trainers"]:
			for r in dl[sect]:
				rows.append("%d %s" % [r["qty"], r["name"]])
		var ll := _label("\n".join(rows), 13 if phone else 14, TEXT)
		ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		deck_box.add_child(ll)
	var moved: Array = deck_plan["moved"]
	var unused: Dictionary = deck_plan["unused"]
	if int(unused["lines"]) > 0:
		var left_out := _label("Left out of every deck: %d Pokémon (%s)." % [int(unused["playable"]), ", ".join(PackedStringArray(unused["types"]))], 14, TEXT_DIM)
		left_out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		deck_box.add_child(left_out)
	var now_count := 0
	for w in store.wants:
		now_count += int(w["target"])
	var need_count := 0
	for w in deck_plan["wants"]:
		need_count += int(w["target"])
	var foot := "These lists need %d more cards (%d on the want list now). USE THIS PLAN makes the want list match: %d cards. %d Pokémon lines would change decks." % [need_count, now_count, need_count, moved.size()]
	if first_plan:
		foot += " This is the first plan, so it replaces the whole starter want list."
	else:
		foot += " Cards you added yourself stay."
	var want_names: PackedStringArray = PackedStringArray()
	for w in deck_plan["wants"]:
		want_names.append("%d %s (deck %s)" % [int(w["target"]), w["name"], w["deck"]])
	if want_names.is_empty():
		foot += " Nothing is missing, so the want list will be empty."
	else:
		foot += " Wanted: " + ", ".join(want_names) + "."
	var foot_label := _label(foot, 14, TEXT_DIM)
	foot_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deck_box.add_child(foot_label)


func _on_copy_lists() -> void:
	if deck_lists.is_empty():
		_notice("Tap PLAN DECKS first to build the deck lists.")
		return
	DisplayServer.clipboard_set(Builder.to_text(deck_lists, Planner.default_config()))
	_notice("Deck lists copied. Paste them into Notepad or a message.")


func _on_apply_plan() -> void:
	if deck_plan.is_empty():
		_notice("Tap PLAN DECKS first to see the plan.")
		return
	if bool(deck_plan.get("first", false)) != not store.plan_adopted():
		_notice("The want list changed since you planned. Tap PLAN DECKS again.")
		return
	if bool(deck_plan.get("first", false)):
		_confirm("Replace the whole want list with the cards this plan needs? The starter list is removed, including any found counts. After this, only cards you add yourself are kept when the plan changes.", _apply_plan)
	else:
		_confirm("Update the want list to match this plan? Cards from earlier plans that are no longer needed are removed, even if some were found. Cards you added yourself stay.", _apply_plan)


func _apply_plan() -> void:
	store.deck_home = deck_plan["where"]
	store.deck_types = deck_plan["types"]
	var res: Dictionary = store.apply_auto_wants(deck_plan["wants"], bool(deck_plan.get("first", false)))
	deck_plan = {}
	_refresh_wants()
	_notice("Want list updated: %d added, %d changed, %d removed. It now has %d cards on it." % [res["added"], res["updated"], res["removed"], store.wants.size()])


func _build_want_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	page.add_child(top)
	want_progress = _label("", 14 if phone else 18, ACCENT)
	want_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	want_progress.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(want_progress)
	want_hide = CheckBox.new()
	want_hide.text = "Hide found"
	want_hide.toggled.connect(func(_on: bool) -> void: _refresh_wants())
	top.add_child(want_hide)

	want_tree = Tree.new()
	want_tree.columns = 5
	want_tree.hide_root = true
	want_tree.column_titles_visible = true
	want_tree.select_mode = Tree.SELECT_ROW
	want_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	want_tree.column_title_clicked.connect(_on_want_title_clicked)
	want_tree.set_column_expand(0, false)
	want_tree.set_column_custom_minimum_width(0, 44 if phone else 56)
	want_tree.set_column_expand_ratio(1, 4)
	want_tree.set_column_expand(2, false)
	want_tree.set_column_custom_minimum_width(2, 56 if phone else 80)
	want_tree.set_column_expand(3, false)
	want_tree.set_column_custom_minimum_width(3, 56 if phone else 80)
	want_tree.set_column_expand_ratio(4, 1)
	want_tree.item_activated.connect(_on_want_activated)
	want_tree.item_selected.connect(_on_want_selected)
	page.add_child(want_tree)
	_thumb_scroll(want_tree)
	var want_help := _label("Tap a card, then +1 FOUND when you get one. Double-tap to look it up. Yellow + marks cards you added yourself; the rest follow the deck plan." if phone else "Click a card, then +1 FOUND when you get one. Adding a card in ADD CARDS ticks it off too. Double-click to look it up. Yellow + marks cards you added yourself; the rest follow the deck plan.", 14, TEXT_DIM)
	want_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(want_help)

	var act := HBoxContainer.new()
	act.add_theme_constant_override("separation", 8)
	page.add_child(act)
	var minus := _button("  -  ", func() -> void: _on_want_found(-1))
	var plus := _button("+1 FOUND", func() -> void: _on_want_found(1))
	plus.custom_minimum_size = Vector2(0, 44)
	minus.custom_minimum_size = Vector2(56, 44)
	plus.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else Control.SIZE_FILL
	act.add_child(minus)
	act.add_child(plus)
	act.add_child(_button("REMOVE", _on_want_remove))
	if not phone:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act.add_child(spacer)
	act.add_child(_button("RESET" if phone else "RESET LIST", func() -> void: _confirm("Replace the want list with the original starter list? Tap PLAN DECKS afterwards to rebuild it from the deck plan.", store.reset_wants)))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	page.add_child(row)
	want_name = LineEdit.new()
	want_name.placeholder_text = "New card to find (use / for either: Hitmonchan / Hitmonlee)"
	want_name.text_submitted.connect(func(_t: String) -> void: _on_want_add())
	want_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(want_name)
	if phone:
		row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		page.add_child(row)
	row.add_child(_label("WANT", 14, TEXT_DIM))
	want_qty = SpinBox.new()
	want_qty.min_value = 1
	want_qty.max_value = 99
	want_qty.value = 1
	row.add_child(want_qty)
	want_deck = LineEdit.new()
	want_deck.placeholder_text = "Deck"
	want_deck.custom_minimum_size = Vector2(60 if phone else 90, 0)
	row.add_child(want_deck)
	var add_new := _button("ADD NEW", _on_want_add)
	if phone:
		add_new.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(add_new)
	return page


func _refresh_wants() -> void:
	want_tree.clear()
	_update_titles(want_tree, WANT_TITLES, want_sort_col, want_sort_asc)
	var root := want_tree.create_item()
	var complete := 0
	var need_total := 0
	var have_total := 0
	var rows: Array = []
	var marks: bool = store.plan_adopted()
	for i in store.wants.size():
		var w: Dictionary = store.wants[i]
		var have := store.want_have(w)
		var target := int(w["target"])
		var done := have >= target
		if done:
			complete += 1
		need_total += target
		have_total += mini(have, target)
		if want_hide.button_pressed and done:
			continue
		rows.append({"i": i, "name": str(w["name"]), "have": have, "target": target, "done": done, "deck": str(w.get("deck", "")), "auto": bool(w.get("auto", false))})
	rows.sort_custom(_want_less)
	var keep_want: TreeItem = null
	for row in rows:
		var it := want_tree.create_item(root)
		var done: bool = row["done"]
		it.set_text(0, "OK" if done else "")
		it.set_text_overrun_behavior(0, TextServer.OVERRUN_NO_TRIMMING)
		if phone:
			it.set_custom_font_size(0, 12)
		it.set_custom_color(0, ACCENT)
		var shown: String = str(row["name"]).replace("|", " / ")
		if marks and not bool(row["auto"]):
			shown = "+ " + shown
			it.set_custom_color(1, ACCENT)
		it.set_text(1, shown)
		it.set_text(2, str(row["have"]))
		it.set_text(3, str(row["target"]))
		it.set_text(4, str(row["deck"]))
		it.set_metadata(0, int(row["i"]))
		if int(row["i"]) == want_sel:
			keep_want = it
		if done:
			for col in range(1, 5):
				it.set_custom_color(col, DONE)
	if keep_want != null:
		keep_want.select(0)
		want_tree.scroll_to_item(keep_want)
	want_progress.text = "FOUND %d OF %d CARDS   ·   %d OF %d DONE" % [have_total, need_total, complete, store.wants.size()]


func _on_want_title_clicked(column: int, _mouse_button: int) -> void:
	if column == want_sort_col:
		want_sort_asc = not want_sort_asc
	else:
		want_sort_col = column
		want_sort_asc = true
	_refresh_wants()


func _want_value(row: Dictionary) -> Variant:
	match want_sort_col:
		0:
			return 1 if row["done"] else 0
		2:
			return int(row["have"])
		3:
			return int(row["target"])
		4:
			return str(row["deck"]).to_lower()
	return Store.norm(str(row["name"]))


func _want_less(a: Dictionary, b: Dictionary) -> bool:
	var va: Variant = _want_value(a)
	var vb: Variant = _want_value(b)
	if va != vb:
		return va < vb if want_sort_asc else va > vb
	return Store.norm(str(a["name"])) < Store.norm(str(b["name"]))


func _on_want_add() -> void:
	var raw := want_name.text.strip_edges()
	if raw == "":
		return
	var names := PackedStringArray()
	for part in raw.split("/"):
		var nm := ListParser.clean_name(part, false)
		if nm != "":
			names.append(nm)
	if names.is_empty():
		return
	store.add_want("|".join(names), int(want_qty.value), want_deck.text.strip_edges())
	want_name.text = ""
	want_qty.value = 1
	_status("Added %s to the want list." % " / ".join(names))


func _on_want_remove() -> void:
	var it := want_tree.get_selected()
	if it == null:
		_status("Pick a card in the want list first.")
		return
	want_sel = -1
	store.remove_want(int(it.get_metadata(0)))


func _on_want_selected() -> void:
	var sel := want_tree.get_selected()
	if sel != null:
		want_sel = int(sel.get_metadata(0))


func _on_want_found(delta: int) -> void:
	var it := want_tree.get_selected()
	if it == null:
		_status("Pick a card in the want list first.")
		return
	var i := int(it.get_metadata(0))
	want_sel = i
	store.change_found(i, delta)
	if i < store.wants.size():
		var w: Dictionary = store.wants[i]
		_status("%s: found %d of %d." % [str(w["name"]).replace("|", " / "), int(w.get("found", 0)), int(w["target"])])


func _on_want_activated() -> void:
	var it := want_tree.get_selected()
	if it == null:
		return
	var w: Dictionary = store.wants[int(it.get_metadata(0))]
	var first := str(w["name"]).split("|")[0]
	_end_match()
	_show_page(2)
	add_name.text = first
	_do_search()
