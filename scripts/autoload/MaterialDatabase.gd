extends Node
## Single source of truth for materials and crafting recipes.
## Raw materials are mined at locations (see BuildDatabase.LOCATION_ORDER);
## refined materials are crafted from them at the Workshop.

# ── Materials ────────────────────────────────────────────────────────────────
# Raw materials first, in location order; refined materials in recipe order.
# sell: cash per unit at the Sell panel.
const MATERIALS: Array[Dictionary] = [
	{"id": "timber",      "name": "Timber",      "tier": "raw",     "sell": 1,  "color": Color(0.82, 0.57, 0.25)},
	{"id": "stone",       "name": "Stone",       "tier": "raw",     "sell": 1,  "color": Color(0.70, 0.70, 0.76)},
	{"id": "sand",        "name": "Sand",        "tier": "raw",     "sell": 1,  "color": Color(0.88, 0.78, 0.45)},
	{"id": "steel_ore",   "name": "Steel Ore",   "tier": "raw",     "sell": 2,  "color": Color(0.60, 0.65, 0.72)},
	{"id": "clay",        "name": "Clay",        "tier": "raw",     "sell": 2,  "color": Color(0.80, 0.48, 0.28)},
	{"id": "copper_ore",  "name": "Copper Ore",  "tier": "raw",     "sell": 2,  "color": Color(0.72, 0.45, 0.20)},
	{"id": "limestone",   "name": "Limestone",   "tier": "raw",     "sell": 2,  "color": Color(0.85, 0.82, 0.70)},
	{"id": "bauxite",     "name": "Bauxite",     "tier": "raw",     "sell": 3,  "color": Color(0.75, 0.38, 0.22)},
	{"id": "lumber",      "name": "Lumber",      "tier": "refined", "sell": 4,  "color": Color(0.95, 0.72, 0.30)},
	{"id": "concrete",    "name": "Concrete",    "tier": "refined", "sell": 4,  "color": Color(0.55, 0.55, 0.62)},
	{"id": "glass",       "name": "Glass",       "tier": "refined", "sell": 6,  "color": Color(0.55, 0.88, 0.95)},
	{"id": "steel_beam",  "name": "Steel Beam",  "tier": "refined", "sell": 8,  "color": Color(0.45, 0.52, 0.65)},
	{"id": "brick",       "name": "Brick",       "tier": "refined", "sell": 6,  "color": Color(0.72, 0.28, 0.18)},
	{"id": "copper_pipe", "name": "Copper Pipe", "tier": "refined", "sell": 8,  "color": Color(0.82, 0.58, 0.22)},
	{"id": "plaster",     "name": "Plaster",     "tier": "refined", "sell": 6,  "color": Color(0.88, 0.86, 0.76)},
	{"id": "aluminium",   "name": "Aluminium",   "tier": "refined", "sell": 10, "color": Color(0.76, 0.80, 0.88)},
]

# ── Recipes ──────────────────────────────────────────────────────────────────
# cost: raw units consumed per refined unit.
const RECIPES: Array[Dictionary] = [
	{"raw": "timber",     "refined": "lumber",      "cost": 3},
	{"raw": "stone",      "refined": "concrete",    "cost": 3},
	{"raw": "sand",       "refined": "glass",       "cost": 3},
	{"raw": "steel_ore",  "refined": "steel_beam",  "cost": 3},
	{"raw": "clay",       "refined": "brick",       "cost": 3},
	{"raw": "copper_ore", "refined": "copper_pipe", "cost": 3},
	{"raw": "limestone",  "refined": "plaster",     "cost": 3},
	{"raw": "bauxite",    "refined": "aluminium",   "cost": 3},
]

## Colour used for ids that aren't materials.
const FALLBACK_COLOR := Color(0.92, 0.92, 0.96)

var _by_id: Dictionary = {}

func _init() -> void:
	for m: Dictionary in MATERIALS:
		_by_id[m["id"]] = m

# ── Public API ───────────────────────────────────────────────────────────────

## All material ids: raw first, then refined.
func all_ids() -> Array[String]:
	var ids: Array[String] = []
	for m: Dictionary in MATERIALS:
		ids.append(m["id"])
	return ids

func raw_ids() -> Array[String]:
	return _ids_of_tier("raw")

func refined_ids() -> Array[String]:
	return _ids_of_tier("refined")

func get_recipes() -> Array[Dictionary]:
	return RECIPES

## Display name, e.g. "Steel Ore". Unknown ids are capitalised as a fallback.
func display_name(id: String) -> String:
	return _by_id.get(id, {}).get("name", id.capitalize())

func color(id: String) -> Color:
	return _by_id.get(id, {}).get("color", FALLBACK_COLOR)

## Cash per unit at the Sell panel (1 for unknown ids).
func sell_price(id: String) -> int:
	return int(_by_id.get(id, {}).get("sell", 1))

func _ids_of_tier(tier: String) -> Array[String]:
	var ids: Array[String] = []
	for m: Dictionary in MATERIALS:
		if m["tier"] == tier:
			ids.append(m["id"])
	return ids
