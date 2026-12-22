extends Node3D
## Runs one match: fixed-tick simulation, both input sources, presentation and round flow.

signal ticked
signal match_over(winner: int)
signal pause_asked

const Moves := preload("res://sim/moves.gd")
const Duel := preload("res://sim/duel.gd")
const Fighter := preload("res://sim/fighter.gd")
const Ai := preload("res://sim/ai.gd")
const Roster := preload("res://data/roster.gd")
const Arenas := preload("res://data/arenas.gd")
const Settings := preload("res://data/settings.gd")
const FighterView := preload("res://view/fighter_view.gd")
const Animator := preload("res://view/fighter_animator.gd")
const Effects := preload("res://view/effects.gd")
const DuelCamera := preload("res://view/duel_camera.gd")
const Sound := preload("res://view/sound.gd")
const ArenaKit := preload("res://arena/arena_kit.gd")
const Controls := preload("res://ui/touch_controls.gd")
const Hud := preload("res://ui/hud.gd")
const DebugView := preload("res://ui/debug_view.gd")

const OPENING_TICKS := 216  ## First round: establishing view and ready motions.
const INTRO_TICKS := 78
const REMATCH_TICKS := 104
const BREAK_TICKS := 170
const HEAVY := 65.0
const HINTS := {
	"slide": "Slide from an element onto an attack to switch and strike in one motion.",
	"step": "Flick the stick up or down to step around a straight attack.",
	"low": "Hold Guard and slide it down to stop low attacks.",
	"throw": "Rival keeps guarding? Hold Guard and flick toward them to throw.",
	"break": "Tap Guard the moment you are grabbed to break free.",
	"state": "Your ring is full. Tap it to enter the Fourfold State.",
}

enum Flow { INTRO, FIGHT, BREAK, OVER }

var ids: Array[String] = ["juno", "corin"]
var arena_id := "rink"
var difficulty := "normal"
var cpu_pattern := Callable()  ## Tests can replace the AI with a reproducible pattern.
var player_pattern := Callable()  ## Same, for the player's side.
var sound: Sound  ## The app shares its own; a match started alone makes one.
var duel: Duel
var ai: Ai
var arena: ArenaKit
var views: Array[FighterView] = []
var animators: Array[Animator] = []
var effects: Effects
var camera: DuelCamera
var controls: Controls
var hud: Hud
var overlay: DebugView
var flow: Flow = Flow.INTRO
var flow_ticks := 0
var intro_length := OPENING_TICKS
var held := false  ## Built and drawn, but not started: the loading card is still up.

var _before: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _cpu_last: Dictionary = {}
var _flash: Array[float] = [0.0, 0.0]
var _fall: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  ## Presentation-only velocity after a knockout.
var _shown: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _winner := -1
var _cheered := false
var _result := ""  ## Words waiting for a knocked-out body to land.
var _audience := Vector2.RIGHT  ## Where the winner turns for the last gesture: toward the camera.
var _skipped := false
var _opened := false  ## The long opening plays once. A rematch goes straight to the ready motions.
var _guarded := 0  ## Attacks of ours the rival has blocked in a row.


func _ready() -> void:
	arena = (load(Arenas.ALL[arena_id].script) as GDScript).new()
	add_child(arena)
	var reduced := bool(Settings.read("reduced"))
	arena.setup(Arenas.outline(arena_id), reduced)
	var specs: Array[Dictionary] = [Roster.spec(ids[0]), Roster.spec(ids[1])]
	duel = Duel.new(int(specs[0].native), int(specs[1].native), ids[0], ids[1])
	duel.set_outline(Arenas.outline(arena_id))
	ai = Ai.new(ids[1], difficulty, randi())
	ai.room = duel.room
	var forms: Array[bool] = []
	for i in 2:
		var view := FighterView.new()
		add_child(view)
		var spec := specs[i].duplicate()
		spec.alt = i == 1 and ids[0] == ids[1]
		view.setup((load("res://assets/fighters/%s.glb" % ids[i]) as PackedScene).instantiate(), spec)
		views.append(view)
		animators.append(Animator.new(ids[i]))
		forms.append(bool(specs[i].orrery))
	effects = Effects.new()
	add_child(effects)
	effects.setup(duel, views, forms, arena, reduced)
	if sound == null:
		sound = Sound.new()
		add_child(sound)
	sound.enter_arena(arena_id, String(Arenas.ALL[arena_id].floor))
	camera = DuelCamera.new()
	camera.fov = 40.0
	add_child(camera)
	camera.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	layer.add_child(hud)
	hud.setup(ids)
	controls = Controls.new()
	layer.add_child(controls)
	controls.zones = hud.zones
	controls.tapped.connect(_on_zone)
	overlay = DebugView.new()
	layer.add_child(overlay)
	overlay.setup(self)
	apply_settings()
	_new_round()
	effects.warm_up()


