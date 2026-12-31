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
const FULL_HIT_SPEED: float = 65.0
## Distancias hasta las que se oyen un sonido común y una explosión.
const HEARING: float = 60.0
const BLAST_HEARING: float = 140.0
const CAPSULE_HEARING: float = 30.0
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
## A quién sigue la cámara: desde ahí se oye. -1 es el jugador.
var listener_id: int = -1
## Batalla: quién desarmó al jugador; -1 si fue un accidente o sigue en pie.
var wrecker_id: int = -1
var _announced_alive: int = 0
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
	_audio.update_engines(state.vehicles, _listener(), _source.config)
	_update_dashes()
	if state.phase == RaceState.Phase.COUNTDOWN:
		var left: int = ceili((_source.config.countdown_ticks - state.tick)
				* SimClock.TICK_DELTA)
		if left != _count:
			_count = left
			_audio.play("count", AudioDirector.ALERTS)
	_alarm -= delta
	if state.vehicles[player].is_eliminated():
		return
	for missile: MissileState in state.missiles:
		if missile.target_id == player and _alarm <= 0.0:
			_audio.play("alarm", AudioDirector.ALERTS)
			_alarm = ALARM_SECONDS


## La esquiva no tiene evento: se la reconoce cuando dash_ticks deja de ser cero.
func _update_dashes() -> void:
	for vehicle: VehicleState in _source.state.vehicles:
		if vehicle.is_eliminated():
			continue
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
			var use: String = _use_sound(event.powerup)
			if not use.is_empty():
				_play_near(use, event.position, mine)
			if vehicles != null:
				if event.powerup == &"jump_jet":
					vehicles.jump(event.vehicle_id)
				elif event.powerup == &"emp":
					vehicles.pulse(event.vehicle_id)
		RaceEvent.Type.MISSILE_LAUNCHED:
			if event.powerup == &"cannon":
				_effects.muzzle_blast(event.position)
			elif event.powerup == &"airstrike":
				# La bomba nace muy arriba: solo cuenta la distancia en planta.
				var at: Vector3 = event.position
				at.y = _source.state.vehicles[player].position.y
				_play_near("whistle", at, false)
		RaceEvent.Type.EXPLOSION:
			_effects.explosion(event.position, _floor_below(event.position),
					1.35 if event.powerup == &"cannon" else 1.15)
			_play_near("explosion", event.position, false, 0.0, BLAST_HEARING)
		RaceEvent.Type.HIT:
			var struck: VehicleState = _source.state.vehicles[event.vehicle_id]
			if event.powerup == &"smoke_screen":
				_effects.smoke(event.position, Color(0.04, 0.038, 0.04, 0.85))
			elif event.powerup == &"napalm":
				_effects.ignite(event.position)
			elif event.powerup == &"emp":
				if mine:
					_hud.announce("¡Pulso electromagnético! Vas más lento", 2.0)
			elif event.powerup == &"machine_gun" and struck.integrity > 0:
				_effects.sparks(event.position, 10, _floor_under(event))
			elif struck.integrity > 0:
				# Al desarmarse, la explosión la pone WRECKED.
				if event.powerup == &"guided_missile":
					_effects.missile_blast(event.position, _floor_under(event))
				else:
					# El fuego lo pone EXPLOSION: acá solo las chispas del golpe.
					_effects.sparks(event.position, 24, _floor_under(event))
					_effects.smoke(event.position)
			_play_near(_hit_sound(event), event.position, mine)
		RaceEvent.Type.HIT_ABSORBED:
			_effects.shield_pop(event.position)
			_play_near("armor", event.position, mine)
		RaceEvent.Type.MISSILE_DESTROYED:
			# El obús y las bombas ya avisan con EXPLOSION.
			if event.powerup == &"guided_missile":
				_effects.missile_blast(event.position, _floor_below(event.position), 0.6)
				_play_near("explosion", event.position, false, -8.0)
		RaceEvent.Type.MISSILE_DEFLECTED:
			_effects.zap(event.position)
			_play_near("deflect", event.position, mine or event.other_id == player)
		RaceEvent.Type.WRECKED:
			var paint: ToyPalette.Paint = _source.paint_of(event.vehicle_id) as ToyPalette.Paint
			# Solo los autos pierden ruedas.
			_effects.debris(event.position, ToyPalette.COLORS[paint], _floor_under(event),
					_source.state.vehicles[event.vehicle_id].category
					== VehicleState.Category.GROUND)
			_play_near("hit", event.position, mine)
			if _source.config.is_battle():
				_battle_news(event)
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
			# Montoncitos y cajas del terreno: golpe blando.
			var id: StringName = _source.track.movables[event.other_id].def.id
			var sound: String = "bump"
			if id.begins_with("litter_"):
				sound = "rustle"
			elif id.begins_with("box_"):
				sound = "carton"
				_effects.thud(event.position)
			_play_near(sound, event.position, mine, linear_to_db(strength))


