extends Node

signal busy_changed(is_busy: bool)

const AppLog = preload("res://scripts/applog.gd")
const BASE := "https://api.tcgdex.net/v2/en"
const CACHE_DIR := "user://cache"
const CARD_DIR := "user://cache/cards"
const MAX_ACTIVE := 4
const SETS_MAX_AGE := 604800
const ERA_ORDER := ["me", "sv", "swsh", "sm", "xy", "bw"]

var last_error := ""
var _active := 0
var _textures: Dictionary = {}
var _sort_query := ""
var _sets: Dictionary = {}
var _cards: Dictionary = {}
var _pocket := RegEx.create_from_string("^(A\\d+[a-z]?|B\\d+[a-z]?|P-[A-Z])-")


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CARD_DIR))


func _fetch(url: String) -> PackedByteArray:
	while _active >= MAX_ACTIVE:
		await get_tree().process_frame
	_active += 1
	busy_changed.emit(true)
	var out := PackedByteArray()
	for attempt in 4:
		var req := HTTPRequest.new()
		req.timeout = 25.0
		add_child(req)
		var err := req.request(url)
		if err != OK:
			req.queue_free()
			last_error = "could not start request (%s)" % error_string(err)
			AppLog.write("%s: %s" % [last_error, url])
			break
		var res: Array = await req.request_completed
		req.queue_free()
		var result: int = res[0]
		var code: int = res[1]
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			out = res[3]
			break
		last_error = "network problem (result %d, HTTP %d)" % [result, code]
		var can_retry := code == 429 or code == 502 or code == 503 or code == 504 or result != HTTPRequest.RESULT_SUCCESS
		if not can_retry or attempt == 3:
			AppLog.write("%s: %s" % [last_error, url])
			break
		await get_tree().create_timer(0.8 * (attempt + 1)).timeout
	_active -= 1
	if _active <= 0:
		_active = 0
		busy_changed.emit(false)
	return out


func ensure_sets() -> void:
	if not _sets.is_empty():
		return
	var path := CACHE_DIR.path_join("sets.json")
	var text := ""
	if FileAccess.file_exists(path) and Time.get_unix_time_from_system() - FileAccess.get_modified_time(path) < SETS_MAX_AGE:
		text = FileAccess.get_file_as_string(path)
	if text == "":
		var body: PackedByteArray = await _fetch("%s/sets" % BASE)
		if body.is_empty():
			return
		text = body.get_string_from_utf8()
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(text)
			f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_ARRAY:
		return
	for st in parsed:
		if typeof(st) == TYPE_DICTIONARY:
			_sets[str(st.get("id", ""))] = str(st.get("name", ""))


func set_name_for(set_id: String) -> String:
	return str(_sets.get(set_id, set_id))


static func split_id(id: String) -> PackedStringArray:
	var i := id.rfind("-")
	if i < 0:
		return PackedStringArray([id, ""])
	return PackedStringArray([id.substr(0, i), id.substr(i + 1)])


func search(query: String) -> Array:
	last_error = ""
	await ensure_sets()
	var q := query.strip_edges()
	var body: PackedByteArray = await _fetch("%s/cards?name=%s" % [BASE, q.uri_encode()])
	if body.is_empty():
		return []
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_ARRAY:
		return []
	var out: Array = []
	for c in parsed:
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var id := str(c.get("id", ""))
		if id == "" or _pocket.search(id) != null:
			continue
		out.append(c)
	_sort_query = q.to_lower()
	out.sort_custom(_result_less)
	return out


func get_card(id: String) -> Dictionary:
	last_error = ""
	if _cards.has(id):
		return _cards[id]
	var path := CARD_DIR.path_join(id.replace("/", "_").replace(":", "_") + ".json")
	if FileAccess.file_exists(path):
		var cached: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(cached) == TYPE_DICTIONARY:
			_cards[id] = cached
			return cached
	var body: PackedByteArray = await _fetch("%s/cards/%s" % [BASE, id.uri_encode()])
	if body.is_empty():
		return {}
	var text := body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	_cards[id] = parsed
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
	return parsed


