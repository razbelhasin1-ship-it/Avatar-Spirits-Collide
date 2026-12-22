extends SceneTree
## Walks through every page with real touch events and checks what each one leads to.
## godot --headless --fixed-fps 60 --path game -s res://tests/run_app_flow.gd [-- OUT_DIR [menus|fight|after]]
## With OUT_DIR (and a display) it also saves a picture of each page.

const Settings := preload("res://data/settings.gd")
const Roster := preload("res://data/roster.gd")
const Arenas := preload("res://data/arenas.gd")
const Main := preload("res://main.gd")

var app: Main
var out := ""
var part := "all"
var checks := 0
var failures := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else ""
	part = args[1] if args.size() > 1 else "all"
	# Never touch the player's own settings.
	Settings.path = "user://test_settings_%s.cfg" % part
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	root.disable_3d = out != ""
	app = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(app)
	_walk()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", what)


func wait(seconds: float) -> void:
	await create_timer(seconds, true).timeout


func until(test: Callable, limit := 12.0) -> bool:
	for i in int(limit * 60.0):
		if test.call():
			return true
		await process_frame
	return false


## The fight's 3D view stays off between pictures, which keeps a software-rendered run short.
func snap(name: String, frames := 2) -> void:
	if out == "":
		return
	root.disable_3d = false
	for i in frames:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	root.disable_3d = true


