extends RefCounted
## Turns simulation state into a pose. Attack poses follow the move clock exactly.

const Poses := preload("res://view/fighter_poses.gd")
const Fighter := preload("res://sim/fighter.gd")
const FighterView := preload("res://view/fighter_view.gd")

const LYING := {hip = Vector3(0, -0.02, 0), yaw = 0.1, lean = 0.0, roll = 0.0, hl = Vector3(0.52, 1.18, 0.02),
	hr = Vector3(-0.50, 1.30, 0.04), fl = Vector3(0.16, 0.03, 0.04), fr = Vector3(-0.13, 0.16, 0.12)}
const GRAB := {hl = Vector3(0.16, 1.34, 0.66), hr = Vector3(-0.16, 1.28, 0.66), hip = Vector3(0, -0.12, 0.16), lean = 0.18, yaw = 0.0}
const WIN := {hip = Vector3(0, -0.02, 0), yaw = -0.15, lean = -0.05, hl = Vector3(0.20, 1.02, 0.24), hr = Vector3(-0.16, 1.74, 0.16), fl = Vector3(0.12, 0, 0.06), fr = Vector3(-0.12, 0, -0.04)}

var current: Dictionary = {}
var from: Dictionary = {}
var pitch := 0.0
var won := false
var _started := -1
var _phase := 0.0
var _time := 0.0
var _last := Vector2.ZERO


func update(f: Fighter, view: FighterView, delta: float, fraction: float, sim_tick: int) -> void:
	_time += delta
	var stance := Poses.stance(f.element)
	if current.is_empty():
		current = stance.duplicate()
		_last = f.planar()
	var target := stance
	var rate := 14.0
	var pitch_goal := 0.0
	match f.state:
		Fighter.State.ATTACK:
			var stamp := sim_tick - f.mtick
			if stamp != _started:
				_started = stamp
				from = current
			current = Poses.sample(f.move_id, float(f.mtick) + fraction, from)
			target = current
		Fighter.State.GUARD, Fighter.State.BLOCKSTUN:
			target = Poses.with(stance, Poses.CROUCH if f.crouching else Poses.GUARD)
			rate = 26.0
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
			target = LYING
			pitch_goal = -1.48
			rate = 20.0
		Fighter.State.RISE:
			target = Poses.with(stance, Poses.CROUCH)
		Fighter.State.THROWING:
			target = Poses.with(stance, GRAB)
			rate = 22.0
		Fighter.State.THROWN:
			target = Poses.with(stance, Poses.HIT_HIGH)
		_:
			target = _locomotion(f, stance, delta)
	if won:
		target = Poses.with(stance, WIN)
		rate = 6.0
	_last = f.planar()
	if f.state != Fighter.State.ATTACK or won:
		current = Poses.blend(current, target, 1.0 - exp(-rate * delta))
	pitch = lerpf(pitch, pitch_goal, 1.0 - exp(-16.0 * delta))
	view.set_body_pitch(pitch)
	view.apply_pose(current)


func _locomotion(f: Fighter, stance: Dictionary, delta: float) -> Dictionary:
	var out := stance.duplicate()
	var breath := sin(_time * 2.3 + f.index * 1.7)
	out.hip = (stance.hip as Vector3) + Vector3(0, 0.008 * breath, 0)
	out.hl = (stance.hl as Vector3) + Vector3(0, 0.012 * breath, 0)
	out.hr = (stance.hr as Vector3) + Vector3(0, 0.010 * breath, 0)
	var moved := f.planar() - _last
	var speed := moved.length() / maxf(delta, 0.0001)
	if speed > 0.4:
		var forward := moved.normalized().dot(f.facing)
		var across := moved.normalized().dot(Vector2(f.facing.y, -f.facing.x))
		var way := Vector3(across, 0, forward)
		_phase += delta * clampf(speed, 1.0, 6.0) * 4.6
		var size := 0.17 if f.state == Fighter.State.NEUTRAL else 0.26
		out.fl = (stance.fl as Vector3) + way * sin(_phase) * size + Vector3(0, maxf(0.0, cos(_phase)) * 0.08, 0)
		out.fr = (stance.fr as Vector3) - way * sin(_phase) * size + Vector3(0, maxf(0.0, -cos(_phase)) * 0.08, 0)
		out.lean = float(stance.lean) + forward * 0.08
		out.roll = -across * 0.10
	return out
