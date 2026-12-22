extends "res://tests/support.gd"
## Signatures, element clashes, stone walls, court outlines, short combos and the strongest possible combo.
## -- [signatures|clashes|courts|routes|limit]   (all of them without an argument)

const Arenas := preload("res://data/arenas.gd")
const AIR := Moves.AIR
const WATER := Moves.WATER
const EARTH := Moves.EARTH
const FIRE := Moves.FIRE
## Distance at which each signature is meant to be used, and how often it then lands on someone standing still.
const RANGES := {"ikaro": [2.2, 2], "nerin": [1.8, 3], "oriel": [2.4, 1], "castor": [3.5, 1], "mirelle": [3.2, 1],
	"bram": [2.6, 1], "hesta": [1.6, 1], "aldous": [2.6, 5], "corin": [2.4, 1], "juno": [1.9, 3]}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var part := args[0] if args.size() > 0 else ""
	if part in ["", "signatures"]:
		_signatures()
	if part in ["", "clashes"]:
		_clashes()
		_walls()
	if part in ["", "courts"]:
		_courts()
	if part in ["", "routes"]:
		_routes()
	if part in ["", "limit"]:
		_limit()
	finish("rules " + part)


func _sig(who: String) -> Dictionary:
	return atk("B", int(Roster.ALL[who].native), 1)


func _dummy(who: String) -> String:
	return "juno" if who != "juno" else "bram"


func _hits(got: Array[Dictionary], who := 0, outcome := "hit") -> int:
	return got.filter(func(c: Dictionary) -> bool: return c.who == who and c.outcome == outcome).size()


## Holds the right guard for whatever contact comes next.
func _right_guard(d: Duel) -> Callable:
	return func(_t: int) -> Dictionary:
		var f := d.fighters[0]
		if f.state != Fighter.State.ATTACK:
			return {"guard": true}
		var next := 0
		while next < int(f.move.hits) - 1 and f.mtick > int(f.move.startup) + Moves.beat(f.move, next) + 1:
			next += 1
		return {"guard": true, "crouch": int(Moves.stage(f.move, next).height) == Moves.Height.LOW}


