extends RefCounted
## The game's music, written as notes, until the owner's own tracks are in.
## tools/bake_sounds.gd plays it into assets/sound/music/.
##
## Notes read "E5:3": its name and how many eighths it lasts; "-" is a rest. A bar has eight,
## and each line below is a bar or two. A track is one voice with one of:
##   notes  a melody
##   arp    for each eighth, which note of the bar's chord to play, or "-"
##   bass   the root (1) or the fifth (5) of the chord, with lengths
##   hold   the whole chord, for the whole bar
##   beat   "x" on the eighths it is struck

## Raise it when play() changes how a tune sounds: the files are then out of date.
const VERSION := 1
const RATE := 22050

const VOICES := {
	# A music box. Its decay lets it ring past the note.
	"box": {"wave": "sine", "harmonics": [0.28, 0.1, 0.12], "decay": 3.2, "ring": 1.2, "volume": 0.3, "echo": [3, 0.28, 2]},
	"bell": {"wave": "sine", "harmonics": [0.0, 0.18], "decay": 4.5, "ring": 0.9, "volume": 0.09, "echo": [3, 0.35, 2]},
	"star": {"wave": "sine", "harmonics": [0.3, 0.0, 0.14], "decay": 3.5, "ring": 1.4, "volume": 0.17, "echo": [3, 0.4, 3]},
	"pluck": {"wave": "square", "duty": 0.25, "lowpass": 2400.0, "attack": 0.006, "decay": 5.0, "ring": 0.25, "volume": 0.2, "echo": [3, 0.25, 2]},
	"tick": {"wave": "square", "duty": 0.5, "lowpass": 1300.0, "attack": 0.006, "decay": 9.0, "ring": 0.1, "volume": 0.09},
	"low": {"wave": "triangle", "harmonics": [0.0, 0.1], "adsr": [0.03, 0.2, 0.75, 0.12], "volume": 0.34},
	"bass": {"wave": "triangle", "adsr": [0.012, 0.25, 0.7, 0.06], "volume": 0.36},
	"pulse": {"wave": "square", "lowpass": 420.0, "adsr": [0.01, 0.1, 0.6, 0.06], "volume": 0.26},
	"pad": {"wave": "square", "lowpass": 650.0, "adsr": [0.35, 0.0, 1.0, 0.5], "ring": 0.3, "volume": 0.055},
	"kick": {"wave": "sine", "freq": [120.0, 48.0], "decay": 16.0, "ring": 0.1, "volume": 0.35},
	"hat": {"wave": "noise", "highpass": 5000.0, "decay": 55.0, "volume": 0.05, "seed": 9},
}

## The bass note, then the chord above it.
const CHORDS := {
	"C": ["C2", "G3", "C4", "E4"],
	"Dm": ["D2", "A3", "D4", "F4"],
	"Dm7": ["D2", "A3", "C4", "F4"],
	"Em": ["E2", "G3", "B3", "E4"],
	"E": ["E2", "G#3", "B3", "E4"],
	"F": ["F2", "A3", "C4", "F4"],
	"Fmaj7": ["F2", "A3", "C4", "E4"],
	"G": ["G2", "G3", "B3", "D4"],
	"Gm": ["G2", "G3", "Bb3", "D4"],
	"Am": ["A2", "A3", "C4", "E4"],
	"A": ["A2", "A3", "C#4", "E4"],
	"Bb": ["Bb2", "F3", "Bb3", "D4"],
}

