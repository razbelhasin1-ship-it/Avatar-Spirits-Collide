extends SceneTree
## Effects-off pose sheet: godot --path game -s res://tests/preview_poses.gd -- OUT.png [commands...]

const FighterView := preload("res://view/fighter_view.gd")
const Poses := preload("res://view/fighter_poses.gd")
const Moves := preload("res://sim/moves.gd")


func _initialize() -> void:
	_run()


func _model(name: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file("res://assets/fighters/%s.glb" % name, state) != OK:
		push_error("cannot read " + name)
	return doc.generate_scene(state)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var commands: Array = args.slice(1) if args.size() > 1 else ["stance", "L", "H", "FH", "RH", "B"]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9fb0bf")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("aab4d0")
	env.environment.ambient_light_energy = 0.45
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 20, 0)
	sun.light_energy = 1.1
	world.add_child(sun)
	await process_frame
	var worst := 0.0
	for e in 4:
		for c in commands.size():
			var view := FighterView.new()
			world.add_child(view)
			view.setup(_model("corin" if e in [Moves.AIR, Moves.FIRE] else "juno"))
			view.position = Vector3(c * 1.75, -e * 2.25, 0)
			view.rotation.y = deg_to_rad(68)
			var pose := Poses.stance(e)
			if commands[c] != "stance":
				var id: String = Moves.ELEMENT_KEYS[e] + "." + commands[c]
				pose = Poses.sample(id, float(Moves.get_move(id).startup), pose)
			view.apply_pose(pose)
			for f: String in ["l", "r"]:
				if (pose["f" + f] as Vector3).y == 0.0:
					worst = maxf(worst, absf(view.to_local(view.bone_position("foot_" + f)).y - 0.09))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 9.2
	cam.far = 40
	world.add_child(cam)
	cam.look_at_from_position(Vector3((commands.size() - 1) * 0.875, -1.9, 12), Vector3((commands.size() - 1) * 0.875, -2.45, 0))
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0])
	print("planted feet off the ground by at most %.4f m" % worst)
	quit()
