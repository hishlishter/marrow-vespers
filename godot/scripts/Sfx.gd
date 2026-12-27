extends Node
## Simple synthesised sound effects (thick bell tolls, slams, shots, whispers
## of light). Every sound is a short procedural waveform rendered to an
## AudioStreamWAV on first use, so the port ships without audio files.
## Toggle with the "Sound" option or M.

const RATE := 22050
const POOL := 14
## [wave, f0, f1, dur, vol, decay, delay] — wave: 0 sine, 1 square, 2 triangle, 3 noise, 4 saw.
const SPECS := {
	"tick": [[1, 900, 700, 0.05, 0.16, 2.0, 0.0]],
	"ui": [[1, 520, 640, 0.05, 0.12, 2.0, 0.0]],
	"pick": [[2, 440, 660, 0.09, 0.28, 1.5, 0.0], [2, 660, 880, 0.12, 0.22, 1.5, 0.07]],
	"relic": [[0, 660, 660, 0.5, 0.24, 2.2, 0.0], [0, 990, 990, 0.6, 0.17, 2.5, 0.08], [0, 1320, 1320, 0.7, 0.11, 3.0, 0.16]],
	"shot": [[3, 1800, 600, 0.09, 0.34, 2.5, 0.0], [1, 600, 180, 0.07, 0.2, 2.0, 0.0]],
	"hurl": [[3, 700, 300, 0.25, 0.26, 1.4, 0.0], [2, 350, 520, 0.2, 0.17, 1.2, 0.0]],
	"sweep": [[3, 900, 300, 0.16, 0.2, 1.8, 0.0]],
	"wind": [[2, 140, 240, 0.3, 0.2, 1.0, 0.0]],
	"slam": [[0, 120, 42, 0.32, 0.55, 1.6, 0.0], [3, 500, 90, 0.18, 0.35, 2.2, 0.0], [2, 240, 60, 0.12, 0.25, 1.8, 0.0]],
	"hit": [[3, 1200, 500, 0.05, 0.24, 2.5, 0.0], [2, 300, 180, 0.06, 0.2, 2.0, 0.0]],
	"crack": [[3, 1500, 500, 0.07, 0.28, 2.4, 0.0]],
	"toll": [[0, 392, 388, 1.1, 0.3, 2.6, 0.0], [0, 784, 776, 0.9, 0.17, 3.0, 0.0], [0, 1176, 1164, 0.6, 0.12, 3.5, 0.0], [0, 523, 519, 0.8, 0.13, 3.0, 0.02]],
	"hurt": [[4, 180, 70, 0.22, 0.4, 1.4, 0.0], [3, 800, 200, 0.12, 0.25, 2.0, 0.0]],
	"heal": [[0, 523, 523, 0.35, 0.18, 2.2, 0.0], [0, 784, 784, 0.45, 0.18, 2.4, 0.1], [0, 1046, 1046, 0.5, 0.12, 2.6, 0.2]],
	"light": [[3, 2400, 1200, 0.07, 0.2, 2.2, 0.0], [0, 880, 1320, 0.2, 0.14, 2.0, 0.0]],
	"snuff": [[3, 500, 140, 0.18, 0.2, 1.8, 0.0]],
	"urn": [[3, 1600, 700, 0.12, 0.3, 2.2, 0.0], [2, 700, 400, 0.1, 0.18, 1.6, 0.0]],
	"gate": [[0, 98, 92, 0.5, 0.42, 1.6, 0.0], [4, 73, 70, 0.45, 0.25, 1.6, 0.0], [3, 300, 100, 0.12, 0.22, 2.0, 0.0]],
	"rise": [[2, 110, 220, 0.3, 0.22, 1.2, 0.0], [3, 500, 250, 0.25, 0.13, 1.4, 0.0]],
	"clear": [[0, 523, 523, 0.5, 0.2, 2.0, 0.0], [0, 659, 659, 0.5, 0.18, 2.0, 0.1], [0, 784, 784, 0.7, 0.18, 2.2, 0.2], [0, 1046, 1046, 0.8, 0.12, 2.5, 0.3]],
	"open": [[1, 220, 440, 0.25, 0.22, 1.4, 0.0], [0, 660, 660, 0.3, 0.13, 2.0, 0.15]],
	"stone": [[3, 160, 70, 0.35, 0.42, 1.5, 0.0], [0, 80, 50, 0.4, 0.35, 1.8, 0.0]],
	"rite": [[3, 1600, 120, 0.45, 0.42, 1.2, 0.0], [0, 196, 98, 0.5, 0.35, 1.6, 0.0], [0, 587, 294, 0.35, 0.17, 2.0, 0.0]],
	"claim": [[4, 260, 60, 0.5, 0.3, 1.3, 0.0], [0, 1318, 659, 0.3, 0.15, 2.0, 0.0]],
	"roar": [[4, 90, 60, 0.55, 0.42, 1.2, 0.0], [3, 320, 110, 0.5, 0.3, 1.5, 0.0], [0, 70, 55, 0.5, 0.35, 1.2, 0.0]],
	"sing": [[0, 520, 520, 0.4, 0.18, 1.8, 0.0], [0, 780, 780, 0.45, 0.15, 2.0, 0.12], [0, 1040, 1040, 0.5, 0.12, 2.4, 0.24]],
	"leap": [[1, 300, 700, 0.12, 0.22, 1.6, 0.0], [3, 700, 900, 0.08, 0.17, 2.0, 0.0]],
	"charge": [[2, 90, 200, 0.5, 0.26, 0.8, 0.0]],
	"whip": [[3, 1000, 2000, 0.08, 0.3, 2.2, 0.0], [2, 1500, 500, 0.12, 0.18, 1.8, 0.03]],
	"dash": [[3, 1200, 500, 0.12, 0.24, 1.9, 0.0], [2, 500, 900, 0.1, 0.14, 1.5, 0.0]],
	"death": [[0, 220, 55, 0.9, 0.4, 1.4, 0.0], [4, 110, 40, 0.9, 0.26, 1.4, 0.0], [0, 330, 82, 0.6, 0.17, 1.8, 0.1]],
	"heart": [[0, 68, 50, 0.13, 0.45, 1.5, 0.0], [0, 60, 44, 0.13, 0.35, 1.5, 0.16]],
	"ward": [[0, 660, 990, 0.25, 0.26, 1.6, 0.0], [0, 1320, 1320, 0.3, 0.13, 2.2, 0.05]],
}

