extends SceneTree
## CPU cost per frame during an AI against AI fight.
## Headless it is the cost of the game's own code. With a display it adds the engine's own timers for preparing the picture.
## -- [frames] [first second court]

const Match := preload("res://match.gd")
const Ai := preload("res://sim/ai.gd")

var game: Match
var frames := 240
var seen := 0
var began := 0
var setup := 0.0
var record := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	frames = int(args[0]) if args.size() > 0 else 240
	game = Match.new()
	if args.size() > 3:
		game.ids.assign([args[1], args[2]])
		game.arena_id = args[3]
	var brain := Ai.new(game.ids[0], "normal", 7)
	game.player_pattern = func(duel: Match.Duel, side: int) -> Dictionary: return brain.think(duel.fighters[side], duel.fighters[1 - side], duel.sim_tick)
	root.add_child(game)
	game.skip_intro.call_deferred()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)


func _process(_delta: float) -> bool:
	seen += 1
	if seen == 40:
		began = Time.get_ticks_usec()
	elif seen > 40:
		setup += RenderingServer.get_frame_setup_time_cpu()
		record += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
	if seen == 40 + frames:
		print("PER FRAME wall %.2f ms, scene setup %.2f ms, recording %.2f ms, draws %d, primitives %d, nodes %d" % [(Time.get_ticks_usec() - began) / 1000.0 / frames, setup / frames, record / frames,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		quit()
	return false