## Two worlds waiting: a music box, a low voice answering where it rests. It goes round.
const MENU := {
	"bpm": 80.0, "loops": true, "rms_db": -21.0,
	"chords": "Am Fmaj7 C G Am Fmaj7 Dm7 E F G C Am Dm7 G C E",
	"tracks": [
		{"voice": "box", "notes": "A4:1 C5:1 E5:4 D5:1 C5:1  E5:3 C5:1 A4:4"
			+ " G4:1 C5:1 E5:4 F5:1 E5:1  D5:6 -:2"
			+ " A4:1 C5:1 E5:4 G5:1 E5:1  A5:3 G5:1 E5:2 C5:2"
			+ " F5:3 E5:1 D5:2 C5:2  B4:5 B4:1 C5:1 D5:1"
			+ " C6:3 A5:1 F5:2 A5:2  B5:3 G5:1 D5:4"
			+ " G5:3 E5:1 C5:2 E5:2  E5:6 -:2"
			+ " F5:2 A5:2 C6:3 A5:1  B5:3 A5:1 G5:4"
			+ " E5:2 G5:2 C5:4  B4:3 C5:1 B4:2 G#4:2"},
		{"voice": "low", "notes": "-:24 -:4 B3:1 D4:1 G3:2 -:24 -:2 E3:2 G#3:2 B3:2 -:24 -:4 A3:1 C4:1 E3:2 -:24 -:4 E3:4"},
		{"voice": "bell", "arp": "- 1 2 - 0 2 - 1", "up": 2},
		{"voice": "pad", "hold": true},
		{"voice": "bass", "bass": "1:5 5:3"},
	],
}

## The light world: curious, on its toes.
const STAGE_1 := {
	"bpm": 100.0, "loops": false, "rms_db": -20.0,
	"chords": "C Am F G C Em F G Am Em F C Dm Em F G C",
	"tracks": [
		{"voice": "pluck", "notes": "-:1 E5:1 G5:1 E5:1 C6:2 B5:1 G5:1  A5:2 E5:2 -:1 C5:1 D5:1 E5:1"
			+ " F5:2 A5:1 F5:1 C5:2 F5:1 E5:1  D5:4 -:4"
			+ " -:1 E5:1 G5:1 E5:1 C6:2 D6:1 C6:1  B5:2 G5:2 -:1 E5:1 G5:1 B5:1"
			+ " A5:2 G5:1 F5:1 E5:2 C5:2  D5:3 E5:1 D5:4"
			+ " E5:2 A5:2 C6:3 B5:1  B5:2 G5:2 E5:4"
			+ " A5:2 F5:2 C5:1 D5:1 F5:2  E5:4 -:4"
			+ " D5:1 F5:1 A5:2 -:2 A5:1 G5:1  E5:1 G5:1 B5:2 -:2 B5:1 A5:1"
			+ " A5:1 C6:1 A5:1 F5:1 C5:2 D5:1 E5:1  D5:2 G5:2 B4:4  C5:8"},
		{"voice": "tick", "arp": "0 2 1 2 0 2 1 2", "up": 1, "rest_last": true},
		{"voice": "pad", "hold": true},
		{"voice": "bass", "bass": "1:3 1:1 5:2 1:2"},
		{"voice": "hat", "beat": "..x...x.", "rest_last": true},
	],
}

## The dark world: slow and deep, with stars far above.
const STAGE_2 := {
	"bpm": 90.0, "loops": false, "rms_db": -20.0,
	"chords": "Dm Dm Bb Bb Gm Gm A A Dm F Bb C Gm Dm A A Dm",
	"tracks": [
		{"voice": "low", "notes": "D4:6 E4:2  F4:4 E4:2 D4:2  F4:6 G4:2  D4:8"
			+ " G4:4 A4:2 Bb4:2  D4:6 -:2  E4:4 F4:2 E4:2  C#4:6 -:2"
			+ " A4:6 G4:2  F4:4 G4:2 A4:2  Bb4:4 A4:2 F4:2  G4:6 E4:2"
			+ " Bb4:3 A4:1 G4:4  F4:3 E4:1 D4:4  E4:4 G4:2 E4:2  C#4:4 E4:4  D4:8"},
		{"voice": "star", "notes": "-:3 A5:1 D6:1 -:3  -:8  -:3 F5:1 Bb5:1 -:3  -:4 D6:1 C6:1 A5:2"
			+ " -:3 G5:1 D6:1 -:3  -:4 Bb5:1 G5:1 D5:2  -:3 E5:1 A5:1 -:3  -:4 E6:1 C#6:1 A5:2"
			+ " -:3 D6:1 F6:1 -:3  -:5 C6:1 A5:2  -:3 D6:1 F6:1 -:3  -:4 E6:1 C6:1 G5:2"
			+ " -:3 G5:1 D6:1 -:3  -:4 A5:1 F5:1 D5:2  -:3 E5:1 A5:1 -:3  -:4 E6:1 C#6:1 A5:2  -:2 A5:1 D6:5"},
		{"voice": "pad", "hold": true},
		{"voice": "pulse", "bass": "1:1 -:1 1:1 1:1 -:1 1:1 5:1 -:1", "last": "1:8"},
	],
}

