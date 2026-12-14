extends RefCounted

const OPENING_HAND: int = 7
const MAX_COPIES: int = 4
const WILD: String = "Colorless"


static func default_config() -> Dictionary:
	return {
		"deck_ids": ["1", "2", "3"],
		"auto_types": true,
		"max_types": 2,
		"max_candidates": 9,
		"deck_types": {},
		"deck_size": 40,
		"pokemon_target": 18,
		"energy_target": 14,
		"min_opening": 0.95,
		"trainer_copies": 3,
		"trainer_priority": [
			"Professor's Research", "Nest Ball", "Poké Ball", "Great Ball", "Ultra Ball",
			"Switch", "Potion", "Boss's Orders", "Iono", "Energy Retrieval", "Rare Candy",
		],
		"w_fill": 1.0,
		"w_open": 2.0,
		"w_energy": 1.0,
		"w_theme": 0.5,
		"w_worst": 3.0,
		"w_move": 0.05,
		"w_keep": 0.15,
		"w_pool": 0.05,
	}


static func norm(s: String) -> String:
	return s.to_lower().strip_edges()


static func at_least_one(pop: int, hits: int, draws: int) -> float:
	if hits <= 0 or pop <= 0:
		return 0.0
	if pop - hits < draws:
		return 1.0
	var miss: float = 1.0
	for i in draws:
		miss *= float(pop - hits - i) / float(pop - i)
	return 1.0 - miss


static func shares_type(a: Array, b: Array) -> bool:
	for t in a:
		if b.has(t):
			return true
	return false


static func _is_pokemon(c: Dictionary) -> bool:
	return str(c.get("category", "")).to_lower().begins_with("pok")


static func _entries(cards: Array) -> Dictionary:
	var out: Dictionary = {}
	for c in cards:
		if not bool(c.get("matched", false)) or not _is_pokemon(c):
			continue
		var qty: int = int(c.get("qty", 0))
		if qty <= 0:
			continue
		var nm: String = str(c.get("name", ""))
		if nm == "":
			continue
		if not out.has(nm):
			out[nm] = {
				"name": nm, "qty": 0, "stage": str(c.get("stage", "")),
				"evolve_from": str(c.get("evolve_from", "")), "types": [],
			}
		var e: Dictionary = out[nm]
		e["qty"] = int(e["qty"]) + qty
		var ts: Array = e["types"]
		for t in c.get("types", []):
			if not ts.has(str(t)):
				ts.append(str(t))
	return out


static func _root(nm: String, entries: Dictionary) -> String:
	var cur: String = nm
	for i in 6:
		if not entries.has(cur):
			return cur
		var parent: String = str(entries[cur]["evolve_from"])
		if parent == "":
			return cur
		cur = parent
	return cur


static func _playable(nm: String, entries: Dictionary, depth: int = 0) -> int:
	if depth > 6 or not entries.has(nm):
		return 0
	var e: Dictionary = entries[nm]
	var parent: String = str(e["evolve_from"])
	if parent != "" and _playable(parent, entries, depth + 1) <= 0:
		return 0
	return mini(int(e["qty"]), MAX_COPIES)


static func _missing(nm: String, entries: Dictionary, depth: int = 0) -> String:
	if depth > 6 or not entries.has(nm):
		return nm
	var parent: String = str(entries[nm]["evolve_from"])
	if parent == "":
		return ""
	if _playable(parent, entries) > 0:
		return ""
	return _missing(parent, entries, depth + 1)


static func build_lines(cards: Array) -> Array:
	var entries: Dictionary = _entries(cards)
	var lines: Dictionary = {}
	for nm in entries.keys():
		var root: String = _root(str(nm), entries)
		if not lines.has(root):
			lines[root] = {"id": root, "types": [], "kinds": [], "playable": 0, "basics": 0, "members": [], "unlock": {}}
		var line: Dictionary = lines[root]
		var e: Dictionary = entries[nm]
		var ts: Array = line["types"]
		var ks: Array = line["kinds"]
		for t in e["types"]:
			if not ts.has(t):
				ts.append(t)
			if str(t) != WILD and not ks.has(t):
				ks.append(t)
		var members: Array = line["members"]
		members.append(str(nm))
		var p: int = _playable(str(nm), entries)
		line["playable"] = int(line["playable"]) + p
		if p > 0 and str(e["evolve_from"]) == "":
			line["basics"] = int(line["basics"]) + p
		if p == 0:
			var m: String = _missing(str(nm), entries)
			if m != "":
				var unlock: Dictionary = line["unlock"]
				unlock[m] = int(unlock.get(m, 0)) + mini(int(e["qty"]), MAX_COPIES)
	var out: Array = lines.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	return out


