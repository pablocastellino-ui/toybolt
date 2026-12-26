class_name SimClock
extends RefCounted

const TICK_RATE: int = 60
const TICK_DELTA: float = 1.0 / TICK_RATE


## Convierte segundos a pasos, redondeando al más cercano.
static func seconds_to_ticks(seconds: float) -> int:
	return roundi(seconds * TICK_RATE)