## Cápsula que aparece en una arena: se oye solo de cerca.
func capsule_appeared(at: Vector3) -> void:
	_play_near("appear", at, false, -10.0, CAPSULE_HEARING)


## Avisos de la batalla: quién desarmó a quién y cuántos quedan.
func _battle_news(event: RaceEvent) -> void:
	var player: int = _source.player_id
	var victim: int = _source.paint_of(event.vehicle_id) + 1
	var by_rival: bool = event.other_id >= 0 and event.other_id != event.vehicle_id
	var alive: int = Battle.alive(_source.state)
	if event.vehicle_id == player:
		wrecker_id = event.other_id if by_rival else -1
		var place: int = _source.state.vehicles[player].race_position
		_hud.announce("Eliminado: puesto %d" % place, 2.0)
		_audio.play("error", AudioDirector.ALERTS)
	elif by_rival and event.other_id == player:
		_hud.announce("Desarmaste al %d" % victim, 2.0)
		_audio.play("lap", AudioDirector.ALERTS)
	elif by_rival:
		_hud.feed("El %d desarmó al %d" % [_source.paint_of(event.other_id) + 1, victim])
	else:
		_hud.feed("El %d quedó fuera" % victim)
	# Una vez cada uno, aunque caigan dos en el mismo paso.
	if (alive == 3 or alive == 2) and alive != _announced_alive:
		_announced_alive = alive
		_hud.feed("Quedan %d" % alive)


func _listener() -> int:
	return _source.player_id if listener_id < 0 else listener_id


## Altura del suelo bajo el vehículo del evento; un avión en el aire no lo tiene.
func _floor_under(event: RaceEvent) -> float:
	match _source.state.vehicles[event.vehicle_id].category:
		VehicleState.Category.AIR:
			return -INF
		VehicleState.Category.SPACE:
			return event.position.y - _source.state.vehicles[event.vehicle_id].flight_height
	return event.position.y - Effects.GROUND_OFFSET


## Suelo real bajo un punto, para lo que se rompe a cualquier altura.
func _floor_below(at: Vector3) -> float:
	var hit: SimHit = _source.world.raycast(at, at + Vector3.DOWN * 30.0)
	return hit.position.y if hit.hit else -INF


static func _hit_sound(event: RaceEvent) -> String:
	match event.powerup:
		&"smoke_screen":
			return "smoke"
		&"machine_gun":
			return "bump"
		&"napalm":
			return "fire"
		&"emp":
			return "emp"
	return "hit"


# Vacío: el sonido lo pone otro hecho.
static func _use_sound(powerup: StringName) -> String:
	match powerup:
		&"guided_missile":
			return "launch"
		&"cannon":
			return "cannon"
		&"rocket_booster":
			return "turbo"
		&"armor":
			return "armor"
		&"napalm":
			return "fire"
		&"smoke_screen":
			return "smoke"
		&"machine_gun":
			return "gun"
		&"countermeasures":
			return "flare"
		&"jump_jet":
			return "jet"
		&"mines":
			return "arm"
		&"emp":
			return "emp"
	return ""


func _play_near(sound: String, at: Vector3, mine: bool, volume_db: float = 0.0,
		hearing: float = HEARING) -> void:
	var listener: VehicleState = _source.state.vehicles[_listener()]
	var distance: float = 0.0 if mine else at.distance_to(listener.position)
	if distance < hearing:
		_audio.play(sound, AudioDirector.EFFECTS, volume_db - distance * 0.4 * HEARING / hearing)