## Called at the start and whenever the settings panel closes.
func apply_settings() -> void:
	camera.shake_scale = float(Settings.read("shake"))
	Engine.max_fps = 30 if bool(Settings.read("fps30")) else 60
	effects.reduced = bool(Settings.read("reduced"))
	controls.apply_settings()
	overlay.visible = bool(Settings.read("debug"))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func rematch() -> void:
	duel.wins.assign([0, 0])
	duel.round_index = 1
	duel.reset_round()
	_new_round()


func _new_round() -> void:
	Engine.time_scale = 1.0
	flow = Flow.INTRO
	flow_ticks = 0
	var fresh := duel.round_index == 1 and duel.wins == [0, 0]
	intro_length = OPENING_TICKS if fresh and not _opened else REMATCH_TICKS if fresh else INTRO_TICKS
	_opened = true
	_winner = -1
	_result = ""
	_skipped = false
	_cheered = false
	_guarded = 0
	effects.clear()
	controls.model.cancel_all()
	for i in 2:
		animators[i].reset()
		_before[i] = duel.fighters[i].pos
		_shown[i] = _before[i]
		_flash[i] = 0.0
		_fall[i] = Vector3.ZERO
	hud.new_round(duel.round_index, intro_length == OPENING_TICKS)
	sound.calm()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and flow == Flow.INTRO:
		skip_intro()


## The establishing view can be skipped with one tap.
func skip_intro() -> void:
	if intro_length != OPENING_TICKS or flow_ticks < 12 or flow_ticks > intro_length - 26:
		return
	flow_ticks = intro_length - 26
	_skipped = true
	for a in animators:
		a.settle()


func _physics_process(_delta: float) -> void:
	if held:
		return
	flow_ticks += 1
	ticked.emit()
	match flow:
		Flow.INTRO:
			if intro_length == OPENING_TICKS:
				if flow_ticks == 44:
					animators[0].enter()
					hud.introduce(0)
				elif flow_ticks == 128:
					animators[1].enter()
					hud.introduce(1)
			elif intro_length == REMATCH_TICKS and flow_ticks == 3:
				for a in animators:
					a.enter()
			if flow_ticks >= intro_length:
				_begin()
		Flow.FIGHT:
			_fight_tick()
		Flow.BREAK:
			_aftermath()
			if flow_ticks >= BREAK_TICKS:
				duel.next_round()
				_new_round()
		Flow.OVER:
			_aftermath()
			if flow_ticks == 60:
				_cheer()
			elif flow_ticks == 150:
				match_over.emit(_winner)


## The last movement runs out, and after a knockout the body lands before any words appear.
func _aftermath() -> void:
	duel.wind_down()
	if flow_ticks == 34 and _result != "":
		hud.say(_result, 99.0)
		_result = ""


## The one round-start event: voice, caption, clock and controls all open here.
func _begin() -> void:
	controls.model.flush()
	duel.begin_fight()
	flow = Flow.FIGHT
	flow_ticks = 0
	sound.begin_cue()
	hud.say("Begin!", 1.1)