## Both: a bright call, a dark answer, and at the end the two together.
const STAGE_3 := {
	"bpm": 110.0, "loops": false, "rms_db": -20.0,
	"chords": "C G Am Em C G Am E F G Dm Am F G E E Am F C G C",
	"tracks": [
		{"voice": "pluck", "notes": "G5:1 E5:1 G5:1 C6:3 B5:1 A5:1  B5:2 G5:2 D5:3 -:1  -:16"
			+ " G5:1 E5:1 G5:1 C6:3 D6:1 E6:1  D6:2 B5:2 G5:3 -:1  -:16"
			+ " A5:2 F5:1 A5:1 C6:2 A5:2  B5:2 G5:1 B5:1 D6:3 -:1  -:16"
			+ " C6:2 A5:1 F5:1 A5:2 C6:2  D6:2 B5:1 G5:1 D5:3 -:1  -:16"
			+ " E5:2 A5:2 C6:3 B5:1  A5:2 F5:2 C5:4  G5:2 E5:2 C5:3 D5:1  D5:4 B4:4  C5:8"},
		{"voice": "low", "notes": "-:16  A3:1 C4:1 E4:1 A4:3 G4:1 E4:1  G4:2 E4:2 B3:3 -:1"
			+ " -:16  A3:1 C4:1 E4:1 A4:3 B4:1 C5:1  B4:2 G#4:2 E4:3 -:1"
			+ " -:16  F4:2 D4:1 F4:1 A4:2 F4:2  E4:2 C4:1 E4:1 A4:3 -:1"
			+ " -:16  G#3:1 B3:1 E4:1 G#4:3 F4:1 E4:1  D4:2 B3:2 E3:3 -:1"
			+ " A3:4 C4:4  C4:4 A3:4  E4:4 G3:4  B3:4 D4:4  E4:8"},
		{"voice": "tick", "arp": "0 - 1 2 - 1 2 -", "up": 1, "rest_last": true},
		{"voice": "pad", "hold": true},
		{"voice": "bass", "bass": "1:3 1:3 5:2", "last": "1:8"},
		{"voice": "kick", "beat": "x...x...", "rest_last": true},
		{"voice": "hat", "beat": "..x...x.", "rest_last": true},
	],
}


## Every tune by the name of its file, with all it is played from.
static func all() -> Dictionary:
	var made := {}
	var tunes := {"menu": MENU, "stage_1": STAGE_1, "stage_2": STAGE_2, "stage_3": STAGE_3}
	for name: String in tunes:
		made[name] = (tunes[name] as Dictionary).merged({"version": VERSION, "rate": RATE, "voices": VOICES, "named_chords": CHORDS})
	return made


## The seconds `tune` lasts, without the ring after the last bar of one that ends.
static func seconds(tune: Dictionary) -> float:
	return (str(tune["chords"]).split(" ", false).size() * 8) * _eighth(tune)


static func _eighth(tune: Dictionary) -> float:
	return 30.0 / float(tune["bpm"])


## "C#5" as its frequency.
static func pitch(note: String) -> float:
	var half: int = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}[note[0]]
	half += 1 if note.contains("#") else (-1 if note.contains("b") else 0)
	return 440.0 * pow(2.0, (half - 9) / 12.0 + int(note.right(1)) - 4)


