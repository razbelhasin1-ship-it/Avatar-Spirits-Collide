extends Node
## The whole app: title, fighter, opponent, map, fight, and every way back.

const Ink := preload("res://ui/ink.gd")
const Roster := preload("res://data/roster.gd")
const Settings := preload("res://data/settings.gd")
const Sound := preload("res://view/sound.gd")
const Match := preload("res://match.gd")
const TitleScreen := preload("res://ui/title_screen.gd")
const RosterScreen := preload("res://ui/roster_screen.gd")
const MapsScreen := preload("res://ui/maps_screen.gd")
const VersusCard := preload("res://ui/versus_card.gd")
const FightMenu := preload("res://ui/fight_menu.gd")
const MoveList := preload("res://ui/move_list.gd")
const SettingsPanel := preload("res://ui/settings_panel.gd")

enum At { TITLE, FIGHTER, RIVAL, MAPS, LOADING, FIGHT }

var where: At = At.TITLE
var fighter := "juno"
var rival := "corin"
var arena := "rink"
var sound := Sound.new()
var game: Match
var screen: Control  ## The current page.
var sheet: Control  ## Pause or end menu over a fight.
var over: Control  ## Settings or move list, over whatever opened it.

var _stage := Node.new()
var _layer := CanvasLayer.new()
var _root := Control.new()
var _wanted: Array[String] = []
var _kept: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().quit_on_go_back = false
	Settings.load_all()
	fighter = _known(String(Settings.read("fighter")), "juno")
	rival = _known(String(Settings.read("rival")), "corin")
	arena = String(Settings.read("arena"))
	Engine.max_fps = 30 if bool(Settings.read("fps30")) else 60
	add_child(sound)
	Ink.press_sound = sound.ui
	_stage.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_stage)
	_layer.layer = 10
	add_child(_layer)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = Ink.theme()
	_layer.add_child(_root)
	# Models load in the background while the title is up. The remembered fighter comes first.
	for id in [fighter, rival] + Roster.ORDER:
		var path := "res://assets/fighters/%s.glb" % id
		if path not in _wanted:
			_wanted.append(path)
			ResourceLoader.load_threaded_request(path)
	go(At.TITLE)


func _known(id: String, fallback: String) -> String:
	return id if Roster.ALL.has(id) else fallback


func _process(_delta: float) -> void:
	if not _wanted.is_empty() and ResourceLoader.load_threaded_get_status(_wanted[0]) == ResourceLoader.THREAD_LOAD_LOADED:
		_kept[_wanted[0]] = ResourceLoader.load_threaded_get(_wanted[0])
		_wanted.pop_front()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			go_back()
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			pause()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		go_back()


func go_back() -> void:
	if over:
		_close_over()
	elif sheet:
		if get_tree().paused:
			_on_menu("resume")
	else:
		match where:
			At.TITLE: get_tree().quit()
			At.FIGHTER: go(At.TITLE)
			At.RIVAL: go(At.FIGHTER)
			At.MAPS: go(At.RIVAL)
			At.FIGHT: pause()


## Opens a page. Anything belonging to a fight is dropped first.
func go(to: At) -> void:
	where = to
	_close_over()
	_close_sheet()
	if game and to not in [At.LOADING, At.FIGHT]:
		game.queue_free()
		game = null
	match to:
		At.TITLE:
			var page := TitleScreen.new()
			page.play.connect(go.bind(At.FIGHTER))
			page.settings.connect(_open_settings)
			_turn_to(page)
			sound.menu()
		At.FIGHTER:
			var page := RosterScreen.new()
			page.setup(false, fighter)
			page.back.connect(go_back)
			page.chosen.connect(func(id: String) -> void:
				fighter = id
				Settings.write("fighter", id)
				go(At.RIVAL))
			_turn_to(page)
			sound.menu()
		At.RIVAL:
			var page := RosterScreen.new()
			page.setup(true, rival, fighter)
			page.back.connect(go_back)
			page.chosen.connect(func(id: String) -> void:
				rival = id
				Settings.write("rival", id)
				go(At.MAPS))
			_turn_to(page)
			sound.menu()
		At.MAPS:
			var page := MapsScreen.new()
			page.setup(arena, [fighter, rival] as Array[String])
			page.back.connect(go_back)
			page.chosen.connect(func(id: String) -> void:
				arena = id
				Settings.write("arena", id)
				_load_fight())
			_turn_to(page)
			sound.menu()


