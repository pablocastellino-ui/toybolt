extends RefCounted
## Arma carreras sobre el suelo plano y coloca vehículos para las pruebas de reglas.

const Fixture: GDScript = preload("res://tests/track_fixture.gd")
const RaceSetup: GDScript = preload("res://content/race_setup.gd")

const GROUND: VehicleState.Category = VehicleState.Category.GROUND
const AIR: VehicleState.Category = VehicleState.Category.AIR
## Índices de RaceSetup.POWERUPS.
const MISSILE: int = 0
const BUBBLE: int = 1
const TURBO: int = 2
const GLUE: int = 3
const SMOKE: int = 4
const BURST: int = 5
const BAND: int = 6
const MAGNET: int = 7
const SPRING: int = 8
const MARBLES: int = 9
const TIMER: int = 10
const GIANT: int = 11


static func create(fixture: Fixture, participants: int = 1,
		category: VehicleState.Category = GROUND) -> RaceSimulation:
	var config: RaceConfig = RaceSetup.create(participants, category)
	config.max_ticks = 1000000
	config.countdown_ticks = 0
	var simulation := RaceSimulation.new(config, fixture.world, fixture.track)
	simulation.start()
	return simulation


## Coloca el vehículo quieto a una distancia de la meta, sobre el primer tramo recto.
static func place(simulation: RaceSimulation, id: int, offset: float,
		lateral: float = 0.0) -> VehicleState:
	var vehicle: VehicleState = simulation.state.vehicles[id]
	var track: TrackDefinition = simulation.track
	var point: Vector3 = track.point_at(offset) + track.side_at(offset) * lateral
	var tuning: VehicleTuning = simulation.config.tuning_for(vehicle.category)
	if vehicle.category != GROUND:
		vehicle.flight_level = 0
		point.y += tuning.level_height(0)
	VehicleMotion.place(vehicle, point, track.direction_at(offset), tuning,
			simulation.config.participants[id].stats, simulation.world)
	vehicle.track_offset = fposmod(offset, track.length())
	return vehicle


static func run(simulation: RaceSimulation, ticks: int,
		inputs: Dictionary = {}) -> Array[RaceEvent]:
	var typed: Dictionary[int, VehicleInput] = {}
	typed.assign(inputs)
	var events: Array[RaceEvent] = []
	for index: int in ticks:
		events.append_array(simulation.step(typed))
	return events


static func count(events: Array[RaceEvent], type: RaceEvent.Type, id: int = -1) -> int:
	var total: int = 0
	for event: RaceEvent in events:
		total += int(event.type == type and (id < 0 or event.vehicle_id == id))
	return total
