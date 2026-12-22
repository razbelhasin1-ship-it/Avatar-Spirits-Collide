extends SceneTree
## Two-thumb input tests with synthetic touch IDs: godot --headless --path game -s res://tests/run_touch_tests.gd

const Model := preload("res://ui/touch_model.gd")
const Duel := preload("res://sim/duel.gd")
const Moves := preload("res://sim/moves.gd")
const LEFT := 0
const RIGHT := 1

var _checks := 0
var _failures := 0


func _init() -> void:
	_test_layout()
	_test_gestures()
	_test_stick()
	_test_route_with_two_thumbs()
	print("checks=%d failures=%d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _ok(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		print("FAIL ", label)


func _spot(m: Model, name: String) -> Vector2:
	return m.glyphs[int(name.substr(1))].get_center() if name.begins_with("E") else m.buttons[name].pos


func _test_layout() -> void:
	for area in [Vector2(1600, 720), Vector2(1280, 720), Vector2(1760, 720)]:
		var m := Model.new()
		m.layout(area)
		var names: Array = ["L", "H", "B", "G", "S", "E0", "E1", "E2", "E3"]
		for a: String in names:
			_ok(m.pick(_spot(m, a)) == a, "%s owns its centre" % a)
			for b: String in names:
				if a < b:
					var ra := 44.0 if a.begins_with("E") else float(m.buttons[a].r)
					var rb := 44.0 if b.begins_with("E") else float(m.buttons[b].r)
					_ok(_spot(m, a).distance_to(_spot(m, b)) > ra + rb - 1.0, "%s and %s do not overlap" % [a, b])
			_ok(_spot(m, a).x > area.x * 0.5, "%s stays out of the centre" % a)


func _test_gestures() -> void:
	var m := Model.new()
	m.press(RIGHT, _spot(m, "H"))
	_ok(m.sample(1, 1).events == [{"type": "attack", "button": "H"}], "a direct tap fires on touch-down")
	m.release(RIGHT, _spot(m, "H"))
	_ok(m.sample(1, 1).events.is_empty(), "releasing a tap adds nothing")
	m.press(RIGHT, _spot(m, "E2"))
	for stop in ["E3", "L", "H"]:
		m.drag(RIGHT, _spot(m, stop))
		_ok(m.sample(1, 1).events.is_empty(), "sliding across %s fires nothing" % stop)
	_ok(m.hover == "H", "the destination is highlighted")
	m.release(RIGHT, _spot(m, "H"))
	_ok(m.sample(1, 1).events == [{"type": "attack", "button": "H", "element": 2}], "a slide gives one ordered command")
	m.press(RIGHT, _spot(m, "E3"))
	m.release(RIGHT, _spot(m, "E3"))
	_ok(m.sample(1, 1).events == [{"type": "switch", "element": 3}], "releasing on the glyph only switches")
	m.press(RIGHT, _spot(m, "E3"))
	m.release(RIGHT, Vector2(800, 200))
	_ok(m.sample(1, 1).events.is_empty(), "dragging outside cancels")
	m.press(RIGHT, _spot(m, "E1"))
	m.release(RIGHT, _spot(m, "B"), true)
	_ok(m.sample(1, 1).events.is_empty() and m.sliding == -1, "a canceled touch issues nothing")
	m.press(RIGHT, _spot(m, "G"))
	_ok(m.sample(1, 1).guard, "guard holds")
	m.drag(RIGHT, _spot(m, "G") + Vector2(0, 60))
	_ok(m.sample(1, 1).crouch, "sliding down in guard crouches")
	m.cancel_all()
	var after := m.sample(1, 1)
	_ok(not after.guard and not after.crouch, "focus loss releases guard")


func _test_stick() -> void:
	var m := Model.new()
	var base := Vector2(220, 520)
	m.press(LEFT, base)
	m.drag(LEFT, base + Vector2(95, 0))
	_ok((m.sample(1, 1).stick as Vector2).x > 0.9, "right is toward when the opponent is on the right")
	_ok((m.sample(-1, 1).stick as Vector2).x > 0.9, "a held gesture does not reverse on crossover")
	m.release(LEFT, base)
	m.sample(-1, 1)
	m.press(LEFT, base)
	m.drag(LEFT, base + Vector2(95, 0))
	_ok((m.sample(-1, 1).stick as Vector2).x < -0.9, "the next gesture uses the new side")
	m.cancel_all()
	m.sample(1, 1)
	m.press(LEFT, base)
	m.drag(LEFT, base + Vector2(0, -95))
	m.sample(1, 1)
	m.release(LEFT, base)
	_ok(m.sample(1, 1).events == [{"type": "sidestep", "dir": 1}], "a depth flick sidesteps")
	var dash: Array = []
	for i in 2:
		m.press(LEFT, base)
		m.drag(LEFT, base + Vector2(95, 0))
		dash.append_array(m.sample(1, 1).events)
		m.release(LEFT, base)
		dash.append_array(m.sample(1, 1).events)
	_ok(dash == [{"type": "dash", "dir": 1}], "a double tap dashes, got %s" % str(dash))
	for i in 30:
		m.sample(1, 1)
	m.press(RIGHT, _spot(m, "G"))
	m.press(LEFT, base)
	m.drag(LEFT, base + Vector2(95, 0))
	_ok(m.sample(1, 1).events == [{"type": "throw"}], "guard plus a flick toward throws with two thumbs")


## The full four-element route, using only touch IDs 0 and 1 and never more than two at once.
func _test_route_with_two_thumbs() -> void:
	var m := Model.new()
	var d := Duel.new(Moves.WATER, Moves.AIR)
	d.fighters[0].pos = Vector3(-1.2, 0, 0)
	d.fighters[1].pos = Vector3(1.2, 0, 0)
	d.begin_fight()
	var base := Vector2(220, 520)
	var plan: Array = [["E2", "H", true], ["E0", "B", false], ["E3", "H", false]]
	var landed: Array = []
	var step := -1
	var opened := -1
	var most := 0
	m.press(RIGHT, _spot(m, "B"))
	for i in 260:
		if i == 2:
			m.release(RIGHT, _spot(m, "B"))
		var f := d.fighters[0]
		if d.freeze == 0 and f.contact_hit and f.mtick + 1 == f.contact_tick + int(f.move.follow) and step + 1 < plan.size():
			step += 1
			opened = d.sim_tick
		if opened >= 0 and step < plan.size():
			var at := d.sim_tick - opened
			var p: Array = plan[step]
			if at == 3 and d.freeze == 0 and m.sliding < 0:
				m.press(RIGHT, _spot(m, p[0]))
				if p[2]:
					m.press(LEFT, base)
					m.drag(LEFT, base + Vector2(90, 0))
			elif at == 7:
				m.drag(RIGHT, _spot(m, p[1]))
			elif at == 10 and m.sliding >= 0:
				m.release(RIGHT, _spot(m, p[1]))
			elif at == 12 and m.stick_down:
				m.release(LEFT, base)
		most = maxi(most, m._touch.size())
		d.step([m.sample(1, 1), {}])
		for e in d.events:
			if e.type == "contact" and int(e.who) == 0:
				landed.append("%s:%s" % [e.move, e.outcome])
	_ok(landed == ["water.B:hit", "earth.FH:hit", "air.B:hit", "fire.H:hit"], "two thumbs land the whole route, got %s" % str(landed))
	_ok(most <= 2, "never more than two touches (%d)" % most)
