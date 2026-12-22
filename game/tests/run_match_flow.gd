extends SceneTree
## Plays two whole matches AI against AI through the real match scene, with a rematch between them.
## godot --headless --fixed-fps 60 --path game -s res://tests/run_match_flow.gd

const Ai := preload("res://sim/ai.gd")

var game: Node3D
var pilot := Ai.new("juno", "hard", 5)
var last := -1
var begins := 0
var rounds := 0
var matches := 0
var ticks := 0
var peak_combo := 0
var powers := [0, 0]
var switches := [0, 0]
var bad := 0


func _initialize() -> void:
	game = (load("res://match.tscn") as PackedScene).instantiate()
	game.player_pattern = func(duel: RefCounted, _i: int) -> Dictionary: return pilot.think(duel.fighters[0], duel.fighters[1], duel.sim_tick)
	root.add_child(game)
	game.ticked.connect(_tick)


func _tick() -> void:
	ticks += 1
	for e: Dictionary in game.duel.events:
		if e.type == "power_start":
			powers[int(e.who)] += 1
		elif e.type == "switch":
			switches[int(e.who)] += 1
	for f in game.duel.fighters:
		peak_combo = maxi(peak_combo, f.combo_hits)
	if game.flow != last:
		if game.flow == game.Flow.FIGHT:
			begins += 1
			if game.duel.fighters[0].health != 1000.0 or game.duel.fighters[1].health != 1000.0 or not game.duel.projectiles.is_empty():
				bad += 1
		if last == game.Flow.FIGHT:
			rounds += 1
			print("round %d ended: health %d / %d, clock %d s, wins %s" % [rounds, game.duel.fighters[0].health, game.duel.fighters[1].health, game.duel.clock / 60, str(game.duel.wins)])
		last = game.flow
		if game.flow == game.Flow.OVER:
			matches += 1
			if matches == 1:
				_rematch.call_deferred()
			else:
				_finish(true)
	if ticks > 45000:
		_finish(false)


func _rematch() -> void:
	game.rematch()
	if game.duel.wins != [0, 0]:
		bad += 1


func _finish(complete: bool) -> void:
	var ok: bool = complete and bad == 0 and begins == rounds
	print("matches=%d rounds=%d start_cues=%d ticks=%d longest_combo=%d ultimates=%s switches=%s stale_state=%d %s" % [matches, rounds, begins, ticks, peak_combo, str(powers), str(switches), bad, "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)
