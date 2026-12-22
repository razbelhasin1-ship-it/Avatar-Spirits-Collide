extends RefCounted
## Turns simulation state into a pose. Attack poses follow the move clock exactly.

const Poses := preload("res://view/fighter_poses.gd")
const Moves := preload("res://sim/moves.gd")
const Fighter := preload("res://sim/fighter.gd")
const FighterView := preload("res://view/fighter_view.gd")

const LYING := {hip = Vector3(0, -0.02, 0), yaw = 0.1, lean = 0.0, roll = 0.0, hl = Vector3(0.52, 1.18, 0.02),
	hr = Vector3(-0.50, 1.30, 0.04), fl = Vector3(0.16, 0.03, 0.04), fr = Vector3(-0.13, 0.16, 0.12)}
const GRAB := {hl = Vector3(0.16, 1.34, 0.66), hr = Vector3(-0.16, 1.28, 0.66), hip = Vector3(0, -0.12, 0.16), lean = 0.18, yaw = 0.0}
const HURL := {hl = Vector3(0.44, 1.06, 0.30), hr = Vector3(0.10, 0.96, 0.46), hip = Vector3(0, -0.24, 0), lean = 0.30, yaw = 1.0}
const CHANGE := 0.30  ## Seconds an element transition takes.
## Step length, foot lift and cadence per element: light circling, sliding, planted, quick.
const STEPS: Array = [[0.19, 0.06, 5.2], [0.17, 0.025, 4.2], [0.15, 0.11, 3.8], [0.17, 0.08, 5.4]]

var who := ""
var current: Dictionary = {}
var from: Dictionary = {}
var pitch := 0.0
var won := false
var out := false  ## Knocked out: stay down.
var stepped := false  ## True on the frame a foot meets the floor.
var _started := -1
var _phase := 0.0
var _time := 0.0
var _last := Vector2.ZERO
var _scene: Array = []
var _scene_time := 0.0
var _scene_from: Dictionary = {}
var _scene_holds := false
var _element := -1
var _left := 0
var _change := 1.0


func _init(fighter_id := "") -> void:
	who = fighter_id


## Plays an authored sequence over the neutral stance. Victories hold their last pose.
func play(keys: Array, holds := false) -> void:
	_scene = keys
	_scene_time = 0.0
	_scene_from = current
	_scene_holds = holds


func enter() -> void:
	play(Poses.ENTRANCES.get(who, []))


func celebrate() -> void:
	won = true
	play(Poses.VICTORIES.get(who, []), true)


## Loses on time: goes down on one knee and stays there.
func concede(staff: bool) -> void:
	play(Poses.CONCEDE_STAFF if staff else Poses.CONCEDE, true)


func reset() -> void:
	won = false
	out = false
	_scene = []
	pitch = 0.0


## Ends a ready motion early, easing back into the stance.
func settle() -> void:
	_scene = []
	if not current.is_empty():
		current.spin = 0.0


