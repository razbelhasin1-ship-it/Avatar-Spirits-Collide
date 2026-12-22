extends RefCounted
## Authored move data. Distances are metres, times are 60 Hz ticks.
## `link` is the usable follow-up window once `follow` ticks of follow-through end.

const AIR := 0
const WATER := 1
const EARTH := 2
const FIRE := 3
const ELEMENT_KEYS: Array[String] = ["air", "water", "earth", "fire"]
const COMMANDS: Array[String] = ["L", "L2", "RL", "H", "FH", "RH", "B", "FB", "RB", "BX"]

enum Height { HIGH, MID, LOW }
enum Kind { STRIKE, SWEEP, PROJECTILE, DEFLECT, BARRIER, PILLAR }

const DEFAULTS: Dictionary = {
	"name": "", "kind": Kind.STRIKE, "height": Height.MID,
	"startup": 12, "active": 3, "recovery": 18, "track": 6, "turn": 0.12,
	"reach": 1.6, "half": 0.22, "arc": 0.0, "lo": 0.5, "hi": 1.5,
	"damage": 40.0, "stun": 18, "blockstun": 12, "follow": 5, "link": 0,
	"push": 0.5, "block_push": 0.5, "launch": 0.0, "pull_to": 0.0, "hold": false,
	"knockdown": false, "advance": 0.0, "lateral": 0.0, "hitstop": 6,
	"speed": 0.0, "muzzle": 0.0, "life": 0, "hits": 1, "gap": 0, "chain": "", "lock": 0,
}

static var _table: Dictionary = {}


static func all() -> Dictionary:
	if _table.is_empty():
		_build()
	return _table


static func get_move(id: String) -> Dictionary:
	return all()[id]


## dir: 1 toward, -1 away, 0 neutral or depth.
static func resolve(element: int, button: String, dir: int, empowered: bool) -> String:
	var key := button
	if dir > 0 and button != "L":
		key = "F" + button
	elif dir < 0:
		key = "R" + button
	if key == "B" and empowered:
		key = "BX"
	return ELEMENT_KEYS[element] + "." + key


static func total_ticks(m: Dictionary) -> int:
	return int(m.startup) + (int(m.hits) - 1) * int(m.gap) + int(m.active) + int(m.recovery)


static func _add(element: int, cmd: String, title: String, props: Dictionary) -> void:
	var m: Dictionary = DEFAULTS.duplicate()
	m.merge(props, true)
	m["name"] = title
	m["element"] = element
	m["command"] = cmd
	_table[ELEMENT_KEYS[element] + "." + cmd] = m


static func _high(startup: int, reach: float, damage: float, chain: String) -> Dictionary:
	return {"height": Height.HIGH, "startup": startup, "reach": reach, "damage": damage,
		"lo": 1.2, "hi": 1.6, "recovery": 14, "stun": 18, "chain": chain, "hitstop": 4}


static func _low(startup: int, reach: float, damage: float) -> Dictionary:
	return {"height": Height.LOW, "startup": startup, "reach": reach, "damage": damage,
		"lo": 0.0, "hi": 0.35, "recovery": 24, "stun": 16, "blockstun": 9}


static func _sweep(startup: int, reach: float, arc: float, damage: float) -> Dictionary:
	return {"kind": Kind.SWEEP, "startup": startup, "active": 4, "reach": reach, "arc": arc,
		"damage": damage, "lo": 0.7, "hi": 1.2, "recovery": 26, "stun": 20, "blockstun": 13, "push": 0.9}


static func _launcher(startup: int, reach: float, damage: float, lift: float, link: int) -> Dictionary:
	return {"startup": startup, "reach": reach, "damage": damage, "launch": lift, "link": link,
		"follow": 6, "lo": 0.0, "hi": 1.2, "half": 0.3, "recovery": 32, "blockstun": 14, "push": 0.25, "hitstop": 8}