## The samples of `tune`, mono. What rings past the end of one that loops is heard at its start.
static func play(tune: Dictionary) -> PackedFloat32Array:
	var loops: bool = tune["loops"]
	var length := WimiSynth.samples_for(seconds(tune), RATE)
	var out := WimiSynth.silence(seconds(tune) + (0.0 if loops else 1.5), RATE)
	var eighth := _eighth(tune)
	var made := {}
	for track: Dictionary in tune["tracks"]:
		var voice: Dictionary = VOICES[track["voice"]]
		for event: Array in events(tune, track):
			var key := str(track["voice"], event[1], "/", event[2])
			if not made.has(key):
				made[key] = _sound(voice, float(event[1]), float(event[2]) * eighth)
			var sound: PackedFloat32Array = made[key]
			_add(out, sound, roundi(length * float(event[0]) / (seconds(tune) / eighth)), 1.0, loops)
			var echo: Array = voice.get("echo", [0, 0.0, 0])
			for tap in range(1, int(echo[2]) + 1):
				_add(out, sound, WimiSynth.samples_for((float(event[0]) + float(echo[0]) * tap) * eighth, RATE), pow(float(echo[1]), tap), loops)
	if not loops:
		WimiSynth.fade_tail(out, 1.2, RATE)
	var power := 0.0
	for sample in out:
		power += sample * sample
	WimiSynth.scale(out, db_to_linear(float(tune["rms_db"])) / sqrt(power / out.size()))
	return WimiSynth.soft_limit(out, 0.6)


## What `track` plays: [the eighth it starts on, its frequency, how many eighths].
static func events(tune: Dictionary, track: Dictionary) -> Array[Array]:
	var found: Array[Array] = []
	if track.has("notes"):
		_read(str(track["notes"]), 0, pitch, found)
		return found
	var chords := str(tune["chords"]).split(" ", false)
	for bar in chords.size():
		var chord: Array = CHORDS[chords[bar]]
		var last: bool = bar == chords.size() - 1 and not bool(tune["loops"])
		if last and bool(track.get("rest_last", false)):
			continue
		if track.has("hold"):
			for note: String in chord.slice(1):
				found.append([bar * 8, pitch(note), 8])
		elif track.has("bass"):
			var root := pitch(str(chord[0]))
			var line := str(track.get("last", track["bass"])) if last else str(track["bass"])
			_read(line, bar * 8, func(which: String) -> float: return root * (1.5 if which == "5" else 1.0), found)
		elif track.has("arp"):
			var steps := str(track["arp"]).split(" ")
			for i in steps.size():
				if steps[i] != "-":
					found.append([bar * 8 + i, pitch(str(chord[1 + int(steps[i])])) * pow(2.0, int(track["up"])), 1])
		elif track.has("beat"):
			for i in 8:
				if str(track["beat"])[i] == "x":
					found.append([bar * 8 + i, 0.0, 1])
	return found


static func _read(line: String, from: int, sounding: Callable, found: Array[Array]) -> void:
	var at := from
	for word in line.split(" ", false):
		var parts := word.split(":")
		if parts[0] != "-":
			found.append([at, sounding.call(parts[0]), int(parts[1])])
		at += int(parts[1])


static func _sound(voice: Dictionary, hz: float, long: float) -> PackedFloat32Array:
	var layer := voice.duplicate()
	layer.erase("echo")
	layer["length"] = long + float(voice.get("ring", 0.0))
	if hz > 0.0:
		layer["freq"] = hz
	return WimiSynth.fade_tail(WimiSynth.render_layer(layer, RATE), 0.02, RATE)


static func _add(out: PackedFloat32Array, sound: PackedFloat32Array, at: int, gain: float, loops: bool) -> void:
	var size := out.size()
	for i in sound.size():
		var to := at + i
		if to >= size:
			if not loops:
				return
			to = to % size
		out[to] += sound[i] * gain