func _signatures() -> void:
	var names := {}
	for who in Roster.ORDER:
		var native := int(Roster.ALL[who].native)
		var foe := _dummy(who)
		var gap: float = RANGES[who][0]
		var m := Moves.get_move("sig." + who)
		names[m.name] = true
		ok(Moves.resolve(native, "B", 1, false, native, who) == "sig." + who, who + ": toward and Weave in the native stance is the signature")
		ok(Moves.resolve((native + 1) % 4, "B", 1, false, native, who) == Moves.ELEMENT_KEYS[(native + 1) % 4] + ".FB", who + ": other stances keep the shared move")
		ok(String(Roster.ALL[who].signature) == String(m.name), who + ": the roster names the same signature")
		var d := pair(gap, who, foe)
		var got := play(d, {0: _sig(who)}, {}, 110)
		ok(_hits(got) == int(RANGES[who][1]), "%s: lands %d times at %.1f m, got %s" % [who, RANGES[who][1], gap, got])
		d = pair(gap, who, foe)
		got = play(d, {0: _sig(who)}, _right_guard(d), 110)
		ok(got.size() >= 1 and _hits(got) == 0 and d.fighters[1].health == Fighter.MAX_HEALTH, "%s: the right guard stops all of it, got %s" % [who, got])
		var last := Moves.stage(m, int(m.hits) - 1)
		var edge := int(m.active) + int(m.recovery) - int(last.blockstun)
		ok(edge >= 12, "%s: blocked signature can be punished (%d ticks)" % [who, edge])
	ok(names.size() == 10, "ten different signatures")
	# What makes each one itself.
	var d := pair(1.9, "ikaro", "juno")
	var got := play(d, {0: _sig("ikaro")}, {3: atk("L", FIRE)}, 80)
	ok(_hits(got, 1) == 0 and _hits(got) == 2, "Blowpipe Slip ducks a high jab and answers twice, got %s" % [got])
	d = pair(1.9, "ikaro", "juno")
	got = play(d, {0: _sig("ikaro")}, func(_t: int) -> Dictionary: return {"guard": true}, 80)
	ok(_hits(got) >= 1, "Blowpipe Slip starts low, so a standing guard fails")
	d = pair(1.8, "nerin", "juno")
	got = play(d, {0: _sig("nerin")}, func(_t: int) -> Dictionary: return {"guard": true}, 80)
	ok(got.size() >= 2 and got[0].outcome == "block" and got[1].outcome == "hit", "Late Lantern's delayed second kick goes under a standing guard, got %s" % [got])
	d = pair(1.8, "nerin", "juno")
	got = play(d, {0: _sig("nerin")}, func(t: int) -> Dictionary: return {"guard": t > 34, "crouch": t > 34}, 80)
	ok(got.size() == 3 and got[1].outcome == "block", "the pause in Late Lantern is long enough to react, got %s" % [got])
	for dir in [1, -1]:
		d = pair(2.2, "oriel", "juno")
		got = play(d, {0: _sig("oriel")}, {10: {"events": [{"type": "sidestep", "dir": dir}]}}, 80)
		ok(_hits(got) == 1, "True North catches a sidestep to side %d" % dir)
	d = pair(3.5, "castor", "juno")
	got = play(d, {0: _sig("castor")}, {13: {"events": [{"type": "sidestep", "dir": 1}]}}, 90)
	ok(got.is_empty(), "Spillway misses someone who leaves the marked spot, got %s" % [got])
	d = pair(3.2, "mirelle", "juno")
	play(d, {0: _sig("mirelle")}, {}, 29)
	ok(gap_of(d) < 2.9, "Struck Bell draws its target in first (from 3.2 m to %.2f m)" % gap_of(d))
	got = play(d, {}, {}, 4)
	ok(_hits(got) == 1, "and then rings, got %s" % [got])
	d = pair(1.6, "mirelle", "juno")
	got = play(d, {0: _sig("mirelle")}, {14: {"events": [{"type": "sidestep", "dir": 1}]}}, 80)
	ok(got.is_empty(), "Struck Bell's cone can be left from close by, got %s" % [got])
	d = pair(0.8, "bram", "juno")
	got = play(d, {0: _sig("bram")}, {}, 80)
	ok(got.is_empty(), "Haul Line passes over someone too close, got %s" % [got])
	d = pair(3.2, "bram", "juno")
	got = play(d, {0: _sig("bram")}, {}, 60)
	ok(got.size() == 1 and gap_of(d) < 1.8, "Haul Line drags its target in (now %.2f m)" % gap_of(d))
	d = pair(4.0, "hesta", "juno")
	got = play(d, {0: _sig("hesta")}, {}, 90)
	ok(got.is_empty(), "Split Quarry leaves a safe lane in the middle at range")
	for dir in [1, -1]:
		d = pair(4.0, "hesta", "juno")
		got = play(d, {0: _sig("hesta")}, {30: {"events": [{"type": "sidestep", "dir": dir}]}}, 90)
		ok(_hits(got) == 1, "Split Quarry covers a sidestep to side %d, got %s" % [dir, got])
	d = pair(2.6, "aldous", "juno")
	got = play(d, {0: _sig("aldous")}, {12: {"events": [{"type": "sidestep", "dir": 1}]}}, 90)
	ok(got.is_empty(), "Long Firing burns a line that can be stepped off, got %s" % [got])
	d = pair(1.8, "corin", "juno")
	got = play(d, {0: _sig("corin")}, {0: atk("L", AIR, -1)}, 80)
	ok(_hits(got, 1) == 0 and _hits(got) == 1, "Kite Turn vaults a low sweep, got %s" % [got])
	d = pair(1.7, "juno", "bram")
	got = play(d, {0: _sig("juno")}, func(t: int) -> Dictionary: return {"events": [{"type": "dash", "dir": -1}]} if t == 37 else {}, 80)
	ok(_hits(got) >= 2, "Breakpoint's first two punches connect together, got %s" % [got])


