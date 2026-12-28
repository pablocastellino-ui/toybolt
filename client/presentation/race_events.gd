extends RefCounted
## Recibe los eventos de la simulación y dispara efectos, sonido y avisos.
## La simulación no conoce la presentación.

const RaceSource: GDScript = preload("res://presentation/race_source.gd")
const Effects: GDScript = preload("res://presentation/effects.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")
const ToyPalette: GDScript = preload("res://presentation/toy_palette.gd")
const RaceHud: GDScript = preload("res://ui/race_hud.gd")
const RaceVehicles: GDScript = preload("res://presentation/race_vehicles.gd")

## Separación entre pitidos del aviso de misil.
const ALARM_SECONDS: float = 0.35
## Cierre con el que el golpe a un obstáculo suena a pleno volumen.
const FULL_HIT_SPEED: float = 40.0
## Obstáculos que sacan chispas al golpearlos.
const METAL: Array[StringName] = [&"can"]

## Quien dibuja lo que sale de un vehículo al usar un powerup.
var vehicles: RaceVehicles

var _source: RaceSource
var _effects: Effects
var _audio: AudioDirector
var _hud: RaceHud
var _alarm: float = 0.0
var _count: int = 0
## Esquiva de cada participante en el paso anterior, para notar cuando arranca.
var _dashes: Dictionary[int, int] = {}


func _init(source: RaceSource, effects: Effects, audio: AudioDirector, hud: RaceHud) -> void:
	_source = source
	_effects = effects
	_audio = audio
	_hud = hud


func handle(events: Array[RaceEvent]) -> void:
	for event: RaceEvent in events:
		_handle(event)


## Sonidos continuos: motores, cuenta regresiva y aviso de misil.
func update(delta: float) -> void:
	var player: int = _source.player_id
	var state: RaceState = _source.state
	_audio.update_engines(state.vehicles, player)
	_update_dashes()
	if state.phase == RaceState.Phase.COUNTDOWN:
		var left: int = ceili((_source.config.countdown_ticks - state.tick)
				* SimClock.TICK_DELTA)
		if left != _count:
			_count = left
			_audio.play("count", AudioDirector.ALERTS)
	_alarm -= delta
	for missile: MissileState in state.missiles:
		if missile.target_id == player and _alarm <= 0.0:
			_audio.play("alarm", AudioDirector.ALERTS)
			_alarm = ALARM_SECONDS


## La esquiva no tiene evento: se la reconoce cuando dash_ticks deja de ser cero.
func _update_dashes() -> void:
	for vehicle: VehicleState in _source.state.vehicles:
		if vehicle.dash_ticks != 0 and _dashes.get(vehicle.id, 0) == 0:
			var side: Vector3 = Basis(vehicle.rotation).x * signf(vehicle.dash_ticks)
			_effects.dash(vehicle.position, side)
			_play_near("dash", vehicle.position, vehicle.id == _source.player_id)
		_dashes[vehicle.id] = vehicle.dash_ticks


