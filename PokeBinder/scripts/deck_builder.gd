extends RefCounted

const Planner = preload("res://scripts/deck_planner.gd")
const MAX_COPIES_B: int = 4


static func _entries(cards: Array) -> Dictionary:
	var out: Dictionary = {}
	for c in cards:
		if not bool(c.get("matched", false)):
			continue
		if not str(c.get("category", "")).to_lower().begins_with("pok"):
			continue
		var qty: int = int(c.get("qty", 0))
		var nm: String = str(c.get("name", ""))
		if qty <= 0 or nm == "":
			continue
		if not out.has(nm):
			out[nm] = {"name": nm, "qty": 0, "evolve_from": str(c.get("evolve_from", "")), "hp": 0}
		var e: Dictionary = out[nm]
		e["qty"] = int(e["qty"]) + qty
		e["hp"] = maxi(int(e["hp"]), int(c.get("hp", 0)))
	return out


static func _chain(nm: String, entries: Dictionary) -> Array:
	var out: Array = []
	var cur: String = nm
	for i in 6:
		if not entries.has(cur):
			break
		out.push_front(cur)
		var parent: String = str(entries[cur]["evolve_from"])
		if parent == "":
			break
		cur = parent
	return out


static func _line_rank( members: Array, entries: Dictionary) -> float:
	var best_len: int = 0
	var best_hp: int = 0
	for m in members:
		if Planner._playable(m, entries) <= 0:
			continue
		best_len = maxi(best_len, _chain(m, entries).size())
		best_hp = maxi(best_hp, int(entries[m]["hp"]))
	return float(best_len) * 1000.0 + float(best_hp)


static func _pick_pokemon(group_lines: Array, entries: Dictionary, target: int) -> Dictionary:
	var picked: Dictionary = {}
	var total: int = 0
	var ranked: Array = []
	for l in group_lines:
		var members: Array = l["members"]
		ranked.append({"id": str(l["id"]), "members": members, "rank": _line_rank(members, entries)})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["rank"]) != float(b["rank"]):
			return float(a["rank"]) > float(b["rank"])
		return str(a["id"]) < str(b["id"]))
	for round_no in range(1, 5):
		for r in ranked:
			var members: Array = r["members"]
			var tops: Array = []
			for m in members:
				if Planner._playable(m, entries) >= round_no:
					tops.append(str(m))
			tops.sort_custom(func(a: String, b: String) -> bool:
				return _chain(a, entries).size() < _chain(b, entries).size())
			for m in tops:
				if total >= target:
					break
				var parent: String = str(entries[m]["evolve_from"])
				if parent != "" and int(picked.get(parent, 0)) < int(picked.get(m, 0)) + 1:
					continue
				if parent != "" and not picked.has(parent):
					continue
				if int(picked.get(m, 0)) >= round_no:
					continue
				picked[m] = int(picked.get(m, 0)) + 1
				total += 1
		if total >= target:
			break
	return picked


static func _count_basics(picked: Dictionary, entries: Dictionary) -> int:
	var n: int = 0
	for nm in picked.keys():
		if str(entries[nm]["evolve_from"]) == "":
			n += int(picked[nm])
	return n


static func _energy_alloc(decks: Array, energy: Dictionary, picked_by_deck: Dictionary, entries: Dictionary, cfg: Dictionary) -> Dictionary:
	var want: Dictionary = {}
	var demand: Dictionary = {}
	for d in decks:
		var did: String = str(d["id"])
		var types: Array = d["types"]
		var lst: Dictionary = {}
		want[did] = lst
		if types.is_empty():
			lst[Planner.WILD] = int(cfg["energy_target"])
			demand[Planner.WILD] = int(demand.get(Planner.WILD, 0)) + int(cfg["energy_target"])
			continue
		var weight: Dictionary = {}
		var wsum: float = 0.0
		var picked: Dictionary = picked_by_deck[did]
		for t in types:
			weight[t] = 1.0
		for nm in picked.keys():
			var ts: Array = entries[nm].get("types", [])
			for t in ts:
				if weight.has(t):
					weight[t] = float(weight[t]) + float(picked[nm])
		for t in types:
			wsum += float(weight[t])
		var left: int = int(cfg["energy_target"])
		for i in types.size():
			var t: String = str(types[i])
			var share: int = left if i == types.size() - 1 else int(round(float(cfg["energy_target"]) * float(weight[t]) / wsum))
			share = clampi(share, 0, left)
			left -= share
			lst[t] = share
			demand[t] = int(demand.get(t, 0)) + share
	var out: Dictionary = {}
	for d in decks:
		out[str(d["id"])] = {}
	for t in demand.keys():
		var owned: int = int(energy.get(t, 0))
		var need: int = int(demand[t])
		var avail: int = mini(owned, need)
		var left_t: int = avail
		var ids: Array = []
		for d in decks:
			if int(want[str(d["id"])].get(t, 0)) > 0:
				ids.append(str(d["id"]))
		for i in ids.size():
			var did2: String = ids[i]
			var w: int = int(want[did2][t])
			var g: int = left_t if i == ids.size() - 1 else int(floor(float(avail) * float(w) / float(need)))
			g = clampi(g, 0, mini(left_t, w))
			left_t -= g
			var o: Dictionary = out[did2]
			o[t] = {"have": g, "want": w}
	return out


