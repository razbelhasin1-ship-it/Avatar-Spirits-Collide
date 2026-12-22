extends RefCounted
## The eight courts. `outline` is the convex fighting floor used by both the simulation and the scenery.

const ORDER: Array[String] = ["rink", "saltpan", "tilewright", "underbough", "bellcrest", "cinder", "foundry", "reedmouth"]

const ALL := {
	"rink": {"name": "Lanternfrost Rink", "about": "A moonlit harbour court of cut ice.", "script": "res://arena/lanternfrost_rink.gd", "floor": "ice", "size": Vector2(6.5, 6.5), "sides": 40},
	"saltpan": {"name": "Saltpan Wharf", "about": "Packed salt, sail-carts and a long horizon.", "script": "res://arena/saltpan_wharf.gd", "floor": "salt", "size": Vector2(7.8, 5.3), "sides": 32},
	"tilewright": {"name": "Tilewright's Yard", "about": "Warm kilns around a square of glazed tile.", "script": "res://arena/tilewrights_yard.gd", "floor": "tile", "size": Vector2(6.9, 5.5), "corner": 1.1},
	"underbough": {"name": "The Underbough", "about": "Planks slung under a petrified root.", "script": "res://arena/underbough.gd", "floor": "wood",
		"points": [Vector2(6.4, 0.6), Vector2(5.4, 3.4), Vector2(2.6, 5.4), Vector2(-1.4, 5.9), Vector2(-4.6, 4.2), Vector2(-6.2, 1.2), Vector2(-5.8, -2.4), Vector2(-3.4, -5.0), Vector2(0.6, -5.8), Vector2(4.2, -4.4), Vector2(6.0, -2.0)]},
	"bellcrest": {"name": "Bellcrest Observatory", "about": "A summit court above the cloud.", "script": "res://arena/bellcrest_observatory.gd", "floor": "stone", "size": Vector2(6.2, 6.2), "sides": 12},
	"cinder": {"name": "Cinder Shelf", "about": "A basalt ledge between sea and embers.", "script": "res://arena/cinder_shelf.gd", "floor": "stone",
		"points": [Vector2(7.0, -3.2), Vector2(7.2, 0.4), Vector2(5.6, 3.6), Vector2(2.4, 5.4), Vector2(-1.6, 5.6), Vector2(-5.2, 4.0), Vector2(-7.0, 0.8), Vector2(-7.0, -3.2), Vector2(-5.0, -4.6), Vector2(5.0, -4.6)]},
	"foundry": {"name": "Foundry Forecourt", "about": "Copper roofs, braziers and drum echoes.", "script": "res://arena/foundry_forecourt.gd", "floor": "metal", "size": Vector2(6.0, 6.0), "corner": 1.8},
	"reedmouth": {"name": "Reedmouth Landing", "about": "A tidal deck beside a turning mill.", "script": "res://arena/reedmouth_landing.gd", "floor": "wood",
		"points": [Vector2(7.4, 0.0), Vector2(5.6, 3.9), Vector2(1.8, 4.9), Vector2(-1.8, 4.9), Vector2(-5.6, 3.9), Vector2(-7.4, 0.0), Vector2(-5.6, -3.9), Vector2(-1.8, -4.9), Vector2(1.8, -4.9), Vector2(5.6, -3.9)]},
}


static func outline(id: String) -> PackedVector2Array:
	var a: Dictionary = ALL[id]
	var out := PackedVector2Array()
	if a.has("points"):
		out.append_array(a.points)
	elif a.has("sides"):
		for i in int(a.sides):
			out.append(Vector2.from_angle(TAU * i / int(a.sides)) * (a.size as Vector2))
	else:
		var s: Vector2 = a.size
		var c := float(a.corner)
		out.append_array([Vector2(s.x, -s.y + c), Vector2(s.x, s.y - c), Vector2(s.x - c, s.y), Vector2(-s.x + c, s.y),
			Vector2(-s.x, s.y - c), Vector2(-s.x, -s.y + c), Vector2(-s.x + c, -s.y), Vector2(s.x - c, -s.y)])
	return out
