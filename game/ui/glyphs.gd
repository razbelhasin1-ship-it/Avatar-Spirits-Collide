extends RefCounted
## Original element glyphs. Each has its own outline so it survives grayscale.

const COLORS: Array[Color] = [Color("cdbcf2"), Color("22b0aa"), Color("dfa034"), Color("ee5846")]
const NAMES: Array[String] = ["Air", "Water", "Earth", "Fire"]


static func draw(ci: CanvasItem, element: int, c: Vector2, r: float, color: Color) -> void:
	var w := r * 0.15
	match element:
		0:  # Three stepped feather barbs.
			for i in 3:
				var o := c + Vector2(-0.30 + 0.30 * i, 0.44 - 0.44 * i) * r
				ci.draw_polyline(PackedVector2Array([o + Vector2(-0.48, 0.24) * r, o + Vector2(0.08, 0.12) * r, o + Vector2(0.40, -0.26) * r]), color, w, true)
		1:  # A drop held between two level bars.
			ci.draw_line(c + Vector2(-0.72, -0.82) * r, c + Vector2(0.72, -0.82) * r, color, w, true)
			ci.draw_line(c + Vector2(-0.72, 0.82) * r, c + Vector2(0.72, 0.82) * r, color, w, true)
			var drop := PackedVector2Array([c + Vector2(0, -0.58) * r])
			for i in 13:
				var a := lerpf(-0.45, PI + 0.45, i / 12.0)
				drop.append(c + Vector2(cos(a) * 0.36, 0.18 + sin(a) * 0.36) * r)
			ci.draw_colored_polygon(drop, color)
		2:  # Three offset strata inside a hexagon.
			var hex := PackedVector2Array()
			for i in 7:
				hex.append(c + Vector2.from_angle(TAU * i / 6.0) * r * 0.92)
			ci.draw_polyline(hex, color, w, true)
			for i in 3:
				var y := (-0.36 + 0.36 * i) * r
				var x := (-0.12 if i % 2 == 0 else 0.14) * r
				ci.draw_line(c + Vector2(x - 0.38 * r, y), c + Vector2(x + 0.38 * r, y), color, w, true)
		3:  # A split diamond spark.
			for k in [-1.0, 1.0]:
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.10 * k, -0.92 - 0.06 * k) * r, c + Vector2(0.66 * k, 0.02) * r, c + Vector2(0.10 * k, 0.90 - 0.06 * k) * r]), color)
