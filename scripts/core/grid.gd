class_name Grid
extends RefCounted
## Grid geometry: wheels are tile strips; a stop is the strip index shown in
## the TOP visible row, so the visible window of wheel c is
## strip[stop + 0 .. stop + rows - 1]. Paylines are lists of (column, row)
## cells read left to right. Every visible row is a payline; extra line
## patterns (bought as upgrades) trace shapes across the rows.

const MAX_WHEELS := 10
const MAX_ROWS := 5
const LINE_SYMBOLS: Array[String] = ["elysium", "asphodel", "tartarus", "obol"]

## Line patterns beyond the horizontal rows.
const PATTERNS := {
	"serpent": {"name": "The Serpent", "min_rows": 2, "desc": "Zig-zags between two middle rows."},
	"descent": {"name": "The Descent", "min_rows": 3, "desc": "Falls diagonally from the top row, bouncing off the bottom."},
	"ascent": {"name": "The Ascent", "min_rows": 3, "desc": "Climbs diagonally from the bottom row, bouncing off the top."},
	"valley": {"name": "The Valley", "min_rows": 3, "desc": "A V: high at both ends, dipping to the bottom row in the middle."},
	"crown": {"name": "The Crown", "min_rows": 3, "desc": "A peak: low at both ends, rising to the top row in the middle."},
	"chalice": {"name": "The Chalice", "min_rows": 3, "desc": "A repeating W.", "cycle": [0.0, 1.0, 0.5, 1.0]},
	"steps": {"name": "The Stair", "min_rows": 3, "desc": "Descends two wheels at a time, then climbs back.", "cycle": [0.0, 0.0, 0.5, 0.5, 1.0, 1.0, 0.5, 0.5]},
	"twin_peaks": {"name": "The Twin Peaks", "min_rows": 3, "desc": "A repeating M.", "cycle": [1.0, 0.0, 0.5, 0.0]},
}
const PATTERN_ORDER: Array[String] = ["serpent", "descent", "ascent", "valley", "crown", "chalice", "steps", "twin_peaks"]

static func tile_at(wheels: Array, stops: Array, c: int, r: int) -> Dictionary:
	var w: Array = wheels[c]
	if w.is_empty():
		return {"uid": -1, "type": "void"}
	return w[posmod(int(stops[c]) + r, w.size())]

## Visible tiles as [column][row].
static func window(wheels: Array, stops: Array, rows: int) -> Array:
	var out: Array = []
	for c in wheels.size():
		var col: Array = []
		for r in rows:
			col.append(tile_at(wheels, stops, c, r))
		out.append(col)
	return out

static func _bounce(c: int, rows: int) -> int:
	var period := 2 * (rows - 1)
	var k := c % period
	return k if k < rows else period - k

## Row index used by `pattern` at column c (or -1 when the pattern needs more rows).
static func pattern_row(pattern: String, c: int, cols: int, rows: int) -> int:
	var def: Dictionary = PATTERNS.get(pattern, {})
	if def.is_empty() or rows < int(def["min_rows"]):
		return -1
	match pattern:
		"serpent":
			@warning_ignore("integer_division")
			var top := maxi(0, (rows - 2) / 2)
			return top + c % 2
		"descent":
			return _bounce(c, rows)
		"ascent":
			return rows - 1 - _bounce(c, rows)
		"valley", "crown":
			var m := (cols - 1) / 2.0
			var depth := 0.0 if m <= 0.0 else 1.0 - absf(c - m) / m
			var r := int(round((rows - 1) * depth))
			return r if pattern == "valley" else rows - 1 - r
	if def.has("cycle"):
		var cyc: Array = def["cycle"]
		return int(round(float(cyc[c % cyc.size()]) * (rows - 1)))
	return -1

## Active paylines: one per visible row, then owned patterns (skipping any
## that need more rows than are visible).
## Each line: {id, name, cells: Array[Vector2i]}
static func lines(cols: int, rows: int, patterns: Array) -> Array:
	var out: Array = []
	for r in rows:
		var cells: Array[Vector2i] = []
		for c in cols:
			cells.append(Vector2i(c, r))
		out.append({"id": "row%d" % r, "name": "Row %d" % (r + 1), "cells": cells})
	for p in PATTERN_ORDER:
		if not patterns.has(p) or rows < int(PATTERNS[p]["min_rows"]):
			continue
		var cells2: Array[Vector2i] = []
		for c in cols:
			cells2.append(Vector2i(c, pattern_row(p, c, cols, rows)))
		out.append({"id": p, "name": String(PATTERNS[p]["name"]), "cells": cells2})
	return out

