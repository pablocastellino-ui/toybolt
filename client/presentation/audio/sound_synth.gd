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
		"appear": _sweep(700.0, 2100.0, 0.18, 1.0),
		"launch": _sweep(200.0, 900.0, 0.3, 0.5),
		"turbo": _sweep(120.0, 420.0, 0.6, 0.6),
		"armor": _strikes([420.0, 310.0, 560.0], 0.05, 0.18),
		"smoke": _sweep(120.0, 60.0, 0.7, 1.6),
		"gun": _repeat(_sweep(240.0, 90.0, 0.06, 1.7), 20, 5.0 / 60.0),
		"hit": _sweep(180.0, 50.0, 0.3, 0.8),
		"bump": _sweep(130.0, 70.0, 0.1, 0.6),
		"cannon": _boom(95.0, 0.45, 0.5),
		"explosion": _boom(70.0, 1.1, 1.0),
		"whistle": _wobble(1900.0, 620.0, 0.55, 9.0, 0.02),
		"fire": _boom(110.0, 0.7, 2.0),
		"emp": _wobble(900.0, 120.0, 0.6, 70.0, 0.55),
		"arm": _strikes([1800.0, 2400.0], 0.09, 0.05),
		"flare": _sweep(2200.0, 900.0, 0.5, 1.6),
		"jet": _sweep(180.0, 620.0, 0.35, 1.3),
		"deflect": _wobble(1500.0, 2600.0, 0.18, 45.0, 0.15),
		"dash": _sweep(1500.0, 260.0, 0.22, 1.3),
		"splash": _sweep(1400.0, 250.0, 0.3, 1.95),
		"squelch": _wobble(240.0, 60.0, 0.26, 26.0, 0.5),
		"scrape": _sweep(900.0, 420.0, 0.22, 1.9),
		"rustle": _sweep(2600.0, 1400.0, 0.14, 2.0),
		"carton": _sweep(240.0, 90.0, 0.16, 1.1),
	}


## Zumbido en bucle: armónicos enteros para que el empalme no suene.
static func engine(category: VehicleState.Category) -> AudioStreamWAV:
	if category == VehicleState.Category.SPACE:
		return _hover_engine()
	var air: bool = category == VehicleState.Category.AIR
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


## Viento en bucle. Cada categoría suena distinta: grave en autos, abierto en aviones y con un
## silbido en naves.
static func wind(category: VehicleState.Category) -> AudioStreamWAV:
	match category:
		VehicleState.Category.AIR:
			return _noise_loop(0.22, 0.02, 0.0, 21)
		VehicleState.Category.SPACE:
			return _noise_loop(0.14, 0.01, 0.06, 23)
	return _noise_loop(0.13, 0.012, 0.0, 19)


## Rodadura de las ruedas: un retumbo grave y granulado.
static func rolling() -> AudioStreamWAV:
	return _noise_loop(0.06, 0.004, 0.0, 31)


# Ruido entre dos pasa bajos (`high` y `low`, de 0 a 1), con ráfagas lentas. El final se funde
# con el principio para que el bucle no chasquee. `tone` agrega un silbido de ciclos enteros.
static func _noise_loop(high: float, low: float, tone: float, seed_value: int) -> AudioStreamWAV:
	var length: int = RATE * 2
	var fade: int = RATE / 4
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var raw := PackedFloat32Array()
	raw.resize(length + fade)
	var fast: float = 0.0
	var slow: float = 0.0
	for index: int in raw.size():
		var noise: float = random.randf_range(-1.0, 1.0)
		fast += (noise - fast) * high
		slow += (noise - slow) * low
		raw[index] = fast - slow
	var samples := PackedFloat32Array()
	samples.resize(length)
	var peak: float = 0.001
	for index: int in length:
		var value: float = raw[index]
		if index < fade:
			var weight: float = float(index) / fade * PI * 0.5
			value = value * sin(weight) + raw[length + index] * cos(weight)
		var turn: float = TAU * index / length
		value *= 1.0 + 0.18 * sin(turn * 3.0) + 0.12 * sin(turn * 7.0)
		samples[index] = value
		peak = maxf(peak, absf(value))
	for index: int in length:
		var turn: float = TAU * index / length
		samples[index] = samples[index] / peak * (0.8 - tone) \
				+ sin(turn * 1240.0 + sin(turn * 5.0) * 4.0) * tone
	var stream: AudioStreamWAV = _wav(samples)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = length
	return stream


# Turbina de juguete: tono limpio con batido y un silbido agudo. Los ciclos enteros empalman.
static func _hover_engine() -> AudioStreamWAV:
	var length: int = RATE / 4
	var samples := PackedFloat32Array()
	var random := RandomNumberGenerator.new()
	random.seed = 9
	for index: int in length:
		var turn: float = TAU * index / length
		var value: float = sin(turn * 33.0) * 0.4 + sin(turn * 35.0) * 0.3 \
				+ sin(turn * 101.0) * 0.12 + sin(turn * 262.0) * 0.05 * (1.0 + sin(turn * 3.0))
		samples.append((value + random.randf_range(-0.03, 0.03)) * 0.55)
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


# Estampido: un grave que cae y una cola de ruido filtrado. noise gradúa la cola.
static func _boom(pitch: float, seconds: float, noise: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var length: int = int(seconds * RATE)
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var phase: float = 0.0
	var rumble: float = 0.0
	for index: int in length:
		var weight: float = float(index) / length
		phase += TAU * pitch * (1.0 - weight * 0.6) / RATE
		# Pasa bajos que se cierra: el chasquido inicial se vuelve retumbo.
		rumble += (random.randf_range(-1.0, 1.0) - rumble) * lerpf(0.6, 0.04, sqrt(weight))
		var envelope: float = minf(1.0, index / 40.0) * pow(1.0 - weight, 2.0)
		samples.append((sin(phase) * 0.55 * (1.0 - weight) + rumble * noise) * envelope * 0.9)
	return _wav(samples)


# Barrido con vibrato: silbidos y zumbidos eléctricos.
static func _wobble(from: float, to: float, seconds: float, rate: float,
		depth: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var length: int = int(seconds * RATE)
	var phase: float = 0.0
	for index: int in length:
		var weight: float = float(index) / length
		var bend: float = 1.0 + depth * sin(TAU * rate * index / RATE)
		phase += TAU * lerpf(from, to, weight) * bend / RATE
		var envelope: float = minf(1.0, index / 100.0) * (1.0 - weight)
		samples.append((sin(phase) + sin(phase * 2.0) * 0.3) * envelope * 0.5)
	return _wav(samples)


# Golpes seguidos de vidrio o metal: cada nota se apaga sola y lleva un armónico desafinado.
static func _strikes(notes: Array[float], gap: float, ring: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int((gap * (notes.size() - 1) + ring) * RATE))
	var length: int = int(ring * RATE)
	for strike: int in notes.size():
		var start: int = int(gap * strike * RATE)
		for index: int in mini(length, samples.size() - start):
			var envelope: float = minf(1.0, index / 30.0) * pow(1.0 - float(index) / length, 3.0)
			var angle: float = TAU * notes[strike] * index / RATE
			samples[start + index] += (sin(angle) + sin(angle * 2.76) * 0.35) * envelope * 0.4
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


# El mismo golpe varias veces, con la cadencia de la ametralladora.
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
