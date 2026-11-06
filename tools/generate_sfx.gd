extends SceneTree
## Génère les sons placeholder : boucles moteur et bruitages de course (.wav).
## Synthèse procédurale, donc aucune licence à créditer.
##
## Lancer depuis la racine du projet, éditeur fermé :
##   godot --headless --script res://tools/generate_sfx.gd
##   godot --headless --import
## (ou rouvrir l'éditeur, qui réimporte les .wav tout seul).

const SR := 44100
const ENGINE_DIR := "res://audio/engine/"
const SFX_DIR := "res://audio/sfx/"

## Boucles moteur : nom, régime de référence (tr/min), brillance (0-1).
## Le régime de référence doit correspondre à EngineAudio.engine_rpms.
const ENGINE_LAYERS := [
	["engine_low", 1500.0, 0.2],
	["engine_mid", 3500.0, 0.55],
	["engine_high", 6000.0, 1.0],
]
const LOOP_SECONDS := 2.0
## 4 cylindres, 4 temps : 4 explosions par cycle de 2 tours. Les petites
## irrégularités fixes entre cylindres donnent le grondement « vivant ».
const CYLINDER_GAIN := [1.0, 0.82, 0.93, 0.76]
const CYLINDER_OFFSET := [0.0, 0.012, -0.008, 0.006]  # fraction de cycle

var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 2026
	for dir in [ENGINE_DIR, SFX_DIR]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	for layer in ENGINE_LAYERS:
		_save_wav(ENGINE_DIR + layer[0] + ".wav", _engine_loop(layer[1], layer[2]), true)
	_save_wav(SFX_DIR + "shift.wav", _blow_off(), false)
	_save_wav(SFX_DIR + "backfire.wav", _backfire(), false)
	_save_wav(SFX_DIR + "tire_screech.wav", _tire_screech(), false)
	quit()


# --- Sons ---------------------------------------------------------------------

## Boucle moteur à régime constant. Sa longueur est un nombre entier de cycles
## moteur et les filtres tournent en boucle, donc elle se raccorde sans clic.
func _engine_loop(base_rpm: float, brightness: float) -> PackedFloat32Array:
	var cycle_hz := base_rpm / 120.0
	var cycles := roundi(LOOP_SECONDS * cycle_hz)
	var length := roundi(cycles * SR / cycle_hz)
	var period := float(length) / cycles  # échantillons par cycle, ajusté pour boucler pile

	# Excitation : une impulsion bruitée par explosion.
	var excitation := PackedFloat32Array()
	excitation.resize(length)
	var burst := int(0.006 * SR)
	var rasp := 0.25 + 0.5 * brightness
	for c in cycles:
		for k in 4:
			var offset: float = CYLINDER_OFFSET[k]
			var start := (c + k / 4.0 + offset + rng.randf_range(-0.004, 0.004)) * period
			var gain: float = CYLINDER_GAIN[k] * rng.randf_range(0.9, 1.1)
			for n in burst:
				var pulse := exp(-n / (0.0012 * SR)) + rng.randf_range(-1.0, 1.0) * rasp * exp(-n / (0.003 * SR))
				excitation[posmod(int(start) + n, length)] += gain * pulse

	# Résonances de l'échappement : graves pour le grondement, aiguës pour le rugissement.
	var out := _lowpass(excitation, 160.0, true)
	_scale(out, 0.6)
	var bands := [
		[90.0, 1.2, 1.0],
		[260.0, 1.5, 0.7],
		[700.0, 1.8, 0.2 + 0.4 * brightness],
		[2200.0, 1.2, 0.05 + 0.3 * brightness],
	]
	for band in bands:
		_mix(out, _bandpass(excitation, band[0], band[1], true), band[2])
	out = _highpass(out, 30.0, true)
	return _finish(out, 2.0, 0.7, false)


## Passage de rapport : « clonk » de la boîte + clic + souffle de soupape de décharge.
func _blow_off() -> PackedFloat32Array:
	var length := int(0.45 * SR)
	var noise := _noise(length)
	var hiss := _normalized(_bandpass(noise, 3500.0, 0.8, false))
	var low := _normalized(_bandpass(noise, 1200.0, 1.5, false))
	var out := PackedFloat32Array()
	out.resize(length)
	for i in length:
		var t := float(i) / SR
		var env := minf(t / 0.008, 1.0) * exp(-t / 0.12)
		out[i] = (hiss[i] + 0.4 * low[i]) * env * 0.7
		out[i] += 0.5 * sin(TAU * 1800.0 * t) * exp(-t / 0.006)
		out[i] += 0.6 * sin(TAU * 140.0 * t) * exp(-t / 0.025)
	return _finish(out, 1.2, 0.8, true)


## Pétarade d'échappement : coup sourd qui descend + claquement + traîne.
func _backfire() -> PackedFloat32Array:
	var length := int(0.35 * SR)
	var noise := _noise(length)
	var crack := _normalized(_highpass(noise, 1500.0, false))
	var tail := _normalized(_lowpass(noise, 400.0, false))
	var out := PackedFloat32Array()
	out.resize(length)
	var phase := 0.0
	for i in length:
		var t := float(i) / SR
		phase += TAU * (55.0 + 85.0 * exp(-t / 0.03)) / SR
		out[i] = sin(phase) * exp(-t / 0.04)
		out[i] += 0.8 * crack[i] * exp(-t / 0.004)
		out[i] += 0.35 * tail[i] * exp(-t / 0.06)
	return _finish(out, 3.0, 0.9, true)


