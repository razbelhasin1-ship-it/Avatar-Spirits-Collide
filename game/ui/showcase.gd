extends SubViewportContainer
## A small live stage for the roster and the move list: the real models and the real simulation, fed with scripted input.
## A cue is [tick, event] or [from, to, held input].

signal started(title: String)
signal finished

const Moves := preload("res://sim/moves.gd")
const Duel := preload("res://sim/duel.gd")
const Fighter := preload("res://sim/fighter.gd")
const Roster := preload("res://data/roster.gd")
const Settings := preload("res://data/settings.gd")
const FighterView := preload("res://view/fighter_view.gd")
const Animator := preload("res://view/fighter_animator.gd")
const Effects := preload("res://view/effects.gd")

var duel: Duel
var stage := SubViewport.new()
var camera := Camera3D.new()
var views: Array[FighterView] = []
var animators: Array[Animator] = []
var effects: Effects
var cues: Array = [[], []]
var solo := true
var clock := -1
var length := 0  ## Ticks until the script ends. 0 means just stand there.
var repeats := false
var gap := 3.2
var yaw := 0.72
var distance := 4.3
var shift := 0.0

var _before: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _shade: Array[MeshInstance3D] = []
var _look := Vector3(-1.6, 0.92, 0)
var _links: Array = []  ## Attacks fed one by one, each when the hit before it opens its link window.
var _lean := 0  ## Ticks the stick stays forward for a linked attack.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The stage is transparent, so its colours arrive already multiplied by alpha.
	var flat := CanvasItemMaterial.new()
	flat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = flat
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.handle_input_locally = false
	add_child(stage)
	light(stage)
	camera.fov = 30.0
	stage.add_child(camera)
	for i in 2:
		var blot := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.7, 1.2)
		quad.orientation = PlaneMesh.FACE_Y
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var soft := GradientTexture2D.new()
		soft.fill = GradientTexture2D.FILL_RADIAL
		soft.fill_from = Vector2(0.5, 0.5)
		soft.fill_to = Vector2(0.5, 0.0)
		soft.gradient = Gradient.new()
		soft.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		soft.gradient.colors = PackedColorArray([Color(0.14, 0.10, 0.16, 0.55), Color(0.14, 0.10, 0.16, 0.30), Color(0.14, 0.10, 0.16, 0.0)])
		m.albedo_texture = soft
		quad.material = m
		blot.mesh = quad
		blot.visible = false
		stage.add_child(blot)
		_shade.append(blot)


## The same soft daylight for every model shown on paper.
static func light(port: SubViewport, from := Vector3(-1.4, 3.6, 3.2)) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("b9b6cf")
	env.environment.ambient_light_energy = 0.42
	port.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.look_at_from_position(from, Vector3.ZERO)
	sun.light_color = Color("fff1dc")
	sun.light_energy = 1.15
	port.add_child(sun)


## One fighter alone, or a pair when `rival` is given. `alt` dresses the first in the second palette.
func present(id: String, rival := "", alt := false) -> void:
	for v in views:
		if is_instance_valid(v):
			v.queue_free()
	views.clear()
	animators.clear()
	solo = rival == ""
	var ids: Array[String] = [id, id if solo else rival]
	duel = Duel.new(int(Roster.ALL[ids[0]].native), int(Roster.ALL[ids[1]].native), ids[0], ids[1])
	for i in 1 if solo else 2:
		var spec := Roster.spec(ids[i]).duplicate()
		spec.alt = alt if i == 0 else ids[0] == ids[1]
		var view := FighterView.new()
		stage.add_child(view)
		view.setup((load("res://assets/fighters/%s.glb" % ids[i]) as PackedScene).instantiate(), spec)
		views.append(view)
		animators.append(Animator.new(ids[i]))
	if solo:
		views.append(views[0])
		animators.append(animators[0])
	var forms: Array[bool] = [bool(Roster.ALL[ids[0]].orrery), bool(Roster.ALL[ids[1]].orrery)]
	if effects == null:
		effects = Effects.new()
		stage.add_child(effects)
		effects.setup(duel, views, forms, null, bool(Settings.read("reduced")))
	else:
		effects.clear()
		effects.duel = duel
		effects.views = views
		effects.orrery = forms
	rest()


## Back to standing in the native stance.
func rest() -> void:
	cues = [[], []]
	length = 0
	_rewind()


func run(first: Array, second: Array, ticks: int, again := false, apart := 3.2) -> void:
	cues = [first, second]
	length = ticks
	repeats = again
	gap = apart
	_rewind()


func _rewind() -> void:
	clock = -1
	_links = []
	_lean = 0
	if effects:
		effects.clear()
	duel.reset_round()
	duel.fighters[0].pos.x = -gap * 0.5
	duel.fighters[1].pos.x = gap * 0.5
	duel.begin_fight()
	for i in 2:
		animators[i].reset()
		_before[i] = duel.fighters[i].pos