## Two travelling attacks meet half way.
func _meet(a: String, b: String) -> Dictionary:
	var d := pair(5.6, "hesta", "corin")  # Neither is native to an element whose toward and Weave is tested here.
	var parts := [a.split("."), b.split(".")]
	var press: Array = []
	var slowest := maxi(int(Moves.get_move(a).startup), int(Moves.get_move(b).startup))
	for i in 2:
		var m := Moves.get_move([a, b][i])
		var cmd: String = parts[i][1]
		if cmd == "BX":
			d.fighters[i].power_ticks = 500
		press.append({1 + slowest - int(m.startup): atk("B", Moves.ELEMENT_KEYS.find(parts[i][0]), 1 if cmd == "FB" else 0)})
	var kinds: Array = []
	var hits: Array = []
	var start := d.sim_tick
	for i in 260:
		var t := d.sim_tick - start
		if t > 130:
			break
		var inputs := [press[0].get(t, {}), press[1].get(t, {})]
		if d.freeze > 0:
			inputs = [{}, {}]
		d.step(inputs)
		for e in events_of(d, "clash"):
			kinds.append(e.kind)
		for c in contacts(d):
			hits.append(int(c.who))
	return {"kinds": kinds, "hits": hits, "health": [d.fighters[0].health, d.fighters[1].health]}


func _clashes() -> void:
	for row: Array in [["air.B", "fire.B", "kindle", 0], ["air.B", "water.FB", "spray", 0], ["air.B", "earth.B", "dust", 1],
			["fire.B", "water.FB", "steam", -1], ["fire.B", "earth.B", "fracture", -1], ["water.FB", "earth.B", "fracture", -1],
			["earth.B", "earth.B", "fracture", -1], ["fire.B", "fire.B", "cancel", -1], ["air.B", "air.B", "cancel", -1], ["water.FB", "water.FB", "cancel", -1],
			["water.BX", "fire.B", "steam", 0], ["earth.BX", "air.B", "dust", 0], ["air.BX", "earth.B", "dust", 0]]:
		for swap in [false, true]:
			var a: String = row[1] if swap else row[0]
			var b: String = row[0] if swap else row[1]
			var wins: int = row[3] if not swap or int(row[3]) < 0 else 1 - int(row[3])
			var r := _meet(a, b)
			ok((r.kinds as Array).size() == 1 and r.kinds[0] == row[2], "%s against %s makes one %s, got %s" % [a, b, row[2], r])
			ok(r.hits == ([] if wins < 0 else [wins]), "%s against %s: %s goes on, got %s" % [a, b, "nobody" if wins < 0 else [a, b][wins], r])
	var plain := 1000.0 - float(_meet("air.B", "earth.RB").health[1])
	var hot := 1000.0 - float(_meet("air.B", "fire.B").health[1])
	ok(hot > plain + 10.0 or plain == 0.0, "a gust carrying fire hurts more (%.0f against %.0f)" % [hot, plain])


func _walls() -> void:
	var d := pair(4.0, "hesta", "castor")
	var broke := 0
	var got: Array[Dictionary] = []
	var start := d.sim_tick
	for i in 200:
		var t := d.sim_tick - start
		d.step([atk("B", EARTH, -1) if t == 0 else {}, atk("B", FIRE) if t in [4, 60] and d.freeze == 0 else {}])
		broke += events_of(d, "barrier_break").size()
		for c in contacts(d, 1):
			got.append({"t": t})
	ok(broke == 1, "a stone wall stops one travelling attack and breaks")
	ok(got.size() == 1 and int(got[0].t) > 60, "the next one gets through, got %s" % [got])
	d = pair(4.0, "hesta", "castor")
	play(d, {0: atk("B", EARTH, -1)}, {}, 20)
	ok(d.barriers.size() == 1, "the wall stands")
	play(d, {}, {}, 75)
	ok(d.barriers.is_empty(), "the wall crumbles by itself")
	d = pair(1.9, "hesta", "castor")
	play(d, {0: atk("B", EARTH, -1)}, {}, 18)
	got = play(d, {}, {1: atk("H", EARTH)}, 40)
	ok(got.size() == 1, "a direct strike passes the wall, so it is no safe house, got %s" % [got])
	d = pair(4.0, "hesta", "castor")
	play(d, {0: atk("B", EARTH, -1)}, {}, 42)
	got = play(d, {1: atk("B", EARTH)}, {}, 60)
	ok(_hits(got) == 1, "nobody is stopped by their own wall, got %s" % [got])
	play(d, {0: atk("B", EARTH, -1)}, {}, 20)
	d.reset_round()
	ok(d.barriers.is_empty() and d.projectiles.is_empty(), "a new round clears the floor")


