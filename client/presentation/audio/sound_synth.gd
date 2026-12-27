extends RefCounted
## Sonidos sintetizados en memoria (WAV de 16 bits, mono).

const RATE: int = 22050


static func create_all() -> Dictionary[String, AudioStreamWAV]:
	return {
		"count": _tones([440.0], 0.16),
		"go": _tones([880.0], 0.4),
		"lap": _tones([660.0, 880.0], 0.11),
		"finish": _tones([523.0, 659.0, 784.0, 1047.0], 0.14),
		"error": _tones([220.0, 165.0], 0.16),
		"alarm": _tones([1320.0, 990.0], 0.07),
		"pick": _tones([990.0, 1480.0], 0.05),
		"click": _tones([700.0], 0.03),
		"launch": _sweep(200.0, 900.0, 0.3, 0.5),
		"turbo": _sweep(120.0, 420.0, 0.6, 0.6),
		"bubble": _sweep(500.0, 1100.0, 0.2, 0.0),
		"glue": _sweep(260.0, 80.0, 0.3, 0.3),
		"smoke": _sweep(120.0, 60.0, 0.7, 1.6),
		"burst": _repeat(_sweep(700.0, 160.0, 0.07, 1.0), 10, 5.0 / 60.0),
		"hit": _sweep(180.0, 50.0, 0.3, 0.8),
		"bump": _sweep(130.0, 70.0, 0.1, 0.6),
	}


## Zumbido en bucle: armónicos enteros para que el empalme no suene.
static func engine(air: bool) -> AudioStreamWAV:
	var cycles: int = 20 if air else 14
	var length: int = RATE / 4
	var samples := PackedFloat32Array()
	var random := RandomNumberGenerator.new()
	random.seed = 3
	for index: int in length:
		var phase: float = TAU * cycles * index / length
		var value: float = sin(phase) * 0.5 + sin(phase * 2.0) * 0.25 + sin(phase * 3.0) * 0.18 \
				+ sin(phase * (7.0 if air else 5.0)) * 0.08
		if not air:
			value *= 0.75 + 0.25 * signf(sin(phase * 0.5))
		samples.append((value + random.randf_range(-0.04, 0.04)) * 0.5)
	var stream: AudioStreamWAV = _wav(samples)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = length
	return stream


static func _tones(notes: Array[float], seconds: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var length: int = int(seconds * RATE)
	for note: float in notes:
		for index: int in length:
			var envelope: float = minf(1.0, index / 100.0) * (1.0 - float(index) / length)
			samples.append(sin(TAU * note * index / RATE) * envelope * 0.6)
	return _wav(samples)


# Barrido de frecuencia mezclado con ruido.
static func _sweep(from: float, to: float, seconds: float, noise: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var length: int = int(seconds * RATE)
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var phase: float = 0.0
	for index: int in length:
		var weight: float = float(index) / length
		phase += TAU * lerpf(from, to, weight) / RATE
		var envelope: float = minf(1.0, index / 100.0) * (1.0 - weight)
		samples.append(lerpf(sin(phase), random.randf_range(-1.0, 1.0), noise * 0.5)
				* envelope * 0.7)
	return _wav(samples)


# El mismo golpe varias veces, con la cadencia de la ráfaga.
static func _repeat(sound: AudioStreamWAV, times: int, seconds: float) -> AudioStreamWAV:
	var piece: PackedByteArray = sound.data
	piece.resize(int(seconds * RATE) * 2)
	var data := PackedByteArray()
	for index: int in times:
		data.append_array(piece)
	sound.data = data
	return sound


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for index: int in samples.size():
		data.encode_s16(index * 2, int(clampf(samples[index], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream
