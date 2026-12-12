extends Node
## Sound effects and music. Recorded sounds from assets/audio/sfx/<name>_<n>.ogg
## (imported from the audio packs by tools/import_audio.py) replace the
## procedurally synthesised fallback of the same name; several files per name
## are variants picked at random. Music tracks live in assets/audio/music/.

const RATE := 22050

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"

var _streams: Dictionary = {}
var _variants: Dictionary = {}       # name -> Array[AudioStream] (recorded)
var _track := ""
var _song := -1
var _players: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _last_play: Dictionary = {}
## Soundtrack playlists, found by file-name prefix in MUSIC_DIR so new songs
## join automatically (e.g. drop in "song-6_...mp3" or "upgrades-song-2_...mp3").
## A playlist keeps playing across screens that ask for it again; songs
## advance when one finishes. "menu" opens on The Final Gate Awaits.
const PREFIXES := {
	"gameplay": "song-",
	"upgrades": "upgrades-song-",
	"round_won": "round-completed-song-",
	"round_failed": "round-failed-song-",
	"urgent": "running-out-of-time-song-",
	"abyss": "abyss-track-",
}
const MENU_SONG := "song-2_The_Final_Gate_Awaits.mp3"
var _songs: Array = []          # current playlist (file names)
## Reel-spin sound presets (Settings > Reel sound): a loop while wheels turn
## plus an optional tick per tile. "classic" is the synthesised tick only.
const REEL_PRESETS := {
	"gears": "Clockwork gears", "ratchet": "Iron ratchet", "gacha": "Fortune wheel",
	"clock": "Ticking clock", "rotary": "Rotary dial", "classic": "Classic tick",
}
var _reel: AudioStreamPlayer
var _reel_tween: Tween

