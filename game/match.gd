extends Node3D
## Runs one match: fixed-tick simulation, both input sources, presentation and round flow.

signal ticked

const Moves := preload("res://sim/moves.gd")
const Duel := preload("res://sim/duel.gd")
const Fighter := preload("res://sim/fighter.gd")
const Ai := preload("res://sim/ai.gd")
const FighterView := preload("res://view/fighter_view.gd")
const Animator := preload("res://view/fighter_animator.gd")
const Effects := preload("res://view/effects.gd")
const DuelCamera := preload("res://view/duel_camera.gd")
const Sound := preload("res://view/sound.gd")
const Rink := preload("res://arena/lanternfrost_rink.gd")
const Controls := preload("res://ui/touch_controls.gd")
const Hud := preload("res://ui/hud.gd")

const ROSTER := {
	"juno": {"name": "Juno Marrick", "native": Moves.WATER, "orrery": false},
	"corin": {"name": "Corin Larkspur", "native": Moves.AIR, "orrery": true},
}
const INTRO_TICKS := 100
const BREAK_TICKS := 170

enum Flow { INTRO, FIGHT, BREAK, OVER }

var ids: Array[String] = ["juno", "corin"]
var difficulty := "normal"
var cpu_pattern := Callable()  ## Tests can replace the AI with a reproducible pattern.
var player_pattern := Callable()  ## Same, for the player's side.
var duel: Duel
var ai: Ai
var views: Array[FighterView] = []
var animators: Array[Animator] = []
var effects: Effects
var sound: Sound
var camera: DuelCamera
var controls: Controls
var hud: Hud
var flow: Flow = Flow.INTRO
var flow_ticks := 0

var _before: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _cpu_last: Dictionary = {}
var _again: Button


func _ready() -> void:
	var arena := Rink.new()
	add_child(arena)
	duel = Duel.new(ROSTER[ids[0]].native, ROSTER[ids[1]].native)
	ai = Ai.new(ids[1], difficulty, randi())
	var forms: Array[bool] = []
	for id in ids:
		var view := FighterView.new()
		add_child(view)
		view.setup((load("res://assets/fighters/%s.glb" % id) as PackedScene).instantiate())
		views.append(view)
		animators.append(Animator.new())
		forms.append(bool(ROSTER[id].orrery))
	effects = Effects.new()
	add_child(effects)
	effects.setup(duel, views, forms, arena)
	sound = Sound.new()
	add_child(sound)
	camera = DuelCamera.new()
	camera.fov = 40.0
	add_child(camera)
	camera.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	layer.add_child(hud)
	hud.names = [ROSTER[ids[0]].name, ROSTER[ids[1]].name]
	controls = Controls.new()
	layer.add_child(controls)
	_again = Button.new()
	_again.text = "Rematch"
	_again.add_theme_font_size_override("font_size", 40)
	_again.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_again.custom_minimum_size = Vector2(300, 96)
	_again.position -= Vector2(150, -40)
	_again.visible = false
	_again.pressed.connect(rematch)
	layer.add_child(_again)
	_new_round()


func rematch() -> void:
	duel.wins.assign([0, 0])
	duel.round_index = 1
	duel.reset_round()
	_again.visible = false
	_new_round()


func _new_round() -> void:
	flow = Flow.INTRO
	flow_ticks = 0
	effects.clear()
	controls.model.cancel_all()
	for i in 2:
		animators[i].won = false
		_before[i] = duel.fighters[i].pos
	hud.ghost.assign([1.0, 1.0])
	hud.caption = "Round %d" % duel.round_index
	hud.caption_alpha = 1.0


func _physics_process(_delta: float) -> void:
	flow_ticks += 1
	ticked.emit()
	match flow:
		Flow.INTRO:
			if flow_ticks >= INTRO_TICKS:
				_begin()
		Flow.FIGHT:
			_fight_tick()
		Flow.BREAK:
			if flow_ticks >= BREAK_TICKS:
				duel.next_round()
				_new_round()


