class_name BotDifficulty
extends Resource
## Calidad de decisiones de un bot. No cambia estadísticas ni física (RF-24).

## Pasos entre que ve una oportunidad y usa el powerup.
@export var reaction_ticks: int = 18
## Desvío máximo de la trazada deseada, en unidades.
@export var line_error: float = 1.0
## Cada cuántos pasos cambia el error de trazada.
@export var error_interval_ticks: int = 90
## Cada cuántos pasos se toman decisiones (6 = 10 Hz).
@export var decision_interval_ticks: int = 6
## Hasta dónde mira cápsulas, rivales y trampas, sobre la pista.
@export var sight_distance: float = 30.0
## Pasos tras los que usa un powerup aunque no haya buena ocasión.
@export var hoard_ticks: int = 900
