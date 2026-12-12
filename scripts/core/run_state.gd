class_name RunState
extends RefCounted
## Persistent state of one run (10 rounds). Serializable at decision boundaries.
## `grace` is the spendable currency shown to players as Soul Points.

const VERSION := 2

enum Phase { MENU, BRIEFING, READY, RESOLVING, PRESENTING, BOON_SELECTION, ROUND_COMPLETE, SHOP, RUN_DEFEAT, RUN_VICTORY }
const PHASE_NAMES := ["MENU", "BRIEFING", "READY", "RESOLVING", "PRESENTING", "BOON_SELECTION", "ROUND_COMPLETE", "SHOP", "RUN_DEFEAT", "RUN_VICTORY"]

var seed_value: int = 0
var machine: String = "judgment"
var handle: String = ""                 # lever (data/handles.json); "" = none
var difficulty: String = "mortal"
var pact: String = "none"
var practice: bool = false
var mode: String = "standard"            # standard | story
var chapter: String = ""                 # Chronicle chapter id in story mode
var vows: Array = []                    # Descent vows taken for a Dive (Abyss)
var endless := false                     # the Abyss: rounds keep generating past the table
var unlocked: Array[String] = []        # snapshot of profile unlocks at run start
var tileset: Dictionary = {}               # good tile counts the wheels are dealt from (Loadout)
var pool: Array = []                    # upgrade ids the Forge/boons may offer (empty = all)

var round_index: int = 0
var plan: Array = []                    # per round {spins, target, conditions, cond_params}
var wheels: Array = []                  # persistent run wheels
var upgrades: Array = []                # owned run upgrades [{id, targets}]
var next_uid: int = 1

var grace: int = 0
var grace_earned: int = 0
var grace_spent: int = 0
var score: int = 0                      # total souls saved across the run

var pending_boons: int = 0
var boon_offer: Array = []              # upgrade ids currently offered (persisted: no reroll on reload)
var shop: Dictionary = {}
var charges: Dictionary = {}

var phase: int = Phase.BRIEFING
var status: String = "active"           # active | defeat | victory
@warning_ignore("shadowed_global_identifier")
var round: RoundState = null
var history: Array = []                 # round summaries
var best_spin: int = 0
var effect_totals: Dictionary = {}
var legacy_awarded: int = 0

var reel_rng := RandomNumberGenerator.new()
var meta_rng := RandomNumberGenerator.new()

func is_tutorial() -> bool:
	return mode == "tutorial"

func is_dive() -> bool:
	return mode == "dive"

func is_story() -> bool:
	return mode == "story"

func round_total() -> int:
	return plan.size()

## Display name of a round: the wave name in story mode.
func round_title(i: int) -> String:
	if i < plan.size() and (plan[i] as Dictionary).has("name"):
		return String(plan[i]["name"])
	return ContentDB.db().round_name(i)

func new_uid() -> int:
	next_uid += 1
	return next_uid

func uid_source() -> Callable:
	return new_uid

func current_wheels() -> Array:
	return round.wheels if round != null else wheels

func owns(id: String) -> bool:
	for u: Dictionary in upgrades:
		if u["id"] == id:
			return true
	if round != null:
		for b: Dictionary in round.boons:
			if b["id"] == id:
				return true
	return false

func to_dict() -> Dictionary:
	var round_dict: Variant = null
	if round != null:
		round_dict = round.to_dict()
	return {
		"version": VERSION, "seed": seed_value, "machine": machine, "difficulty": difficulty, "pact": pact,
		"practice": practice, "mode": mode, "chapter": chapter, "endless": endless, "vows": vows, "unlocked": Array(unlocked), "tileset": tileset, "pool": pool, "handle": handle, "round_index": round_index, "plan": plan,
		"wheels": wheels, "upgrades": upgrades, "next_uid": next_uid, "grace": grace,
		"grace_earned": grace_earned, "grace_spent": grace_spent, "score": score,
		"pending_boons": pending_boons, "boon_offer": boon_offer,
		"shop": shop, "charges": charges, "phase": phase, "status": status,
		"round": round_dict, "history": history, "best_spin": best_spin,
		"effect_totals": effect_totals, "legacy_awarded": legacy_awarded,
		# RNG state stored as strings: 64-bit values must not pass through floats.
		"reel_rng": [str(reel_rng.seed), str(reel_rng.state)],
		"meta_rng": [str(meta_rng.seed), str(meta_rng.state)],
	}

static func from_dict(d: Dictionary) -> RunState:
	if int(d.get("version", -1)) != VERSION:
		push_warning("RunState: unsupported save version %s" % d.get("version", "?"))
		return null
	var r := RunState.new()
	r.seed_value = int(d["seed"])
	r.machine = String(d["machine"])
	r.difficulty = String(d["difficulty"])
	r.pact = String(d.get("pact", "none"))
	r.practice = bool(d.get("practice", false))
	r.mode = String(d.get("mode", "standard"))
	r.chapter = String(d.get("chapter", ""))
	r.endless = bool(d.get("endless", false))
	r.vows = (d.get("vows", []) as Array).duplicate()
	r.unlocked.assign(d.get("unlocked", []))
	r.tileset = d.get("tileset", d.get("deck", {}))   # "deck" in saves from before the rename
	r.handle = String(d.get("handle", ""))
	r.pool = d.get("pool", [])
	r.round_index = int(d["round_index"])
	r.plan = d["plan"]
	r.wheels = d["wheels"]
	r.upgrades = d["upgrades"]
	r.next_uid = int(d["next_uid"])
	r.grace = int(d["grace"])
	r.grace_earned = int(d["grace_earned"])
	r.grace_spent = int(d["grace_spent"])
	r.score = int(d["score"])
	r.pending_boons = int(d["pending_boons"])
	r.boon_offer = d.get("boon_offer", [])
	r.shop = d.get("shop", {})
	r.charges = d.get("charges", {})
	r.phase = int(d["phase"])
	r.status = String(d.get("status", "active"))
	if d.get("round") != null:
		r.round = RoundState.from_dict(d["round"])
		if r.round == null:
			return null
	r.history = d.get("history", [])
	r.best_spin = int(d.get("best_spin", 0))
	r.effect_totals = d.get("effect_totals", {})
	r.legacy_awarded = int(d.get("legacy_awarded", 0))
	var rr: Array = d["reel_rng"]
	r.reel_rng.seed = String(rr[0]).to_int()
	r.reel_rng.state = String(rr[1]).to_int()
	var mr: Array = d["meta_rng"]
	r.meta_rng.seed = String(mr[0]).to_int()
	r.meta_rng.state = String(mr[1]).to_int()
	return r
