extends Control
## Health, element echo, meter, timer, round pips and the spoken-cue caption.

const Glyphs := preload("res://ui/glyphs.gd")

var names: Array[String] = ["", ""]
var health: Array[float] = [1.0, 1.0]
var ghost: Array[float] = [1.0, 1.0]
var meter: Array[float] = [0.0, 0.0]
var power: Array[float] = [0.0, 0.0]
var element: Array[int] = [0, 0]
var wins: Array[int] = [0, 0]
var combo: Array[int] = [0, 0]
var seconds := 60
var caption := ""
var caption_alpha := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	for i in 2:
		ghost[i] = maxf(health[i], ghost[i] - delta * 0.35)
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var w := size.x
	var paper := Color("f7f0df")
	var bar := w * 0.36
	for i in 2:
		var mirror := i == 1
		var x := w - 80.0 - bar if mirror else 80.0
		var back := Rect2(x, 30, bar, 26)
		draw_rect(back.grow(4), Color(0.06, 0.05, 0.09, 0.75))
		for layer in [[ghost[i], Color("e9b8a0")], [health[i], Color("d8e6c4") if health[i] > 0.3 else Color("f0a060")]]:
			var len := bar * float(layer[0])
			draw_rect(Rect2(x + (bar - len if mirror else 0.0), 30, len, 26), layer[1])
		var fill := power[i] if power[i] > 0.0 else meter[i]
		draw_rect(Rect2(x + (bar * 0.45 if mirror else 0.0), 62, bar * 0.55, 9), Color(0.06, 0.05, 0.09, 0.6))
		draw_rect(Rect2(x + (bar * 0.45 + bar * 0.55 * (1.0 - fill) if mirror else 0.0), 62, bar * 0.55 * fill, 9), Color.WHITE if power[i] > 0.0 or meter[i] >= 1.0 else Color("8fb8d8"))
		var g := Vector2(w - 42.0 if mirror else 42.0, 48)
		draw_circle(g, 30, Color(0.06, 0.05, 0.09, 0.75))
		Glyphs.draw(self, element[i], g, 18, Glyphs.COLORS[element[i]])
		draw_string(font, Vector2(x, 96), names[i], HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT, bar, 24, paper)
		for r in 2:
			draw_circle(Vector2(w * 0.5 + (70 + r * 26) * (1 if mirror else -1), 74), 8, paper if wins[i] > r else Color(0.06, 0.05, 0.09, 0.7))
		if combo[i] >= 2:
			draw_string(font, Vector2(w - 380 if mirror else 90, 210), "%d hits" % combo[i], HORIZONTAL_ALIGNMENT_RIGHT if mirror else HORIZONTAL_ALIGNMENT_LEFT, 290, 44, paper)
	draw_string(font, Vector2(w * 0.5 - 60, 62), str(seconds), HORIZONTAL_ALIGNMENT_CENTER, 120, 50, paper)
	if caption_alpha > 0.0:
		draw_string_outline(font, Vector2(0, size.y * 0.42), caption, HORIZONTAL_ALIGNMENT_CENTER, w, 96, 14, Color(0.06, 0.05, 0.09, caption_alpha))
		draw_string(font, Vector2(0, size.y * 0.42), caption, HORIZONTAL_ALIGNMENT_CENTER, w, 96, Color(paper, caption_alpha))
