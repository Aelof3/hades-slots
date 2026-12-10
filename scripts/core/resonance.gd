class_name Resonance
extends RefCounted
## Upgrade combinations. Every upgrade (except capacity) belongs to a family
## (`family` in upgrades.json). Owning several of a family awakens tiered
## resonance bonuses, and specific pairs of upgrades form duets
## (data/resonance.json). Capstone relics (`family_scale`) grow with the size
## of their family. All bonuses are expressed as ordinary effect kinds, so the
## SpinResolver needs no special handling.
##
## Counted: every run upgrade (Forge relics AND reel edits, kits, heirlooms)
## plus round boons while the round is live.

const SCALE_KIND := "family_scale"

static func data() -> Dictionary:
	return ContentDB.db().resonance

static func family_def(id: String) -> Dictionary:
	for f: Dictionary in data().get("families", []):
		if f["id"] == id:
			return f
	return {}

static func family_of(def: Dictionary) -> String:
	return String(def.get("family", ""))

## Owned upgrade counts per family.
static func counts(run: RunState) -> Dictionary:
	var db := ContentDB.db()
	var out := {}
	for u: Dictionary in run.upgrades:
		var f := family_of(db.upgrade(String(u["id"])))
		if f != "":
			out[f] = int(out.get(f, 0)) + 1
	if run.round != null and not run.round.finished:
		for b: Dictionary in run.round.boons:
			var f := family_of(db.upgrade(String(b["id"])))
			if f != "":
				out[f] = int(out.get(f, 0)) + 1
	return out

## Counts needed for each tier (Attunement lowers every threshold by one).
static func thresholds(run: RunState) -> Array[int]:
	var off := Dominion.rank(run.unlocked, "dom_attune")
	var out: Array[int] = []
	for t: Variant in data().get("thresholds", [2, 4, 6]):
		out.append(maxi(1, int(t) - off))
	return out

## Tiers awakened (0..3) for a family count.
static func tier_for(run: RunState, n: int) -> int:
	var t := 0
	for th in thresholds(run):
		if n >= th:
			t += 1
	return t

static func duet_ready(run: RunState, d: Dictionary) -> bool:
	for id: Variant in d["requires"]:
		if not run.owns(String(id)):
			return false
	return true

static func active_duets(run: RunState) -> Array:
	var out: Array = []
	for d: Dictionary in data().get("duets", []):
		if duet_ready(run, d):
			out.append(d)
	return out

## Effect entries granted by awakened tiers and duets.
static func effects(run: RunState, cnt: Dictionary) -> Array:
	var out: Array = []
	var idx := 0
	for f: Dictionary in data().get("families", []):
		var tiers: Array = f["tiers"]
		var t := mini(tier_for(run, int(cnt.get(f["id"], 0))), tiers.size())
		for ti in t:
			var tier: Dictionary = tiers[ti]
			for e: Dictionary in tier["effects"]:
				idx += 1
				out.append(Effects.make_entry("resonance", idx, "res_%s_%d" % [f["id"], ti + 1],
					"%s: %s" % [f["name"], tier["name"]], String(e["kind"]), (e["params"] as Dictionary).duplicate(), {}))
	for d: Dictionary in active_duets(run):
		for e: Dictionary in d["effects"]:
			idx += 1
			out.append(Effects.make_entry("resonance", idx, "duet_%s" % d["id"], String(d["name"]),
				String(e["kind"]), (e["params"] as Dictionary).duplicate(), {}))
	return out

## Turns a capstone (`family_scale`) entry into concrete effect entries.
static func expand_scale(entry: Dictionary, cnt: Dictionary) -> Array:
	var p: Dictionary = entry["params"]
	var n := int(cnt.get(String(p["family"]), 0))
	var out: Array = []
	var specs: Array = [{"kind": p["as"], "base": p.get("base", {}), "per": p.get("per", {})}]
	if p.has("extra"):
		specs.append(p["extra"])
	var i := 0
	for s: Dictionary in specs:
		var params: Dictionary = (s["base"] as Dictionary).duplicate()
		for k: Variant in s["per"]:
			params[k] = float(params.get(k, 0.0)) + float(s["per"][k]) * n
			if String(k) in ["pct", "chance"]:
				params[k] = mini(100, int(params[k]))
		var e := entry.duplicate()
		e["key"] = "%s#%d" % [entry["key"], i]
		e["kind"] = String(s["kind"])
		e["params"] = params
		out.append(e)
		i += 1
	return out

# ------------------------------------------------------------- display ---

## One-line hint for an offered upgrade: progress towards a tier or a duet.
static func card_hint(run: RunState, def: Dictionary) -> String:
	var parts: PackedStringArray = []
	var f := family_of(def)
	if f != "":
		var fd := family_def(f)
		var n := int(counts(run).get(f, 0))
		var th := thresholds(run)
		var next := ""
		for ti in th.size():
			if n + 1 == th[ti]:
				next = " - awakens %s" % (fd["tiers"] as Array)[ti]["name"]
		if n + 1 > th[th.size() - 1]:
			parts.append("[color=%s]%s %d - all tiers awake[/color]" % [fd["color"], String(fd["name"]).to_upper(), n + 1])
		else:
			parts.append("[color=%s]%s %d/%d%s[/color]" % [fd["color"], String(fd["name"]).to_upper(), n + 1, th[th.size() - 1], next])
	for d: Dictionary in data().get("duets", []):
		var req: Array = d["requires"]
		if not req.has(def["id"]) or duet_ready(run, d):
			continue
		var other := String(req[1] if req[0] == def["id"] else req[0])
		if run.owns(other):
			parts.append("[color=#7fe6ff]Completes duet: %s[/color]" % d["name"])
	return "\n".join(parts)

## BBCode lines describing every family and the duets for the inspector/Forge.
static func summary_lines(run: RunState, include_dormant: bool = true) -> PackedStringArray:
	var out: PackedStringArray = []
	var cnt := counts(run)
	var th := thresholds(run)
	for f: Dictionary in data().get("families", []):
		var n := int(cnt.get(f["id"], 0))
		var t := tier_for(run, n)
		if t == 0 and not include_dormant:
			continue
		var tiers: Array = f["tiers"]
		var segs: PackedStringArray = []
		for ti in tiers.size():
			var on := ti < t
			segs.append("[color=%s]%d %s[/color]" % ["#f0e6ff" if on else "#6f6688", th[ti], tiers[ti]["name"]])
		out.append("[color=%s][b]%s[/b][/color] %d  -  %s" % [f["color"], f["name"], n, "  |  ".join(segs)])
	for d: Dictionary in active_duets(run):
		out.append("[color=#7fe6ff][b]Duet: %s[/b][/color] - %s" % [d["name"], d["desc"]])
	return out