static func _build() -> void:
	# WATER: yield, draw in, return.
	_add(WATER, "L", "Cuff Lash", _high(10, 1.5, 30.0, "water.L2"))
	_add(WATER, "L2", "Backhand Return", {"startup": 12, "reach": 1.7, "damage": 40.0, "stun": 19})
	_add(WATER, "RL", "Ankle Wash", _low(15, 1.8, 45.0))
	_add(WATER, "H", "Folding Crest", {"startup": 20, "reach": 2.0, "damage": 85.0, "recovery": 27, "stun": 22, "blockstun": 15, "push": 1.2, "hitstop": 8})
	_add(WATER, "FH", "Frozen Lip", _launcher(19, 1.8, 70.0, 5.2, 32))
	_add(WATER, "RH", "Waist Whip", _sweep(22, 2.6, 150.0, 65.0))
	_add(WATER, "B", "Undertow", {"startup": 18, "active": 4, "recovery": 30, "reach": 4.4, "half": 0.18, "track": 8, "damage": 40.0, "pull_to": 1.35, "follow": 6, "link": 34, "lo": 0.6, "hi": 1.4})
	_add(WATER, "FB", "Rolling Breaker", {"kind": Kind.PROJECTILE, "startup": 24, "speed": 7.0, "muzzle": 0.9, "life": 55, "half": 0.5, "damage": 75.0, "recovery": 28, "stun": 22, "blockstun": 16, "push": 1.6, "lo": 0.0, "hi": 1.3})
	_add(WATER, "RB", "Guiding Palm", {"kind": Kind.DEFLECT, "startup": 4, "active": 12, "recovery": 26, "damage": 0.0, "follow": 4})
	_add(WATER, "BX", "Tsunami", {"kind": Kind.PROJECTILE, "startup": 30, "speed": 8.0, "muzzle": 1.0, "life": 75, "half": 1.3, "damage": 140.0, "recovery": 36, "stun": 28, "blockstun": 20, "push": 3.0, "block_push": 2.4, "lo": 0.0, "hi": 2.0, "knockdown": true, "hitstop": 10})
	# EARTH: settle, root, release.
	_add(EARTH, "L", "Stone Forearm", _high(12, 1.4, 38.0, "earth.L2"))
	_add(EARTH, "L2", "Rooted Palm", {"startup": 14, "reach": 1.6, "damage": 52.0, "stun": 20, "push": 0.9})
	_add(EARTH, "RL", "Low Seam", _low(20, 3.0, 55.0))
	_add(EARTH, "H", "Shoulder Slab", {"startup": 22, "reach": 2.4, "damage": 110.0, "recovery": 31, "stun": 24, "blockstun": 17, "push": 2.0, "hitstop": 10})
	_add(EARTH, "FH", "Rising Shelf", _launcher(18, 1.9, 80.0, 5.2, 34))
	_add(EARTH, "RH", "Curved Ridge", _sweep(26, 2.6, 140.0, 80.0))
	_add(EARTH, "B", "Driven Block", {"kind": Kind.PROJECTILE, "startup": 24, "speed": 13.0, "muzzle": 0.8, "life": 45, "half": 0.25, "damage": 90.0, "recovery": 27, "stun": 22, "blockstun": 16, "push": 1.6, "lo": 0.7, "hi": 1.3, "hitstop": 8})
	_add(EARTH, "FB", "Stone Shoulder", {"startup": 24, "reach": 1.5, "half": 0.32, "advance": 1.6, "damage": 100.0, "recovery": 31, "stun": 24, "blockstun": 16, "push": 1.8, "hitstop": 9})
	_add(EARTH, "RB", "Angled Wall", {"kind": Kind.BARRIER, "startup": 14, "active": 4, "recovery": 20, "life": 70, "damage": 0.0})
	_add(EARTH, "BX", "Earthquake", {"kind": Kind.PROJECTILE, "startup": 28, "speed": 9.0, "muzzle": 0.8, "life": 65, "half": 0.6, "damage": 140.0, "recovery": 38, "launch": 5.0, "follow": 6, "link": 26, "blockstun": 19, "lo": 0.0, "hi": 0.9, "hitstop": 10})
	# AIR: make space, turn the corner, redirect.
	_add(AIR, "L", "Open Palm", _high(9, 1.5, 25.0, "air.L2"))
	_add(AIR, "L2", "Turning Elbow", {"startup": 11, "reach": 1.5, "damage": 35.0, "stun": 18})
	_add(AIR, "RL", "Floor Spiral", _low(14, 1.7, 35.0))
	_add(AIR, "H", "Twin Repulse", {"startup": 18, "reach": 2.1, "damage": 70.0, "recovery": 27, "stun": 20, "blockstun": 14, "push": 3.0, "hitstop": 7})
	_add(AIR, "FH", "Rising Helix", _launcher(17, 1.7, 60.0, 5.5, 32))
	_add(AIR, "RH", "Wide Crescent", _sweep(20, 2.9, 200.0, 50.0))
	_add(AIR, "B", "Narrow Gust", {"kind": Kind.PROJECTILE, "startup": 12, "speed": 14.0, "muzzle": 1.6, "life": 45, "half": 0.16, "track": 5, "damage": 35.0, "recovery": 24, "stun": 16, "push": 2.4, "block_push": 1.0, "hold": true, "follow": 6, "link": 32, "lo": 0.7, "hi": 2.3})
	_add(AIR, "FB", "Cutting Current", {"startup": 18, "reach": 1.7, "advance": 1.2, "lateral": 0.7, "damage": 60.0, "recovery": 25, "stun": 20})
	_add(AIR, "RB", "Side Eddy", {"kind": Kind.SWEEP, "arc": 110.0, "startup": 14, "reach": 1.6, "lateral": 1.1, "damage": 40.0, "recovery": 22, "stun": 18})
	_add(AIR, "BX", "Hurricane", {"kind": Kind.PROJECTILE, "startup": 26, "speed": 4.5, "muzzle": 0.9, "life": 90, "half": 0.7, "damage": 130.0, "recovery": 35, "launch": 5.6, "follow": 6, "link": 26, "blockstun": 18, "lo": 0.0, "hi": 2.4, "hitstop": 9})
	# FIRE: breathe, accelerate, recover.
	_add(FIRE, "L", "Spark Jab", _high(9, 1.5, 34.0, "fire.L2"))
	_add(FIRE, "L2", "Flash Cross", {"startup": 11, "reach": 1.7, "damage": 46.0, "stun": 19})
	_add(FIRE, "RL", "Heel Flare", _low(15, 1.8, 45.0))
	_add(FIRE, "H", "Bright Roundhouse", {"height": Height.HIGH, "startup": 16, "reach": 2.1, "half": 0.3, "damage": 95.0, "recovery": 29, "stun": 24, "blockstun": 15, "push": 3.5, "knockdown": true, "lo": 1.1, "hi": 2.0, "hitstop": 9})
	_add(FIRE, "FH", "Climbing Flame", _launcher(17, 1.8, 80.0, 5.4, 32))
	_add(FIRE, "RH", "Spinning Crescent", _sweep(21, 2.3, 220.0, 70.0))
	_add(FIRE, "B", "Straight Blast", {"kind": Kind.PROJECTILE, "startup": 14, "speed": 17.0, "muzzle": 1.0, "life": 40, "half": 0.16, "track": 5, "damage": 60.0, "recovery": 25, "stun": 18, "push": 1.2, "lo": 0.9, "hi": 1.4})
	_add(FIRE, "FB", "Palm Volley", {"startup": 16, "hits": 3, "gap": 9, "active": 3, "reach": 1.6, "advance": 1.3, "damage": 32.0, "recovery": 30, "stun": 16, "push": 0.45})
	_add(FIRE, "RB", "Counter Flare", {"startup": 13, "reach": 2.0, "advance": -0.6, "damage": 50.0, "recovery": 27, "stun": 19})
	_add(FIRE, "BX", "Fire Tornado", {"kind": Kind.PILLAR, "startup": 36, "active": 10, "lock": 14, "half": 0.8, "damage": 150.0, "recovery": 38, "launch": 5.4, "follow": 6, "link": 24, "blockstun": 18, "lo": 0.0, "hi": 3.0, "hitstop": 10})
