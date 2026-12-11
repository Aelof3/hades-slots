class_name ContentDB
extends RefCounted
## Loads every data-driven definition from res://data/*.json.
## Pure data access: no gameplay state lives here.

static var _instance: ContentDB = null

var tiles: Dictionary = {}
var tile_order: Array[String] = []
var rules: Dictionary = {}
var upgrades: Dictionary = {}
var upgrade_order: Array[String] = []
var conditions: Dictionary = {}
var condition_order: Array[String] = []
var machines: Dictionary = {}
var machine_order: Array[String] = []
var handles: Dictionary = {}
var handle_order: Array[String] = []
var difficulties: Dictionary = {}
var difficulty_order: Array[String] = []
var pacts: Dictionary = {}
var pact_order: Array[String] = []
var unlocks: Dictionary = {}
var unlock_order: Array[String] = []
var objectives: Dictionary = {}
var objective_order: Array[String] = []
var achievements: Dictionary = {}
var achievement_order: Array[String] = []
var chapters: Dictionary = {}
var chapter_order: Array[String] = []
var resonance: Dictionary = {}
var combos: Dictionary = {}
var combo_order: Array[String] = []

const DESTINATIONS: Array[String] = ["elysium", "asphodel", "tartarus"]
const RARITIES: Array[String] = ["common", "rare", "epic", "legendary"]
const RARITY_COLORS := {
	"common": Color("#b9b3c9"), "rare": Color("#5fb8e8"), "epic": Color("#c070ff"), "legendary": Color("#f2c14e"),
}

static func db() -> ContentDB:
	if _instance == null:
		_instance = ContentDB.new()
		_instance.load_all()
	return _instance

func load_all() -> void:
	_load_list("res://data/tiles.json", tiles, tile_order)
	rules = _read_json("res://data/rules.json") as Dictionary
	_load_list("res://data/upgrades.json", upgrades, upgrade_order)
	_load_list("res://data/conditions.json", conditions, condition_order)
	_load_list("res://data/machines.json", machines, machine_order)
	_load_list("res://data/handles.json", handles, handle_order)
	_load_list("res://data/difficulties.json", difficulties, difficulty_order)
	_load_list("res://data/pacts.json", pacts, pact_order)
	_load_list("res://data/unlocks.json", unlocks, unlock_order)
	_load_list("res://data/objectives.json", objectives, objective_order)
	_load_list("res://data/achievements.json", achievements, achievement_order)
	_load_list("res://data/chronicle.json", chapters, chapter_order)
	_load_list("res://data/combos.json", combos, combo_order)
	var res: Variant = _read_json("res://data/resonance.json")
	resonance = res if res is Dictionary else {}
	_validate()

func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("ContentDB: cannot open %s" % path)
		return null
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed == null:
		push_error("ContentDB: invalid JSON in %s" % path)
	return parsed

func _load_list(path: String, into: Dictionary, order: Array[String]) -> void:
	var data: Variant = _read_json(path)
	if not (data is Array):
		return
	for entry: Variant in data:
		var d: Dictionary = entry
		var id: String = d["id"]
		into[id] = d
		order.append(id)

func _validate() -> void:
	for id: String in upgrade_order:
		var u: Dictionary = upgrades[id]
		if not Effects.KNOWN_KINDS.has(String(u["kind"])):
			push_error("Upgrade %s uses unknown kind %s" % [id, u["kind"]])
	for id: String in condition_order:
		for e: Dictionary in conditions[id]["effects"]:
			if not Effects.KNOWN_KINDS.has(String(e["kind"])):
				push_error("Condition %s uses unknown kind %s" % [id, e["kind"]])
	var fams := {}
	for f: Dictionary in resonance.get("families", []):
		fams[f["id"]] = true
		for t: Dictionary in f["tiers"]:
			for e: Dictionary in t["effects"]:
				if not Effects.KNOWN_KINDS.has(String(e["kind"])):
					push_error("Resonance %s uses unknown kind %s" % [f["id"], e["kind"]])
	for d: Dictionary in resonance.get("duets", []):
		for r: Variant in d["requires"]:
			if not upgrades.has(String(r)):
				push_error("Duet %s requires unknown upgrade %s" % [d["id"], r])
		for e: Dictionary in d["effects"]:
			if not Effects.KNOWN_KINDS.has(String(e["kind"])):
				push_error("Duet %s uses unknown kind %s" % [d["id"], e["kind"]])
	for id: String in upgrade_order:
		var fam := String(upgrades[id].get("family", ""))
		if fam != "" and not fams.has(fam):
			push_error("Upgrade %s has unknown family %s" % [id, fam])

# ---- helpers -------------------------------------------------------------

func tile(id: String) -> Dictionary:
	return tiles.get(id, {})

func tile_dest(id: String) -> String:
	return String(tiles.get(id, {}).get("dest", ""))

func tile_color(id: String) -> Color:
	return Color(String(tiles.get(id, {}).get("color", "#ffffff")))

func is_special(id: String) -> bool:
	return bool(tiles.get(id, {}).get("special", false))

func is_hazard(id: String) -> bool:
	return bool(tiles.get(id, {}).get("hazard", false))

## How a tile reads in lines: its `cat` (wild, fury, mirror) or its own id.
func tile_cat(id: String) -> String:
	return String(tiles.get(id, {}).get("cat", id))

func tile_name(id: String) -> String:
	return String(tiles.get(id, {}).get("name", id.capitalize()))

func upgrade(id: String) -> Dictionary:
	return upgrades.get(id, {})

func round_count() -> int:
	return (rules["rounds"] as Array).size()

func round_cfg(index: int) -> Dictionary:
	return (rules["rounds"] as Array)[index]

func chapter(id: String) -> Dictionary:
	return chapters.get(id, {})

## Waves of a Chronicle chapter: soul targets scale with the chapter's
## `scale` (tuned by the balance sim); spins default to the chapter's `spins`.
func chapter_waves(id: String) -> Array:
	var c := chapter(id)
	var out: Array = []
	var waves: Array = c.get("waves", [])
	var scale := float(c.get("scale", 1.0))
	for i in waves.size():
		var w: Dictionary = waves[i]
		out.append({"name": w["name"], "text": w["text"], "target": maxi(1, int(round(float(w["target"]) * scale))),
			"spins": int(w.get("spins", c.get("spins", 8))), "conditions": w["conditions"]})
	return out

func round_name(index: int) -> String:
	var names: Array = rules.get("round_names", [])
	return String(names[index]) if index < names.size() else "Round %d" % (index + 1)

func price_for(rarity: String, round_index: int) -> int:
	var base: float = float(rules["prices"][rarity])
	return int(round(base * (1.0 + float(rules["price_growth_per_round"]) * round_index)))

func icon_path(short_path: String) -> String:
	if short_path.begins_with("@"):
		return "res://assets/ui/screens/%s.png" % short_path.substr(1)   # setup-sheet art
	return "res://assets/icons/%s.png" % short_path