func _courts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var areas := {}
	for id in Arenas.ORDER:
		var shape := Arenas.outline(id)
		var turn := 0.0
		var convex := true
		var area := 0.0
		for i in shape.size():
			var a := shape[i]
			var b := shape[(i + 1) % shape.size()]
			var c := shape[(i + 2) % shape.size()]
			var cross := (b - a).cross(c - b)
			if absf(cross) > 0.0001:
				if turn != 0.0 and signf(cross) != turn:
					convex = false
				turn = signf(cross)
			area += a.cross(b) * 0.5
		areas[id] = absf(area)
		ok(convex, id + ": the floor is convex")
		ok(absf(area) > 90.0 and absf(area) < 155.0, "%s: fair size (%.0f square metres)" % [id, absf(area)])
		var d := Duel.new(WATER, AIR, "juno", "corin")
		d.set_outline(shape)
		var sides: Array[float] = []
		for f in d.fighters:
			var nearest := 99.0
			for k in 24:
				nearest = minf(nearest, d.room(f.planar(), Vector2.from_angle(TAU * k / 24.0)))
			sides.append(nearest)
			ok(d.beyond(f.planar()) == Vector2.ZERO and nearest > 2.5, "%s: spawn has %.1f m around it" % [id, nearest])
		ok(absf(sides[0] - sides[1]) < 0.9, "%s: both spawns are equally free (%.1f and %.1f m)" % [id, sides[0], sides[1]])
		ok(d.fighters[0].facing.dot(d.fighters[1].planar() - d.fighters[0].planar()) > 0.0, id + ": fighters face each other")
		# Rough play against every edge.
		d.begin_fight()
		var outside := 0
		var rebounds := 0
		var most := 0
		for t in 2600:
			var inputs: Array = []
			for s in 2:
				var ev: Array = []
				if rng.randf() < 0.12:
					ev.append({"type": "attack", "button": ["L", "H", "B"][rng.randi() % 3], "element": rng.randi_range(-1, 3)})
				elif rng.randf() < 0.06:
					ev.append({"type": ["sidestep", "dash"][rng.randi() % 2], "dir": 1 if rng.randf() < 0.3 else -1})
				inputs.append({"stick": Vector2(-1.0 if s == 1 else 0.8, rng.randf_range(-0.7, 0.7)), "events": ev})
			d.step(inputs)
			if d.fighters[1].combo_hits == 0:
				rebounds = 0
			for e in events_of(d, "wall_hit"):
				if int(e.who) == 1:
					rebounds += 1
			most = maxi(most, rebounds)
			for f in d.fighters:
				f.health = 1000.0
				if d.beyond(f.planar()).length() > 0.02:
					outside += 1
			d.clock = 3000
		ok(outside == 0, "%s: nobody leaves the floor (%d ticks outside)" % [id, outside])
		ok(most <= 1, "%s: one wall rebound per combo at most (%d)" % [id, most])
		# A shot from the middle ends at the edge in every direction.
		for k in 12:
			d = Duel.new(FIRE, AIR, "castor", "corin")
			d.set_outline(shape)
			var dir := Vector2.from_angle(TAU * k / 12.0)
			d.fighters[0].pos = Vector3.ZERO
			d.fighters[0].facing = dir
			d.fighters[1].pos = Vector3(-dir.x, 0, -dir.y) * 2.0
			d.begin_fight()
			d.projectiles.append({"uid": 900, "volley": 900, "owner": 0, "move": Moves.get_move("fire.B"), "id": "fire.B", "origin": Vector2.ZERO, "y": 0.0, "aim": dir, "front": 0.0, "life": 200, "fresh": true, "kindled": false})
			var ended := Vector2.INF
			for t in 200:
				d.step([{}, {}])
				for e in events_of(d, "wall_impact"):
					ended = e.pos
			ok(ended != Vector2.INF and d.beyond(ended).length() < 0.8, "%s: a shot at %d degrees stops at the edge" % [id, k * 30])
	ok(areas.size() == 8, "eight courts")


