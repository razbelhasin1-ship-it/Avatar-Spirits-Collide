extends RefCounted
## Opponent that plays through the same input format as the player.
## It only sees the other fighter through a delayed snapshot, never the live input.

const Moves := preload("res://sim/moves.gd")
const Fighter := preload("res://sim/fighter.gd")

const LEVELS := {
	"easy": {"delay": 26, "defend": 0.35, "link": 0.15, "pace": 46},
	"normal": {"delay": 18, "defend": 0.60, "link": 0.55, "pace": 30},
	"hard": {"delay": 12, "defend": 0.82, "link": 0.90, "pace": 18},
}
## Personality: preferred range, how often it circles, and favourite openers.
const STYLES := {
	"juno": {"range": 1.7, "circle": 0.25, "openers": [["B", 1, 0], ["L", 1, 0], ["H", 2, 1], ["H", 3, 0], ["H", 1, -1]]},
	"corin": {"range": 2.8, "circle": 0.60, "openers": [["B", 0, 0], ["H", 0, -1], ["B", 0, -1], ["L", 0, 0], ["B", 3, 0], ["B", 1, 0]]},
}

var level: Dictionary
var style: Dictionary
var rng := RandomNumberGenerator.new()
var _seen: Array[Dictionary] = []
var _wait := 40
var _stick := Vector2.ZERO
var _guard := 0
var _crouch := false
var _answered := -1
var _link_at := -1
var _link: Array = []
var _tried_link := -1


func _init(fighter_id: String, difficulty: String, seed_value: int) -> void:
	level = LEVELS[difficulty]
	style = STYLES.get(fighter_id, STYLES["juno"])
	rng.seed = seed_value


func think(me: Fighter, opp: Fighter, tick: int) -> Dictionary:
	_seen.append({"state": opp.state, "move": opp.move_id, "mtick": opp.mtick, "gap": me.planar().distance_to(opp.planar()), "start": tick - opp.mtick})
	if _seen.size() > int(level.delay) + 1:
		_seen.pop_front()
	var seen: Dictionary = _seen[0]
	var gap := me.planar().distance_to(opp.planar())
	var events: Array = []
	if me.state == Fighter.State.ATTACK:
		_follow_up(me, opp, tick, events)
		return {"stick": _stick_for_link(), "events": events}
	_link_at = -1
	_defend(seen, tick, events)
	if _guard > 0:
		_guard -= 1
		return {"guard": true, "crouch": _crouch, "events": events}
	if me.meter >= 100.0 and not me.power_used and me.state == Fighter.State.NEUTRAL and rng.randf() < 0.02:
		events.append({"type": "state"})
	_wait -= 1
	if _wait <= 0 and events.is_empty():
		_wait = int(level.pace) + rng.randi_range(0, int(level.pace))
		_choose(gap, events)
	return {"stick": _stick, "events": events}


func _choose(gap: float, events: Array) -> void:
	var want := float(style.range)
	if gap < want + 0.9 and rng.randf() < 0.72:
		if gap < 1.05 and rng.randf() < 0.22:
			_stick = Vector2.ZERO
			events.append({"type": "throw"})
			return
		var pick: Array = style.openers[rng.randi() % style.openers.size()]
		_stick = Vector2(pick[2], 0)
		events.append({"type": "attack", "button": pick[0], "element": pick[1]})
	elif rng.randf() < float(style.circle):
		_stick = Vector2(0.2 if gap > want else -0.3, 1.0 if rng.randf() < 0.5 else -1.0)
	else:
		_stick = Vector2(1.0 if gap > want else -0.6, 0)


func _defend(seen: Dictionary, tick: int, events: Array) -> void:
	if int(seen.state) != Fighter.State.ATTACK or String(seen.move) == "" or int(seen.start) == _answered:
		return
	var m := Moves.get_move(String(seen.move))
	var threat := 7.0 if int(m.kind) == Moves.Kind.PROJECTILE else float(m.reach) + 0.6
	if int(seen.mtick) > int(m.startup) or float(seen.gap) > threat:
		return
	_answered = int(seen.start)
	if rng.randf() > float(level.defend):
		return
	if int(m.kind) != Moves.Kind.SWEEP and float(seen.gap) > 1.6 and rng.randf() < 0.45:
		events.append({"type": "sidestep", "dir": 1 if rng.randf() < 0.5 else -1})
		return
	_guard = 24
	_crouch = int(m.height) == Moves.Height.LOW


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
	return ["L", Moves.FIRE, 0]


func _stick_for_link() -> Vector2:
	return Vector2(_link[2], 0) if _link_at >= 0 and _link.size() == 3 else Vector2.ZERO
