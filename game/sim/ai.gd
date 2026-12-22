extends RefCounted
## Opponent that plays through the same input format as the player.
## It sees the other fighter only through a delayed snapshot, never the live input, and it makes mistakes.

const Moves := preload("res://sim/moves.gd")
const Fighter := preload("res://sim/fighter.gd")
const Roster := preload("res://data/roster.gd")

## delay = reaction in ticks, defend = chance to answer a seen attack, learn = answer to a repeated one.
const LEVELS := {
	"easy": {"delay": 26, "defend": 0.32, "learn": 0.40, "link": 0.15, "punish": 0.20, "pace": 46, "bait": 0.0, "signature": 0.5},
	"normal": {"delay": 18, "defend": 0.58, "learn": 0.88, "link": 0.55, "punish": 0.60, "pace": 30, "bait": 0.25, "signature": 1.0},
	"hard": {"delay": 12, "defend": 0.80, "learn": 0.95, "link": 0.92, "punish": 0.92, "pace": 17, "bait": 1.0, "signature": 1.2},
}
const DIRS := {"F": 1, "R": -1}

var level: Dictionary
var style: Dictionary
var native := 0
var rng := RandomNumberGenerator.new()
var room := Callable()  ## Duel.room, so it can feel the walls behind it.

var _seen: Array[Dictionary] = []
var _wait := 40
var _stick := Vector2.ZERO
var _guard := 0
var _crouch := false
var _answered := -1
var _link_at := -1
var _link: Array = []
var _tried_link := -1
var _habit: Dictionary = {}  ## How often each opposing move was seen lately.
var _blocked := 0.0  ## Rises while the other fighter keeps guarding.
var _bait := 0
var _punished := -1


func _init(fighter_id: String, difficulty: String, seed_value: int) -> void:
	level = LEVELS[difficulty]
	var spec := Roster.spec(fighter_id if Roster.ALL.has(fighter_id) else "juno")
	style = spec.style
	native = int(spec.native)
	rng.seed = seed_value


func think(me: Fighter, opp: Fighter, tick: int) -> Dictionary:
	_seen.append({"state": opp.state, "move": opp.move_id, "mtick": opp.mtick, "gap": me.planar().distance_to(opp.planar()),
		"start": tick - opp.mtick, "landed": opp.contact_hit})
	if _seen.size() > int(level.delay) + 1:
		_seen.pop_front()
	var seen: Dictionary = _seen[0]
	var gap := me.planar().distance_to(opp.planar())
	var events: Array = []
	if me.state == Fighter.State.ATTACK:
		_follow_up(me, opp, tick, events)
		return {"stick": _stick_for_link(), "events": events}
	_link_at = -1
	_blocked = clampf(_blocked + (0.012 if int(seen.state) in [Fighter.State.GUARD, Fighter.State.BLOCKSTUN] else -0.004), 0.0, 1.0)
	if me.state == Fighter.State.THROWN:
		# A fresh guard breaks throws; better players notice in time.
		return {"guard": me.t == int(level.delay) and rng.randf() < float(level.defend), "events": events}
	_defend(seen, gap, events)
	if _guard > 0:
		_guard -= 1
		return {"guard": true, "crouch": _crouch, "events": events}
	if me.meter >= 100.0 and not me.power_used and me.state == Fighter.State.NEUTRAL and _wants_state(me, opp, gap):
		events.append({"type": "state"})
	if events.is_empty():
		_punish(me, seen, gap, events)
	_wait -= 1
	if _bait > 0:
		_bait -= 1
		_stick = Vector2(0.9 if _bait > 14 else -1.0, 0)
	elif _wait <= 0 and events.is_empty():
		var pace := float(level.pace) * float(style.pace) * (0.75 if me.health < opp.health * 0.7 else 1.0)
		_wait = int(pace) + rng.randi_range(0, int(pace))
		_choose(me, opp, gap, events)
	return {"stick": _stick, "events": events}


## Hold the state for a moment it can matter: close enough to act, not while already winning easily.
func _wants_state(me: Fighter, opp: Fighter, gap: float) -> bool:
	var urgent := me.health < 350.0 or opp.health < 400.0
	return gap < 4.5 and rng.randf() < (0.05 if urgent else 0.012)


func _attack(button: String, element: int, events: Array) -> void:
	var dir: int = DIRS.get(button.left(1), 0) if button.length() == 2 else 0
	_stick = Vector2(dir, 0)
	events.append({"type": "attack", "button": button.right(1), "element": element})


func _choose(me: Fighter, opp: Fighter, gap: float, events: Array) -> void:
	var want := float(style.range)
	var away := (me.planar() - opp.planar()).normalized()
	var cornered := room.is_valid() and float(room.call(me.planar(), away)) < 1.2
	if cornered and rng.randf() < 0.6:
		events.append({"type": "sidestep", "dir": 1 if rng.randf() < 0.5 else -1})
		_stick = Vector2(0.4, 1.0 if rng.randf() < 0.5 else -1.0)
		return
	# Someone who only guards gets thrown or checked low.
	if gap < 1.1 and rng.randf() < float(style.throw) + _blocked * 0.7:
		_stick = Vector2.ZERO
		events.append({"type": "throw"})
		return
	if rng.randf() < float(style.bait) * float(level.bait) and gap > 1.4 and gap < 3.2:
		_bait = 26
		return
	if gap < want + 1.4 and rng.randf() < 0.80:
		var reach := _signature_reach()
		var total := 0.0
		var options: Array = []
		for o: Array in style.openers:
			if gap >= float(o[3]) and gap <= float(o[4]) + 0.3:
				var weight := float(o[5]) * (1.8 if _blocked > 0.5 and String(o[0]) == "RL" else 1.0)
				options.append([o[0], o[1], weight])
				total += weight
		if gap <= reach:
			options.append(["FB", native, float(style.signature) * float(level.signature)])
			total += float(options[-1][2])
		if not options.is_empty():
			var roll := rng.randf() * total
			for o: Array in options:
				roll -= float(o[2])
				if roll <= 0.0:
					_attack(o[0], o[1], events)
					return
	if rng.randf() < float(style.circle):
		_stick = Vector2(0.25 if gap > want else -0.3, 1.0 if rng.randf() < 0.5 else -1.0)
	elif gap > want + 1.8 and rng.randf() < 0.35:
		events.append({"type": "dash", "dir": 1})
	else:
		_stick = Vector2(1.0 if gap > want else (-0.7 if not cornered else 0.5), 0)


