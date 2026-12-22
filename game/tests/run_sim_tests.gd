extends SceneTree
## Headless combat tests: godot --headless --path game -s res://tests/run_sim_tests.gd

const Moves := preload("res://sim/moves.gd")
const Fighter := preload("res://sim/fighter.gd")
const Duel := preload("res://sim/duel.gd")

var _checks := 0
var _failures := 0


func _init() -> void:
	_test_move_table()
	for side in 2:
		for deg in [0.0, 135.0]:
			_test_route(side, deg)
	_test_route_defences()
	_test_live_opening()
	_test_heights()
	_test_depth()
	_test_switch_rules()
	_test_defensive_tools()
	_test_power()
	_test_round_rules()
	_test_fuzz()
	print("checks=%d failures=%d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _ok(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		print("FAIL ", label)


func _duel(gap: float, a := Moves.WATER, b := Moves.AIR, deg := 0.0) -> Duel:
	var d := Duel.new(a, b)
	var dir := Vector2.RIGHT.rotated(deg_to_rad(deg))
	for i in 2:
		var p := dir * gap * (-0.5 if i == 0 else 0.5)
		d.fighters[i].pos = Vector3(p.x, 0, p.y)
		d.fighters[i].facing = dir if i == 0 else -dir
	d.begin_fight()
	return d


func _atk(button: String, element := -1, stick := Vector2.ZERO) -> Dictionary:
	return {"stick": stick, "events": [{"type": "attack", "button": button, "element": element}]}


func _step(d: Duel, side: int, mine: Dictionary, theirs: Dictionary = {}) -> void:
	d.step([mine, theirs] if side == 0 else [theirs, mine])


func _contact(d: Duel, who: int) -> Dictionary:
	for e in d.events:
		if e.type == "contact" and int(e.who) == who:
			return e
	return {}


## Runs until `side` lands a contact. Returns {ticks, outcome, move}, ticks = unfrozen ticks since the call.
func _until_contact(d: Duel, side: int, theirs: Dictionary = {}, limit := 90) -> Dictionary:
	var start := d.sim_tick
	while d.sim_tick - start < limit and d.phase == Duel.Phase.FIGHT:
		_step(d, side, {}, theirs)
		var c := _contact(d, side)
		if not c.is_empty():
			return {"ticks": d.sim_tick - start, "outcome": c.outcome, "move": c.move}
	return {"ticks": -1, "outcome": "none", "move": ""}


## Leaves the duel so that the next step is the first legal switch tick.
func _to_window(d: Duel, side: int) -> void:
	var f := d.fighters[side]
	for i in 60:
		if d.freeze == 0 and f.contact_hit and f.mtick + 1 >= f.contact_tick + int(f.move.follow):
			return
		_step(d, side, {})


## Presses at +delay from the first legal tick, returns the contact tick on the same scale.
func _link(d: Duel, side: int, press: Dictionary, delay: int) -> Dictionary:
	_to_window(d, side)
	for i in delay:
		_step(d, side, {})
	_step(d, side, press)
	var r := _until_contact(d, side, {}, 40)
	if int(r.ticks) >= 0:
		r.ticks += delay
	return r


func _test_move_table() -> void:
	for e in 4:
		for cmd in Moves.COMMANDS:
			_ok(Moves.all().has(Moves.ELEMENT_KEYS[e] + "." + cmd), "move exists %d.%s" % [e, cmd])
		for cmd in ["H", "FH", "RH"]:
			var m := Moves.get_move(Moves.ELEMENT_KEYS[e] + "." + cmd)
			var edge := int(m.active) + int(m.recovery) - int(m.blockstun)
			_ok(edge >= 12, "blocked %s.%s is punishable (%d)" % [Moves.ELEMENT_KEYS[e], cmd, edge])


func _test_route(side: int, deg: float) -> void:
	var tag := "route side %d at %d deg: " % [side, int(deg)]
	var d := _duel(2.4, Moves.WATER, Moves.AIR, deg)
	var toward := Vector2(1, 0)
	_step(d, side, _atk("B", Moves.WATER))
	var r := _until_contact(d, side)
	_ok(r.outcome == "hit" and int(r.ticks) == 18, tag + "water contact at 18, got %s" % r)
	r = _link(d, side, _atk("H", Moves.EARTH, toward), 10)
	_ok(r.outcome == "hit" and int(r.ticks) == 28 and r.move == "earth.FH", tag + "earth at +28, got %s" % r)
	r = _link(d, side, _atk("B", Moves.AIR), 10)
	_ok(r.outcome == "hit" and int(r.ticks) == 22 and r.move == "air.B", tag + "air at +22, got %s" % r)
	r = _link(d, side, _atk("H", Moves.FIRE), 10)
	_ok(r.outcome == "hit" and int(r.ticks) == 26 and r.move == "fire.H", tag + "fire at +26, got %s" % r)
	_ok(d.fighters[1 - side].combo_hits == 4, tag + "one unbroken four-hit combo")


func _test_route_defences() -> void:
	var d := _duel(2.4)
	for i in 6:
		_step(d, 0, {}, {"guard": true})
	_step(d, 0, _atk("B", Moves.WATER), {"guard": true})
	var r := _until_contact(d, 0, {"guard": true})
	for i in 30:
		_step(d, 0, {}, {"guard": true})
	_ok(r.outcome == "block", "guard stops the ribbon")
	_ok(d.fighters[0].planar().distance_to(d.fighters[1].planar()) >= 2.35, "blocked ribbon does not pull")

	d = _duel(2.4)
	_step(d, 0, _atk("B", Moves.WATER))
	for i in 8:
		_step(d, 0, {})
	_step(d, 0, {}, {"events": [{"type": "sidestep", "dir": 1}]})
	_ok(_until_contact(d, 0, {}, 45).outcome == "none", "a sidestep makes the ribbon miss")

	d = _duel(2.4)
	_step(d, 0, _atk("B", Moves.WATER))
	_until_contact(d, 0)
	_link(d, 0, _atk("H", Moves.EARTH, Vector2(1, 0)), 10)
	var late := _link(d, 0, _atk("B", Moves.AIR), 24)
	_ok(late.outcome != "hit" or d.fighters[1].combo_hits < 3, "waiting too long drops the combo")

	d = _duel(2.4)
	_step(d, 0, _atk("B", Moves.WATER))
	_until_contact(d, 0)
	var early := _link(d, 0, {}, 0)
	_ok(early.outcome == "none", "nothing happens without the player's input")


func _test_live_opening() -> void:
	var d := _duel(2.6)
	_step(d, 0, {}, _atk("B", Moves.AIR))
	_step(d, 0, {})
	_step(d, 0, {"events": [{"type": "sidestep", "dir": 1}]})
	var struck := false
	for i in 14:
		_step(d, 0, {})
		struck = struck or not _contact(d, 1).is_empty()
	_step(d, 0, _atk("B", Moves.WATER))
	var r := _until_contact(d, 0, {}, 30)
	_ok(not struck, "stepping around the gust avoids it")
	_ok(r.outcome == "hit", "the ribbon catches the gust's recovery, got %s" % r)


func _test_heights() -> void:
	var d := _duel(1.2)
	for i in 6:
		_step(d, 0, {}, {"guard": true, "crouch": true})
	_step(d, 0, _atk("H", Moves.FIRE), {"guard": true, "crouch": true})
	_ok(_until_contact(d, 0, {"guard": true, "crouch": true}, 30).outcome == "none", "crouch evades a high")
	for pair in [["H", Moves.WATER, Vector2.ZERO, true, "hit"], ["L", Moves.FIRE, Vector2(-1, 0), true, "block"],
			["L", Moves.FIRE, Vector2(-1, 0), false, "hit"], ["H", Moves.WATER, Vector2.ZERO, false, "block"]]:
		var g := {"guard": true, "crouch": pair[3]}
		d = _duel(1.2)
		for i in 6:
			_step(d, 0, {}, g)
		_step(d, 0, _atk(pair[0], pair[1], pair[2]), g)
		_ok(_until_contact(d, 0, g, 40).outcome == pair[4], "height rule %s" % str(pair))


func _test_depth() -> void:
	for e in 4:
		var d := _duel(1.7)
		_step(d, 0, _atk("H", e, Vector2(-1, 0)))
		for i in 8:
			_step(d, 0, {})
		_step(d, 0, {}, {"events": [{"type": "sidestep", "dir": 1}]})
		_ok(_until_contact(d, 0, {}, 30).outcome == "hit", "%s sweep catches a sidestep" % Moves.ELEMENT_KEYS[e])
	var d := _duel(3.4)
	_step(d, 0, _atk("B", Moves.FIRE))
	for i in 5:
		_step(d, 0, {})
	_step(d, 0, {}, {"events": [{"type": "sidestep", "dir": -1}]})
	var passed := false
	var struck := false
	for i in 60:
		_step(d, 0, {})
		struck = struck or not _contact(d, 0).is_empty()
		for e in d.events:
			passed = passed or e.type == "wall_impact"
	_ok(passed and not struck, "a fire blast misses in depth and reaches the wall")
	d = _duel(2.0)
	var lap := 0.0
	var last := d.fighters[0].planar().angle_to_point(d.fighters[1].planar())
	for i in 1200:
		_step(d, 0, {"stick": Vector2(0, 1)})
		var now := d.fighters[0].planar().angle_to_point(d.fighters[1].planar())
		lap += absf(angle_difference(last, now))
		last = now
	_ok(lap >= TAU, "a held depth input circles 360 degrees")


func _test_switch_rules() -> void:
	var d := _duel(4.0)
	_step(d, 0, {"events": [{"type": "switch", "element": Moves.FIRE}]})
	_ok(d.fighters[0].element == Moves.FIRE, "neutral switch is immediate")
	_step(d, 0, _atk("H"))
	_step(d, 0, _atk("B", Moves.EARTH))
	_step(d, 0, {"events": [{"type": "switch", "element": Moves.AIR}]})
	var f := d.fighters[0]
	_ok(f.element == Moves.FIRE and f.pending_element == Moves.AIR and f.buffer.is_empty(), "newest pending element wins and drops the older link")
	while f.state == Fighter.State.ATTACK:
		_step(d, 0, {})
	_ok(f.element == Moves.AIR, "pending element applies on recovery")
	d = _duel(1.2)
	_step(d, 0, _atk("H", Moves.WATER))
	_until_contact(d, 0)
	var before := d.fighters[1].stun
	d.freeze = 0
	_step(d, 0, {}, {"events": [{"type": "switch", "element": Moves.FIRE}]})
	_ok(d.fighters[1].stun == before - 1, "switching never shortens hit stun")
	for from in 4:
		for to in 4:
			if from == to:
				continue
			d = _duel(4.0, from, Moves.AIR)
			_step(d, 0, _atk("B", to))
			_ok(d.fighters[0].element == to and d.fighters[0].move_id == Moves.ELEMENT_KEYS[to] + ".B", "transition %d to %d attacks on the same tick" % [from, to])


func _test_defensive_tools() -> void:
	var d := _duel(1.2)
	_step(d, 0, _atk("H", Moves.EARTH))
	for i in 13:
		_step(d, 0, {})
	_step(d, 0, {}, _atk("B", Moves.WATER, Vector2(-1, 0)))
	var r := _until_contact(d, 0, {}, 20)
	_ok(r.outcome == "deflect", "water reversal guides a straight strike aside, got %s" % r)
	_step(d, 1, _atk("H", Moves.EARTH))
	_ok(_until_contact(d, 1, {}, 40).outcome == "hit", "the reversal leads to an earth punish")

	d = _duel(3.4)
	_step(d, 0, {}, _atk("B", Moves.EARTH, Vector2(-1, 0)))
	for i in 10:
		_step(d, 0, {})
	_step(d, 0, _atk("B", Moves.EARTH))
	_ok(_until_contact(d, 0, {}, 60).outcome == "none", "the angled wall stops a stone")

	for breaks in [true, false]:
		d = _duel(0.95)
		_step(d, 0, {"events": [{"type": "throw"}]}, {"guard": true})
		var broke := false
		for i in 40:
			var tap: bool = breaks and d.fighters[1].state == Fighter.State.THROWN and d.fighters[1].t == 6
			var holding: bool = not breaks or d.fighters[1].state != Fighter.State.THROWN or tap
			_step(d, 0, {}, {"guard": holding})
			for e in d.events:
				broke = broke or e.type == "throw_break"
		_ok(broke == breaks and (d.fighters[1].health < 1000.0) == (not breaks), "throw beats passive guard, fresh tap breaks it (%s)" % breaks)


func _test_power() -> void:
	var d := _duel(3.0)
	var f := d.fighters[0]
	_step(d, 0, {"events": [{"type": "state"}]})
	_ok(f.power_ticks == 0, "no activation without a full meter")
	f.meter = 100.0
	_step(d, 0, {"events": [{"type": "state"}]})
	_ok(f.power_ticks == 540 and d.freeze > 0, "full meter activates for nine seconds with a shared hold")
	var clock := d.clock
	_step(d, 0, {})
	_ok(d.clock == clock and f.power_ticks == 540, "both clocks pause during the hold")
	while d.freeze > 0:
		_step(d, 0, {})
	_step(d, 0, _atk("B", Moves.WATER))
	_ok(f.move_id == "water.BX", "neutral B is enhanced in the state")
	for i in 700:
		_step(d, 0, {})
	f.meter = 100.0
	_step(d, 0, {"events": [{"type": "state"}]})
	_ok(f.power_ticks == 0, "only once per round")
	d = _duel(1.2)
	d.fighters[1].meter = 100.0
	_step(d, 0, _atk("H", Moves.WATER))
	_until_contact(d, 0)
	for i in 14:
		_step(d, 0, {}, {"events": [{"type": "state"}]})
	_ok(d.fighters[1].power_ticks == 0 or d.fighters[1].stun == 0, "activation cannot escape hit stun")


func _test_round_rules() -> void:
	var d := _duel(1.2, Moves.FIRE, Moves.FIRE)
	for f in d.fighters:
		f.health = 10.0
	d.step([_atk("H", Moves.WATER), _atk("H", Moves.WATER)])
	for i in 30:
		d.step([{}, {}])
		if d.phase != Duel.Phase.FIGHT:
			break
	_ok(d.phase == Duel.Phase.ROUND_END and d.last_winner == -1 and d.wins == [0, 0], "simultaneous knockout awards nobody")
	d.next_round()
	_ok(d.round_index == 1 and d.fighters[0].health == 1000.0, "a tied round is replayed")
	d.step([_atk("H"), {}])
	_ok(d.fighters[0].state == Fighter.State.NEUTRAL, "no action before the start cue")
	d.begin_fight()
	d.clock = 1
	d.fighters[1].health = 900.0
	d.step([{}, {}])
	_ok(d.last_winner == 0 and d.wins == [1, 0], "time compares remaining health")
	d.next_round()
	d.begin_fight()
	d.clock = 1
	d.step([{}, {}])
	_ok(d.last_winner == -1 and d.wins == [1, 0], "an exact tie on time awards nobody")


func _test_fuzz() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	var longest := 0
	var bad := 0
	for run in 40:
		var d := _duel(2.4, rng.randi() % 4, rng.randi() % 4)
		for f in d.fighters:
			f.meter = rng.randf() * 100.0
		for i in 1500:
			var inputs: Array = []
			for s in 2:
				var ev: Array = []
				if rng.randf() < 0.16:
					ev.append({"type": "attack", "button": ["L", "H", "B"][rng.randi() % 3], "element": rng.randi_range(-1, 3)})
				elif rng.randf() < 0.05:
					ev.append({"type": ["sidestep", "dash", "throw", "state"][rng.randi() % 4], "dir": 1 if rng.randf() < 0.5 else -1})
				inputs.append({"stick": Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)), "guard": rng.randf() < 0.2, "crouch": rng.randf() < 0.4, "events": ev})
			d.step(inputs)
			for f in d.fighters:
				longest = maxi(longest, f.combo_hits)
				if not f.pos.is_finite() or f.planar().length() > d.arena_radius + 0.01 or f.pos.y < 0.0 or f.stun > 70:
					bad += 1
			if d.phase != Duel.Phase.FIGHT:
				break
	_ok(bad == 0, "fuzz keeps every state legal (%d bad)" % bad)
	_ok(longest <= 10, "combos always end (longest %d)" % longest)
	print("fuzz longest combo=", longest)
