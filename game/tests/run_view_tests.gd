extends "res://tests/support.gd"
## Presentation checks on the real models, effects and match scene.
## godot --headless --fixed-fps 60 --path game -s res://tests/run_view_tests.gd -- forms|changes|stress
## ... -- load COURT [COURT...]   builds every pair of fighters in those courts and starts the fight

const Arenas := preload("res://data/arenas.gd")
const Settings := preload("res://data/settings.gd")
const Poses := preload("res://view/fighter_poses.gd")
const FighterView := preload("res://view/fighter_view.gd")
const Animator := preload("res://view/fighter_animator.gd")
const ORBIT := ["ikaro", "mirelle", "corin"]
const PLAIN := ["nerin", "oriel", "castor", "bram", "hesta", "aldous", "juno"]
const MARKED := ["oriel", "mirelle", "corin"]
const WATCHED: Array[String] = ["hips", "head", "hand_l", "hand_r", "foot_l", "foot_r"]

var _models: Array = []


func _initialize() -> void:
	Settings.path = "user://view_tests_%d.cfg" % OS.get_process_id()
	for id in Roster.ORDER:
		_models.append(load("res://assets/fighters/%s.glb" % id))
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var part := args[0] if args.size() > 0 else "forms"
	match part:
		"forms": await _forms()
		"changes": await _changes()
		"stress": await _stress()
		"load": await _load(args.slice(1))
	finish("view " + " ".join(args))


func _match(a: String, b: String, court := "rink") -> Node3D:
	var game: Node3D = (load("res://match.tscn") as PackedScene).instantiate()
	game.ids.assign([a, b])
	game.arena_id = court
	game.player_pattern = func(_d: Duel, _i: int) -> Dictionary: return {}
	game.cpu_pattern = game.player_pattern
	return game


## Jumps over the opening, straight to the start cue.
func _start(game: Node3D) -> void:
	while game.flow == game.Flow.INTRO:
		game.flow_ticks = maxi(game.flow_ticks, game.intro_length - 2)
		await physics_frame


func _wait(ticks: int) -> void:
	for i in ticks:
		await physics_frame
	await process_frame


func _strands_out(game: Node3D) -> int:
	return game.effects._live.size() + game.effects._shots.size() + game.effects._walls.size()


# ---------------------------------------------------------------- the ultimate forms

func _surfaces(view: FighterView, mat: Material) -> int:
	var n := 0
	for mi: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh:
			for s in mi.mesh.get_surface_count():
				if mi.get_surface_override_material(s) == mat:
					n += 1
	return n


func _lit(mat: ShaderMaterial) -> bool:
	var v: Variant = mat.get_shader_parameter("power")
	return v != null and float(v) > 0.99