static func _names_of(full: Dictionary, field: String) -> Array:
	var out: Array = []
	if typeof(full.get(field)) == TYPE_ARRAY:
		for a in full[field]:
			if typeof(a) == TYPE_DICTIONARY and a.get("name") != null:
				out.append(str(a["name"]))
	return out


static func search_blob(full: Dictionary) -> String:
	var parts := PackedStringArray([_s(full, "name")])
	for n in _names_of(full, "attacks"):
		parts.append(n)
	for n in _names_of(full, "abilities"):
		parts.append(n)
	return " | ".join(parts).to_lower()


func load_texture(id: String, image_base: String, quality: String) -> Texture2D:
	if image_base == "" or id == "":
		return null
	var key := "%s_%s" % [id.replace("/", "_").replace(":", "_"), quality]
	if _textures.has(key):
		return _textures[key]
	var path := CACHE_DIR.path_join(key + ".png")
	var img: Image = null
	if FileAccess.file_exists(path):
		img = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		var body: PackedByteArray = await _fetch("%s/%s.png" % [image_base, quality])
		if body.is_empty():
			return null
		img = Image.new()
		if img.load_png_from_buffer(body) != OK:
			if img.load_webp_from_buffer(body) != OK:
				AppLog.write("Could not read picture for %s" % id)
				return null
		img.save_png(path)
	var tex := ImageTexture.create_from_image(img)
	_textures[key] = tex
	return tex


func _result_less(a: Dictionary, b: Dictionary) -> bool:
	var ra := _name_rank(str(a.get("name", "")))
	var rb := _name_rank(str(b.get("name", "")))
	if ra != rb:
		return ra < rb
	var ia := str(a.get("id", ""))
	var ib := str(b.get("id", ""))
	var ea := era_rank(ia)
	var eb := era_rank(ib)
	if ea != eb:
		return ea < eb
	return ia > ib


func _name_rank(card_name: String) -> int:
	var n := card_name.to_lower()
	if n == _sort_query:
		return 0
	if n.begins_with(_sort_query + " ") or n.ends_with(" " + _sort_query) or n.ends_with("'s " + _sort_query):
		return 1
	return 2


static func era_rank(id: String) -> int:
	var p := id.to_lower()
	for i in ERA_ORDER.size():
		if p.begins_with(ERA_ORDER[i]):
			return i
	return ERA_ORDER.size()


static func is_modern(id: String) -> bool:
	return era_rank(id) <= 1


static func _s(d: Dictionary, k: String) -> String:
	var v: Variant = d.get(k)
	if v == null:
		return ""
	if typeof(v) == TYPE_FLOAT and float(v) == floorf(float(v)):
		return str(int(v))
	return str(v)


static func card_info(full: Dictionary) -> Dictionary:
	var set_d: Dictionary = {}
	if typeof(full.get("set")) == TYPE_DICTIONARY:
		set_d = full["set"]
	var types: Array = []
	if typeof(full.get("types")) == TYPE_ARRAY:
		for t in full["types"]:
			types.append(str(t))
	var card_name := _s(full, "name")
	var category := _s(full, "category")
	if category == "Energy" and types.is_empty() and card_name.ends_with(" Energy"):
		types.append(card_name.trim_suffix(" Energy").replace("Basic ", "").strip_edges())
	var hp_text := _s(full, "hp")
	var hp := 0
	if hp_text.is_valid_int():
		hp = hp_text.to_int()
	return {
		"id": _s(full, "id"),
		"name": card_name,
		"category": category,
		"types": types,
		"stage": _s(full, "stage"),
		"evolve_from": _s(full, "evolveFrom"),
		"hp": hp,
		"set_name": _s(set_d, "name"),
		"set_id": _s(set_d, "id"),
		"local_id": _s(full, "localId"),
		"rarity": _s(full, "rarity"),
		"reg_mark": _s(full, "regulationMark"),
		"trainer_type": _s(full, "trainerType"),
		"image": _s(full, "image"),
		"attacks": _names_of(full, "attacks"),
		"abilities": _names_of(full, "abilities"),
	}