static func _energy_by_type(cards: Array) -> Dictionary:
	var out: Dictionary = {}
	for c in cards:
		if not bool(c.get("matched", false)) or str(c.get("category", "")).to_lower() != "energy":
			continue
		var ts: Array = c.get("types", [])
		var t: String = str(ts[0]) if ts.size() > 0 else ""
		if t == "":
			continue
		out[t] = int(out.get(t, 0)) + int(c.get("qty", 0))
	return out


static func base_name(nm: String) -> String:
	var i: int = nm.find(" (")
	if i > 0 and nm.ends_with(")"):
		return nm.substr(0, i)
	return nm


static func _pool(cards: Array, category: String) -> Dictionary:
	var pool: Dictionary = {}
	for c in cards:
		if not bool(c.get("matched", false)):
			continue
		if str(c.get("category", "")).to_lower() != category:
			continue
		var nm: String = base_name(str(c.get("name", "")))
		pool[nm] = int(pool.get(nm, 0)) + int(c.get("qty", 0))
	return pool


static func _score_partition(cands: Array, assign: Array, n_decks: int, ctx: Dictionary) -> float:
	var cfg: Dictionary = ctx["cfg"]
	var prev: Dictionary = ctx["prev"]
	var play: Array = []
	var bas: Array = []
	var en: Array = []
	var groups: Array = []
	for g in n_decks:
		play.append(float(ctx["wild_p"]) / float(n_decks))
		bas.append(float(ctx["wild_b"]) / float(n_decks))
		en.append(0.0)
		groups.append([])
	for i in cands.size():
		var g: int = int(assign[i])
		if g >= n_decks:
			continue
		var t: String = str(cands[i])
		play[g] = float(play[g]) + float(ctx["pool_p"].get(t, 0))
		bas[g] = float(bas[g]) + float(ctx["pool_b"].get(t, 0))
		en[g] = float(en[g]) + float(ctx["energy"].get(t, 0))
		var arr: Array = groups[g]
		arr.append(t)
	var target: float = float(cfg["pokemon_target"])
	var worst: float = 1000000.0
	var total: float = 0.0
	for g in n_decks:
		var fill: float = minf(float(play[g]) / target, 1.0)
		var opening: float = at_least_one(int(cfg["deck_size"]), int(minf(float(bas[g]), target)), OPENING_HAND)
		var efill: float = minf(float(en[g]) / float(cfg["energy_target"]), 1.0)
		var s: float = fill * float(cfg["w_fill"]) + opening * float(cfg["w_open"]) + efill * float(cfg["w_energy"])
		worst = minf(worst, s)
		total += s
		total += minf(float(play[g]), target * 1.3) / target * float(cfg["w_pool"])
		var best_overlap: int = 0
		for pid in prev.keys():
			var ov: int = 0
			for t in groups[g]:
				if prev[pid].has(t):
					ov += 1
			best_overlap = maxi(best_overlap, ov)
		total += float(best_overlap) * float(cfg["w_keep"])
	return worst * float(cfg["w_worst"]) + total


static func _enumerate(idx: int, cands: Array, assign: Array, counts: Array, n_decks: int, max_types: int, ctx: Dictionary, best: Dictionary) -> void:
	if idx == cands.size():
		var s: float = _score_partition(cands, assign, n_decks, ctx)
		if s > float(best["score"]) + 0.000001:
			best["score"] = s
			best["assign"] = assign.duplicate()
		return
	for g in range(n_decks + 1):
		if g < n_decks:
			if int(counts[g]) >= max_types:
				continue
			if g > 0 and int(counts[g - 1]) == 0:
				continue
		assign[idx] = g
		if g < n_decks:
			counts[g] = int(counts[g]) + 1
		_enumerate(idx + 1, cands, assign, counts, n_decks, max_types, ctx, best)
		if g < n_decks:
			counts[g] = int(counts[g]) - 1


