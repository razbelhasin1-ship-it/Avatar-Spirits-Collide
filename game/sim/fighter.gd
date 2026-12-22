extends RefCounted
## State for one fighter inside the fixed-tick simulation. No rendering here.

enum State { NEUTRAL, GUARD, SIDESTEP, DASH, ATTACK, HITSTUN, BLOCKSTUN, AIRBORNE, AIR_RECOVER, KNOCKDOWN, RISE, THROWING, THROWN }

const MAX_HEALTH := 1000.0
const MAX_METER := 100.0

var index := 0
var id := ""
var native := 0
var element := 0
var pending_element := -1
var pos := Vector3.ZERO
var facing := Vector2.RIGHT
var vy := 0.0
var slide := Vector2.ZERO
var state: State = State.NEUTRAL
var t := 0
var health := MAX_HEALTH
var meter := 0.0
var power_ticks := 0
var power_used := false

var stick := Vector2.ZERO
var guard_held := false
var guard_fresh := false
var crouch_held := false
var crouching := false
var guard_ticks := 0
var side := 1
var buffer: Dictionary = {}
var buffer_age := 0

var move: Dictionary = {}
var move_id := ""
var mtick := 0
var contact_tick := -1
var contact_hit := false
var hits_done := 0
var pillar := Vector3.ZERO

var stun := 0
var hold_ticks := 0
var reel_ticks := 0
var reel_to := 1.35
var combo_hits := 0
var combo_moves: Dictionary = {}
var launches := 0
var held := false
var wall_used := false
var last_hit_element := -1


func _init(i: int, native_element: int) -> void:
	index = i
	native = native_element
	element = native_element


func reset_for_round(start: Vector3, face: Vector2) -> void:
	pos = start
	facing = face
	element = native
	vy = 0.0
	slide = Vector2.ZERO
	health = MAX_HEALTH
	meter = 0.0
	power_ticks = 0
	power_used = false
	last_hit_element = -1
	clear_input()
	end_combo()
	to_neutral()


func clear_input() -> void:
	buffer = {}
	buffer_age = 0
	pending_element = -1
	stick = Vector2.ZERO
	guard_held = false
	guard_fresh = false
	crouch_held = false


func to_neutral() -> void:
	set_state(State.NEUTRAL)
	move = {}
	move_id = ""
	contact_hit = false
	contact_tick = -1
	stun = 0
	hold_ticks = 0
	reel_ticks = 0


func set_state(next: State) -> void:
	state = next
	t = 0
	if next != State.GUARD and next != State.BLOCKSTUN:
		crouching = false


func end_combo() -> void:
	combo_hits = 0
	combo_moves = {}
	launches = 0
	held = false
	wall_used = false


func planar() -> Vector2:
	return Vector2(pos.x, pos.z)


func stick_dir() -> int:
	if absf(stick.x) < 0.5 or absf(stick.x) < absf(stick.y):
		return 0
	return 1 if stick.x > 0.0 else -1


func height() -> float:
	if state == State.AIRBORNE:
		return 1.4
	return 1.05 if crouching or _within("duck") else 1.7


## Extra clearance while a signature vaults. Low attacks pass underneath.
func lift() -> float:
	if not _within("hop"):
		return 0.0
	var w: Vector2i = move.hop
	return 0.62 * sin(PI * float(mtick - w.x) / float(w.y - w.x))


func _within(key: String) -> bool:
	if state != State.ATTACK or move.is_empty():
		return false
	var w: Vector2i = move[key]
	return w.y > 0 and mtick >= w.x and mtick <= w.y


func untouchable() -> bool:
	return state in [State.AIR_RECOVER, State.KNOCKDOWN, State.RISE, State.THROWN]


func in_combo() -> bool:
	return stun > 0 and state in [State.HITSTUN, State.AIRBORNE]


func link_open() -> bool:
	return state == State.ATTACK and contact_hit and mtick >= contact_tick + int(move.follow)
