extends Node
## Buses, motores y efectos, con un máximo de 32 voces simultáneas.

const Synth: GDScript = preload("res://presentation/audio/sound_synth.gd")

const MUSIC: StringName = &"Música"
const ENGINES: StringName = &"Motores"
const EFFECTS: StringName = &"Efectos"
const ALERTS: StringName = &"Avisos"
const INTERFACE: StringName = &"Interfaz"
## Volumen de cada bus, en decibelios.
const BUS_VOLUMES: Dictionary[StringName, float] = {
	MUSIC: -12.0, ENGINES: -16.0, EFFECTS: -8.0, ALERTS: -8.0, INTERFACE: -12.0,
}
const MAX_VOICES: int = 32
const MAX_ENGINES: int = 8
## Voces de los bucles de viento y rodadura.
const SPEED_VOICES: int = 2

var _sounds: Dictionary[String, AudioStreamWAV] = {}
var _voices: Array[AudioStreamPlayer] = []
var _engines: Array[AudioStreamPlayer] = []
var _next: int = 0
var _wind: AudioStreamPlayer
var _rolling: AudioStreamPlayer
## Se sintetizan una vez por categoría.
var _winds: Dictionary[int, AudioStreamWAV] = {}


func _ready() -> void:
	# La interfaz suena también en pausa.
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus: StringName in BUS_VOLUMES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), BUS_VOLUMES[bus])
	_sounds = Synth.create_all()
	_wind = _loop(EFFECTS)
	_rolling = _loop(ENGINES)
	_rolling.stream = Synth.rolling()
	for index: int in MAX_VOICES - MAX_ENGINES - SPEED_VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


## Sin voz libre se reutiliza la más antigua.
func play(sound: String, bus: StringName, volume_db: float = 0.0) -> void:
	var voice: AudioStreamPlayer = _voices[_next]
	for index: int in _voices.size():
		var other: AudioStreamPlayer = _voices[(_next + index) % _voices.size()]
		if not other.playing:
			voice = other
			break
	_next = (_next + 1) % _voices.size()
	voice.stream = _sounds[sound]
	voice.bus = bus
	voice.volume_db = volume_db
	voice.play()


func stop_all() -> void:
	stop_race_sounds()
	for voice: AudioStreamPlayer in _voices:
		voice.stop()


func start_engines(count: int, category: VehicleState.Category) -> void:
	stop_race_sounds()
	var stream: AudioStreamWAV = Synth.engine(category)
	for index: int in mini(count, MAX_ENGINES):
		var engine := AudioStreamPlayer.new()
		engine.stream = stream
		engine.bus = ENGINES
		engine.volume_db = -60.0
		engine.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(engine)
		engine.play()
		_engines.append(engine)
	if not _winds.has(category):
		_winds[category] = Synth.wind(category)
	_wind.stream = _winds[category]
	_wind.play()
	_rolling.play()


## Viento según la intensidad de velocidad (speed_feel.gd) y rodadura según la fracción de la
## velocidad máxima; 0 en el aire.
func update_speed(intensity: float, rolling: float) -> void:
	_wind.volume_db = maxf(linear_to_db(minf(intensity, 1.5) * 0.75), -60.0)
	_wind.pitch_scale = 0.8 + 0.35 * clampf(intensity, 0.0, 1.5)
	_rolling.volume_db = maxf(linear_to_db(minf(rolling, 1.2) * 0.9), -60.0)
	_rolling.pitch_scale = 0.7 + 0.6 * clampf(rolling, 0.0, 1.5)


func _loop(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	player.volume_db = -60.0
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(player)
	return player


## El tono sigue a la velocidad; los rivales suenan según su cercanía.
func update_engines(vehicles: Array[VehicleState], player: int,
		config: RaceConfig) -> void:
	var here: Vector3 = vehicles[player].position
	# Hay menos voces que vehículos: suenan los más cercanos.
	# Los eliminados no suenan ni ocupan voz.
	var near: Array[VehicleState] = vehicles.filter(
			func(vehicle: VehicleState) -> bool: return not vehicle.is_eliminated())
	near.sort_custom(func(a: VehicleState, b: VehicleState) -> bool:
		return a.position.distance_squared_to(here) < b.position.distance_squared_to(here))
	for index: int in range(near.size(), _engines.size()):
		_engines[index].volume_db = -60.0
	for index: int in mini(near.size(), _engines.size()):
		var vehicle: VehicleState = near[index]
		var distance: float = vehicle.position.distance_to(here)
		var volume: float = -2.0 if vehicle.id == player else -8.0 - distance * 0.6
		_engines[index].volume_db = volume \
				if vehicle.respawn_ticks == 0 and not vehicle.is_eliminated() else -60.0
		var scale: float = config.tuning_for(vehicle.category).speed_scale
		_engines[index].pitch_scale = 0.7 + vehicle.linear_velocity.length() / (56.0 * scale) \
				+ vehicle.id * 0.015


func stop_race_sounds() -> void:
	for engine: AudioStreamPlayer in _engines:
		engine.stop()
		engine.queue_free()
	_engines.clear()
	for loop: AudioStreamPlayer in [_wind, _rolling]:
		loop.stop()
		loop.volume_db = -60.0