static func choose_types(lines: Array, energy: Dictionary, cfg: Dictionary, prev: Dictionary) -> Dictionary:
	var ids: Array = cfg["deck_ids"]
	var n_decks: int = ids.size()
	var pool_p: Dictionary = {}
	var pool_b: Dictionary = {}
	var wild_p: int = 0
	var wild_b: int = 0
	for l in lines:
		var kinds: Array = l["kinds"]
		if kinds.is_empty():
			wild_p += int(l["playable"])
			wild_b += int(l["basics"])
		elif kinds.size() == 1:
			var t: String = str(kinds[0])
			pool_p[t] = int(pool_p.get(t, 0)) + int(l["playable"])
			pool_b[t] = int(pool_b.get(t, 0)) + int(l["basics"])
	var cands: Array = []
	for t in pool_p.keys():
		if int(pool_p[t]) > 0:
			cands.append(str(t))
	cands.sort_custom(func(a: String, b: String) -> bool:
		var pa: int = int(pool_p[a]) + int(energy.get(a, 0))
		var pb: int = int(pool_p[b]) + int(energy.get(b, 0))
		if pa != pb:
			return pa > pb
		return a < b)
	var cap: int = int(cfg["max_candidates"])
	if cands.size() > cap:
		cands = cands.slice(0, cap)
	var ctx: Dictionary = {
		"cfg": cfg, "prev": prev, "pool_p": pool_p, "pool_b": pool_b, "energy": energy,
		"wild_p": wild_p, "wild_b": wild_b,
	}
	var assign: Array = []
	for i in cands.size():
		assign.append(n_decks)
	var counts: Array = []
	for g in n_decks:
		counts.append(0)
	var best: Dictionary = {"score": -1000000.0, "assign": assign.duplicate()}
	_enumerate(0, cands, assign, counts, n_decks, int(cfg["max_types"]), ctx, best)
	var groups: Array = []
	for g in n_decks:
		groups.append([])
	var chosen: Array = best["assign"]
	for i in cands.size():
		var g: int = int(chosen[i])
		if g < n_decks:
			var arr: Array = groups[g]
			arr.append(str(cands[i]))
	for g in n_decks:
		var arr2: Array = groups[g]
		arr2.sort()
	var pairs: Array = []
	for g in n_decks:
		for pid in ids:
			var ov: int = 0
			if prev.has(pid):
				for t in groups[g]:
					if prev[pid].has(t):
						ov += 1
			if ov > 0:
				pairs.append([ov, g, str(pid)])
	pairs.sort_custom(func(a: Array, b: Array) -> bool:
		if int(a[0]) != int(b[0]):
			return int(a[0]) > int(b[0])
		if str(a[2]) != str(b[2]):
			return str(a[2]) < str(b[2])
		return int(a[1]) < int(b[1]))
	var out: Dictionary = {}
	var group_done: Dictionary = {}
	for p in pairs:
		if group_done.has(int(p[1])) or out.has(str(p[2])):
			continue
		out[str(p[2])] = groups[int(p[1])]
		group_done[int(p[1])] = true
	for g in n_decks:
		if group_done.has(g):
			continue
		for pid in ids:
			if not out.has(str(pid)):
				out[str(pid)] = groups[g]
				break
	return out


static func allowed_decks(l: Dictionary, deck_types: Dictionary, ids: Array) -> Array:
	var kinds: Array = l["kinds"]
	var ok: Array = []
	for d in ids:
		var dt: Array = deck_types[d]
		var fits: bool = true
		for k in kinds:
			if not dt.has(k):
				fits = false
		if fits:
			ok.append(str(d))
	return ok


static func deck_score(group: Array, deck_types: Array, cfg: Dictionary) -> float:
	var playable: int = 0
	var basics: int = 0
	var on_theme: int = 0
	for l in group:
		playable += int(l["playable"])
		basics += int(l["basics"])
		if shares_type(l["types"], deck_types):
			on_theme += int(l["playable"])
	var fill: float = minf(float(playable) / float(cfg["pokemon_target"]), 1.0)
	var used_basics: int = mini(basics, int(cfg["pokemon_target"]))
	var opening: float = at_least_one(int(cfg["deck_size"]), used_basics, OPENING_HAND)
	var themed: float = float(on_theme) / maxf(float(playable), 1.0)
	return fill * float(cfg["w_fill"]) + opening * float(cfg["w_open"]) + themed * float(cfg["w_theme"])


static func _groups(lines: Array, where: Dictionary, cfg: Dictionary) -> Dictionary:
	var groups: Dictionary = {}
	for d in cfg["deck_ids"]:
		groups[d] = []
	for l in lines:
		var dk: String = str(where[l["id"]])
		var arr: Array = groups[dk]
		arr.append(l)
	return groups


static func objective(lines: Array, where: Dictionary, cfg: Dictionary, home: Dictionary) -> float:
	var groups: Dictionary = _groups(lines, where, cfg)
	var worst: float = 1000000.0
	var total: float = 0.0
	for d in cfg["deck_ids"]:
		var s: float = deck_score(groups[d], cfg["deck_types"][d], cfg)
		worst = minf(worst, s)
		total += s
	var moved: int = 0
	for l in lines:
		if home.has(l["id"]) and str(home[l["id"]]) != str(where[l["id"]]):
			moved += 1
	return worst * float(cfg["w_worst"]) + total - float(moved) * float(cfg["w_move"])


