class_name NetPredictedProps
extends RefCounted
## Proyectiles y trampas en el presente del cliente: los del servidor adelantados,
## más los propios que todavía no confirmó.

## Pasos que se espera a la trampa propia, que viaja por el canal confiable.
const HAZARD_WAIT: int = 30
const SAME_PATCH_DISTANCE: float = 5.0

var _config: RaceConfig
var _own_id: int
## Por paso de lanzamiento.
var _missiles: Dictionary[int, MissileState] = {}
## Por paso: un uso puede soltar varias trampas.
var _hazards: Dictionary[int, Array] = {}
## Id del servidor de un misil propio -> id con que se dibujó al lanzarlo.
var _aliases: Dictionary[int, int] = {}
var _server_hazards: Array[HazardPatch] = []
var _server_hazard_tick: int = 0


func _init(config: RaceConfig, own_id: int) -> void:
	_config = config
	_own_id = own_id


## Olvida lo lanzado después de un paso: se va a repetir.
func forget_after(tick: int) -> void:
	for launch: int in _missiles.keys():
		if launch > tick:
			_missiles.erase(launch)
	for drop: int in _hazards.keys():
		if drop > tick:
			_hazards.erase(drop)


## Guarda lo que produjo un uso propio en ese paso.
func add(tick: int, missiles: Array[MissileState], hazards: Array[HazardPatch]) -> void:
	for missile: MissileState in missiles:
		missile.id = -tick
		_missiles[tick] = missile
	if not hazards.is_empty():
		_hazards[tick] = hazards.duplicate()


## Misiles en el paso now a partir de la lista del servidor en el paso server_tick.
func missiles_at(server: Array[MissileState], server_tick: int,
		now: int) -> Array[MissileState]:
	var result: Array[MissileState] = []
	for missile: MissileState in server:
		var copy: MissileState = missile.duplicate_state()
		if copy.owner_id == _own_id and not _aliases.has(copy.id):
			var launch: int = _confirmed_launch(server_tick)
			if launch >= 0:
				_aliases[copy.id] = -launch
				_missiles.erase(launch)
		copy.id = _aliases.get(copy.id, copy.id)
		advance(copy, now - server_tick)
		result.append(copy)
	# Lo lanzado antes del estado ya figura en él, o el servidor lo rechazó.
	for launch: int in _missiles.keys():
		if launch <= server_tick:
			_missiles.erase(launch)
			continue
		var copy: MissileState = _missiles[launch].duplicate_state()
		advance(copy, now - launch)
		result.append(copy)
	return result


func advance(missile: MissileState, ticks: int) -> void:
	var def: PowerupDef = _config.powerups[missile.powerup]
	if def.kind == PowerupDef.Kind.CANNON:
		# El obús cae: se repite su recorrido paso a paso.
		for step: int in ticks:
			missile.position += Cannon.fly(missile, def,
					_config.participants[missile.owner_id].category)
		return
	missile.position += missile.direction * def.speed * ticks * SimClock.TICK_DELTA


## Copias de las trampas tal como estarían en ese paso. received_tick es el paso
## del servidor conocido al llegar la lista; en drawn, lo que ya afectó no vuelve
## a afectar.
func hazards_at(server: Array[HazardPatch], received_tick: int, tick: int,
		drawn: Array[HazardPatch] = []) -> Array[HazardPatch]:
	if not is_same(server, _server_hazards):
		_server_hazards = server
		_server_hazard_tick = received_tick
	var result: Array[HazardPatch] = []
	for patch: HazardPatch in server:
		var copy: HazardPatch = patch.duplicate_state()
		copy.age_ticks = maxi(0, copy.age_ticks + tick - _server_hazard_tick)
		result.append(copy)
	for drop: int in _hazards.keys():
		var pending: Array = _hazards[drop].filter(func(mine: HazardPatch) -> bool:
			return not _listed(server, mine))
		if received_tick > drop + HAZARD_WAIT or pending.is_empty():
			_hazards.erase(drop)
			continue
		_hazards[drop] = pending
		if drop > tick:
			continue
		for mine: HazardPatch in pending:
			var copy: HazardPatch = mine.duplicate_state()
			copy.age_ticks = tick - drop
			result.append(copy)
	var bit: int = 1 << _own_id
	for copy: HazardPatch in result:
		for old: HazardPatch in drawn:
			if old.affected & bit != 0 and old.owner_id == copy.owner_id \
					and old.powerup == copy.powerup \
					and old.position.distance_to(copy.position) < SAME_PATCH_DISTANCE:
				copy.affected |= bit
	return result


# El lanzamiento pendiente más antiguo que el estado ya cubre; -1 si no hay.
func _confirmed_launch(server_tick: int) -> int:
	for launch: int in _missiles:
		if launch <= server_tick:
			return launch
	return -1


static func _listed(server: Array[HazardPatch], mine: HazardPatch) -> bool:
	for patch: HazardPatch in server:
		if patch.owner_id == mine.owner_id and patch.powerup == mine.powerup \
				and patch.position.distance_to(mine.position) < SAME_PATCH_DISTANCE:
			return true
	return false