func _signature_reach() -> float:
	for id: String in Roster.ALL:
		if is_same(Roster.ALL[id].style, style):
			var m := Moves.get_move("sig." + id)
			return maxf(maxf(float(m.reach) + float(m.advance) * 0.8, float(m.range)), 4.0 if int(m.kind) == Moves.Kind.PROJECTILE else 0.0)
	return 2.0


func _defend(seen: Dictionary, gap: float, events: Array) -> void:
	if int(seen.state) != Fighter.State.ATTACK or String(seen.move) == "" or int(seen.start) == _answered:
		return
	var m := Moves.get_move(String(seen.move))
	var threat := 7.0 if int(m.kind) == Moves.Kind.PROJECTILE else maxf(float(m.reach) + float(m.advance), float(m.range)) + 0.6
	if int(seen.mtick) > int(m.startup) + Moves.last_beat(m) or float(seen.gap) > threat:
		return
	_answered = int(seen.start)
	for id: String in _habit.keys():
		_habit[id] = float(_habit[id]) * 0.86
	_habit[seen.move] = float(_habit.get(seen.move, 0.0)) + 1.0
	var known := float(_habit[seen.move]) >= 2.2
	if rng.randf() > float(level.learn if known else level.defend):
		return
	var straight := int(m.kind) != Moves.Kind.SWEEP
	if straight and gap > 1.4 and rng.randf() < (0.75 if known else 0.45):
		events.append({"type": "sidestep", "dir": 1 if rng.randf() < 0.5 else -1})
		return
	_guard = maxi(12, _until_contact(m, seen, gap) + Moves.last_beat(m) + int(m.active) + 6)
	_crouch = int(m.height) == Moves.Height.LOW
	if rng.randf() < 0.12 and not known:
		_crouch = not _crouch


## Its own estimate of the ticks left before a seen attack arrives.
func _until_contact(m: Dictionary, seen: Dictionary, gap: float) -> int:
	var left := int(m.startup) - int(seen.mtick) - int(level.delay)
	if int(m.kind) == Moves.Kind.PROJECTILE:
		left += int(maxf(0.0, gap - float(m.muzzle)) / float(m.speed) * 60.0)
	return left


## A missed or blocked slow attack leaves time for a real answer.
func _punish(me: Fighter, seen: Dictionary, gap: float, events: Array) -> void:
	if int(seen.state) != Fighter.State.ATTACK or int(seen.start) == _punished or bool(seen.landed) or String(seen.move) == "":
		return
	var m := Moves.get_move(String(seen.move))
	var left := Moves.total_ticks(m) - int(seen.mtick) - int(level.delay)
	if int(seen.mtick) < int(m.startup) + Moves.last_beat(m) + int(m.active) or left < 10:
		return
	_punished = int(seen.start)
	if me.state not in [Fighter.State.NEUTRAL, Fighter.State.GUARD, Fighter.State.SIDESTEP] or rng.randf() > float(level.punish):
		return
	_guard = 0
	if gap < 1.7:
		_attack("FH" if left > 18 else "L", native if left > 18 else Moves.FIRE, events)
	elif gap < 4.2 and left > 16:
		_attack("B", Moves.WATER if left > 18 else Moves.FIRE, events)


func _follow_up(me: Fighter, opp: Fighter, tick: int, events: Array) -> void:
	if not me.contact_hit:
		return
	var stamp := tick - me.mtick + me.contact_tick
	if _link_at < 0 and _tried_link != stamp:
		_tried_link = stamp
		if rng.randf() < float(level.link):
			_link = _best_link(me, opp)
			_link_at = tick + int(me.move.follow) + rng.randi_range(1, 9)
	if _link_at >= 0 and tick >= _link_at:
		_link_at = -1
		events.append({"type": "attack", "button": _link[0], "element": _link[1]})


func _best_link(me: Fighter, opp: Fighter) -> Array:
	if opp.state == Fighter.State.AIRBORNE:
		if opp.held or me.move_id == "air.B":
			return ["H", Moves.FIRE, 0]
		return ["B", Moves.AIR, 0]
	if me.move_id == "water.B":
		return ["H", Moves.EARTH, 1]
	if me.move_id == "water.RB":
		return ["H", Moves.EARTH, 0]
	if String(me.move.chain) != "":
		return ["L", me.element, 0]
	return ["L", native, 0]


func _stick_for_link() -> Vector2:
	return Vector2(_link[2], 0) if _link_at >= 0 and _link.size() == 3 else Vector2.ZERO
