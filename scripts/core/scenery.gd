class_name Scenery
## Which background sits behind the machine at each point of a run: the
## chapter's own scene in the Chronicle, the Abyss once an endless run passes
## the round table, and in standard runs a hall that changes as the judgment
## deepens. Pure (no nodes), so tests can check every path exists.

const DEFAULT := "res://assets/source/background.png"
const DIR := "res://assets/scene/backgrounds/%s.png"
## Subtle animated atmosphere behind Hades per backdrop (CutsceneFX kinds,
## run at reduced density and strength), keyed by the file's base name.
const FX := {
	"background": ["dust", "mist"],
	"standard_meadows": ["petals", "dust", "godrays"],
	"standard_styx": ["mist", "souls", "water"],
	"standard_eclipse": ["embers", "ash", "redsky"],
	"abyss_01": ["souls", "mist", "embers"],
	"abyss_02": ["ash", "embers", "redsky", "heat"],
	"deluge": ["rain_light", "lightning_far", "mist"],
	"troy": ["embers", "smoke", "fireglow"],
	"thera": ["ash", "embers", "heat"],
	"athens": ["torchglow", "dust", "mist"],
	"vesuvius": ["ash", "embers", "redsky", "heat"],
	"justinian": ["mist", "dust", "flicker"],
	"mongols": ["smoke", "ash", "dust"],
	"black_death": ["mist", "gas", "flicker"],
	"thirty_years": ["smoke", "embers", "ash"],
	"lisbon": ["dust", "smoke", "embers"],
	"famine": ["rain_light", "mist"],
	"krakatoa": ["ash", "embers", "redsky"],
	"great_war": ["smoke", "ash", "film"],
	"influenza": ["mist", "dust", "film"],
}

static func fx_for(path: String) -> Array:
	return FX.get(path.get_file().get_basename(), [])

## Standard rounds I-X.
const HALL := ["", "", "", "standard_meadows", "standard_meadows", "standard_styx", "standard_styx", "standard_styx", "standard_eclipse", "standard_eclipse"]
## Abyss depths 1-3 use the first scene, deeper ones the darkest.
const ABYSS_SHALLOW := 3

static func backdrop_for(run: RunState) -> String:
	if run == null or run.is_tutorial():
		return DEFAULT
	if run.is_story():
		return String(ContentDB.db().chapter(run.chapter).get("background", DEFAULT))
	var i := run.round_index if run.round == null else run.round.index
	var table := ContentDB.db().round_count()
	if run.is_dive():
		return DIR % ("abyss_01" if i < table else "abyss_02")
	if i >= table:
		return DIR % ("abyss_01" if i - table < ABYSS_SHALLOW else "abyss_02")
	var name: String = HALL[mini(i, HALL.size() - 1)]
	return DEFAULT if name == "" else DIR % name
