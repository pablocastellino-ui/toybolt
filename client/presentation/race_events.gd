extends RefCounted
## Recibe los eventos de la simulación y dispara efectos, sonido y avisos.
## La simulación no conoce la presentación.

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const Effects: GDScript = preload("res://presentation/effects.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceHud: GDScript = preload("res://ui/race_hud.gd")

## Separación entre pitidos del aviso de misil.
const ALARM_SECONDS: float = 0.35

var _simulation: RaceSimulation
var _options: RaceOptions
var _effects: Effects
var _audio: AudioDirector
var _hud: RaceHud
var _alarm: float = 0.0
var _count: int = 0


func _init(simulation: RaceSimulation, options: RaceOptions, effects: Effects,
		audio: AudioDirector, hud: RaceHud) -> void:
	_simulation = simulation
	_options = options
	_effects = effects
	_audio = audio
	_hud = hud


func handle(events: Array[RaceEvent]) -> void:
	for event: RaceEvent in events:
		_handle(event)


## Sonidos continuos: motores, cuenta regresiva y aviso de misil.
func update(delta: float) -> void:
	var player: int = _options.player_id()
	var state: RaceState = _simulation.state
	_audio.update_engines(state.vehicles, player)
	if state.phase == RaceState.Phase.COUNTDOWN:
		var left: int = ceili((_simulation.config.countdown_ticks - state.tick)
				* SimClock.TICK_DELTA)
		if left != _count:
			_count = left
			_audio.play("count", AudioDirector.ALERTS)
	_alarm -= delta
	for missile: MissileState in state.missiles:
		if missile.target_id == player and _alarm <= 0.0:
			_audio.play("alarm", AudioDirector.ALERTS)
			_alarm = ALARM_SECONDS


func _handle(event: RaceEvent) -> void:
	var player: int = _options.player_id()
	var mine: bool = event.vehicle_id == player
	match event.type:
		RaceEvent.Type.COUNTDOWN_ENDED:
			_hud.announce("¡YA!", 1.0)
			_audio.play("go", AudioDirector.ALERTS)
		RaceEvent.Type.LAP_COMPLETED when mine and event.value < _simulation.config.laps:
			var last: bool = event.value == _simulation.config.laps - 1
			_hud.announce("¡Última vuelta!" if last else "Vuelta %d" % (event.value + 1), 2.5)
			_audio.play("lap", AudioDirector.ALERTS)
		RaceEvent.Type.VEHICLE_FINISHED when mine:
			_hud.announce("¡Llegaste %d.º!" % event.value, 4.0)
			_audio.play("finish", AudioDirector.ALERTS)
		RaceEvent.Type.CHECKPOINT_MISSED when mine:
			_hud.announce("Punto de control omitido: vuelve atrás o reaparece", 3.5)
			_audio.play("error", AudioDirector.ALERTS)
		RaceEvent.Type.RESPAWN_STARTED when mine:
			_hud.announce("Reapareciendo...", 2.0)
		RaceEvent.Type.CAPSULE_COLLECTED:
			_effects.pop(event.position, ToyPalette.CREAM)
			_play_near("pick", event.position, mine)
		RaceEvent.Type.POWERUP_USED:
			_play_near(_use_sound(event.powerup), event.position, mine)
		RaceEvent.Type.HIT:
			var glue: bool = event.value == 0
			_effects.sparks(event.position, Color("#571F69") if glue else Color("#F7C019"))
			if not glue:
				_effects.smoke(event.position)
			_play_near("glue" if glue else "hit", event.position, mine)
		RaceEvent.Type.HIT_ABSORBED:
			_effects.pop(event.position, Color(0.5, 0.8, 1.0))
			_play_near("bubble", event.position, mine)
		RaceEvent.Type.MISSILE_DESTROYED:
			_effects.sparks(event.position, Color("#C89B62"), 12)
		RaceEvent.Type.WRECKED:
			var paint: ToyPalette.Paint = _options.paint_of(event.vehicle_id) as ToyPalette.Paint
			_effects.debris(event.position, ToyPalette.COLORS[paint])
			_play_near("hit", event.position, mine)
		RaceEvent.Type.COLLISION:
			_effects.sparks(event.position, ToyPalette.CREAM, 8)
			_play_near("bump", event.position, mine or event.other_id == player)


static func _use_sound(powerup: StringName) -> String:
	match powerup:
		&"cork_missile":
			return "launch"
		&"turbo_cell":
			return "turbo"
		&"bubble":
			return "bubble"
	return "glue"


func _play_near(sound: String, at: Vector3, mine: bool) -> void:
	var player: VehicleState = _simulation.state.vehicles[_options.player_id()]
	var distance: float = 0.0 if mine else at.distance_to(player.position)
	if distance < 60.0:
		_audio.play(sound, AudioDirector.EFFECTS, -distance * 0.4)