var _cache: Dictionary = {}
var _players: Array = []
var _next: int = 0
var _noise := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL:
		var pl := AudioStreamPlayer.new()
		pl.bus = "Master"
		add_child(pl)
		_players.append(pl)


func play(name: String, pitch: float = 1.0, vol: float = 1.0) -> void:
	if Save.muted or not SPECS.has(name):
		return
	var stream: AudioStreamWAV = _cache.get(name)
	if stream == null:
		stream = _render(SPECS[name])
		_cache[name] = stream
	var pl: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % POOL
	pl.stream = stream
	pl.pitch_scale = clampf(pitch, 0.4, 2.4) * randf_range(0.97, 1.03)
	pl.volume_db = linear_to_db(clampf(0.42 * vol, 0.001, 1.0))
	pl.play()


func _render(parts: Array) -> AudioStreamWAV:
	var dur := 0.05
	for pt in parts:
		dur = maxf(dur, float(pt[6]) + float(pt[3]))
	var n := int(dur * RATE) + 1
	var mix := PackedFloat32Array()
	mix.resize(n)
	_noise.seed = hash(parts)
	for pt in parts:
		var wave := int(pt[0])
		var f0 := float(pt[1])
		var f1 := float(pt[2])
		var pdur := float(pt[3])
		var pvol := float(pt[4])
		var decay := float(pt[5])
		var delay := float(pt[6])
		var start := int(delay * RATE)
		var count := maxi(1, int(pdur * RATE))
		var ph := 0.0
		var prev_n := 0.0
		for i in count:
			var idx := start + i
			if idx >= n:
				break
			var t := float(i) / RATE
			var k := float(i) / float(count)
			var f := f0 * pow(f1 / f0, k)
			ph += TAU * f / RATE
			var env := pow(maxf(0.0, 1.0 - k), decay) * minf(1.0, t * 140.0)
			var w := 0.0
			match wave:
				0:
					w = sin(ph)
				1:
					w = 0.62 * signf(sin(ph)) + 0.38 * sin(ph)
				2:
					w = (2.0 / PI) * asin(sin(ph))
				3:
					# Softened noise: brown-ish so bursts read as breath and wood, not hiss.
					var raw := _noise.randf_range(-1.0, 1.0)
					prev_n = prev_n * 0.55 + raw * 0.45
					w = prev_n * 1.7
				_:
					w = 2.0 * (ph / TAU - floor(ph / TAU + 0.5))
			mix[idx] += w * env * pvol
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var v := clampf(mix[i], -1.0, 1.0)
		bytes.encode_s16(i * 2, int(v * 32000.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = RATE
	st.stereo = false
	st.data = bytes
	return st