## Crissement de pneus : sifflement aigu dont la hauteur et le volume fluctuent.
func _tire_screech() -> PackedFloat32Array:
	var duration := 1.2
	var length := int(duration * SR)
	var hiss := _normalized(_bandpass(_noise(length), 2500.0, 1.0, false))
	var out := PackedFloat32Array()
	out.resize(length)
	var phase := 0.0
	var wobble := 0.0
	var wobble_target := 0.0
	var amp := 1.0
	var amp_target := 1.0
	for i in length:
		var t := float(i) / SR
		if i % 441 == 0:
			wobble_target = rng.randf_range(-1.0, 1.0)
			amp_target = rng.randf_range(0.6, 1.0)
		wobble = lerpf(wobble, wobble_target, 0.002)
		amp = lerpf(amp, amp_target, 0.002)
		phase += TAU * (1150.0 + 140.0 * wobble) / SR
		var tone := sin(phase) + 0.35 * sin(2.0 * phase) + 0.15 * sin(3.0 * phase)
		var env := minf(t / 0.03, 1.0) * clampf((duration - t) / 0.45, 0.0, 1.0)
		out[i] = (0.7 * tone * amp + 0.3 * hiss[i]) * env
	return _finish(out, 1.5, 0.6, true)


# --- Outils DSP ---------------------------------------------------------------

func _noise(length: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(length)
	for i in length:
		out[i] = rng.randf_range(-1.0, 1.0)
	return out


## Filtres biquad (formules RBJ). circular = deux passes, pour que l'état du filtre
## en fin de buffer se raccorde au début (boucles sans clic).
func _bandpass(x: PackedFloat32Array, freq: float, q: float, circular: bool) -> PackedFloat32Array:
	var w := TAU * freq / SR
	var alpha := sin(w) / (2.0 * q)
	return _biquad(x, alpha, 0.0, -alpha, 1.0 + alpha, -2.0 * cos(w), 1.0 - alpha, circular)


func _lowpass(x: PackedFloat32Array, freq: float, circular: bool) -> PackedFloat32Array:
	var w := TAU * freq / SR
	var alpha := sin(w) / (2.0 * 0.707)
	var c := cos(w)
	return _biquad(x, (1.0 - c) / 2.0, 1.0 - c, (1.0 - c) / 2.0, 1.0 + alpha, -2.0 * c, 1.0 - alpha, circular)


func _highpass(x: PackedFloat32Array, freq: float, circular: bool) -> PackedFloat32Array:
	var w := TAU * freq / SR
	var alpha := sin(w) / (2.0 * 0.707)
	var c := cos(w)
	return _biquad(x, (1.0 + c) / 2.0, -(1.0 + c), (1.0 + c) / 2.0, 1.0 + alpha, -2.0 * c, 1.0 - alpha, circular)


func _biquad(x: PackedFloat32Array, b0: float, b1: float, b2: float, a0: float, a1: float, a2: float, circular: bool) -> PackedFloat32Array:
	b0 /= a0
	b1 /= a0
	b2 /= a0
	a1 /= a0
	a2 /= a0
	var y := PackedFloat32Array()
	y.resize(x.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for _pass in (2 if circular else 1):
		for i in x.size():
			var v := b0 * x[i] + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
			x2 = x1
			x1 = x[i]
			y2 = y1
			y1 = v
			y[i] = v
	return y


func _mix(into: PackedFloat32Array, x: PackedFloat32Array, gain: float) -> void:
	for i in into.size():
		into[i] += x[i] * gain


func _scale(x: PackedFloat32Array, gain: float) -> void:
	for i in x.size():
		x[i] *= gain


func _normalized(x: PackedFloat32Array) -> PackedFloat32Array:
	var peak := 0.0
	for v in x:
		peak = maxf(peak, absf(v))
	if peak > 0.0:
		_scale(x, 1.0 / peak)
	return x


## Normalise, sature doucement (tanh) puis règle le niveau de crête.
## Les sons courts reçoivent un fondu de 10 ms à la fin.
func _finish(x: PackedFloat32Array, drive: float, peak: float, fade_out: bool) -> PackedFloat32Array:
	_normalized(x)
	var norm := peak / tanh(drive)
	for i in x.size():
		x[i] = tanh(drive * x[i]) * norm
	if fade_out:
		var fade := int(0.01 * SR)
		for n in fade:
			x[x.size() - 1 - n] *= float(n) / fade
	return x


# --- Écriture WAV -------------------------------------------------------------

## WAV 16 bits mono. loop = ajoute un chunk « smpl » : Godot règle alors la
## boucle automatiquement à l'import (option « Loop Mode : Detect From WAV »).
func _save_wav(path: String, samples: PackedFloat32Array, loop: bool) -> void:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, clampi(roundi(samples[i] * 32767.0), -32768, 32767))

	var smpl_size := 60
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(4 + (8 + 16) + (8 + data.size()) + ((8 + smpl_size) if loop else 0))
	file.store_buffer("WAVE".to_ascii_buffer())
	file.store_buffer("fmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)  # PCM
	file.store_16(1)  # mono
	file.store_32(SR)
	file.store_32(SR * 2)  # octets par seconde
	file.store_16(2)  # octets par échantillon
	file.store_16(16)  # bits
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(data.size())
	file.store_buffer(data)
	if loop:
		file.store_buffer("smpl".to_ascii_buffer())
		file.store_32(smpl_size)
		for value in [0, 0, 1000000000 / SR, 60, 0, 0, 0, 1, 0]:
			file.store_32(value)
		# Boucle : id, type (0 = avant), début, fin, fraction, nombre de répétitions.
		for value in [0, 0, 0, samples.size() - 1, 0, 0]:
			file.store_32(value)
	file.close()
	print("%s  %.2f s%s" % [path, float(samples.size()) / SR, "  (boucle)" if loop else ""])
