extends SceneTree
## Renders the roster portraits from the real models: godot --path game -s res://tests/make_portraits.gd -- OUT_DIR [ids]

const Roster := preload("res://data/roster.gd")
const FighterView := preload("res://view/fighter_view.gd")
const Poses := preload("res://view/fighter_poses.gd")
const Showcase := preload("res://ui/showcase.gd")
const SIZE := Vector2i(288, 336)


func _initialize() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var ids: Array = args.slice(1) if args.size() > 1 else Array(Roster.ORDER)
	var port := SubViewport.new()
	port.size = SIZE
	port.own_world_3d = true
	port.transparent_bg = true
	port.msaa_3d = Viewport.MSAA_8X
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(port)
	Showcase.light(port, Vector3(-1.8, 3.0, 3.4))
	var cam := Camera3D.new()
	cam.fov = 24.0
	port.add_child(cam)
	for id: String in ids:
		var view := FighterView.new()
		port.add_child(view)
		view.setup((load("res://assets/fighters/%s.glb" % id) as PackedScene).instantiate(), Roster.spec(id))
		var pose := Poses.personal(int(Roster.ALL[id].native), id).duplicate()
		for i in 3:
			view.sway(0.016)
			view.apply_pose(pose)
			await process_frame
		var head := view.bone_position("head")
		var aim := head + Vector3(0.02, 0.0, 0.02)
		cam.look_at_from_position(aim + Vector3(-0.86, 0.06, 1.46), aim)
		for i in 3:
			await RenderingServer.frame_post_draw
		var image := port.get_texture().get_image()
		# The render is premultiplied; textures in the interface are not.
		for y in image.get_height():
			for x in image.get_width():
				var c := image.get_pixel(x, y)
				if c.a > 0.0 and c.a < 1.0:
					image.set_pixel(x, y, Color(minf(1.0, c.r / c.a), minf(1.0, c.g / c.a), minf(1.0, c.b / c.a), c.a))
		image.save_png("%s/%s.png" % [args[0], id])
		view.queue_free()
		print("portrait ", id)
	quit()
