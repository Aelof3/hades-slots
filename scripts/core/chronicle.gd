class_name Chronicle
extends RefCounted
## Story-mode progress stored in the profile under "story":
##   {"cleared": [chapter ids], "best": {chapter id: best score}}
## Chapters unlock in order: each requires the previous one cleared.

static func _story(profile: Dictionary) -> Dictionary:
	var s: Dictionary = profile.get("story", {})
	if not s.has("cleared"):
		s["cleared"] = []
	if not s.has("best"):
		s["best"] = {}
	profile["story"] = s
	return s

static func cleared(profile: Dictionary) -> Array:
	return _story(profile)["cleared"]

static func is_cleared(profile: Dictionary, id: String) -> bool:
	return cleared(profile).has(id)

static func is_unlocked(profile: Dictionary, id: String) -> bool:
	var order := ContentDB.db().chapter_order
	var i := order.find(id)
	if i <= 0:
		return i == 0
	return is_cleared(profile, order[i - 1])

static func best(profile: Dictionary, id: String) -> int:
	return int((_story(profile)["best"] as Dictionary).get(id, 0))

## Records a cleared chapter. Returns true on the first clear.
static func record_clear(profile: Dictionary, id: String, score: int) -> bool:
	var s := _story(profile)
	var b: Dictionary = s["best"]
	b[id] = maxi(int(b.get(id, 0)), score)
	var c: Array = s["cleared"]
	if c.has(id):
		return false
	c.append(id)
	return true

static func next_chapter(id: String) -> String:
	var order := ContentDB.db().chapter_order
	var i := order.find(id)
	return order[i + 1] if i >= 0 and i + 1 < order.size() else ""

static func total_souls(id: String) -> int:
	var t := 0
	for w: Dictionary in ContentDB.db().chapter_waves(id):
		t += int(w["target"])
	return t