func _forms() -> void:
	ok(ORBIT.size() + PLAIN.size() == 10 and Roster.ORDER.size() == 10, "ten Wardens")
	var orbit: Array = Array(Roster.ORDER).filter(func(id: String) -> bool: return Roster.ALL[id].orrery)
	var marked: Array = Array(Roster.ORDER).filter(func(id: String) -> bool: return Roster.ALL[id].marks)
	orbit.sort()
	marked.sort()
	ok(orbit == ["corin", "ikaro", "mirelle"], "exactly three Orrery Forms, got %s" % [orbit])
	ok(marked == ["corin", "mirelle", "oriel"], "exactly three glowing markings, got %s" % [marked])
	for id in Roster.ORDER:
		ok((int(Roster.ALL[id].native) == Moves.AIR) == (id in MARKED), id + ": markings belong to the native Air fighters")
	for pair_index in 5:
		var who := [Roster.ORDER[pair_index * 2], Roster.ORDER[pair_index * 2 + 1]]
		var game := _match(who[0], who[1])
		root.add_child(game)
		await _start(game)
		await _wait(3)
		for i in 2:
			var v: FighterView = game.views[i]
			ok(_surfaces(v, v.eye_material) >= 1, who[i] + ": the model has eyes that can light up")
			ok((_surfaces(v, v.mark_material) >= 1) == (who[i] in MARKED), who[i] + ": has a marking surface only if it should")
			ok(not _lit(v.eye_material) and (game.effects._halo[i] as Dictionary).is_empty(), who[i] + ": calm before the state")
			game.duel.fighters[i].meter = Fighter.MAX_METER
		# One after the other, so each has the state while the other does not, then both.
		var step := [0]
		game.player_pattern = func(_d: Duel, _i: int) -> Dictionary: return {"events": [{"type": "state"}]} if step[0] == 1 else {"events": [{"type": "switch", "element": step[0] - 10}]} if step[0] >= 10 else {}
		game.cpu_pattern = func(_d: Duel, _i: int) -> Dictionary: return {"events": [{"type": "state"}]} if step[0] == 2 else {"events": [{"type": "switch", "element": step[0] - 10}]} if step[0] >= 10 else {}
		step[0] = 1
		await _wait(2)
		step[0] = 0
		await _wait(40)
		ok(_lit(game.views[0].eye_material) and not _lit(game.views[1].eye_material), "%s: only the one in the state has white eyes" % who[0])
		step[0] = 2
		await _wait(2)
		step[0] = 0
		await _wait(40)
		for element in 4:
			step[0] = 10 + element
			await _wait(2)
			step[0] = 0
			await _wait(8)
			for i in 2:
				var f: Fighter = game.duel.fighters[i]
				var h: Dictionary = game.effects._halo[i]
				ok(f.element == element and f.power_ticks > 0, "%s: switches to %s inside the state" % [who[i], Moves.ELEMENT_KEYS[element]])
				ok(_lit(game.views[i].eye_material), "%s: eyes stay white in %s" % [who[i], Moves.ELEMENT_KEYS[element]])
				ok(_lit(game.views[i].mark_material), "%s: any markings stay lit in %s" % [who[i], Moves.ELEMENT_KEYS[element]])
				if who[i] in ORBIT:
					ok((h.air as Array).size() == 3 and (h.water as Array).size() == 2 and (h.fire as Array).size() == 3 and h.rocks != null and h.ice != null and (h.wisps as Array).is_empty(), who[i] + ": four orbiting layers")
				else:
					ok((h.air as Array).is_empty() and (h.water as Array).is_empty() and (h.fire as Array).is_empty() and h.rocks == null and h.ice == null, who[i] + ": nothing orbits")
		# The rocks really go round, each turning by itself, and tilted.
		for i in 2:
			# Without a display the engine keeps no rock positions, so this one needs a drawn run.
			if who[i] in ORBIT and DisplayServer.get_name() != "headless":
				var rocks: MultiMesh = (game.effects._halo[i].rocks as MultiMeshInstance3D).multimesh
				var before: Array[Transform3D] = []
				for k in rocks.instance_count:
					before.append(rocks.get_instance_transform(k))
				await _wait(12)
				var travelled := 99.0
				var turned := 99.0
				var low := 99.0
				var high := -99.0
				for k in rocks.instance_count:
					var now := rocks.get_instance_transform(k)
					travelled = minf(travelled, now.origin.distance_to(before[k].origin))
					turned = minf(turned, now.basis.orthonormalized().get_rotation_quaternion().angle_to(before[k].basis.orthonormalized().get_rotation_quaternion()))
					low = minf(low, now.origin.y)
					high = maxf(high, now.origin.y)
				ok(travelled > 0.10 and turned > 0.05 and high - low > 0.7, "%s: rocks travel, spin and tilt (%.2f m, %.2f rad, %.2f m high)" % [who[i], travelled, turned, high - low])
		var health := [game.duel.fighters[0].health, game.duel.fighters[1].health]
		for f: Fighter in game.duel.fighters:
			f.pos = Vector3(-0.4 if f.index == 0 else 0.4, 0, 0)
		await _wait(60)
		ok(health == [game.duel.fighters[0].health, game.duel.fighters[1].health], "%s and %s: standing inside the layers does no damage" % who)
		while game.duel.fighters[1].power_ticks > 0:
			game.duel.fighters[0].power_ticks = mini(game.duel.fighters[0].power_ticks, 3)
			game.duel.fighters[1].power_ticks = mini(game.duel.fighters[1].power_ticks, 5)
			await _wait(1)
		await _wait(3)
		for i in 2:
			ok(not _lit(game.views[i].eye_material) and not _lit(game.views[i].mark_material) and (game.effects._halo[i] as Dictionary).is_empty(), who[i] + ": everything goes out when the time is up")
			ok(game.duel.fighters[i].power_used, who[i] + ": spent for this round")
		game.queue_free()
		await process_frame