## The one round-start event: caption, clock and controls all open here.
func _begin() -> void:
	controls.model.cancel_all()
	duel.begin_fight()
	flow = Flow.FIGHT
	flow_ticks = 0
	sound.begin_cue()
	hud.caption = "Begin!"
	hud.caption_alpha = 1.0


func _fight_tick() -> void:
	for i in 2:
		_before[i] = duel.fighters[i].pos
	var mine: Dictionary = player_pattern.call(duel, 0) if player_pattern.is_valid() else _player_input()
	if duel.freeze == 0:
		_cpu_last = cpu_pattern.call(duel, 1) if cpu_pattern.is_valid() else ai.think(duel.fighters[1], duel.fighters[0], duel.sim_tick)
	else:
		_cpu_last = {"stick": _cpu_last.get("stick", Vector2.ZERO), "guard": _cpu_last.get("guard", false), "crouch": _cpu_last.get("crouch", false)}
	duel.step([mine, _cpu_last])
	effects.on_events(duel.events)
	var at: Array[Vector3] = [duel.fighters[0].pos + Vector3.UP, duel.fighters[1].pos + Vector3.UP]
	sound.on_events(duel.events, at)
	for e in duel.events:
		match String(e.type):
			"contact":
				camera.shake = maxf(camera.shake, (0.35 + float(Moves.get_move(e.move).damage) / 160.0) * (1.0 if e.outcome == "hit" else 0.4))
			"power_start":
				camera.shake = 1.0
			"round_end":
				_finish(int(e.who))


func _player_input() -> Dictionary:
	var me := duel.fighters[0].planar()
	var to := (duel.fighters[1].planar() - me).normalized()
	var side := Vector2(-to.y, to.x)
	return controls.model.sample(1.0 if to.dot(camera.planar_right()) >= 0.0 else -1.0, 1.0 if side.dot(camera.planar_forward()) >= 0.0 else -1.0)


func _finish(winner: int) -> void:
	flow = Flow.OVER if duel.phase == Duel.Phase.MATCH_END else Flow.BREAK
	flow_ticks = 0
	if winner >= 0:
		animators[winner].won = true
		hud.caption = "%s wins%s" % [ROSTER[ids[winner]].name.get_slice(" ", 0), " the match" if flow == Flow.OVER else ""]
	else:
		hud.caption = "Even round"
	hud.caption_alpha = 1.0
	_again.visible = flow == Flow.OVER


func _process(delta: float) -> void:
	var moving := flow == Flow.FIGHT and duel.freeze == 0
	var fraction := Engine.get_physics_interpolation_fraction() if moving else 0.0
	for i in 2:
		var f := duel.fighters[i]
		var at := _before[i].lerp(f.pos, fraction) if moving else f.pos
		views[i].position = at
		var yaw := atan2(f.facing.x, f.facing.y)
		views[i].rotation.y = lerp_angle(views[i].rotation.y, yaw, 1.0 - exp(-24.0 * delta))
		animators[i].update(f, views[i], delta, fraction, duel.sim_tick)
		views[i].set_power(1.0 if f.power_ticks > 0 else 0.0)
		hud.health[i] = f.health / Fighter.MAX_HEALTH
		hud.meter[i] = f.meter / Fighter.MAX_METER
		hud.power[i] = float(f.power_ticks) / Duel.POWER_TICKS
		hud.element[i] = f.element
		hud.wins[i] = duel.wins[i]
		hud.combo[1 - i] = f.combo_hits if f.in_combo() else 0
	hud.seconds = ceili(duel.clock / 60.0)
	var hold := 1.0 if flow in [Flow.BREAK, Flow.OVER] else 0.0
	hud.caption_alpha = maxf(hold, hud.caption_alpha - delta * (0.9 if flow == Flow.FIGHT else 0.0))
	var me := duel.fighters[0]
	controls.element = me.element
	controls.pending = me.pending_element
	controls.meter = me.meter
	controls.power = float(me.power_ticks) / Duel.POWER_TICKS
	var big := 1.0 if duel.fighters[0].power_ticks > 0 or duel.fighters[1].power_ticks > 0 else 0.0
	camera.follow(views[0].position, views[1].position, big, delta)