func _routes() -> void:
	# Around a thrown stone, then two jabs.
	for gap: float in [1.4, 1.6, 1.8]:
		for start in [12, 14, 16]:
			for delay in [0, 2]:
				var d := pair(gap, "corin", "hesta")
				var got := play(d, {start: atk("B", AIR, -1)}, {0: atk("B", EARTH)}, start + 15)
				var more := chain(d, [["L", FIRE, 0], ["L", -1, 0]], delay, 70)
				ok(_hits(got) == 1 and _hits(got, 1) == 0 and more.size() == 2 and more[0].outcome == "hit" and more[1].move == "fire.L2" and int(more[1].hits) == 3,
					"stone, Side Eddy, Spark Jab, Flash Cross at %.1f m, start %d, delay %d: %s then %s" % [gap, start, delay, got, more])
	# Turn a strike aside, then the slab.
	for gap: float in [1.0, 1.3, 1.6]:
		for delay in [0, 5, 9]:
			var d := pair(gap, "juno", "corin")
			var got := play(d, {6: atk("B", WATER, -1)}, {0: atk("H", WATER)}, 22)
			var more := chain(d, [["H", EARTH, 0]], delay, 70)
			ok(got.size() == 1 and got[0].outcome == "deflect" and more.size() == 1 and more[0].outcome == "hit" and more[0].move == "earth.H",
				"Guiding Palm into Shoulder Slab at %.1f m, delay %d: %s then %s" % [gap, delay, got, more])
	# The main route, against someone guarding as soon as they can.
	var d := pair(2.4, "juno", "corin")
	play(d, {0: atk("B", WATER)}, {}, 19)
	var all := chain(d, [["H", EARTH, 1], ["B", AIR, 0], ["H", FIRE, 0]], 8, 260)
	ok(all.map(func(c: Dictionary) -> String: return c.move) == ["earth.FH", "air.B", "fire.H"] and int(all[-1].hits) == 4, "the four-element route is a true combo, got %s" % [all])


# ---------------------------------------------------------------- the strongest combo

var _duel_keys: Array[String] = []
var _fighter_keys: Array[String] = []


func _keys(o: Object) -> Array[String]:
	var out: Array[String] = []
	for p in o.get_property_list():
		if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.append(String(p.name))
	return out


func _copy(d: Duel) -> Duel:
	var c := Duel.new(0, 0)
	if _duel_keys.is_empty():
		_duel_keys = _keys(d)
		_duel_keys.erase("fighters")
		_duel_keys.erase("projectiles")
		_duel_keys.erase("barriers")
		_fighter_keys = _keys(d.fighters[0])
	for k in _duel_keys:
		c.set(k, d.get(k))
	for i in 2:
		for k in _fighter_keys:
			var v: Variant = d.fighters[i].get(k)
			c.fighters[i].set(k, (v as Dictionary).duplicate() if v is Dictionary and k != "move" else v)
	for p in d.projectiles:
		c.projectiles.append(p.duplicate())
	c.wins = d.wins.duplicate()
	return c


