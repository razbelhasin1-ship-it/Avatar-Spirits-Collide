extends "res://tests/support.gd"
## How the computer fights: fair information, reaction delay, difficulty, learning and ten different plans.
## godot --headless --path game -s res://tests/run_ai_tests.gd -- [fair|levels|plans]

const Ai := preload("res://sim/ai.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var part := args[0] if args.size() > 0 else ""
	if part in ["", "fair"]:
		_fair()
		_learning()
	if part in ["", "levels"]:
		_levels()
	if part in ["", "plans"]:
		_plans()
	finish("ai " + part)


## What the AI on side 1 does while side 0 follows `script`, tick by tick.
func _watch(level: String, seed_value: int, script: Dictionary, ticks: int, gap := 4.2) -> Array:
	var d := pair(gap, "juno", "corin")
	var ai := Ai.new("corin", level, seed_value)
	ai.room = d.room
	var out: Array = []
	var start := d.sim_tick
	for i in ticks * 2:
		var t := d.sim_tick - start
		if t >= ticks:
			break
		var answer: Dictionary = ai.think(d.fighters[1], d.fighters[0], d.sim_tick) if d.freeze == 0 else {}
		if d.freeze == 0:
			out.append(answer)
		d.step([script.get(t, {}) if d.freeze == 0 else {}, answer])
	return out


func _fair() -> void:
	var source := FileAccess.get_file_as_string("res://sim/ai.gd")
	for secret in ["opp.stick", "opp.buffer", "opp.pending_element", "opp.guard_held", "opp.guard_fresh", "Input."]:
		ok(not source.contains(secret), "the AI never looks at " + secret)
	const AT := 60
	for level: String in Ai.LEVELS:
		var delay := int(Ai.LEVELS[level].delay)
		var earliest := 999
		var reacted := 0
		for s in 60:
			var calm := _watch(level, s, {}, AT + 44)
			var struck := _watch(level, s, {AT: atk("B", Moves.EARTH)}, AT + 44)
			for i in mini(calm.size(), struck.size()):
				if str(calm[i]) != str(struck[i]):
					earliest = mini(earliest, i - AT)
					reacted += 1
					break
		print("%s: earliest answer %d ticks after the attack starts (delay %d), %d of 60 answer at all" % [level, earliest, delay, reacted])
		ok(earliest >= delay, "%s: no answer before %d ticks, earliest %d" % [level, delay, earliest])
	# Everything it does is something two thumbs can do.
	for level: String in Ai.LEVELS:
		var bad := 0
		for s in 6:
			for r: Dictionary in _watch(level, 100 + s, {30: atk("L"), 90: atk("H"), 150: atk("B"), 240: atk("L", -1, -1)}, 500, 2.0):
				var events: Array = r.get("events", [])
				if events.size() > 1 or (r.get("stick", Vector2.ZERO) as Vector2).length() > 1.5:
					bad += 1
				for e: Dictionary in events:
					if String(e.type) not in ["attack", "sidestep", "dash", "throw", "state"]:
						bad += 1
		ok(bad == 0, "%s: one command at a time (%d breaches)" % [level, bad])


## The same attack thrown again and again must stop working.
func _learning() -> void:
	var first := {}
	for level in ["easy", "normal", "hard"]:
		var early := [0, 0]
		var late := [0, 0]
		for s in 40:
			var d := pair(3.4, "hesta", "bram")
			var ai := Ai.new("bram", level, 900 + s)
			ai.room = d.room
			var thrown := 0
			var wait := 20
			for t in 1500:
				if d.phase != Duel.Phase.FIGHT:
					break
				var f := d.fighters[0]
				wait -= 1
				var mine := {}
				# Kept at the same distance, so only the answers change.
				if wait <= 0 and f.state == Fighter.State.NEUTRAL and d.fighters[1].state in [Fighter.State.NEUTRAL, Fighter.State.GUARD]:
					var away := (d.fighters[1].planar() - f.planar()).normalized() * 3.4
					f.pos = Vector3(-away.x * 0.5, 0, -away.y * 0.5)
					d.fighters[1].pos = Vector3(away.x * 0.5, 0, away.y * 0.5)
					mine = atk("B", Moves.EARTH)
					thrown += 1
					wait = 80
				for g in d.fighters:
					g.health = Fighter.MAX_HEALTH
				d.step([mine, ai.think(d.fighters[1], f, d.sim_tick) if d.freeze == 0 else {}])
				for c in contacts(d, 0):
					if c.outcome == "hit" and c.move == "earth.B":
						(early if thrown <= 2 else late)[0] += 1
			early[1] += mini(thrown, 2)
			late[1] += maxi(0, thrown - 2)
		var a := float(early[0]) / maxf(1.0, early[1])
		var b := float(late[0]) / maxf(1.0, late[1])
		first[level] = a
		print("%s: a repeated Driven Block lands %.0f%% at first, %.0f%% later" % [level, a * 100, b * 100])
		if level != "easy":
			ok(b < a * 0.75, "%s: repetition stops working (%.2f, then %.2f)" % [level, a, b])
	ok(first.easy > first.normal + 0.05 and first.normal > first.hard + 0.05, "better players stop more at first sight, got %s" % first)
	ok(first.hard > 0.05, "even Hard misses some")


## Plays one round. Returns {winner, stats: [{gap, moves, steps, throws, states}]}.
func _round(ids: Array, levels: Array, seed_value: int) -> Dictionary:
	var d := pair(3.2, ids[0], ids[1])
	var ai: Array = []
	var stats: Array = []
	for i in 2:
		ai.append(Ai.new(ids[i], levels[i], seed_value * 2 + i))
		ai[i].room = d.room
		stats.append({"moves": {}, "steps": 0, "throws": 0, "states": 0})
	var gap := 0.0
	var ticks := 0
	while d.phase == Duel.Phase.FIGHT and ticks < 5000:
		var inputs: Array = [{}, {}]
		if d.freeze == 0:
			for i in 2:
				inputs[i] = ai[i].think(d.fighters[i], d.fighters[1 - i], d.sim_tick)
		d.step(inputs)
		ticks += 1
		gap += gap_of(d)
		for e in d.events:
			match String(e.type):
				"start":
					var m: Dictionary = stats[e.who].moves
					m[e.move] = int(m.get(e.move, 0)) + 1
				"throw": stats[e.who].throws += 1
				"power_start": stats[e.who].states += 1
	for i in 2:
		stats[i].gap = gap / ticks
	return {"winner": d.last_winner, "stats": stats, "ticks": ticks, "left": [d.fighters[0].health, d.fighters[1].health]}


func _levels() -> void:
	for row: Array in [["hard", "easy", 0.80], ["normal", "easy", 0.62], ["hard", "normal", 0.60]]:
		var won := 0
		var decided := 0
		for k in 40:
			var ids := [Roster.ORDER[k % 10], Roster.ORDER[(k * 3 + 4) % 10]]
			var flip := k % 2
			var r := _round(ids, [row[flip], row[1 - flip]], 5000 + k)
			if int(r.winner) >= 0:
				decided += 1
				won += int(int(r.winner) == flip)
		var share := float(won) / maxf(1.0, decided)
		print("%s beats %s in %d of %d rounds" % [row[0], row[1], won, decided])
		ok(share >= float(row[2]), "%s beats %s clearly (%.0f%%)" % [row[0], row[1], share * 100])


func _plans() -> void:
	var tops := {}
	var gaps := {}
	for id in Roster.ORDER:
		var moves := {}
		var gap := 0.0
		var signature := 0
		var throws := 0
		var states := 0
		var total := 0
		for k in 8:
			var foe: String = Roster.ORDER[(Roster.ORDER.find(id) + 1 + k) % 10]
			var mine: Dictionary = _round([id, foe], ["normal", "normal"], 7000 + k * 13).stats[0]
			gap += float(mine.gap) / 8.0
			throws += int(mine.throws)
			states += int(mine.states)
			for m: String in mine.moves:
				moves[m] = int(moves.get(m, 0)) + int(mine.moves[m])
				total += int(mine.moves[m])
		signature = int(moves.get("sig." + id, 0))
		gaps[id] = gap
		var order: Array = moves.keys()
		order.sort_custom(func(a: String, b: String) -> bool: return moves[a] > moves[b])
		var top: Array = order.slice(0, 3)
		var elements := {}
		for m: String in moves:
			elements[int(Moves.get_move(m).element)] = true
		print("%-8s keeps %.1f m, signature %d of %d, throws %d, state %d, favours %s" % [id, gap, signature, total, throws, states, ", ".join(top.map(func(m: String) -> String: return "%s x%d" % [Moves.get_move(m).name, moves[m]]))])
		ok(signature >= 4, "%s: shows its signature (%d times in eight rounds)" % [id, signature])
		ok(elements.size() >= 3, "%s: uses several elements" % id)
		ok(states >= 1, "%s: reaches and uses the state" % id)
		top.sort()
		tops[str(top)] = id
	ok(tops.size() == 10, "ten different favourites (%d)" % tops.size())
	for near in ["juno", "nerin"]:
		for far in ["oriel", "castor"]:
			ok(gaps[near] < gaps[far], "%s fights closer than %s (%.2f and %.2f m)" % [near, far, gaps[near], gaps[far]])