func _turn_to(page: Control) -> void:
	var old := screen
	screen = page
	_root.add_child(page)
	page.modulate.a = 0.0
	var fade := create_tween()
	fade.tween_property(page, "modulate:a", 1.0, 0.14)
	if old:
		old.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fade.tween_callback(old.queue_free)


## The card stays up until the court has been built and drawn a few times, so the fight starts smoothly.
func _load_fight() -> void:
	where = At.LOADING
	var card := VersusCard.new()
	card.setup([fighter, rival] as Array[String], arena, String(Settings.read("difficulty")))
	_turn_to(card)
	var least := get_tree().create_timer(1.2)
	await get_tree().create_timer(0.25).timeout
	game = Match.new()
	game.ids.assign([fighter, rival])
	game.arena_id = arena
	game.difficulty = String(Settings.read("difficulty"))
	game.sound = sound
	game.held = true
	game.pause_asked.connect(pause)
	game.match_over.connect(_on_match_over)
	_stage.add_child(game)
	for i in 12:
		await get_tree().process_frame
	if least.time_left > 0.0:
		await least.timeout
	if where != At.LOADING:
		return
	where = At.FIGHT
	var fade := create_tween()
	fade.tween_property(card, "modulate:a", 0.0, 0.25)
	fade.tween_callback(card.queue_free)
	screen = null
	game.held = false
	if not get_window().has_focus() and OS.has_feature("mobile"):
		pause()


func pause() -> void:
	if where != At.FIGHT or sheet or game == null or game.flow == Match.Flow.OVER:
		return
	game.controls.model.cancel_all()
	get_tree().paused = true
	_open_sheet(false)


func _open_sheet(ended: bool) -> void:
	var menu := FightMenu.new()
	menu.setup(ended)
	menu.picked.connect(_on_menu)
	sheet = menu
	_root.add_child(menu)
	_show_controls(false)
	menu.modulate.a = 0.0
	create_tween().tween_property(menu, "modulate:a", 1.0, 0.12)


func _close_sheet() -> void:
	get_tree().paused = false
	if sheet:
		sheet.queue_free()
		sheet = null
		_show_controls(true)


## The fight's own buttons step aside while a menu is up.
func _show_controls(on: bool) -> void:
	if game:
		game.controls.visible = on
		game.hud.pause_visible = on
		game.hud.queue_redraw()


func _close_over() -> void:
	if over:
		over.queue_free()
		over = null


func _on_match_over(_winner: int) -> void:
	if where == At.FIGHT and sheet == null:
		_open_sheet(true)


func _on_menu(action: String) -> void:
	match action:
		"resume":
			_close_sheet()
		"restart", "rematch":
			_close_sheet()
			game.rematch()
		"moves":
			var list := MoveList.new()
			list.setup(fighter, rival)
			list.back.connect(_close_over)
			_open_over(list)
		"settings":
			_open_settings()
		"rival": go(At.RIVAL)
		"fighter": go(At.FIGHTER)
		"maps": go(At.MAPS)
		"title": go(At.TITLE)


func _open_over(page: Control) -> void:
	_close_over()
	over = page
	_root.add_child(page)


func _open_settings() -> void:
	var panel := SettingsPanel.new()
	panel.back.connect(_close_over)
	panel.changed.connect(func() -> void:
		sound.apply_volumes()
		Engine.max_fps = 30 if bool(Settings.read("fps30")) else 60
		if game:
			game.apply_settings())
	_open_over(panel)
