extends SceneTree
## Renders each court from a few camera yaws with the real duel framing, and reports load time and draw cost.
## -- OUT_DIR SIZE arena[,arena...] [yaw,yaw...]

const Arenas := preload("res://data/arenas.gd")
const FighterView := preload("res://view/fighter_view.gd")
const Poses := preload("res://view/fighter_poses.gd")
const Roster := preload("res://data/roster.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var yaws: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray(["0", "90", "180", "270"])
	var cam := Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	cam.make_current()
	var pair: Array[Node3D] = []
	for i in 2:
		var id: String = ["mirelle", "hesta"][i]
		var view := FighterView.new()
		root.add_child(view)
		view.setup((load("res://assets/fighters/%s.glb" % id) as PackedScene).instantiate(), Roster.spec(id))
		view.position.x = -1.5 + 3.0 * i
		view.rotation.y = PI / 2 if i == 0 else -PI / 2
		view.apply_pose(Poses.personal(int(Roster.spec(id).native), id))
		pair.append(view)
	for id in args[1].split(","):
		var began := Time.get_ticks_usec()
		var arena: Node3D = (load(Arenas.ALL[id].script) as GDScript).new()
		root.add_child(arena)
		arena.setup(Arenas.outline(id))
		var built := (Time.get_ticks_usec() - began) / 1000.0
		for y in yaws:
			var a := deg_to_rad(float(y))
			var out := Vector3(sin(a), 0, cos(a))
			for i in 2:
				pair[i].position = Vector3(cos(a), 0, -sin(a)) * (-1.5 + 3.0 * i)
				pair[i].rotation.y = a + (PI / 2 if i == 0 else -PI / 2)
			cam.h_offset = 0.35
			cam.v_offset = -0.38
			cam.look_at_from_position(Vector3(0, 0.98, 0) + out * 6.45 + Vector3(0, 1.39, 0), Vector3(0, 0.98, 0))
			arena.look(Vector3(0, 0.98, 0))
			for k in 5:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/arena_%s_%s.png" % [args[0], id, y])
		print("ARENA %s build_ms=%.0f draws=%d prims=%d" % [id, built, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		arena.free()
	quit()
