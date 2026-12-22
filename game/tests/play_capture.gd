extends SceneTree
## Plays the acceptance scenes through real touch events and saves in-engine frames.
## godot --fixed-fps 60 --path game -s res://tests/play_capture.gd -- OUT_DIR [route|debug|state|open|ko [FIGHTER RIVAL COURT]]
## debug: the route again, with the training overlay on.

const Moves := preload("res://sim/moves.gd")
const Fighter := preload("res://sim/fighter.gd")
const Settings := preload("res://data/settings.gd")

var game: Node3D
var out := ""
var clock := 0
var step := 0
var opened := -1
var done := {}
var log_lines: Array[String] = []
var base := Vector2(220, 520)
var mark := 0
var part := "route"


func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	if OS.get_cmdline_user_args().size() > 1:
		part = OS.get_cmdline_user_args()[1]
	Settings.path = "user://capture_%s.cfg" % part
	Settings.write("debug", part == "debug")
	if part == "debug":
		part = "route"
	game = (load("res://match.tscn") as PackedScene).instantiate()
	if OS.get_cmdline_user_args().size() > 4:
		game.ids.assign(OS.get_cmdline_user_args().slice(2, 4))
		game.arena_id = OS.get_cmdline_user_args()[4]
	game.cpu_pattern = _cpu
	root.add_child(game)
	game.ticked.connect(_tick)


func _touch(id: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = at
	e.pressed = down
	root.push_input(e, true)


func _drag(id: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = id
	e.position = at
	root.push_input(e, true)


func _spot(name: String) -> Vector2:
	var m: RefCounted = game.controls.model
	return m.glyphs[int(name.substr(1))].get_center() if name.begins_with("E") else m.buttons[name].pos


func _shoot(name: String) -> void:
	if done.has(name):
		return
	done[name] = true
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	if name != "09_last":
		RenderingServer.render_loop_enabled = false


## Reproducible opponent: one forward gust, then stand and take it until the ultimate scene.
func _cpu(duel: RefCounted, _i: int) -> Dictionary:
	if clock == 24 and part != "ko":
		return {"events": [{"type": "attack", "button": "B", "element": Moves.AIR}]}
	if mark > 0 and clock == mark + 8:
		duel.fighters[1].meter = 100.0
		return {"events": [{"type": "state"}]}
	return {}


func _tick() -> void:
	if game.flow == game.Flow.INTRO:
		if game.flow_ticks == 2:
			RenderingServer.render_loop_enabled = false
		if part != "open":
			if game.flow_ticks == 14:
				game.skip_intro()
		else:
			var shots := {8: "o1_wide", 60: "o2_first", 84: "o3_first", 150: "o4_second", 176: "o5_second", 215: "o6_duel"}
			if shots.has(game.flow_ticks):
				_shoot(shots[game.flow_ticks])
		return
	if part == "open":
		quit()
		return
	clock += 1
	var f: Fighter = game.duel.fighters[0]
	var foe: Fighter = game.duel.fighters[1]
	for e: Dictionary in game.duel.events:
		if e.type == "contact":
			log_lines.append("tick %d %s %s" % [clock, e.move, e.outcome])
			if int(e.who) == 0 and e.outcome == "hit":
				_shoot({"water.B": "03_ribbon", "earth.FH": "04_shelf", "air.B": "05_catch", "fire.H": "06_kick"}.get(e.move, "extra"))
	if part == "ko":
		_knockout(foe)
		return
	if part == "state" and mark == 0:
		mark = clock
	# Left thumb: depth flick around the gust.
	match clock if part == "route" else -1:
		27:
			_touch(0, base, true)
			_drag(0, base + Vector2(0, -95))
		29: _touch(0, base, false)
		39: _shoot("02_sidestep")
		43: _touch(1, _spot("B"), true)
		45: _touch(1, _spot("B"), false)
	if mark == 0:
		_route(f)
	else:
		_ultimates(clock - mark, f, foe)


## The last hit of a match, the fall and the winner's gesture.
func _knockout(foe: Fighter) -> void:
	if game.flow == game.Flow.FIGHT:
		match clock:
			4:
				foe.health = 20.0
				game.duel.wins.assign([1, 0])
				foe.pos = game.duel.fighters[0].pos + Vector3(1.7, 0, 0)
			8: _touch(1, _spot("E3"), true)
			11: _drag(1, _spot("H"))
			14: _touch(1, _spot("H"), false)
	else:
		var shots := {3: "k1_hit", 16: "k2_fall", 50: "k3_down", 84: "k4_turn", 150: "k5_gesture", 230: "k6_end"}
		if shots.has(game.flow_ticks):
			_shoot(shots[game.flow_ticks])
		if game.flow_ticks > 236:
			quit()


func _route(f: Fighter) -> void:
	var plan: Array = [["E2", "H", true], ["E0", "B", false], ["E3", "H", false]]
	if step < 3 and game.duel.freeze == 0 and f.contact_hit and opened < 0 and f.link_open():
		opened = clock
	if opened >= 0:
		var p: Array = plan[step]
		match clock - opened:
			1:
				_touch(1, _spot(p[0]), true)
				if p[2]:
					_touch(0, base, true)
					_drag(0, base + Vector2(92, 0))
			4: _drag(1, _spot(p[1]))
			7: _touch(1, _spot(p[1]), false)
			9:
				if p[2]:
					_touch(0, base, false)
				step += 1
				opened = -1
	if step == 3 and opened < 0 and f.state == Fighter.State.NEUTRAL or clock > 420:
		mark = clock
		log_lines.append("route finished at tick %d, foe health %d" % [clock, game.duel.fighters[1].health])
		for l in log_lines:
			print(l)
		quit()


func _ultimates(t: int, f: Fighter, _foe: Fighter) -> void:
	match t:
		70: _shoot("07_orrery")
		80:
			f.meter = 100.0
			_touch(1, _spot("S"), true)
		82: _touch(1, _spot("S"), false)
		130: _touch(1, _spot("E1"), true)
		132: _touch(1, _spot("E1"), false)
		136: _touch(1, _spot("B"), true)
		138: _touch(1, _spot("B"), false)
		172: _shoot("08_wave")
		215: _shoot("09_last")
		222:
			for l in log_lines:
				print(l)
			quit()