func _read(list: Array) -> Dictionary:
	var out := {"stick": Vector2.ZERO, "guard": false, "crouch": false, "events": []}
	for c: Array in list:
		if c.size() == 3:
			if clock >= int(c[0]) and clock < int(c[1]):
				out.merge(c[2], true)
		elif int(c[0]) == clock:
			match String(c[1].type):
				"enter": animators[0].enter()
				"cheer": animators[0].celebrate()
				"links": _links = (c[1].list as Array).duplicate()
				"fill":
					duel.fighters[0].meter = Fighter.MAX_METER
					duel.fighters[0].power_used = false
				_: (out.events as Array).append(c[1])
	return out


func _physics_process(_delta: float) -> void:
	if duel == null or not is_visible_in_tree():
		return
	if length > 0 and duel.freeze == 0:
		clock += 1
		if clock >= length:
			if repeats:
				_rewind()
				clock = 0
			else:
				rest()
				finished.emit()
	for i in 2:
		_before[i] = duel.fighters[i].pos
		duel.fighters[i].health = Fighter.MAX_HEALTH
	duel.clock = Duel.ROUND_TICKS
	if solo:
		# Nobody is there: attacks pass through and nothing is drawn.
		duel.fighters[1].state = Fighter.State.KNOCKDOWN
		duel.fighters[1].t = 0
	var mine := _read(cues[0])
	_feed_link(mine)
	duel.step([mine, _read(cues[1])])
	effects.on_events(duel.events)
	for e in duel.events:
		if e.type == "start" and int(e.who) == 0:
			started.emit(String(Moves.get_move(e.move).name))
		elif e.type == "power_start" and int(e.who) == 0:
			started.emit(Roster.form(duel.fighters[0].id))


func _feed_link(mine: Dictionary) -> void:
	if _lean > 0:
		_lean -= 1
		mine.stick = Vector2(1, 0)
	if _links.is_empty() or duel.freeze > 0 or not duel.fighters[0].link_open():
		return
	var next: Array = _links.pop_front()
	if int(next[2]) > 0:
		_lean = 3
		mine.stick = Vector2(1, 0)
	(mine.events as Array).append({"type": "attack", "button": next[0], "element": next[1]})


func _process(delta: float) -> void:
	if duel == null or not is_visible_in_tree():
		return
	var part := Engine.get_physics_interpolation_fraction() if duel.freeze == 0 else 1.0
	for i in 1 if solo else 2:
		var f := duel.fighters[i]
		var at := _before[i].lerp(f.pos, part)
		at.y += f.lift()
		views[i].position = at
		views[i].rotation.y = lerp_angle(views[i].rotation.y, atan2(f.facing.x, f.facing.y), 1.0 - exp(-24.0 * delta))
		animators[i].update(f, views[i], delta if duel.freeze == 0 else 0.0, part, duel.sim_tick)
		views[i].set_power(1.0 if f.power_ticks > 0 else 0.0)
		_shade[i].visible = true
		_shade[i].position = Vector3(at.x, 0.004, at.z)
		_shade[i].scale = Vector3.ONE * maxf(0.5, 1.0 - at.y * 0.25)
	_shade[1].visible = not solo
	var goal := views[0].position if solo else (views[0].position + views[1].position) * 0.5
	goal.y = 0.92
	_look = _look.lerp(goal, 1.0 - exp(-5.0 * delta))
	var wide := distance * (1.12 if duel.fighters[0].power_ticks > 0 and duel.fighters[0].id in ["ikaro", "mirelle", "corin"] else 1.0)
	camera.h_offset = shift
	camera.look_at_from_position(_look + Vector3(sin(yaw), 0.16, cos(yaw)) * wide, _look)


## The roster's movement demo: ready motion, footwork, native strings, a tour of the other elements,
## the signature, the ultimate form and the victory gesture.
func demo() -> void:
	var native := duel.fighters[0].native
	var list: Array = [[0, {"type": "enter"}]]
	var hit := func(t: int, button: String, element: int, dir := 0) -> void:
		if dir != 0:
			list.append([t - 1, t + 2, {"stick": Vector2(dir, 0)}])
		list.append([t, {"type": "attack", "button": button, "element": element}])
	list.append([98, 128, {"stick": Vector2(1, 0)}])
	list.append([128, 150, {"stick": Vector2(-1, 0)}])
	list.append([152, {"type": "sidestep", "dir": 1}])
	list.append([172, {"type": "sidestep", "dir": -1}])
	hit.call(196, "L", native)
	hit.call(210, "L", native)
	hit.call(246, "H", native)
	hit.call(306, "B", native, 1)
	var t := 392
	for step in 3:
		var element := (native + 1 + step) % 4
		hit.call(t, ["H", "H", "B"][step], element, [-1, 1, 0][step])
		t += 66
	list.append([t, {"type": "fill"}])
	list.append([t + 1, {"type": "state"}])
	hit.call(t + 44, "B", native)
	hit.call(t + 128, "H", (native + 2) % 4)
	list.append([t + 210, {"type": "cheer"}])
	run(list, [], t + 330)