## Tries every follow-up after every hit and keeps the most damaging lines. The victim guards as soon as it can.
func _strongest(who: String, power: bool, wall: bool, width: int) -> Dictionary:
	var best := {"damage": 0.0, "hits": 0, "path": []}
	var native := int(Roster.ALL[who].native)
	var frontier: Array = []
	for opener: Array in [["B", WATER, 0, 2.2], ["H", EARTH, 1, 1.4], ["H", FIRE, 1, 1.4], ["B", native, 1, float(RANGES[who][0]) * 0.85], ["B", EARTH, 0, 1.8], ["B", AIR, 0, 2.0]]:
		var d := pair(opener[3], who, _dummy(who))
		if power:
			d.fighters[0].power_ticks = Duel.POWER_TICKS
		if wall:
			for f in d.fighters:
				f.pos.x += d.arena_radius - 0.5 - float(opener[3]) * 0.5
		d.step([atk(opener[0], opener[1], opener[2]), {}])
		_run(d, best, [], 0, frontier)
	for depth in 11:
		frontier.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.damage > b.damage)
		# Keeps at most two lines ending in the same move, so the search stays wide without being slow.
		var now: Array = []
		var ends := {}
		for node: Dictionary in frontier:
			var end: String = node.path[-1]
			ends[end] = int(ends.get(end, 0)) + 1
			if int(ends[end]) <= 2 and now.size() < width:
				now.append(node)
		frontier = []
		for node: Dictionary in now:
			var base: Duel = node.duel
			var stun := base.fighters[1].stun
			var wait := maxi(0, int(base.fighters[0].contact_tick) + int(base.fighters[0].move.follow) - base.fighters[0].mtick)
			for element in 4:
				for button in ["L", "H", "B"]:
					for dir in [0, 1, -1]:
						if button == "L" and dir == 1:
							continue
						var m := Moves.get_move(Moves.resolve(element, button, dir, power, native, who))
						if wait + int(m.startup) > stun + 2 or int(m.kind) in [Moves.Kind.DEFLECT, Moves.Kind.BARRIER]:
							continue
						var d := _copy(base)
						d.step([atk(button, element, dir), {"guard": true}])
						_run(d, best, node.path, int(node.hits), frontier)
		if frontier.is_empty():
			break
	return best


## Runs on until the next hit lands or the combo is over.
func _run(d: Duel, best: Dictionary, path: Array, hits: int, frontier: Array) -> void:
	var f := d.fighters[0]
	for i in 90:
		for c in contacts(d, 0):
			if c.outcome != "hit" or d.fighters[1].combo_hits <= hits:
				return
			var damage := Fighter.MAX_HEALTH - d.fighters[1].health
			var line: Array = path + [String(c.move)]
			if damage > float(best.damage):
				best.damage = damage
				best.path = line
			best.hits = maxi(int(best.hits), d.fighters[1].combo_hits)
			frontier.append({"duel": d, "damage": damage, "hits": d.fighters[1].combo_hits, "path": line})
			if f.state != Fighter.State.ATTACK or not f.contact_hit:
				frontier.pop_back()
			return
		if hits > 0 and not d.fighters[1].in_combo():
			return
		d.step([{}, {"guard": hits > 0}])


func _limit() -> void:
	var args := OS.get_cmdline_user_args()
	var ids: Array = args.slice(1) if args.size() > 1 else Array(Roster.ORDER)
	for who: String in ids:
		for power in [false, true]:
			for wall in [false, true]:
				var tag := who + (" empowered" if power else "") + (" at a wall" if wall else "")
				var r := _strongest(who, power, wall, 9)
				print("%s: %.0f damage, longest %d, %s" % [tag, r.damage, r.hits, " > ".join(r.path)])
				ok(int(r.hits) >= 3 and int(r.hits) <= 10, "%s: combos exist and always end (%d hits)" % [tag, r.hits])
				ok(float(r.damage) < (700.0 if power else 520.0), "%s: no single opening takes most of a round (%.0f)" % [tag, r.damage])