## Reads a line of categories left to right. Wilds substitute for anything;
## a line of only wilds counts as Elysium. Returns {symbol, length}.
static func read_line(cats: Array) -> Dictionary:
	var sym := ""
	var n := 0
	for c: String in cats:
		if c == "wild":
			n += 1
			continue
		if c == "fury":
			# A Fury is a wild for Tartarus only: it commits the line to Tartarus.
			if sym == "" or sym == "tartarus":
				sym = "tartarus"
				n += 1
				continue
			break
		if not LINE_SYMBOLS.has(c):
			break
		if sym == "":
			sym = c
			n += 1
		elif c == sym:
			n += 1
		else:
			break
	if sym == "" and n > 0:
		sym = "elysium"
	return {"symbol": sym, "length": n}

## Every run on a line, anywhere along it (a run of 3+ pays wherever it sits):
## ELY OBL ELY ELY ELY pays the three Elysium. Runs are maximal; Wilds where a
## run breaks are shared with the next run, so in ASP ASP WILD ELY ELY the
## Wild completes both the Asphodel and the Elysium line. Tiles that are not
## line symbols just separate runs. [{symbol, length, start}]
static func read_runs(cats: Array) -> Array:
	var out: Array = []
	var start := 0
	while start < cats.size():
		var rd := read_line(cats.slice(start))
		var n := int(rd["length"])
		if n == 0:
			start += 1
			continue
		rd["start"] = start
		out.append(rd)
		var stop := start + n
		if stop >= cats.size():
			break
		# The trailing Wilds of this run (never all of it) open the next run.
		var j := stop
		while j > start and String(cats[j - 1]) == "wild":
			j -= 1
		start = stop if (j == stop or j == start) else j
	return out

# ---------------------------------------------------------------- combos ---

## Symbol shared by `cells` (Wilds match anything), or "" when they differ.
## Only line symbols count; all-Wild cells read as Elysium.
static func shared_symbol(cats: Array, cells: Array) -> String:
	var sym := ""
	for cell: Vector2i in cells:
		var c := String((cats[cell.x] as Array)[cell.y])
		if c == "wild":
			continue
		if c == "fury":
			c = "tartarus"
		if not LINE_SYMBOLS.has(c):
			return ""
		if sym == "":
			sym = c
		elif sym != c:
			return ""
	return "elysium" if sym == "" else sym

## Finds a grid-shape combo. Returns {symbol, cells} or {} when absent.
## `wins` is the evaluated winning-line list (for line-based combos); shapes
## made of `skip` (Tartarus while it claims) are ignored.
static func find_combo(check: String, cats: Array, rows: int, wins: Array, skip: String = "") -> Dictionary:
	var cols := cats.size()
	var tries: Array = []
	match check:
		"pillar":
			for c in cols:
				var cells: Array = []
				for r in rows:
					cells.append(Vector2i(c, r))
				tries.append(cells)
		"block":
			for c in cols - 1:
				for r in rows - 1:
					tries.append([Vector2i(c, r), Vector2i(c + 1, r), Vector2i(c, r + 1), Vector2i(c + 1, r + 1)])
		"corners":
			if rows >= 2:
				tries.append([Vector2i(0, 0), Vector2i(cols - 1, 0), Vector2i(0, rows - 1), Vector2i(cols - 1, rows - 1)])
		"cross":
			for c in range(1, cols - 1):
				for r in range(1, rows - 1):
					tries.append([Vector2i(c, r), Vector2i(c - 1, r), Vector2i(c + 1, r), Vector2i(c, r - 1), Vector2i(c, r + 1)])
		"host":
			var cells2: Array = []
			for c in cols:
				for r in rows:
					var t := String((cats[c] as Array)[r])
					if t == "elysium" or t == "wild":
						cells2.append(Vector2i(c, r))
			return {"symbol": "elysium", "cells": cells2} if cells2.size() >= 5 else {}
		"balance":
			var seen := {}
			var cells3: Array = []
			for w: Dictionary in wins:
				seen[String(w["symbol"])] = true
				cells3.append_array(w["cells"])
			return {"symbol": "elysium", "cells": cells3} if seen.has("elysium") and seen.has("asphodel") and seen.has("tartarus") else {}
		"unanimous":
			if rows < 2:
				return {}
			var won := {}
			var cells4: Array = []
			for w: Dictionary in wins:
				if int(w["claim"]) == 0 and String(w["line"]).begins_with("row"):
					won[w["line"]] = true
					cells4.append_array(w["cells"])
			return {"symbol": "elysium", "cells": cells4} if won.size() == rows else {}
	for cells5: Array in tries:
		var sym := shared_symbol(cats, cells5)
		if sym != "" and sym != skip:
			return {"symbol": sym, "cells": cells5}
	return {}