func _fight_tick() -> void:
	for i in 2:
		_before[i] = duel.fighters[i].pos
	var mine: Dictionary = player_pattern.call(duel, 0) if player_pattern.is_valid() else _player_input()
	if duel.freeze == 0:
		_cpu_last = cpu_pattern.call(duel, 1) if cpu_pattern.is_valid() else ai.think(duel.fighters[1], duel.fighters[0], duel.sim_tick)
	else:
		_cpu_last = {"stick": _cpu_last.get("stick", Vector2.ZERO), "guard": _cpu_last.get("guard", false), "crouch": _cpu_last.get("crouch", false)}
	if overlay.visible:
		overlay.note_input(mine)
	duel.step([mine, _cpu_last])
	effects.on_events(duel.events)
	var at: Array[Vector3] = [duel.fighters[0].pos + Vector3.UP, duel.fighters[1].pos + Vector3.UP]
	sound.on_events(duel.events, at)
	if duel.freeze == 0:
		for f in duel.fighters:
			if f.power_ticks == 60:
				sound.play("last_second", at[f.index], -3.0)
	hud.on_events(duel.events, duel)
	_teach()
	for e in duel.events:
		var who := int(e.who)
		match String(e.type):
			"contact":
				var damage := float(Moves.get_move(e.move).damage)
				camera.shake = maxf(camera.shake, (0.35 + damage / 160.0) * (1.0 if e.outcome == "hit" else 0.4))
				if e.outcome == "hit":
					_flash[1 - who] = 1.0
				buzz((40 if damage >= HEAVY else 24) if who == 1 else (22 if damage >= HEAVY else 12))
			"power_start":
				camera.shake = 1.0
				buzz(90)
			"throw_land":
				camera.shake = 0.9
				buzz(45)
			"round_end":
				_finish(who, e.by == "ko")


func _on_zone(zone: String) -> void:
	if zone == "hint":
		hud.close_hint()
	elif zone == "pause":
		pause_asked.emit()


## Each hint appears once, when it would have helped, and never over another.
func _teach() -> void:
	if hud.hint_open():
		return
	var me := duel.fighters[0]
	var wanted := ""
	for e in duel.events:
		if e.type == "contact" and int(e.who) == 1 and e.outcome == "hit":
			var m := Moves.get_move(e.move)
			if int(m.height) == Moves.Height.LOW and me.guard_held:
				wanted = "low"
			elif int(m.kind) == Moves.Kind.PROJECTILE:
				wanted = "step"
		elif e.type == "contact" and int(e.who) == 0:
			_guarded = _guarded + 1 if e.outcome == "block" else 0
		elif e.type == "throw" and int(e.who) == 1:
			wanted = "break"
	if _guarded >= 4:
		wanted = "throw"
	if me.meter >= Fighter.MAX_METER and not me.power_used:
		wanted = "state"
	if flow_ticks == 90:
		wanted = "slide"
	if wanted != "" and Settings.first_time(wanted):
		hud.hint(HINTS[wanted])


func buzz(milliseconds: int) -> void:
	if bool(Settings.read("haptics")) and OS.has_feature("mobile"):
		Input.vibrate_handheld(milliseconds)


func _player_input() -> Dictionary:
	var me := duel.fighters[0].planar()
	var to := (duel.fighters[1].planar() - me).normalized()
	var side := Vector2(-to.y, to.x)
	return controls.model.sample(1.0 if to.dot(camera.planar_right()) >= 0.0 else -1.0, 1.0 if side.dot(camera.planar_forward()) >= 0.0 else -1.0)


func _finish(winner: int, knocked_out: bool) -> void:
	flow = Flow.OVER if duel.phase == Duel.Phase.MATCH_END else Flow.BREAK
	flow_ticks = 0
	_winner = winner
	controls.model.cancel_all()
	if knocked_out:
		for i in 2:
			if duel.fighters[i].health <= 0.0:
				animators[i].out = true
				var from := duel.fighters[1 - i]
				_fall[i] = Vector3(from.facing.x, 0, from.facing.y) * 1.9 + Vector3(0, maxf(2.2, duel.fighters[i].vy), 0)
		camera.punch = 1.0
		sound.knockout()
		if DisplayServer.get_name() != "headless":
			Engine.time_scale = 0.30
			get_tree().create_timer(0.55, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)
	else:
		sound.play("bell", Vector3.ZERO, -4.0)
		if winner >= 0:
			animators[1 - winner].concede(views[1 - winner].weapon.ends_with("staff"))
	var title := "Even round"
	if winner >= 0:
		title = Roster.first_name(ids[winner]) + (" wins the match" if flow == Flow.OVER else " wins")
		if ids[0] == ids[1]:
			title = ("You win" if winner == 0 else "Rival wins") + (" the match" if flow == Flow.OVER else "")
	if knocked_out:
		_result = title
	else:
		hud.say(title, 99.0)


