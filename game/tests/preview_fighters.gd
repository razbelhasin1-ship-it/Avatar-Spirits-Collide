extends SceneTree
## Renders turnarounds and faces: godot --path game -s res://tests/preview_fighters.gd -- OUT_DIR name...


func _initialize() -> void:
	_run()


func _load(name: String, glow: float) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file("res://assets/fighters/%s.glb" % name, state) != OK:
		push_error("cannot read " + name)
		quit(1)
	var node: Node3D = doc.generate_scene(state)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D"):
		for s in mi.mesh.get_surface_count():
			var mat := ShaderMaterial.new()
			if mi.mesh.surface_get_material(s).resource_name == "body":
				mat.shader = load("res://view/toon.gdshader")
				var line := ShaderMaterial.new()
				line.shader = load("res://view/outline.gdshader")
				mat.next_pass = line
			else:
				mat.shader = load("res://view/glow.gdshader")
				mat.set_shader_parameter("power", glow)
			mi.set_surface_override_material(s, mat)
	return node


## Poses only register once the skeleton is inside the scene tree.
func _lower_arms(node: Node3D) -> void:
	var sk: Skeleton3D = node.find_children("*", "Skeleton3D")[0]
	for side in ["l", "r"]:
		var b := sk.find_bone("upperarm_" + side)
		var rest := sk.get_bone_global_rest(b)
		var turn := Basis(Vector3.BACK, deg_to_rad(-58.0 if side == "l" else 58.0))
		var parent := sk.get_bone_global_rest(sk.get_bone_parent(b))
		sk.set_bone_pose_rotation(b, (parent.basis.inverse() * turn * rest.basis).get_rotation_quaternion())


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8fa3b5")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("aab4d0")
	env.environment.ambient_light_energy = 0.45
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 32, 0)
	sun.light_energy = 1.1
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	world.add_child(cam)
	var names := args.slice(1)
	var x := 0.0
	var faces: Array[Vector3] = []
	var models: Array[Node3D] = []
	for n in names:
		for yaw in [0.0, 90.0, 180.0]:
			var node := _load(n, 0.0)
			node.position.x = x
			node.rotation_degrees.y = yaw
			world.add_child(node)
			models.append(node)
			if yaw == 0.0:
				faces.append(Vector3(x, 1.63, 0))
			x += 1.05
	cam.size = maxf(2.05, x * 0.46)
	cam.position = Vector3((x - 1.05) * 0.5, 0.92, 6)
	await process_frame
	for model in models:
		_lower_arms(model)
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0] + "/turnaround.png")
	for i in names.size():
		cam.size = 0.42
		cam.look_at_from_position(faces[i] + Vector3(0.9, 0.05, 2.0), faces[i])
		for k in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/face_%s.png" % [args[0], names[i]])
	quit()