func update(f: Fighter, view: FighterView, delta: float, fraction: float, sim_tick: int) -> void:
	_time += delta
	stepped = false
	var stance := Poses.personal(f.element, who)
	if current.is_empty():
		current = stance.duplicate()
		_last = f.planar()
	if _element != f.element:
		if _element >= 0:
			_left = _element
			_change = 0.0
		_element = f.element
	_change = minf(1.0, _change + delta / CHANGE)
	var target := stance
	var rate := 14.0
	var pitch_goal := 0.0
	var opened := 0.0
	var direct := false
	match f.state:
		Fighter.State.ATTACK:
			var stamp := sim_tick - f.mtick
			if stamp != _started:
				_started = stamp
				from = current
			current = Poses.sample(f.move_id, float(f.mtick) + fraction, from)
			target = current
			direct = true
			opened = 1.0 if f.move_id in ["sig.hesta", "earth.RB", "earth.H", "earth.BX"] and f.mtick >= int(f.move.startup) - 8 else 0.25
		Fighter.State.GUARD, Fighter.State.BLOCKSTUN:
			target = Poses.with(stance, Poses.CROUCH if f.crouching else Poses.GUARD)
			if f.state == Fighter.State.BLOCKSTUN:
				target.hip = (target.hip as Vector3) + Vector3(0, -0.03, -0.09)
			rate = 26.0
			opened = 1.0
		Fighter.State.HITSTUN:
			target = Poses.with(stance, Poses.HIT_LOW if f.reel_ticks > 0 else Poses.HIT_HIGH)
			rate = 30.0
		Fighter.State.AIRBORNE:
			target = Poses.with(stance, Poses.AIRBORNE)
			pitch_goal = -0.75
			rate = 18.0
		Fighter.State.AIR_RECOVER:
			target = Poses.with(stance, {hip = Vector3(0, -0.15, 0), fl = Vector3(0.12, 0.25, 0.15), fr = Vector3(-0.12, 0.18, -0.05)})
		Fighter.State.KNOCKDOWN:
			target = Poses.with(stance, LYING)
			pitch_goal = -1.48
			rate = 20.0
		Fighter.State.RISE:
			target = Poses.with(stance, Poses.CROUCH)
		Fighter.State.THROWING:
			target = Poses.with(stance, GRAB if f.t < 20 else HURL)
			rate = 22.0
		Fighter.State.THROWN:
			target = Poses.with(stance, Poses.HIT_HIGH)
		_:
			target = _locomotion(f, stance, delta)
			if _change < 1.0:
				target = Poses.add(target, Poses.LEAVE[_left], sin(PI * clampf(_change * 1.8, 0.0, 1.0)))
				target = Poses.add(target, Poses.BRIDGE[_left][_element], sin(PI * clampf(_change * 1.3 - 0.15, 0.0, 1.0)))
				target = Poses.add(target, Poses.ARRIVE[_element], sin(PI * clampf(_change * 1.6 - 0.6, 0.0, 1.0)))
				rate = 24.0
	if out:
		target = Poses.with(stance, LYING)
		pitch_goal = -1.48
		rate = 9.0
		direct = false
	elif not _scene.is_empty():
		direct = true
		pitch_goal = 0.0
		_scene_time += delta
		var end := float(_scene[-1][0])
		var easy := Poses.with(stance, Poses.EASY_FEET) if _scene_holds else stance
		if _scene_time <= end or _scene_holds:
			current = Poses.run(_scene, _scene_time, _scene_from, easy)
			if _scene_time > end:
				current.hip = (current.hip as Vector3) + Vector3(0, 0.007 * sin(_time * 2.2), 0)
		else:
			# A staff that twirled a whole number of turns is back where it started.
			current.spin = 0.0
			_scene = []
			direct = false
		opened = 1.0
	_last = f.planar()
	if not direct:
		current = Poses.blend(current, target, 1.0 - exp(-rate * delta))
	pitch = lerpf(pitch, pitch_goal, 1.0 - exp(-(6.0 if out else 16.0) * delta))
	view.guard_open = opened
	view.sway(delta)
	view.set_body_pitch(pitch)
	view.apply_pose(current)


func _locomotion(f: Fighter, stance: Dictionary, delta: float) -> Dictionary:
	var pose := stance.duplicate()
	var breath := sin(_time * 2.3 + f.index * 1.7)
	pose.hip = (stance.hip as Vector3) + Vector3(0, 0.008 * breath, 0)
	pose.hl = (stance.hl as Vector3) + Vector3(0, 0.012 * breath, 0.006 * sin(_time * 1.3))
	pose.hr = (stance.hr as Vector3) + Vector3(0, 0.010 * breath, 0)
	pose.yaw = float(stance.yaw) + 0.025 * sin(_time * 1.1 + f.index)
	var moved := f.planar() - _last
	var speed := moved.length() / maxf(delta, 0.0001)
	if speed > 0.4:
		var step: Array = STEPS[f.element]
		var forward := moved.normalized().dot(f.facing)
		var across := moved.normalized().dot(Vector2(f.facing.y, -f.facing.x))
		var way := Vector3(across, 0, forward)
		var before := floorf(_phase / PI)
		_phase += delta * clampf(speed, 1.0, 6.0) * float(step[2])
		stepped = floorf(_phase / PI) != before and f.pos.y <= 0.01
		var size := float(step[0]) * (1.0 if f.state == Fighter.State.NEUTRAL else 1.5)
		pose.fl = (stance.fl as Vector3) + way * sin(_phase) * size + Vector3(0, maxf(0.0, cos(_phase)) * float(step[1]), 0)
		pose.fr = (stance.fr as Vector3) - way * sin(_phase) * size + Vector3(0, maxf(0.0, -cos(_phase)) * float(step[1]), 0)
		pose.lean = float(stance.lean) + forward * 0.08
		pose.roll = -across * 0.10
	return pose