# ---------------------------------------------------------------- twelve changes of element

func _body(v: FighterView) -> PackedVector3Array:
	var out := PackedVector3Array()
	for b in WATCHED:
		out.append(v.bone_position(b) - v.global_position)
	return out


func _apart(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var worst := 0.0
	for i in a.size():
		worst = maxf(worst, a[i].distance_to(b[i]))
	return worst


## How far a pose is from every pose on the straight way between two others.
func _off_line(p: PackedVector3Array, a: PackedVector3Array, b: PackedVector3Array) -> float:
	var best := 99.0
	for k in 11:
		var mid := PackedVector3Array()
		for i in a.size():
			mid.append(a[i].lerp(b[i], k / 10.0))
		best = minf(best, _apart(p, mid))
	return best


func _changes() -> void:
	const STEP := 1.0 / 60.0
	for id in Roster.ORDER:
		var spec := Roster.spec(id)
		var v := FighterView.new()
		root.add_child(v)
		v.setup((load("res://assets/fighters/%s.glb" % id) as PackedScene).instantiate(), spec)
		var paths: Array = []
		var names: Array[String] = []
		var stances: Array[PackedVector3Array] = []
		for element in 4:
			v.apply_pose(Poses.personal(element, id))
			stances.append(_body(v))
		for a in 4:
			for b in range(a + 1, 4):
				ok(_apart(stances[a], stances[b]) > 0.10, "%s: %s and %s stand differently" % [id, Moves.ELEMENT_KEYS[a], Moves.ELEMENT_KEYS[b]])
		for start in 4:
			for to in 4:
				if start == to:
					continue
				var tag := "%s %s to %s" % [id, Moves.ELEMENT_KEYS[start], Moves.ELEMENT_KEYS[to]]
				var d := pair(3.2, id, "juno" if id != "juno" else "corin")
				var f := d.fighters[0]
				f.element = start
				var anim := Animator.new(id)
				for i in 50:
					d.step([{}, {}])
					anim.update(f, v, STEP, 0.0, d.sim_tick)
				var last := _body(v)
				var fastest := 0.0
				var bend := 0.0
				var path: Array[PackedVector3Array] = []
				var settled := -1
				var stood := f.pos
				d.step([{"events": [{"type": "switch", "element": to}]}, {}])
				ok(f.element == to, tag + ": legal at once")
				for i in 60:
					anim.update(f, v, STEP, 0.0, d.sim_tick)
					var now := _body(v)
					fastest = maxf(fastest, _apart(now, last))
					bend = maxf(bend, _off_line(now, stances[start], stances[to]))
					path.append(now)
					if settled < 0 and i > 12 and _apart(now, stances[to]) < 0.05:
						settled = i
					elif _apart(now, stances[to]) >= 0.05:
						settled = -1
					last = now
					d.step([{}, {}])
				ok(fastest < 0.16, "%s: no popping (fastest joint %.3f m in a frame)" % [tag, fastest])
				ok(bend > 0.05, "%s: an authored gesture, not a plain fade (%.3f m)" % [tag, bend])
				ok(settled >= 0 and settled < 40, "%s: settles in the new stance (after %d frames)" % [tag, settled])
				ok(f.pos == stood, tag + ": feet stay where they were")
				paths.append(path)
				names.append(tag)
		var closest := 99.0
		var twins := ""
		for a in 12:
			for b in range(a + 1, 12):
				var gap := 0.0
				for i in 24:
					gap = maxf(gap, _apart(paths[a][i], paths[b][i]))
				if gap < closest:
					closest = gap
					twins = names[a] + " and " + names[b]
		ok(closest > 0.12, "%s: all twelve changes look different (closest %.3f m: %s)" % [id, closest, twins])
		v.queue_free()
		await process_frame


# ---------------------------------------------------------------- both orbit forms at full noise

func _stress() -> void:
	await process_frame
	var base_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var fx := preload("res://view/effects.gd").new()
	var puff := fx._cloud_emitter()
	ok(((puff.mesh as QuadMesh).material as BaseMaterial3D).billboard_keep_scale, "waiting dust puffs stay invisible")
	fx.free()
	for who: Array in [["ikaro", "mirelle"], ["corin", "corin"]]:
		var game := _match(who[0], who[1], "foundry")
		root.add_child(game)
		await _start(game)
		var order := [0]
		# Each side throws all four empowered techniques, overlapping, again and again.
		var press := func(d: Duel, i: int) -> Dictionary:
			var f := d.fighters[i]
			f.health = Fighter.MAX_HEALTH
			if f.power_ticks == 0:
				f.power_used = false
				f.meter = Fighter.MAX_METER
				return {"events": [{"type": "state"}]}
			if f.state == Fighter.State.NEUTRAL:
				order[0] += 1
				return atk("B", (order[0] + i * 2) % 4)
			return {}
		game.player_pattern = press
		game.cpu_pattern = press
		var most_nodes := 0
		var first_most := 0
		var most_live := 0
		var seen := {}
		var began := Time.get_ticks_usec()
		var frames := 0
		for i in 1500:
			await physics_frame
			frames += 1
			game.duel.clock = 3000
			for e: Dictionary in game.duel.events:
				if e.type == "start":
					seen[e.move] = true
			most_nodes = maxi(most_nodes, game.effects.get_child_count())
			most_live = maxi(most_live, _strands_out(game))
			if i == 750:
				first_most = most_nodes
		var each := (Time.get_ticks_usec() - began) / 1000.0 / frames
		print("%s: %d effect nodes at most, %d running at once, %.2f ms a frame" % [who, most_nodes, most_live, each])
		ok(["air.BX", "water.BX", "earth.BX", "fire.BX"].all(func(m: String) -> bool: return seen.has(m)), "%s: all four enhanced techniques were used" % [who])
		ok(most_nodes <= first_most + 6, "%s: effects are reused, not piled up (%d, then %d)" % [who, first_most, most_nodes])
		ok(most_nodes < 260, "%s: bounded number of effect nodes (%d)" % [who, most_nodes])
		ok(not (game.effects._halo[0] as Dictionary).is_empty() and not (game.effects._halo[1] as Dictionary).is_empty(), "%s: both orbits are up together" % [who])
		# A knockout in the middle of it.
		game.player_pattern = func(_d: Duel, _i: int) -> Dictionary: return {}
		game.cpu_pattern = game.player_pattern
		for i in 2:
			game.duel.fighters[i].power_ticks = 200
		game.duel.fighters[1].health = 0.0
		await _wait(4)
		ok(game.flow == game.Flow.BREAK, "%s: the round ends" % [who])
		for i in 2:
			ok((game.effects._halo[i] as Dictionary).is_empty() and not _lit(game.views[i].eye_material), "%s: a knockout puts out both forms" % [who])
		await _wait(70)
		ok(game.duel.freeze == 0 and float(game.views[1].body_material.get_shader_parameter("flash")) < 0.01, "%s: the last hit does not stay frozen or bleached" % [who])
		ok(game.duel.fighters[0].state == Fighter.State.NEUTRAL and game.duel.fighters[1].state != Fighter.State.ATTACK and game.duel.projectiles.is_empty(), "%s: the winner finishes the move and stands" % [who])
		while game.flow == game.Flow.BREAK:
			await physics_frame
		await _wait(1)
		ok(_strands_out(game) == 0 and game.duel.projectiles.is_empty() and game.duel.barriers.is_empty(), "%s: the next round starts with a clean floor (%d left)" % [who, _strands_out(game)])
		ok(game.duel.fighters[0].meter == 0.0 and not game.duel.fighters[0].power_used, "%s: and an empty ring" % [who])
		# Again, but leaving through a rematch.
		await _start(game)
		for i in 2:
			game.duel.fighters[i].meter = Fighter.MAX_METER
		game.player_pattern = press
		game.cpu_pattern = press
		await _wait(120)
		ok(not (game.effects._halo[0] as Dictionary).is_empty(), "%s: the state is on before the rematch" % [who])
		game.rematch()
		await _wait(1)
		ok(_strands_out(game) == 0 and (game.effects._halo[0] as Dictionary).is_empty() and (game.effects._halo[1] as Dictionary).is_empty(), "%s: a rematch clears everything" % [who])
		# And leaving the match altogether with everything running.
		await _start(game)
		await _wait(150)
		game.queue_free()
		await process_frame
		await process_frame
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		ok(nodes == base_nodes and orphans == 0, "%s: leaving frees every node (%d against %d, %d orphans)" % [who, nodes, base_nodes, orphans])


# ---------------------------------------------------------------- 10 x 10 x 8

func _load(courts: Array) -> void:
	var done := 0
	var base_nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for court: String in courts:
		var shape := Arenas.outline(court)
		for a in Roster.ORDER:
			for b in Roster.ORDER:
				var tag := "%s against %s at %s: " % [a, b, court]
				var game := _match(a, b, court)
				root.add_child(game)
				await process_frame
				await process_frame
				var good := true
				for i in 2:
					var v: FighterView = game.views[i]
					var f: Fighter = game.duel.fighters[i]
					var id: String = [a, b][i]
					good = good and v.skeleton != null and v.skeleton.get_bone_count() >= 27 and v.visible
					good = good and f.id == id and f.element == int(Roster.ALL[id].native) and f.health == Fighter.MAX_HEALTH
					good = good and v.position.distance_to(f.pos) < 0.02 and f.pos.y == 0.0 and Geometry2D.is_point_in_polygon(f.planar(), shape)
					good = good and (float(v.body_material.get_shader_parameter("swap")) > 0.5) == (i == 1 and a == b)
					good = good and (v.weapon != "") == (String(Roster.ALL[id].weapon) != "")
				ok(good, tag + "both stand on the floor with their own model, stance and colours")
				ok(absf(gap_of(game.duel) - 3.2) < 0.01 and game.arena.get_child_count() > 6 and game.camera.current, tag + "court, camera and starting distance")
				await _start(game)
				ok(game.flow == game.Flow.FIGHT and game.duel.phase == Duel.Phase.FIGHT, tag + "the fight starts")
				var walk := func(_d: Duel, _i: int) -> Dictionary: return {"stick": Vector2(1, 0)}
				game.player_pattern = walk
				game.cpu_pattern = walk
				await _wait(12)
				ok(gap_of(game.duel) < 3.0 and gap_of(game.duel) > 1.5, tag + "both can move (%.2f m apart)" % gap_of(game.duel))
				game.queue_free()
				await process_frame
				done += 1
	ok(done == 100 * courts.size(), "%d combinations" % done)
	ok(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) == base_nodes and int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "nothing is left behind")
	print("%d combinations loaded and started" % done)
