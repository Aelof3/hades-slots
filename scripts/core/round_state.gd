class_name RoundState
extends RefCounted
## All state local to one round. Discarded at round end, which is how boons
## and temporary wheel changes expire: they only ever touch this object.
##
## A round gives a fixed number of spins to reach a soul target. Souls saved
## fill the round's experience bar; every 20% of the target earns a boon card.

var index: int = 0
var target: int = 0
var spins_total: int = 0
var spins_used: int = 0
var souls: int = 0                      # progress towards the target (the experience bar)
var cards_given: int = 0                # boon thresholds already paid (0..4)
var conditions: Array[String] = []
var cond_params: Dictionary = {}
var objective: Dictionary = {}          # {id, n, reward, status: active|done|failed}
var wheels: Array = []                  # round-local derived wheels
var stops: Array = []                   # current top-row stop per wheel
var boons: Array = []                   # [{id, targets}] round-scoped boons
var holds_used: int = 0
var nudges_used: int = 0
var held: Array = []                    # wheel indices held for the next spin
var pending: Dictionary = {}            # spin result awaiting collection
var counters: Dictionary = {}           # per-round effect state (streaks, once-per-round flags)
var finished: bool = false
var outcome: String = ""                # "" | victory | defeat
var stats: Dictionary = {}

func _init() -> void:
	stats = {
		"best_spin": 0, "lines": 0, "max_lines": 0, "longest": 0, "points": 0, "claimed": 0,
		"wagers_won": 0, "wagers_lost": 0, "nudges": 0, "holds": 0, "effects": {}, "dead_spins": 0,
	}

func spins_left() -> int:
	return spins_total - spins_used

func add_effect_stat(id: String, amount: int) -> void:
	var eff: Dictionary = stats["effects"]
	eff[id] = int(eff.get(id, 0)) + amount

func to_dict() -> Dictionary:
	return {
		"index": index, "target": target, "spins_total": spins_total, "spins_used": spins_used, "souls": souls,
		"cards_given": cards_given, "conditions": Array(conditions), "cond_params": cond_params,
		"objective": objective, "wheels": wheels, "stops": stops, "boons": boons, "holds_used": holds_used,
		"nudges_used": nudges_used, "held": held, "pending": pending, "counters": counters,
		"finished": finished, "outcome": outcome, "stats": stats,
	}

static func from_dict(d: Dictionary) -> RoundState:
	var r := RoundState.new()
	r.index = int(d["index"])
	r.target = int(d["target"])
	r.spins_total = int(d["spins_total"])
	r.spins_used = int(d.get("spins_used", 0))
	r.souls = int(d.get("souls", 0))
	r.cards_given = int(d.get("cards_given", 0))
	r.conditions.assign(d.get("conditions", []))
	r.cond_params = d.get("cond_params", {})
	r.objective = d.get("objective", {})
	r.wheels = d.get("wheels", [])
	r.stops = d.get("stops", [])
	r.boons = d.get("boons", [])
	r.holds_used = int(d.get("holds_used", 0))
	r.nudges_used = int(d.get("nudges_used", 0))
	r.held = d.get("held", [])
	r.pending = d.get("pending", {})
	r.counters = d.get("counters", {})
	r.finished = bool(d.get("finished", false))
	r.outcome = String(d.get("outcome", ""))
	var st: Dictionary = d.get("stats", {})
	for k: String in st:
		r.stats[k] = st[k]
	return r