static func seed_assignment(lines: Array, cfg: Dictionary, home: Dictionary) -> Dictionary:
	var where: Dictionary = {}
	var counts: Dictionary = {}
	for d in cfg["deck_ids"]:
		counts[d] = 0
	for l in lines:
		var allowed: Array = l["allowed"]
		var pick: String = ""
		if home.has(l["id"]) and allowed.has(str(home[l["id"]])):
			pick = str(home[l["id"]])
		else:
			for d in allowed:
				if pick == "" or int(counts[d]) < int(counts[pick]):
					pick = str(d)
		where[l["id"]] = pick
		counts[pick] = int(counts[pick]) + int(l["playable"])
	return where


static func _swap(where: Dictionary, a: String, b: String) -> void:
	var t: String = str(where[a])
	where[a] = where[b]
	where[b] = t


static func optimize(lines: Array, cfg: Dictionary, home: Dictionary) -> Dictionary:
	var where: Dictionary = seed_assignment(lines, cfg, home)
	var best: float = objective(lines, where, cfg, home)
	var movable: Array = []
	for l in lines:
		var al: Array = l["allowed"]
		if al.size() > 1:
			movable.append(l)
	var improved: bool = true
	var rounds: int = 0
	while improved and rounds < 50:
		improved = false
		rounds += 1
		for l in movable:
			var lid: String = str(l["id"])
			var old: String = str(where[lid])
			for d in l["allowed"]:
				if str(d) == old:
					continue
				where[lid] = str(d)
				var s: float = objective(lines, where, cfg, home)
				if s > best + 0.0001:
					best = s
					old = str(d)
					improved = true
				else:
					where[lid] = old
		for a in movable.size():
			for b in range(a + 1, movable.size()):
				var ia: String = str(movable[a]["id"])
				var ib: String = str(movable[b]["id"])
				if str(where[ia]) == str(where[ib]):
					continue
				var aa: Array = movable[a]["allowed"]
				var bb: Array = movable[b]["allowed"]
				if not aa.has(str(where[ib])) or not bb.has(str(where[ia])):
					continue
				_swap(where, ia, ib)
				var s2: float = objective(lines, where, cfg, home)
				if s2 > best + 0.0001:
					best = s2
					improved = true
				else:
					_swap(where, ia, ib)
	return where


static func want_wid(name: String, deck: String) -> String:
	return "a" + (norm(name) + "|" + deck).md5_text().substr(0, 14)


