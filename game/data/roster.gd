extends RefCounted
## The ten Wardens: who they are, how they are drawn and how their AI likes to fight.
## `second` recolours the clothes for a mirror match: hue turn, saturation, brightness.
## `style.openers`: [button, element, direction, nearest useful gap, farthest useful gap, weight].

const AIR := 0
const WATER := 1
const EARTH := 2
const FIRE := 3
const ORDER: Array[String] = ["ikaro", "nerin", "oriel", "castor", "mirelle", "bram", "hesta", "aldous", "corin", "juno"]

const ALL := {
	"ikaro": {"name": "Ikaro Venn", "native": FIRE, "orrery": true, "marks": false, "height": 1.0, "weapon": "",
		"title": "Travelling glassblower", "specialty": "Changes angles", "signature": "Blowpipe Slip",
		"about": "Ducks under a high line, then rises from below.", "tint": Color("b8693a"), "second": Vector3(0.45, 0.75, 0.85),
		"style": {"range": 1.8, "circle": 0.70, "pace": 0.95, "signature": 1.3, "throw": 0.15, "bait": 0.25,
			"openers": [["L", FIRE, 0, 0.0, 1.8, 2.0], ["RB", AIR, 0, 0.8, 2.0, 1.6], ["B", FIRE, 0, 1.8, 5.0, 1.2], ["FH", FIRE, 0, 0.0, 1.9, 0.8], ["RL", FIRE, 0, 0.0, 1.9, 1.0], ["RH", FIRE, 0, 0.0, 2.3, 0.8], ["B", WATER, 0, 1.6, 4.4, 0.8], ["H", EARTH, 0, 0.8, 2.4, 0.6]]}},
	"nerin": {"name": "Nerin Sol", "native": FIRE, "orrery": false, "marks": false, "height": 0.95, "weapon": "",
		"title": "Night courier", "specialty": "Broken rhythm", "signature": "Late Lantern",
		"about": "Leaves a gap in the beat, then kicks through it.", "tint": Color("e39a2d"), "second": Vector3(0.52, 0.8, 0.62),
		"style": {"range": 1.5, "circle": 0.35, "pace": 0.80, "signature": 2.6, "throw": 0.20, "bait": 0.55,
			"openers": [["L", FIRE, 0, 0.0, 1.6, 2.2], ["H", FIRE, 0, 0.6, 2.2, 1.2], ["RL", FIRE, 0, 0.0, 1.9, 1.4], ["L", AIR, 0, 0.0, 1.6, 1.0], ["B", FIRE, 0, 2.4, 5.0, 0.5], ["RH", WATER, 0, 0.6, 2.6, 0.7], ["H", EARTH, 0, 0.8, 2.4, 0.6]]}},
	"oriel": {"name": "Oriel Vant", "native": AIR, "orrery": false, "marks": true, "height": 1.02, "weapon": "vane_staff",
		"title": "Storm surveyor", "specialty": "Controls reach", "signature": "True North",
		"about": "Pivots around a planted staff to sweep the far side.", "tint": Color("b3a0d0"), "second": Vector3(0.4, 0.9, 0.95),
		"style": {"range": 2.7, "circle": 0.45, "pace": 1.05, "signature": 1.4, "throw": 0.08, "bait": 0.35,
			"openers": [["B", AIR, 0, 1.6, 5.5, 2.0], ["RH", AIR, 0, 1.0, 3.0, 1.6], ["B", WATER, 0, 1.6, 4.4, 1.0], ["H", AIR, 0, 0.0, 2.2, 1.2], ["RL", EARTH, 0, 1.4, 3.1, 1.0], ["L", AIR, 0, 0.0, 1.5, 0.8]]}},
	"castor": {"name": "Castor Dray", "native": FIRE, "orrery": false, "marks": false, "height": 1.03, "weapon": "",
		"title": "Canal magistrate", "specialty": "Predicts lanes", "signature": "Spillway",
		"about": "Opens a glowing seam, then a vent under your feet.", "tint": Color("8a4a7c"), "second": Vector3(0.45, 0.75, 0.85),
		"style": {"range": 2.9, "circle": 0.20, "pace": 1.15, "signature": 1.8, "throw": 0.12, "bait": 0.30,
			"openers": [["B", FIRE, 0, 1.6, 5.5, 1.8], ["RL", EARTH, 0, 1.4, 3.1, 1.6], ["B", EARTH, 0, 2.2, 5.5, 1.2], ["RB", EARTH, 0, 1.6, 4.0, 0.7], ["L", FIRE, 0, 0.0, 1.6, 1.0], ["RB", FIRE, 0, 0.0, 1.8, 1.0]]}},
	"mirelle": {"name": "Mirelle Sough", "native": AIR, "orrery": true, "marks": true, "height": 0.98, "weapon": "",
		"title": "Bell founder", "specialty": "Displaces", "signature": "Struck Bell",
		"about": "Draws a breath in, then rings it out in a broad cone.", "tint": Color("e27c66"), "second": Vector3(0.55, 0.7, 0.8),
		"style": {"range": 2.2, "circle": 0.45, "pace": 1.0, "signature": 1.5, "throw": 0.12, "bait": 0.30,
			"openers": [["H", AIR, 0, 0.0, 2.2, 1.8], ["B", AIR, 0, 1.6, 5.5, 1.6], ["RB", WATER, 0, 0.0, 1.6, 0.8], ["FB", WATER, 0, 1.6, 4.5, 1.0], ["FH", AIR, 0, 0.0, 1.8, 1.0], ["L", AIR, 0, 0.0, 1.5, 1.2]]}},
	"bram": {"name": "Bram Okoro", "native": WATER, "orrery": false, "marks": false, "height": 1.09, "weapon": "",
		"title": "Lighthouse keeper", "specialty": "Draws people in", "signature": "Haul Line",
		"about": "Hooks a heavy curl of water and hauls you over.", "tint": Color("c99a2c"), "second": Vector3(0.9, 0.95, 0.78),
		"style": {"range": 1.9, "circle": 0.15, "pace": 1.15, "signature": 1.6, "throw": 0.45, "bait": 0.15,
			"openers": [["B", WATER, 0, 1.6, 4.4, 2.4], ["H", WATER, 0, 0.0, 2.0, 1.2], ["FB", WATER, 0, 1.4, 4.5, 1.2], ["L", EARTH, 0, 0.0, 1.4, 1.2], ["FH", EARTH, 0, 0.0, 1.9, 1.0], ["RH", WATER, 0, 0.6, 2.6, 1.0]]}},
	"hesta": {"name": "Hesta Quarrow", "native": EARTH, "orrery": false, "marks": false, "height": 1.10, "weapon": "bucklers",
		"title": "Quarry mistress", "specialty": "Holds a line", "signature": "Split Quarry",
		"about": "Snaps both bucklers open and splits the ground.", "tint": Color("9a4a2c"), "second": Vector3(0.38, 0.7, 0.8),
		"style": {"range": 1.9, "circle": 0.10, "pace": 1.20, "signature": 1.5, "throw": 0.22, "bait": 0.20,
			"openers": [["L", EARTH, 0, 0.0, 1.5, 2.0], ["H", EARTH, 0, 0.8, 2.4, 1.4], ["B", EARTH, 0, 2.0, 5.5, 1.4], ["RL", EARTH, 0, 1.2, 3.0, 1.4], ["FH", EARTH, 0, 0.0, 1.9, 1.0], ["RB", EARTH, 0, 1.8, 4.0, 0.8]]}},
	"aldous": {"name": "Aldous Fenn", "native": FIRE, "orrery": false, "marks": false, "height": 0.97, "weapon": "",
		"title": "Retired kiln master", "specialty": "Waits for an opening", "signature": "Long Firing",
		"about": "Gathers with both hands, then holds the flame.", "tint": Color("4a58a8"), "second": Vector3(0.42, 0.85, 0.95),
		"style": {"range": 2.4, "circle": 0.30, "pace": 1.55, "signature": 1.0, "throw": 0.18, "bait": 0.65,
			"openers": [["RB", FIRE, 0, 0.0, 2.0, 1.8], ["RB", WATER, 0, 0.0, 1.6, 1.0], ["B", FIRE, 0, 1.8, 5.0, 1.0], ["H", FIRE, 0, 0.6, 2.2, 1.0], ["L", FIRE, 0, 0.0, 1.5, 1.0], ["RL", WATER, 0, 0.0, 1.8, 0.8]]}},
	"corin": {"name": "Corin Larkspur", "native": AIR, "orrery": true, "marks": true, "height": 0.99, "weapon": "reel_staff",
		"title": "Kite maker", "specialty": "Evades and repositions", "signature": "Kite Turn",
		"about": "Vaults outside a straight attack and sweeps the landing.", "tint": Color("1f8a92"), "second": Vector3(0.35, 0.85, 1.0),
		"style": {"range": 2.8, "circle": 0.65, "pace": 1.0, "signature": 1.3, "throw": 0.08, "bait": 0.35,
			"openers": [["B", AIR, 0, 1.6, 5.5, 2.0], ["RB", AIR, 0, 0.4, 2.3, 3.0], ["RL", AIR, 0, 0.0, 1.9, 1.0], ["RH", AIR, 0, 1.4, 2.9, 0.5], ["L", AIR, 0, 0.0, 1.5, 0.6], ["B", FIRE, 0, 1.8, 5.0, 1.0], ["B", WATER, 0, 1.6, 4.4, 1.0]]}},
	"juno": {"name": "Juno Marrick", "native": WATER, "orrery": false, "marks": false, "height": 0.97, "weapon": "",
		"title": "Ice-dock boxer", "specialty": "Cuts off retreats", "signature": "Breakpoint",
		"about": "Two quick punches, a pause, then the breaker.", "tint": Color("9c2f4c"), "second": Vector3(0.4, 0.75, 0.9),
		"style": {"range": 1.4, "circle": 0.25, "pace": 0.85, "signature": 1.6, "throw": 0.18, "bait": 0.25,
			"openers": [["L", WATER, 0, 0.0, 1.5, 2.2], ["B", WATER, 0, 1.6, 4.4, 1.8], ["H", EARTH, 0, 0.8, 2.4, 1.0], ["H", FIRE, 0, 0.6, 2.2, 1.0], ["RH", WATER, 0, 0.6, 2.6, 1.2], ["L", FIRE, 0, 0.0, 1.5, 1.0]]}},
}


static func spec(id: String) -> Dictionary:
	return ALL[id]


static func first_name(id: String) -> String:
	return String(ALL[id].name).get_slice(" ", 0)


static func form(id: String) -> String:
	return "Orrery Form" if ALL[id].orrery else "Clear Form"
