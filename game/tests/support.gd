extends SceneTree
## Shared helpers for the headless suites: checks, set-up duels and scripted inputs.

const Moves := preload("res://sim/moves.gd")
const Fighter := preload("res://sim/fighter.gd")
const Duel := preload("res://sim/duel.gd")
const Roster := preload("res://data/roster.gd")

var checks := 0
var failures := 0


func ok(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("FAIL ", label)


func finish(name: String) -> void:
	print("%s checks=%d failures=%d" % [name, checks, failures])
	quit(1 if failures > 0 else 0)


## Two named fighters `gap` metres apart, already fighting.
func pair(gap: float, a := "juno", b := "corin", deg := 0.0) -> Duel:
	var d := Duel.new(int(Roster.ALL[a].native), int(Roster.ALL[b].native), a, b)
	var dir := Vector2.RIGHT.rotated(deg_to_rad(deg))
	for i in 2:
		var p := dir * gap * (-0.5 if i == 0 else 0.5)
		d.fighters[i].pos = Vector3(p.x, 0, p.y)
		d.fighters[i].facing = dir if i == 0 else -dir
	d.begin_fight()
	return d


func atk(button: String, element := -1, dir := 0) -> Dictionary:
	return {"stick": Vector2(dir, 0), "events": [{"type": "attack", "button": button, "element": element}]}


func contacts(d: Duel, who := -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in d.events:
		if e.type == "contact" and (who < 0 or int(e.who) == who):
			out.append(e)
	return out


func events_of(d: Duel, type: String) -> Array[Dictionary]:
	return d.events.filter(func(e: Dictionary) -> bool: return e.type == type)


func gap_of(d: Duel) -> float:
	return d.fighters[0].planar().distance_to(d.fighters[1].planar())


## Runs scripted inputs. `first` and `second` map an unfrozen tick to an input; a Callable is asked every tick instead.
## Returns every contact as {t, who, move, outcome, gap}.
func play(d: Duel, first: Variant, second: Variant, ticks: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var start := d.sim_tick
	var used := [{}, {}]
	for i in ticks * 3:
		var t := d.sim_tick - start
		if t >= ticks or d.phase != Duel.Phase.FIGHT:
			break
		var inputs: Array = []
		for s in 2:
			var script: Variant = [first, second][s]
			if script is Callable:
				inputs.append(script.call(t))
			else:
				var now: Dictionary = {}
				if (script as Dictionary).has(t) and not used[s].has(t):
					now = script[t]
					used[s][t] = true
				inputs.append(now)
		d.step(inputs)
		for c in contacts(d):
			out.append({"t": d.sim_tick - start, "who": int(c.who), "move": String(c.move), "outcome": String(c.outcome), "gap": gap_of(d)})
	return out


## Presses `list` one by one, each `delay` ticks after the hit before it allows a follow-up.
## The other side guards as soon as it can, so only a real combo keeps hitting.
## list: [button, element, dir]. Returns the contacts of side 0.
func chain(d: Duel, list: Array, delay := 0, limit := 200) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := d.fighters[0]
	var next := 0
	var waited := 0
	for i in limit:
		var mine := {}
		if next < list.size() and d.freeze == 0 and f.state == Fighter.State.ATTACK and f.contact_hit and f.mtick + 1 >= f.contact_tick + int(f.move.follow):
			if waited >= delay:
				mine = atk(list[next][0], list[next][1], list[next][2])
				next += 1
				waited = 0
			else:
				waited += 1
		d.step([mine, {"guard": true}])
		for c in contacts(d, 0):
			out.append({"move": String(c.move), "outcome": String(c.outcome), "hits": d.fighters[1].combo_hits, "gap": gap_of(d)})
	return out