static func plan(cards: Array, existing_wants: Array, home: Dictionary, cfg_in: Dictionary, prev_types: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = cfg_in.duplicate()
	var ids: Array = cfg["deck_ids"]
	var all_lines: Array = build_lines(cards)
	var energy: Dictionary = _energy_by_type(cards)
	var deck_types: Dictionary = {}
	if bool(cfg["auto_types"]):
		deck_types = choose_types(all_lines, energy, cfg, prev_types)
	else:
		deck_types = cfg["deck_types"]
	cfg["deck_types"] = deck_types

	var lines: Array = []
	var unused_count: int = 0
	var unused_cards: int = 0
	var unused_types: Array = []
	for l in all_lines:
		var al: Array = allowed_decks(l, deck_types, ids)
		l["allowed"] = al
		if al.is_empty():
			unused_count += 1
			unused_cards += int(l["playable"])
			for k in l["kinds"]:
				if not unused_types.has(k):
					unused_types.append(k)
		else:
			lines.append(l)
	unused_types.sort()
	var where: Dictionary = optimize(lines, cfg, home)
	var groups: Dictionary = _groups(lines, where, cfg)

	var trainer_pool: Dictionary = _pool(cards, "trainer")
	var order: Array = []
	for nm in cfg["trainer_priority"]:
		order.append(str(nm))
	var rest: Array = []
	for nm in trainer_pool.keys():
		if not order.has(str(nm)):
			rest.append(str(nm))
	rest.sort()
	order.append_array(rest)
	var stock: Dictionary = {}
	for nm in trainer_pool.keys():
		stock[nm] = mini(int(trainer_pool[nm]), int(cfg["trainer_copies"]) * ids.size())
	var trainer_target: int = int(cfg["deck_size"]) - int(cfg["pokemon_target"]) - int(cfg["energy_target"])
	var trainer_have: Dictionary = {}
	var trainer_names: Dictionary = {}
	for d in ids:
		trainer_have[d] = 0
		trainer_names[d] = {}
	var progress: bool = true
	while progress:
		progress = false
		for d in ids:
			if int(trainer_have[d]) >= trainer_target:
				continue
			var mine: Dictionary = trainer_names[d]
			for nm in order:
				if int(stock.get(nm, 0)) > 0 and int(mine.get(nm, 0)) < MAX_COPIES:
					stock[nm] = int(stock[nm]) - 1
					mine[nm] = int(mine.get(nm, 0)) + 1
					trainer_have[d] = int(trainer_have[d]) + 1
					progress = true
					break

	var decks: Array = []
	var new_wants: Array = []
	var trainer_gap: int = 0
	for d in ids:
		var group: Array = groups[d]
		var playable: int = 0
		var basics: int = 0
		var unlock: Dictionary = {}
		var names: Array = []
		for l in group:
			playable += int(l["playable"])
			basics += int(l["basics"])
			names.append(str(l["id"]))
			var lu: Dictionary = l["unlock"]
			for m in lu.keys():
				unlock[m] = int(unlock.get(m, 0)) + int(lu[m])
		var types: Array = deck_types[d]
		var used_basics: int = mini(basics, int(cfg["pokemon_target"]))
		var opening: float = at_least_one(int(cfg["deck_size"]), used_basics, OPENING_HAND)
		var energy_have: int = 0
		for t in types:
			energy_have += int(energy.get(t, 0))
		var problems: Array = []
		var missing: Array = []
		var poke_gap: int = int(cfg["pokemon_target"]) - playable
		if poke_gap > 0:
			problems.append("%d more Pokémon" % poke_gap)
			var ranked: Array = unlock.keys()
			ranked.sort_custom(func(a: String, b: String) -> bool:
				if int(unlock[a]) != int(unlock[b]):
					return int(unlock[a]) > int(unlock[b])
				return a < b)
			var covered: int = 0
			for m in ranked:
				if covered >= poke_gap:
					break
				missing.append(str(m))
				covered += int(unlock[m])
		if opening < float(cfg["min_opening"]):
			problems.append("more Basic Pokémon (opening-hand chance %d%%)" % int(opening * 100.0))
		var energy_gap: int = int(cfg["energy_target"]) - energy_have
		if energy_gap > 0 and not types.is_empty():
			problems.append("%d more Energy" % energy_gap)
			var share: int = int(ceil(float(energy_gap) / float(types.size())))
			for t in types:
				new_wants.append({"name": str(t) + " Energy", "target": share, "deck": str(d), "auto": true})
		var t_gap: int = trainer_target - int(trainer_have[d])
		if t_gap > 0:
			problems.append("%d more Trainers" % t_gap)
			trainer_gap += t_gap
		for m in missing:
			new_wants.append({"name": str(m), "target": 1, "deck": str(d), "auto": true})
		decks.append({
			"id": str(d), "types": types, "lines": names, "playable": playable, "basics": basics,
			"opening": opening, "energy_have": energy_have, "trainer_have": int(trainer_have[d]),
			"missing": missing, "problems": problems, "ok": problems.is_empty(),
			"trainers": trainer_names[d],
		})

	var left: int = trainer_gap
	for nm in cfg["trainer_priority"]:
		if left <= 0:
			break
		var owned: int = int(trainer_pool.get(nm, 0))
		var short: int = int(cfg["trainer_copies"]) - owned
		if short > 0:
			var take: int = mini(short, left)
			new_wants.append({"name": str(nm), "target": take, "deck": "Any", "auto": true})
			left -= take

	var manual: Dictionary = {}
	for w in existing_wants:
		if not bool(w.get("auto", false)):
			for alt in str(w.get("name", "")).split("|"):
				manual[norm(alt)] = true
	var final_wants: Array = []
	var seen: Dictionary = {}
	for w in new_wants:
		var key: String = norm(str(w["name"])) + "|" + str(w["deck"])
		if manual.has(norm(str(w["name"]))) or seen.has(key):
			continue
		seen[key] = true
		w["wid"] = want_wid(str(w["name"]), str(w["deck"]))
		final_wants.append(w)

	var moved: Array = []
	for l in lines:
		if home.has(l["id"]) and str(home[l["id"]]) != str(where[l["id"]]):
			moved.append({"line": str(l["id"]), "from": str(home[l["id"]]), "to": str(where[l["id"]])})
	return {
		"decks": decks, "where": where, "moved": moved, "wants": final_wants, "types": deck_types,
		"unused": {"lines": unused_count, "playable": unused_cards, "types": unused_types},
	}