static func build(cards: Array, plan: Dictionary, cfg: Dictionary) -> Array:
	var entries: Dictionary = _entries(cards)
	var energy: Dictionary = Planner._energy_by_type(cards)
	var lines_by_id: Dictionary = {}
	for l in Planner.build_lines(cards):
		lines_by_id[str(l["id"])] = l
	var decks: Array = plan["decks"]
	var picked_by_deck: Dictionary = {}
	for d in decks:
		var group: Array = []
		for lid in d["lines"]:
			if lines_by_id.has(str(lid)):
				group.append(lines_by_id[str(lid)])
		for nm in entries.keys():
			var e: Dictionary = entries[nm]
			if not e.has("types"):
				e["types"] = []
		picked_by_deck[str(d["id"])] = _pick_pokemon(group, entries, int(cfg["pokemon_target"]))
	for c in cards:
		var nm2: String = str(c.get("name", ""))
		if entries.has(nm2):
			var ts: Array = entries[nm2]["types"]
			for t in c.get("types", []):
				if not ts.has(str(t)):
					ts.append(str(t))
	var alloc: Dictionary = _energy_alloc(decks, energy, picked_by_deck, entries, cfg)
	var spare: Dictionary = Planner._pool(cards, "trainer")
	for d0 in decks:
		var used: Dictionary = d0.get("trainers", {})
		for k in used.keys():
			spare[k] = int(spare.get(k, 0)) - int(used[k])
	var trainer_order: Array = []
	for nm0 in cfg["trainer_priority"]:
		if spare.has(str(nm0)):
			trainer_order.append(str(nm0))
	var rest: Array = []
	for k2 in spare.keys():
		if not trainer_order.has(str(k2)):
			rest.append(str(k2))
	rest.sort()
	trainer_order.append_array(rest)
	var out: Array = []
	for d in decks:
		var did: String = str(d["id"])
		var picked: Dictionary = picked_by_deck[did]
		var poke_rows: Array = []
		var names: Array = picked.keys()
		names.sort_custom(func(a: String, b: String) -> bool:
			var ca: Array = _chain(a, entries)
			var cb: Array = _chain(b, entries)
			if ca[0] != cb[0]:
				return str(ca[0]) < str(cb[0])
			return ca.size() < cb.size())
		var n_poke: int = 0
		for nm3 in names:
			poke_rows.append({"name": str(nm3), "qty": int(picked[nm3])})
			n_poke += int(picked[nm3])
		var en_rows: Array = []
		var n_en: int = 0
		var en_short: int = 0
		var en_missing: Dictionary = {}
		var en_alloc: Dictionary = alloc[did]
		var en_keys: Array = en_alloc.keys()
		en_keys.sort()
		for t in en_keys:
			var rec: Dictionary = en_alloc[t]
			if int(rec["have"]) > 0:
				en_rows.append({"name": str(t) + " Energy", "qty": int(rec["have"])})
			if int(rec["want"]) > int(rec["have"]):
				en_missing[str(t)] = int(rec["want"]) - int(rec["have"])
			n_en += int(rec["have"])
			en_short += int(rec["want"]) - int(rec["have"])
		var tr_rows: Array = []
		var n_tr: int = 0
		var tn: Dictionary = d.get("trainers", {}).duplicate()
		var tkeys: Array = tn.keys()
		tkeys.sort()
		for nm4 in tkeys:
			tr_rows.append({"name": str(nm4), "qty": int(tn[nm4])})
			n_tr += int(tn[nm4])
		var gap: int = int(cfg["deck_size"]) - n_poke - n_en - n_tr
		for nm5 in trainer_order:
			if gap <= 0:
				break
			var mine: int = int(tn.get(nm5, 0))
			var take: int = mini(mini(int(spare.get(nm5, 0)), MAX_COPIES_B - mine), gap)
			if take <= 0:
				continue
			spare[nm5] = int(spare[nm5]) - take
			tn[nm5] = mine + take
			gap -= take
			n_tr += take
			var found: bool = false
			for r in tr_rows:
				if r["name"] == nm5:
					r["qty"] = int(r["qty"]) + take
					found = true
			if not found:
				tr_rows.append({"name": str(nm5), "qty": take})
		if gap > 0:
			var group2: Array = []
			for lid2 in d["lines"]:
				if lines_by_id.has(str(lid2)):
					group2.append(lines_by_id[str(lid2)])
			var bigger: Dictionary = _pick_pokemon(group2, entries, int(cfg["pokemon_target"]) + gap)
			poke_rows = []
			n_poke = 0
			var names2: Array = bigger.keys()
			names2.sort_custom(func(a2: String, b2: String) -> bool:
				var ca2: Array = _chain(a2, entries)
				var cb2: Array = _chain(b2, entries)
				if ca2[0] != cb2[0]:
					return str(ca2[0]) < str(cb2[0])
				return ca2.size() < cb2.size())
			for nm6 in names2:
				poke_rows.append({"name": str(nm6), "qty": int(bigger[nm6])})
				n_poke += int(bigger[nm6])
			picked = bigger
		tr_rows.sort_custom(func(a3: Dictionary, b3: Dictionary) -> bool: return str(a3["name"]) < str(b3["name"]))
		var basics: int = _count_basics(picked, entries)
		var total: int = n_poke + n_en + n_tr
		out.append({
			"id": did, "types": d["types"], "pokemon": poke_rows, "energy": en_rows, "trainers": tr_rows,
			"n_pokemon": n_poke, "n_basics": basics, "n_energy": n_en, "n_trainers": n_tr, "total": total,
			"short": int(cfg["deck_size"]) - total, "energy_short": en_short, "energy_missing": en_missing,
			"opening": Planner.at_least_one(int(cfg["deck_size"]), basics, Planner.OPENING_HAND),
		})
	return out


