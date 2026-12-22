extends SceneTree
## Renders a grid of poses for every fighter in one image.
## -- OUT_DIR stance|signature|enter|win|elements|alt|glow [fighter ...]
## alt: second colours from the front and back, then the first. glow: head and shoulders in the ultimate state.

const FighterView := preload("res://view/fighter_view.gd")
const Poses := preload("res://view/fighter_poses.gd")
const Roster := preload("res://data/roster.gd")

var out := ""
var mode := "stance"
var ids: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	mode = args[1]
	ids.assign(args.slice(2) if args.size() > 2 else Roster.ORDER)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8fa2b3")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("a8b4d0")
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	root.add_child(sun)
	_build.call_deferred()


func _frames(id: String) -> Array:
	var native := int(Roster.spec(id).native)
	var own := Poses.personal(native, id)
	match mode:
		"signature":
			var keys: Array = Poses.SIGNATURES[id]
			return keys.slice(0, 5).map(func(k: Array) -> Dictionary: return Poses.with(Poses.stance(native), k[1]))
		"enter":
			return (Poses.ENTRANCES[id] as Array).map(func(k: Array) -> Dictionary: return Poses.with(own, k[1]))
		"win":
			return (Poses.VICTORIES[id] as Array).map(func(k: Array) -> Dictionary: return Poses.with(Poses.with(own, Poses.EASY_FEET), k[1]))
		"alt", "glow":
			return [own, own, own]
		"elements":
			return [0, 1, 2, 3].map(func(e: int) -> Dictionary: return Poses.personal(e, id))
	return [own, Poses.with(own, Poses.GUARD), Poses.with(own, Poses.HIT_HIGH), Poses.with(own, Poses.CROUCH)]


func _build() -> void:
	var columns := 5 if ids.size() > 5 else ids.size()
	var x := 0.0
	var widest := 0.0
	for n in ids.size():
		var spec := Roster.spec(ids[n])
		var frames := _frames(ids[n])
		if n % columns == 0:
			x = 0.0
		for i in frames.size():
			var view := FighterView.new()
			root.add_child(view)
			spec = Roster.spec(ids[n]).duplicate()
			spec.alt = mode == "alt" and i < 2
			view.setup((load("res://assets/fighters/%s.glb" % ids[n]) as PackedScene).instantiate(), spec)
			view.position = Vector3(x, -2.35 * floorf(float(n) / columns), 0)
			view.rotation.y = 0.75
			view.guard_open = 1.0 if i > 0 else 0.0
			view._fan = view.guard_open
			view.apply_pose(frames[i])
			view.set_power(1.0 if mode in ["win", "glow"] else 0.0)
			if mode == "alt" and i == 1:
				view.rotation.y += PI
			if mode == "glow":
				view.rotation.y = [0.65, 1.25, -0.25][i]
			x += 0.95 if mode == "glow" else 1.45
		x += 0.35
		widest = maxf(widest, x)
	var rows := ceilf(float(ids.size()) / columns)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(rows * 2.4, (widest + 0.4) * root.size.y / root.size.x)
	cam.position = Vector3(widest * 0.5 - 0.9, 0.95 - (rows - 1.0) * 1.175, 12)
	if mode == "glow":
		cam.size = 2.85 * root.size.y / root.size.x
		cam.position = Vector3(0.95, 1.42 * float(Roster.spec(ids[0]).height), 12)
	root.add_child(cam)
	cam.make_current()
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/sheet_%s.png" % [out, mode])
	quit()
