extends RefCounted

const ENERGY_TYPES := {
	"grass": "Grass",
	"fire": "Fire",
	"water": "Water",
	"lightning": "Lightning",
	"electric": "Lightning",
	"psychic": "Psychic",
	"fighting": "Fighting",
	"darkness": "Darkness",
	"dark": "Darkness",
	"metal": "Metal",
	"steel": "Metal",
	"fairy": "Fairy",
	"dragon": "Dragon",
	"colorless": "Colorless",
}

const ALIASES := {
	"crosmoem": "Cosmoem",
	"ghastly": "Gastly",
	"graplloct": "Grapploct",
	"chandalure": "Chandelure",
	"poke pad": "Poké Pad",
	"poke ball": "Poké Ball",
	"pokeball": "Poké Ball",
	"poke ball tower": "Poké Ball Tower",
	"iriss fighting spirit": "Iris's Fighting Spirit",
	"suicine": "Suicune",
	"momoswine": "Mamoswine",
	"nuzzleaf": "Nuzleaf",
	"eelektrike": "Eelektrik",
	"energy retreival": "Energy Retrieval",
	"professors research": "Professor's Research",
	"bosss orders": "Boss's Orders",
}

const HEADERS := ["energy", "energies"]
const SKIP := ["pokemon", "pokémon", "pokemon deck", "pokemon catalogue", "pokemon cartalogue", "pokemon catalog", "trainers", "trainer", "cards", "deck", "items"]
const HEADER_CHARS := "-|#*=:_ "


static func parse(text: String) -> Array:
	var out: Array = []
	var in_energy := false
	var re_bullet := RegEx.create_from_string("^[-*•]\\s+")
	var re_lead := RegEx.create_from_string("^(\\d+)\\s*[x×]?\\s+(.+)$")
	var re_trail := RegEx.create_from_string("^(.+?)\\s*(?:[x×]\\s*(\\d+)|[-–:=]\\s*(\\d+)|\\((\\d+)\\))$")
	var re_note := RegEx.create_from_string("\\(([^)]*)\\)")
	for raw: String in text.split("\n"):
		var line := raw.strip_edges()
		if line.is_empty():
			continue
		var bare := line.lstrip(HEADER_CHARS).rstrip(HEADER_CHARS).strip_edges().to_lower()
		if line.begins_with("--") or line.begins_with("|") or line.begins_with("#"):
			in_energy = bare.contains("energ")
			continue
		if HEADERS.has(bare):
			in_energy = true
			continue
		if SKIP.has(bare):
			in_energy = false
			continue
		line = re_bullet.sub(line, "")
		if line.is_empty():
			continue
		var notes := PackedStringArray()
		for nm: RegExMatch in re_note.search_all(line):
			var inner := nm.get_string(1).strip_edges()
			if not inner.is_valid_int():
				notes.append(inner)
				line = line.replace(nm.get_string(0), " ").strip_edges()
		var qty := 1
		var name := line
		var m := re_lead.search(line)
		if m != null:
			qty = m.get_string(1).to_int()
			name = m.get_string(2)
		else:
			m = re_trail.search(line)
			if m != null:
				name = m.get_string(1)
				for g in [2, 3, 4]:
					if m.get_string(g) != "":
						qty = m.get_string(g).to_int()
		name = clean_name(name, in_energy)
		if name.is_empty() or qty <= 0:
			continue
		out.append({"name": name, "qty": qty, "note": ", ".join(notes)})
	return out


static func clean_name(raw: String, in_energy: bool) -> String:
	var n := raw.strip_edges()
	while n.contains("  "):
		n = n.replace("  ", " ")
	if n.is_empty():
		return ""
	var low := n.to_lower()
	if ALIASES.has(low):
		return ALIASES[low]
	var words := low.split(" ")
	var first: String = words[0]
	if ENERGY_TYPES.has(first):
		if (in_energy and words.size() == 1) or (words.size() == 2 and words[1] == "energy"):
			return "%s Energy" % ENERGY_TYPES[first]
	return title_case(n)


static func title_case(s: String) -> String:
	var out := PackedStringArray()
	for p in s.split(" "):
		if p == "ex":
			out.append("ex")
		elif p == p.to_lower():
			var fixed := PackedStringArray()
			for seg in p.split("-"):
				fixed.append(seg.substr(0, 1).to_upper() + seg.substr(1))
			out.append("-".join(fixed))
		else:
			out.append(p)
	return " ".join(out)