## The winner's own gesture, once per match.
func _cheer() -> void:
	if _cheered or _winner < 0:
		return
	_cheered = true
	var lens := camera.global_position - _shown[_winner]
	_audience = Vector2(lens.x, lens.z).normalized()
	animators[_winner].celebrate()
	hud.settle_caption()
	sound.victory()


func _process(delta: float) -> void:
	var moving := flow == Flow.FIGHT and duel.freeze == 0
	var fraction := Engine.get_physics_interpolation_fraction() if moving else 0.0
	for i in 2:
		var f := duel.fighters[i]
		var at := _before[i].lerp(f.pos, fraction) if moving else f.pos
		at.y += f.lift()
		if animators[i].out:
			at = _tumble(i, delta)
		_shown[i] = at
		# A struck fighter shudders during hit-stop, so weight is felt before the body moves.
		if duel.freeze > 0 and _flash[i] > 0.0 and flow == Flow.FIGHT:
			at += Vector3(f.facing.x, 0, f.facing.y) * 0.025 * sin(duel.freeze * 2.9)
		views[i].position = at
		var way := _audience if _cheered and i == _winner else f.facing
		views[i].rotation.y = lerp_angle(views[i].rotation.y, atan2(way.x, way.y), 1.0 - exp(-(24.0 if way == f.facing else 6.0) * delta))
		animators[i].update(f, views[i], delta if duel.freeze == 0 or flow != Flow.FIGHT else 0.0, fraction, duel.sim_tick)
		if animators[i].stepped and flow == Flow.FIGHT:
			sound.footstep(at)
		views[i].set_power(1.0 if f.power_ticks > 0 else 0.0)
		if duel.freeze == 0:
			_flash[i] = maxf(0.0, _flash[i] - delta * 9.0)
		views[i].set_flash(_flash[i] * 0.28)
	hud.follow(duel)
	var me := duel.fighters[0]
	controls.show_state(me.element, me.pending_element, 0.0 if me.power_used and me.power_ticks == 0 else me.meter, float(me.power_ticks) / Duel.POWER_TICKS, me.power_used)
	var opening := flow == Flow.INTRO and intro_length == OPENING_TICKS and not _skipped and flow_ticks < intro_length - 26
	hud.quiet = opening or (flow == Flow.OVER and flow_ticks > 60)
	hud.skip_visible = opening
	controls.shown = flow == Flow.FIGHT or (flow == Flow.INTRO and flow_ticks > intro_length - 40)
	hud.pause_visible = flow != Flow.OVER
	if flow == Flow.INTRO and intro_length == OPENING_TICKS and not _skipped:
		camera.establish(views[0].position, views[1].position, flow_ticks + Engine.get_physics_interpolation_fraction())
	elif flow == Flow.OVER and _cheered:
		var gap := _shown[1 - _winner] - _shown[_winner]
		camera.feature(_shown[_winner], _audience, Vector2(gap.x, gap.z), delta)
	else:
		var big := 1.0 if duel.fighters[0].power_ticks > 0 or duel.fighters[1].power_ticks > 0 else 0.0
		camera.follow(_shown[0], _shown[1], big, delta)
	arena.look(camera.focus)
	hud.place_markers(camera, _shown, ids[0] == ids[1])


## A knocked-out body keeps its momentum, falls and settles inside the court.
func _tumble(i: int, delta: float) -> Vector3:
	_fall[i].y -= 13.0 * delta
	var at := _shown[i] + _fall[i] * delta
	if at.y <= 0.0:
		at.y = 0.0
		if _fall[i].y < -1.5:
			effects.cloud(at + Vector3(0, 0.15, 0), Color(0.86, 0.82, 0.80, 0.5))
			sound.play("land", at, 0.0)
		_fall[i].y = 0.0
		_fall[i] *= exp(-7.0 * delta)
	var out := duel.beyond(Vector2(at.x, at.z))
	return at - Vector3(out.x, 0, out.y)
