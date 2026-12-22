extends RefCounted
## The game's sound effects, as recipes for WimiSynth (addons/wimi_audio/README.md has the keys).
## tools/bake_sounds.gd makes the files in assets/sound/ from them.
##
## `loudness_db` allows for the volume each scene plays its sound at: the doors +10 dB,
## the turret -10 dB.

const JUMP_PITCHES: Array[float] = [1.0, 1.122, 0.944]
const STEP_PITCHES: Array[float] = [1.0, 0.891, 1.122]

## A falling sigh, and a puff of feathers.
const DEATH := {
	"loudness_db": -18.0,
	"echo": [0.11, 0.3, 2],
	"layers": [
		{"wave": "square", "notes": [587.33, 466.16, 349.23, 233.08], "step": 0.09, "length": 0.17, "duty": 0.5, "decay": 11.0,
			"volume": 0.4, "lowpass": 2200.0},
		{"wave": "triangle", "freq": [220.0, 82.0], "at": 0.33, "length": 0.4, "decay": 7.0, "volume": 0.5},
		{"wave": "noise", "length": 0.3, "lowpass": [3200.0, 500.0], "highpass": 200.0, "decay": 14.0, "volume": 0.25, "seed": 5},
	],
}

## A key turning twice, a bolt, and three notes going up. A door is freed when this ends:
## as long as the sound it had before, so that doors go when they always went.
const DOOR := {
	"loudness_db": -27.0,
	"length": 1.83,
	"layers": [
		{"wave": "noise", "length": 0.04, "bandpass": [2600.0, 2.0], "decay": 90.0, "volume": 0.8, "seed": 2},
		{"wave": "noise", "at": 0.09, "length": 0.04, "bandpass": [2000.0, 2.0], "decay": 90.0, "volume": 0.9, "seed": 3},
		{"wave": "triangle", "freq": [240.0, 110.0], "at": 0.17, "length": 0.14, "decay": 26.0, "volume": 0.5},
		{"wave": "square", "notes": [783.99, 1046.5], "at": 0.24, "step": 0.09, "length": 0.3, "duty": 0.25, "decay": 10.0,
			"volume": 0.16, "lowpass": 4200.0},
		{"wave": "sine", "freq": 1318.51, "at": 0.42, "length": 1.41, "decay": 4.5, "volume": 0.3, "harmonics": [0.2, 0.06]},
	],
}

## Bars running through their frame, up or down, and a clank as they stop.
const GATE := {
	"loudness_db": -24.0,
	"layers": [
		{"wave": "square", "notes": [185.0, 208.0, 233.0], "step": 0.055, "length": 0.05, "duty": 0.25, "decay": 45.0, "volume": 0.35,
			"lowpass": 1800.0},
		{"wave": "noise", "length": 0.18, "bandpass": [1500.0, 1.2], "adsr": [0.02, 0.0, 1.0, 0.08], "volume": 0.2, "seed": 4},
		{"wave": "triangle", "freq": 311.13, "at": 0.17, "length": 0.32, "decay": 14.0, "volume": 0.4, "harmonics": [0.0, 0.3, 0.0, 0.2]},
		{"wave": "sine", "freq": 857.0, "at": 0.17, "length": 0.28, "decay": 18.0, "volume": 0.18},
	],
}

## A soft thump with a hiss: a turret spits its fire.
const SHOT := {
	"loudness_db": -11.0,
	"layers": [
		{"wave": "triangle", "freq": [420.0, 90.0], "length": 0.22, "decay": 13.0, "volume": 0.7},
		{"wave": "noise", "length": 0.26, "lowpass": [3600.0, 500.0], "highpass": 120.0, "decay": 15.0, "volume": 0.6, "seed": 6},
	],
}


## A rising flute-like note with a breath in it.
static func _jump(pitch: float) -> Dictionary:
	return {
		"loudness_db": -19.0,
		"layers": [
			{"wave": "triangle", "freq": [392.0 * pitch, 880.0 * pitch], "length": 0.2, "attack": 0.008, "decay": 12.0, "volume": 0.5},
			{"wave": "sine", "freq": [784.0 * pitch, 1760.0 * pitch], "length": 0.16, "attack": 0.01, "decay": 18.0, "volume": 0.15},
			{"wave": "noise", "length": 0.2, "bandpass": [1500.0, 4200.0, 1.2], "adsr": [0.03, 0.0, 1.0, 0.15], "volume": 0.18, "seed": 1},
		],
	}


## A short, low knock, as of a boot on stone.
static func _step(pitch: float) -> Dictionary:
	return {
		"loudness_db": -20.0,
		"layers": [
			{"wave": "triangle", "freq": [250.0 * pitch, 120.0 * pitch], "length": 0.13, "decay": 24.0, "volume": 0.7},
			{"wave": "square", "freq": [125.0 * pitch, 60.0 * pitch], "length": 0.1, "decay": 30.0, "volume": 0.2, "lowpass": 900.0},
			{"wave": "noise", "length": 0.05, "lowpass": 1400.0, "decay": 70.0, "volume": 0.5, "seed": 8},
		],
	}


static func all() -> Dictionary:
	var made := {"death": DEATH, "door": DOOR, "gate": GATE, "shot": SHOT}
	for i in 3:
		made["light_jump_%d" % (i + 1)] = _jump(JUMP_PITCHES[i])
		made["dark_step_%d" % (i + 1)] = _step(STEP_PITCHES[i])
	return made