func _handle(event: RaceEvent) -> void:
	var player: int = _source.player_id
	var mine: bool = event.vehicle_id == player
	match event.type:
		RaceEvent.Type.COUNTDOWN_ENDED:
			_hud.announce("¡YA!", 1.0)
			_audio.play("go", AudioDirector.ALERTS)
		RaceEvent.Type.LAP_COMPLETED when mine and event.value < _source.config.laps:
			var last: bool = event.value == _source.config.laps - 1
			_hud.announce("¡Última vuelta!" if last else "Vuelta %d" % (event.value + 1), 2.5)
			_audio.play("lap", AudioDirector.ALERTS)
		RaceEvent.Type.VEHICLE_FINISHED when mine:
			_hud.announce("¡Llegaste %d.º!" % event.value, 4.0)
			_audio.play("finish", AudioDirector.ALERTS)
		RaceEvent.Type.CHECKPOINT_MISSED when mine:
			_hud.announce("Te salteaste un tramo: vuelve atrás o reaparece", 3.5)
			_audio.play("error", AudioDirector.ALERTS)
		RaceEvent.Type.RESPAWN_STARTED when mine:
			_hud.announce("Reapareciendo...", 2.0)
		RaceEvent.Type.CAPSULE_COLLECTED:
			var spot: CapsuleSpot = _source.track.capsules[event.value]
			_effects.capsule(event.position, spot.type == CapsuleSpot.Type.REPAIR,
					_floor_below(event.position))
			_play_near("pick", event.position, mine)
		RaceEvent.Type.POWERUP_USED:
			_play_near(_use_sound(event.powerup), event.position, mine)
			if event.powerup == &"spring" and vehicles != null:
				vehicles.spring(event.vehicle_id)
		RaceEvent.Type.HIT:
			var glue: bool = event.value == 0
			var struck: VehicleState = _source.state.vehicles[event.vehicle_id]
			if event.powerup == &"smoke_trail":
				_effects.smoke(event.position, Color(0.04, 0.038, 0.04, 0.85))
			elif event.powerup == &"marbles":
				_effects.glint(event.position)
			elif event.powerup == &"kitchen_timer":
				if mine:
					_hud.announce("¡Reloj de cocina! Vas más lento", 2.0)
			elif glue:
				_effects.glue(event.position, _floor_under(event))
			elif event.powerup == &"burst" and struck.integrity > 0:
				_effects.sparks(event.position, 10, _floor_under(event))
			elif struck.integrity > 0:
				# Al desarmarse, la explosión la pone WRECKED.
				if event.powerup == &"cork_missile":
					_effects.missile_blast(event.position, _floor_under(event))
				elif event.powerup == &"rubber_band":
					_effects.thud(event.position)
					_effects.sparks(event.position, 12, _floor_under(event))
				else:
					_effects.sparks(event.position, 24, _floor_under(event))
					_effects.smoke(event.position)
			_play_near(_hit_sound(event), event.position, mine)
		RaceEvent.Type.HIT_ABSORBED:
			_effects.shield_pop(event.position)
			_play_near("bubble", event.position, mine)
		RaceEvent.Type.MISSILE_DESTROYED:
			# La banda no es de corcho: se afloja sin dejar migas.
			if event.powerup == &"rubber_band":
				_effects.thud(event.position)
				_play_near("boing", event.position, false, -6.0)
			else:
				_effects.cork(event.position, _floor_below(event.position))
		RaceEvent.Type.MISSILE_DEFLECTED:
			_effects.zap(event.position)
			_play_near("deflect", event.position, mine or event.other_id == player)
		RaceEvent.Type.MISSILE_BOUNCED:
			_effects.thud(event.position)
			_play_near("boing", event.position, mine)
		RaceEvent.Type.WRECKED:
			var paint: ToyPalette.Paint = _source.paint_of(event.vehicle_id) as ToyPalette.Paint
			# Solo los autos pierden ruedas.
			_effects.debris(event.position, ToyPalette.COLORS[paint], _floor_under(event),
					_source.state.vehicles[event.vehicle_id].category
					== VehicleState.Category.GROUND)
			_play_near("hit", event.position, mine)
		RaceEvent.Type.COLLISION:
			_effects.sparks(event.position, 8, _floor_under(event))
			_play_near("bump", event.position, mine or event.other_id == player)
		RaceEvent.Type.BUMP_DAMAGE:
			_effects.sparks(event.position, 12, _floor_under(event))
			if mine:
				_audio.play("hit", AudioDirector.EFFECTS)
		RaceEvent.Type.LANDED when mine:
			_audio.play("bump", AudioDirector.EFFECTS, -12.0)
		RaceEvent.Type.MOVABLE_HIT:
			if METAL.has(_source.track.movables[event.other_id].def.id):
				_effects.sparks(event.position, 6, _floor_under(event))
			var strength: float = clampf(event.value / FULL_HIT_SPEED, 0.15, 1.0)
			_play_near("bump", event.position, mine, linear_to_db(strength))


## Altura del suelo bajo el vehículo del evento; un avión en el aire no lo tiene.
func _floor_under(event: RaceEvent) -> float:
	match _source.state.vehicles[event.vehicle_id].category:
		VehicleState.Category.AIR:
			return -INF
		VehicleState.Category.SPACE:
			return event.position.y - _source.config.space_tuning.level_height(
					_source.state.vehicles[event.vehicle_id].flight_level)
	return event.position.y - Effects.GROUND_OFFSET


## Suelo real bajo un punto, para lo que se rompe a cualquier altura.
func _floor_below(at: Vector3) -> float:
	var hit: SimHit = _source.world.raycast(at, at + Vector3.DOWN * 30.0)
	return hit.position.y if hit.hit else -INF


static func _hit_sound(event: RaceEvent) -> String:
	match event.powerup:
		&"smoke_trail":
			return "smoke"
		&"burst":
			return "bump"
		&"rubber_band":
			return "snap"
		&"marbles":
			return "clink"
		&"kitchen_timer":
			return "bell"
	return "glue" if event.value == 0 else "hit"


static func _use_sound(powerup: StringName) -> String:
	match powerup:
		&"cork_missile":
			return "launch"
		&"turbo_cell":
			return "turbo"
		&"bubble":
			return "bubble"
		&"smoke_trail":
			return "smoke"
		&"burst":
			return "burst"
		&"rubber_band":
			return "rubber"
		&"magnet":
			return "magnet"
		&"spring":
			return "spring"
		&"marbles":
			return "marbles"
		&"kitchen_timer":
			return "timer"
		&"giant":
			return "giant"
	return "glue"


func _play_near(sound: String, at: Vector3, mine: bool, volume_db: float = 0.0) -> void:
	var player: VehicleState = _source.state.vehicles[_source.player_id]
	var distance: float = 0.0 if mine else at.distance_to(player.position)
	if distance < 60.0:
		_audio.play(sound, AudioDirector.EFFECTS, volume_db - distance * 0.4)