func _list(prefix: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(MUSIC_DIR)
	if dir == null:
		return out
	for f in dir.get_files():
		var base := f.trim_suffix(".import").trim_suffix(".remap")
		if base.begins_with(prefix) and (base.ends_with(".mp3") or base.ends_with(".ogg")) and not out.has(base):
			out.append(base)
	out.sort()
	return out

func _ready() -> void:
	_streams["tick"] = _tone([220.0], 0.06, 0.5, "click")
	_streams["stop"] = _tone([110.0, 165.0], 0.16, 0.7, "thud")
	_streams["ui"] = _tone([660.0], 0.05, 0.35, "click")
	_streams["elysium"] = _tone([523.25, 659.25, 783.99, 1046.5], 0.9, 0.45, "bell")
	_streams["asphodel"] = _tone([293.66, 349.23], 0.6, 0.35, "pad")
	_streams["tartarus"] = _tone([55.0, 58.27, 82.41], 0.9, 0.7, "growl")
	_streams["coin"] = _tone([1318.5, 1975.5], 0.25, 0.35, "bell")
	_streams["card"] = _tone([392.0, 587.33, 880.0], 0.5, 0.4, "bell")
	_streams["refund"] = _tone([440.0, 330.0], 0.35, 0.4, "pad")
	_streams["fail"] = _tone([98.0, 92.5, 73.4], 1.4, 0.6, "growl")
	_streams["win"] = _tone([392.0, 493.88, 587.33, 783.99, 987.77], 1.6, 0.45, "bell")
	_streams["hover"] = _tone([880.0, 1320.0], 0.035, 0.12, "click")
	_streams["commit"] = _tone([330.0, 660.0], 0.09, 0.25, "bell")
	_streams["charge"] = _tone([55.0, 110.0, 164.81], 0.45, 0.4, "rise")
	_streams["trigger"] = _tone([440.0, 659.25, 880.0], 0.25, 0.3, "bell")
	_streams["upgrade"] = _tone([392.0, 523.25, 783.99, 1046.5], 0.8, 0.4, "bell")
	_streams["jackpot"] = _tone([261.63, 392.0, 523.25, 659.25, 1046.5], 1.1, 0.4, "bell")
	# Spin drama: heavy reel clunk, tension riser, the salvation slam.
	_streams["slam"] = _tone([65.41, 98.0, 130.81], 0.38, 0.9, "thud")
	_streams["boom"] = _tone([36.71, 55.0, 73.42], 1.3, 0.95, "boom")
	_streams["riser"] = _tone([110.0, 164.81, 220.0, 329.63], 1.7, 0.35, "swell")
	_streams["salvation"] = _tone([261.63, 329.63, 392.0, 523.25, 659.25, 783.99, 1046.5], 2.0, 0.42, "bell")
	_load_recorded()
	_reel = AudioStreamPlayer.new()
	_reel.bus = "SFX"
	add_child(_reel)
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.stream = _drone()
	_music.volume_db = -8.0
	add_child(_music)
	_music.finished.connect(_next_song)

## Loads every recorded variant. Files are named <name>_<n>.ogg.
func _load_recorded() -> void:
	var dir := DirAccess.open(SFX_DIR)
	if dir == null:
		return
	var names: Array = []
	for f in dir.get_files():
		var base := f.trim_suffix(".import").trim_suffix(".remap")
		if base.ends_with(".ogg") and not names.has(base):
			names.append(base)
	names.sort()
	for f: String in names:
		var stream := load(SFX_DIR + f) as AudioStream
		if stream == null:
			continue
		var key := f.get_basename()
		key = key.substr(0, key.rfind("_"))
		if not _variants.has(key):
			_variants[key] = []
		(_variants[key] as Array).append(stream)

## Switches the music to a named playlist ("menu", "gameplay", "upgrades",
## "round_won", "round_failed", "urgent"); falls back to the gameplay songs,
## then to the synthesised drone.
func track(p_name: String) -> void:
	if p_name == _track and _music.playing:
		return
	_track = p_name
	# "chapter-N-": a Chronicle chapter's own tracks (see run_track).
	_songs = _list(p_name if p_name.begins_with("chapter-") else String(PREFIXES.get(p_name, "-none-")))
	if p_name == "menu":
		_songs = [MENU_SONG] if ResourceLoader.exists(MUSIC_DIR + MENU_SONG) else []
	if _songs.is_empty():
		_songs = _list(String(PREFIXES["gameplay"]))
	_song = -1
	_next_song()

## The playlist for a run's ordinary play: a Chronicle chapter's own music
## ("chapter-N-", N = its place in the Chronicle) when it has some, the
## Abyss tracks deep in a Dive or an endless run, else the gameplay songs.
func run_track(run: RunState) -> String:
	if run == null:
		return "gameplay"
	if run.is_story():
		var nm := chapter_track(run.chapter)
		if nm != "":
			return nm
	if run.is_dive() or Abyss.depth(run) > 0:
		if not _list(String(PREFIXES["abyss"])).is_empty():
			return "abyss"
	return "gameplay"

## "chapter-N-" for a chapter that has its own music, else "".
func chapter_track(chapter: String) -> String:
	var i := ContentDB.db().chapter_order.find(chapter)
	if i < 0:
		return ""
	var nm := "chapter-%d-" % (i + 1)
	return nm if not _list(nm).is_empty() else ""

func current_track() -> String:
	return _track

func _next_song() -> void:
	if not _songs.is_empty():
		_song = (_song + 1) % _songs.size()
		var path := MUSIC_DIR + String(_songs[_song])
		if ResourceLoader.exists(path):
			_music.stream = load(path)
			_music.volume_db = -6.0
			_music.play()
			return
	_music.stream = _drone()
	_music.volume_db = -8.0
	_music.play()

func reel_preset() -> String:
	var p := String(Persist.settings.get("reel_sound", "gears"))
	return p if REEL_PRESETS.has(p) else "gears"

## Starts the spinning-reel loop (if the preset has one).
func reel_start(pitch: float = 1.0) -> void:
	var v: Array = _variants.get("reel-" + reel_preset(), [])
	if v.is_empty():
		return
	if _reel_tween:
		_reel_tween.kill()
	var st: AudioStream = v[0]
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	if _reel.stream != st or not _reel.playing:
		_reel.stream = st
		_reel.play(randf() * maxf(0.0, st.get_length() - 0.5))
	_reel.volume_db = -3.0
	_reel.pitch_scale = pitch

## Fades the reel loop out (called when the last wheel lands).
func reel_stop(fade: float = 0.25) -> void:
	if not _reel.playing:
		return
	if _reel_tween:
		_reel_tween.kill()
	_reel_tween = create_tween()
	_reel_tween.tween_property(_reel, "volume_db", -40.0, fade)
	_reel_tween.tween_callback(_reel.stop)

## One tile passing the window.
func reel_tick(pitch: float = 1.0) -> void:
	var nm := "tick-" + reel_preset()
	if _variants.has(nm):
		play(nm, pitch)
	elif reel_preset() == "classic":
		play("tick", pitch)

## Name of the song playing now (for the settings/credits screens).
func song_title() -> String:
	if _song < 0 or _song >= _songs.size():
		return ""
	var f := String(_songs[_song]).get_basename()
	return f.substr(f.find("_") + 1).replace("_", " ")

## Per-sound loudness trims for recorded sounds that would otherwise dominate.
## Per-sound gain (dB) so recordings from different packs sit together
## (measured with ffmpeg ebur128: UI and mechanics around -20 LUFS, Hades'
## spells quieter, since they fire on most actions).
const TRIM_DB := {"card_hover": -12.0, "tick": -6.0, "ui": -5.0,
	"spell_bolt": -8.0, "spell_orb": -10.0, "spell_spiral": -6.0, "spell_beam": -8.0, "spell_fire": 2.0,
	"hold": -6.0, "release": -2.0, "nudge": -2.0, "deny": -4.0, "chains": -2.0,
	"shatter": -6.0, "plague": -3.0, "cursed": -4.0, "abyss": -4.0, "anvil": -6.0,
	"overtime": -3.0, "horn": -4.0, "page": -3.0, "achievement": 3.0}

func play(p_name: String, pitch: float = 1.0) -> void:
	if not _streams.has(p_name) and not _variants.has(p_name):
		return
	var now := Time.get_ticks_msec()
	var minimum := 55 if p_name.ends_with("hover") or p_name.begins_with("tick") else 20
	if now - int(_last_play.get(p_name, -1000)) < minimum:
		return
	_last_play[p_name] = now
	for p in _players:
		if not p.playing:
			if _variants.has(p_name):
				var v: Array = _variants[p_name]
				p.stream = v[randi() % v.size()]
			else:
				p.stream = _streams[p_name]
			p.pitch_scale = pitch
			p.volume_db = float(TRIM_DB.get(p_name, 0.0))
			p.play()
			return

func music(on: bool) -> void:
	if on and not _music.playing:
		_music.play()
	elif not on:
		_music.stop()

func _tone(freqs: Array, dur: float, amp: float, shape: String) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var seed_noise := 12345
	for i in n:
		var t := float(i) / RATE
		var env := 1.0
		match shape:
			"rise": env = sin(PI * t / dur) * 0.8
			"click": env = exp(-t * 60.0)
			"thud": env = exp(-t * 22.0)
			"bell": env = exp(-t * 3.2) * minf(1.0, t * 200.0)
			"pad": env = sin(PI * t / dur)
			"growl": env = exp(-t * 2.0) * minf(1.0, t * 30.0)
			"boom": env = exp(-t * 3.6) * minf(1.0, t * 400.0)
			"swell": env = pow(t / dur, 2.2) * minf(1.0, (dur - t) * 40.0)
		var v := 0.0
		for fi in freqs.size():
			var f: float = freqs[fi]
			if shape == "rise": f *= 0.65 + t / dur
			if shape == "swell": f *= 0.6 + 0.7 * t / dur
			if shape == "boom": f *= 1.0 - 0.35 * minf(1.0, t / 0.5)
			var start := 0.0 if shape != "bell" else fi * 0.05
			if t < start:
				continue
			v += sin(TAU * f * (t - start)) * (1.0 if shape != "bell" else exp(-(t - start) * 2.5))
			if shape == "growl":
				v += 0.35 * sin(TAU * f * 2.01 * t)
		v /= maxf(1.0, freqs.size() * 0.8)
		if shape == "boom":
			seed_noise = (seed_noise * 1103515245 + 12345) & 0x7fffffff
			v += (float(seed_noise % 2000) / 1000.0 - 1.0) * 0.9 * exp(-t * 26.0)
		if shape == "click" or shape == "thud":
			seed_noise = (seed_noise * 1103515245 + 12345) & 0x7fffffff
			v += (float(seed_noise % 2000) / 1000.0 - 1.0) * 0.3
		var s := int(clampf(v * env * amp, -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w

## A slow, looping minor-key drone with a distant bell.
func _drone() -> AudioStreamWAV:
	var dur := 12.0
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var chord := [55.0, 82.41, 110.0, 130.81]
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for ci in chord.size():
			var f: float = chord[ci]
			var lfo := 0.6 + 0.4 * sin(TAU * t / dur * (ci + 1))
			v += sin(TAU * f * t) * lfo * 0.25
		var bt := fmod(t, 6.0)
		v += sin(TAU * 659.25 * bt) * exp(-bt * 1.5) * 0.12
		data.encode_s16(i * 2, int(clampf(v * 0.5, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w

func _exit_tree() -> void:
	# Release active playback before the audio server tears down at exit.
	for player in _players:
		player.stop()
		player.stream = null
	if is_instance_valid(_music):
		_music.stop()
		_music.stream = null
	if is_instance_valid(_reel):
		_reel.stop()
		_reel.stream = null
	_streams.clear()
	_variants.clear()

## Names that have recorded (pack) sounds loaded.
func recorded_names() -> Array:
	return _variants.keys()