static func to_text(lists: Array, cfg: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for dl in lists:
		var type_text: String = " + ".join(PackedStringArray(dl["types"]))
		if type_text == "":
			type_text = "Colorless"
		var head: String = "DECK %s (%s) - %d of %d cards" % [dl["id"], type_text, dl["total"], int(cfg["deck_size"])]
		parts.append(head)
		for sect in [["Pokémon", "pokemon", "n_pokemon"], ["Energy", "energy", "n_energy"], ["Trainers", "trainers", "n_trainers"]]:
			parts.append("%s (%d)" % [sect[0], dl[sect[2]]])
			for r in dl[sect[1]]:
				parts.append("%d %s" % [r["qty"], r["name"]])
		parts.append("")
	return "\n".join(parts)


static func wants(lists: Array, plan: Dictionary, cards: Array, existing_wants: Array, cfg: Dictionary) -> Array:
	var raw: Array = []
	for w in plan["wants"]:
		var nm: String = str(w["name"])
		if str(w["deck"]) != "Any" and not nm.ends_with(" Energy"):
			raw.append(w)
	var trainer_gap: int = 0
	for dl in lists:
		var miss: Dictionary = dl["energy_missing"]
		var budget: int = maxi(int(dl["short"]), 0)
		var order: Array = miss.keys()
		order.sort_custom(func(x: String, y: String) -> bool:
			if int(miss[x]) != int(miss[y]):
				return int(miss[x]) > int(miss[y])
			return x < y)
		for t in order:
			if budget <= 0:
				break
			var take_e: int = mini(int(miss[t]), budget)
			budget -= take_e
			raw.append({"name": str(t) + " Energy", "target": take_e, "deck": str(dl["id"]), "auto": true})
		trainer_gap += budget
	var pool: Dictionary = Planner._pool(cards, "trainer")
	var left: int = trainer_gap
	for nm3 in cfg["trainer_priority"]:
		if left <= 0:
			break
		var short: int = int(cfg["trainer_copies"]) - int(pool.get(nm3, 0))
		if short > 0:
			var take: int = mini(short, left)
			raw.append({"name": str(nm3), "target": take, "deck": "Any", "auto": true})
			left -= take
	var manual: Dictionary = {}
	for w2 in existing_wants:
		if not bool(w2.get("auto", false)):
			for alt in str(w2.get("name", "")).split("|"):
				manual[Planner.norm(alt)] = true
	var out: Array = []
	var seen: Dictionary = {}
	for w3 in raw:
		var key: String = Planner.norm(str(w3["name"])) + "|" + str(w3["deck"])
		if manual.has(Planner.norm(str(w3["name"]))) or seen.has(key):
			continue
		seen[key] = true
		w3["wid"] = Planner.want_wid(str(w3["name"]), str(w3["deck"]))
		out.append(w3)
	return out