func tap_at(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = root.get_final_transform() * at
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
		await process_frame


## Finds the visible, topmost control with that name and taps its middle.
func tap(name: String) -> void:
	var top: Control = app.over if app.over else app.sheet if app.sheet else app.screen
	var b := top.find_child(name, true, false) as Control if top else null
	check(b != null and b.is_visible_in_tree(), "control '%s' is on screen" % name)
	if b == null:
		return
	var r := b.get_global_rect()
	check(root.get_visible_rect().encloses(r.grow(-2)), "'%s' fits on the screen: %s" % [name, r])
	if b is Button:
		check(r.size.x >= 88.0 and r.size.y >= 88.0, "'%s' is finger-sized: %s" % [name, r.size])
	await tap_at(r.get_center())


func _walk() -> void:
	await wait(0.4)
	check(app.where == Main.At.TITLE, "starts on the title")
	if part in ["all", "menus"]:
		await _menus()
	if part in ["all", "fight"]:
		await _fight()
	if part in ["all", "after"]:
		await _after()
	app.go(Main.At.TITLE)
	await wait(0.3)
	print("app flow checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _menus() -> void:
	await snap("a1_title")
	await tap("settings")
	check(app.over != null, "settings opens")
	await wait(0.2)
	await snap("a2_settings")
	var before := bool(Settings.read("haptics"))
	await tap("haptics")
	check(bool(Settings.read("haptics")) != before, "a toggle changes its setting")
	var size: HSlider = app.over.find_child("control_size", true, false)
	size.value = 1.3
	await process_frame
	await snap("a3_settings_large")
	size.value = 1.0
	size.drag_ended.emit(true)
	Settings.load_all()
	check(bool(Settings.read("haptics")) != before, "settings survive a reload")
	await tap("back")
	check(app.over == null and app.where == Main.At.TITLE, "settings goes back to the title")
	await tap("fight")
	await wait(0.4)
	check(app.where == Main.At.FIGHTER, "Fight opens the roster")
	check(app.screen._tiles.size() == 10, "ten portraits")
	for id in ["mirelle", "hesta", "oriel"]:
		await tap(id)
		await wait(0.35)
		check(app.screen.picked == id and app.screen.stand.duel.fighters[0].id == id, "portrait shows %s" % id)
		await snap("b_%s" % id)
	await tap("demo")
	await wait(3.4)
	await snap("b_demo1")
	check(app.screen.stand.clock > 60, "the movement demo runs")
	await wait(6.4)
	await snap("b_demo2")
	await tap("choose")
	await wait(0.4)
	check(app.where == Main.At.RIVAL and app.fighter == "oriel", "the fighter is kept")
	check(app.screen._tiles.size() == 11, "ten opponents and Random")
	await tap("oriel")
	await wait(0.3)
	await snap("c_mirror")
	await tap("hard")
	check(String(Settings.read("difficulty")) == "hard", "difficulty is stored")
	await tap("bram")
	await wait(0.3)
	await snap("c_rival")
	await tap("random")
	await wait(0.2)
	await snap("c_random")
	await tap("choose")
	await wait(0.6)
	await snap("c_reveal")
	check(app.screen.picked != "random" and app.screen.picked != "oriel", "Random is revealed and is never the player")
	check(await until(func() -> bool: return app.where == Main.At.MAPS), "Random leads to the maps")
	check(app.rival != "oriel" and Roster.ALL.has(app.rival), "a real opponent was chosen")
	var kept := app.rival
	check(await until(func() -> bool: return app.screen._views.size() == 8), "eight live previews")
	await wait(0.7)
	await snap("d_maps", 12)
	await tap("back")
	await wait(0.3)
	check(app.where == Main.At.RIVAL and app.fighter == "oriel" and app.rival == kept, "going back keeps both fighters")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await wait(0.3)
	check(app.where == Main.At.FIGHTER, "the system back gesture goes back one page")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await wait(0.3)
	check(app.where == Main.At.TITLE, "and again to the title")


func _fight() -> void:
	app.fighter = "hesta"
	app.rival = "mirelle"
	app.go(Main.At.MAPS)
	await wait(0.3)
	await tap("cinder")
	await tap("start")
	await wait(0.2)
	await snap("e1_versus")
	check(app.where == Main.At.LOADING, "a loading card appears")
	check(await until(func() -> bool: return app.where == Main.At.FIGHT, 30.0), "the fight loads")
	var game := app.game
	check(game.ids == ["hesta", "mirelle"] and game.arena_id == "cinder", "the chosen pair and court are used")
	check(game.duel.phase == game.Duel.Phase.READY, "controls are still locked during the opening")
	await wait(1.4)
	await snap("e2_opening")
	await tap_at(Vector2(800, 400))
	check(await until(func() -> bool: return game.flow == game.Flow.FIGHT, 2.0), "one tap skips the opening")
	await wait(0.4)
	await snap("e3_begin")
	# Pause with a thumb still on the stick.
	game.controls.model.press(3, Vector2(220, 520))
	game.controls.model.drag(3, Vector2(300, 520))
	game.controls.model.press(4, game.controls.model.buttons.G.pos)
	check(game.controls.model.guard and game.controls.model.stick.x > 0.5, "inputs are held")
	await tap_at(Vector2(root.get_visible_rect().size.x * 0.5, 122))
	check(paused and app.sheet != null, "the pause button works while a thumb is down")
	check(not game.controls.model.guard and game.controls.model.stick == Vector2.ZERO, "pausing lets go of held inputs")
	var tick := game.duel.sim_tick
	await wait(0.4)
	check(game.duel.sim_tick == tick, "nothing advances while paused")
	await snap("f1_pause")
	await tap("moves")
	await wait(1.1)
	await snap("f2_basics")
	for i in 4:
		await tap("tab%d" % i)
		await tap("row%d" % [6, 9, 7, 4][i])
		await wait([0.75, 1.5, 0.85, 0.8][i])
		await snap("f3_moves_%d" % i)
		check(app.over.stand.clock > 10, "examples run while the fight is paused")
	await tap("back")
	check(app.over == null and app.sheet != null, "the move list returns to the pause menu")
	await tap("settings")
	await tap("back")
	await tap("resume")
	check(not paused and app.sheet == null, "resume")
	await wait(0.3)
	check(game.duel.sim_tick > tick, "the fight goes on")


## Focus loss, restart, the end of a match and every way on from it.
func _after() -> void:
	app.fighter = "corin"
	app.rival = "corin"
	app.arena = "bellcrest"
	app._load_fight()
	await wait(0.2)
	await snap("e4_mirror")
	check(await until(func() -> bool: return app.where == Main.At.FIGHT, 30.0), "the fight loads")
	var game := app.game
	check(game.views[1].body_material.get_shader_parameter("swap") == 1.0 and game.views[0].body_material.get_shader_parameter("swap") == 0.0, "a mirror match gives the opponent the second colours")
	await wait(0.5)
	await tap_at(Vector2(800, 400))
	check(await until(func() -> bool: return game.flow == game.Flow.FIGHT, 2.0), "the opening is skipped")
	# Losing focus pauses.
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await process_frame
	check(paused and app.sheet != null, "losing focus pauses the fight")
	await tap("restart")
	check(not paused and game.duel.wins == [0, 0] and game.flow == game.Flow.INTRO, "restart begins the match again")
	await _win(game)
	check(await until(func() -> bool: return app.sheet != null, 12.0), "the end menu appears")
	await wait(0.4)
	await snap("g1_end")
	await tap("rematch")
	check(app.sheet == null and game == app.game and game.ids == ["corin", "corin"] and game.arena_id == "bellcrest" and game.duel.wins == [0, 0], "rematch keeps fighters and court")
	await _win(game)
	await until(func() -> bool: return app.sheet != null, 12.0)
	await tap("maps")
	await wait(0.3)
	check(app.where == Main.At.MAPS and app.fighter == "corin" and app.rival == "corin", "Maps keeps both fighters")
	await wait(0.2)
	check(app.game == null and app._stage.get_child_count() == 0, "the old fight is gone")


## Lets the player take both rounds on time.
func _win(game: Node3D) -> void:
	for i in 2:
		await until(func() -> bool: return game.flow == game.Flow.FIGHT, 8.0)
		game.duel.fighters[1].health = 400.0
		game.duel.fighters[0].health = 1000.0
		game.duel.clock = 3
		await until(func() -> bool: return game.flow != game.Flow.FIGHT, 4.0)
		if game.flow == game.Flow.OVER:
			return
