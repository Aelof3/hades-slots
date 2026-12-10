class_name WheelOps
extends RefCounted
## Static helpers for wheels. A wheel is an Array of tile Dictionaries:
##   {"uid": int, "type": String, "w": float}
## "uid" is a stable identifier, "w" an optional per-tile landing weight (default 1).
## A machine is an Array of wheels.

## Replacement priority when an effect replaces "any" tile: worst tiles first.
const REPLACE_PRIORITY: Array[String] = ["void", "tartarus", "obol", "asphodel", "key", "elysium"]

static func make_tile(uid: int, type: String) -> Dictionary:
	return {"uid": uid, "type": type, "w": 1.0}

static func copy_wheels(wheels: Array) -> Array:
	return wheels.duplicate(true)

static func count_type(wheel: Array, type: String) -> int:
	var c := 0
	for t: Dictionary in wheel:
		if t["type"] == type:
			c += 1
	return c

static func types_present(wheel: Array) -> Array[String]:
	var out: Array[String] = []
	for t: Dictionary in wheel:
		var ty: String = t["type"]
		if not out.has(ty):
			out.append(ty)
	return out

static func composition(wheel: Array) -> Dictionary:
	var out := {}
	for t: Dictionary in wheel:
		var ty: String = t["type"]
		out[ty] = int(out.get(ty, 0)) + 1
	return out

static func all_of_type(wheel: Array, type: String) -> bool:
	if wheel.is_empty():
		return false
	for t: Dictionary in wheel:
		if t["type"] != type:
			return false
	return true

## Inserts `count` tiles spread evenly through the wheel (deterministic positions).
static func add_tiles(wheel: Array, type: String, count: int, uid_source: Callable) -> void:
	for i in count:
		var pos := int(((i + 1) * (wheel.size() + 1)) / (count + 1))
		pos = clampi(pos, 0, wheel.size())
		wheel.insert(pos, make_tile(int(uid_source.call()), type))

## Replaces up to `count` tiles of `from` (or "any_non_wild" by priority) with `to`.
## count < 0 means all. Returns the number replaced.
static func replace_tiles(wheel: Array, from: String, to: String, count: int) -> int:
	var order: Array[String] = []
	if from == "any_non_wild":
		for p in REPLACE_PRIORITY:
			if p != to:
				order.append(p)
	else:
		order.append(from)
	var replaced := 0
	for ty in order:
		for t: Dictionary in wheel:
			if count >= 0 and replaced >= count:
				return replaced
			if t["type"] == ty:
				t["type"] = to
				replaced += 1
	return replaced

static func replace_all(wheel: Array, to: String) -> int:
	for t: Dictionary in wheel:
		t["type"] = to
	return wheel.size()

static func remove_one(wheel: Array, type: String) -> bool:
	if wheel.size() <= 1:
		return false
	for i in wheel.size():
		if wheel[i]["type"] == type:
			wheel.remove_at(i)
			return true
	return false

static func remove_by_uid(wheel: Array, uid: int) -> bool:
	if wheel.size() <= 1:
		return false
	for i in wheel.size():
		if int(wheel[i]["uid"]) == uid:
			wheel.remove_at(i)
			return true
	return false

## Copies a tile of `type` `copies` times, placed directly after the original.
static func duplicate_type(wheel: Array, type: String, copies: int, uid_source: Callable) -> bool:
	for i in wheel.size():
		if wheel[i]["type"] == type:
			for c in copies:
				var t := make_tile(int(uid_source.call()), type)
				t["w"] = float(wheel[i].get("w", 1.0))
				wheel.insert(i + 1, t)
			return true
	return false

## Moves a tile from index `from_idx` to `to_idx` (repositioning).
static func move_tile(wheel: Array, from_idx: int, to_idx: int) -> void:
	if from_idx < 0 or from_idx >= wheel.size():
		return
	var t: Dictionary = wheel[from_idx]
	wheel.remove_at(from_idx)
	wheel.insert(clampi(to_idx, 0, wheel.size()), t)

static func swap_tiles(wheel: Array, a: int, b: int) -> void:
	var t: Dictionary = wheel[a]
	wheel[a] = wheel[b]
	wheel[b] = t

## Copies `source` onto `dest` with fresh uids.
static func copy_wheel_into(source: Array, uid_source: Callable) -> Array:
	var out: Array = []
	for t: Dictionary in source:
		var nt := make_tile(int(uid_source.call()), String(t["type"]))
		nt["w"] = float(t.get("w", 1.0))
		out.append(nt)
	return out

## Single mode: neighbours of the first Elysium tile with a non-Elysium neighbour become Elysium.
## Ring mode: every Asphodel adjacent to an Elysium becomes Elysium (computed from the original state).
static func adjacency_bless(wheel: Array, mode: String) -> int:
	var n := wheel.size()
	if n < 2:
		return 0
	var changed := 0
	if mode == "ring":
		var to_change: Array[int] = []
		for i in n:
			if wheel[i]["type"] != "asphodel":
				continue
			if wheel[(i + n - 1) % n]["type"] == "elysium" or wheel[(i + 1) % n]["type"] == "elysium":
				to_change.append(i)
		for i in to_change:
			wheel[i]["type"] = "elysium"
			changed += 1
		return changed
	for i in n:
		if wheel[i]["type"] != "elysium":
			continue
		var targets: Array[int] = []
		for j in [(i + n - 1) % n, (i + 1) % n]:
			var ty: String = wheel[j]["type"]
			if ty != "elysium" and ty != "wild":
				targets.append(j)
		if targets.is_empty():
			continue
		for j in targets:
			wheel[j]["type"] = "elysium"
			changed += 1
		return changed
	return changed

static func ring_candidates(wheel: Array) -> int:
	var n := wheel.size()
	var c := 0
	for i in n:
		if wheel[i]["type"] == "asphodel" and (wheel[(i + n - 1) % n]["type"] == "elysium" or wheel[(i + 1) % n]["type"] == "elysium"):
			c += 1
	return c

static func single_bless_possible(wheel: Array) -> bool:
	var n := wheel.size()
	if n < 2:
		return false
	for i in n:
		if wheel[i]["type"] != "elysium":
			continue
		for j in [(i + n - 1) % n, (i + 1) % n]:
			var ty: String = wheel[j]["type"]
			if ty != "elysium" and ty != "wild":
				return true
	return false

static func neighbor_types(wheel: Array, idx: int) -> Array[String]:
	var n := wheel.size()
	if n < 2:
		return []
	return [String(wheel[(idx + n - 1) % n]["type"]), String(wheel[(idx + 1) % n]["type"])]
