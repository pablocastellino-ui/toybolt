extends Node
## Mide el dibujo de una carrera fija y guarda capturas, para comparar cambios visuales (P5).
## Argumentos tras "--": --out=CARPETA --seconds=N --shots=TICK,TICK --paint=N
## --quality=low|medium|high --category=ground|air --no-hud --tour (recorre el trazado sin seguir a un auto)
## --view=X,Y,Z,X,Y,Z (cámara fija: posición y punto al que mira)

const RaceOptions: GDScript = preload("res://presentation/race_options.gd")
const RaceView: GDScript = preload("res://presentation/race_view.gd")
const GraphicsQuality: GDScript = preload("res://presentation/graphics_quality.gd")
const AudioDirector: GDScript = preload("res://presentation/audio/audio_director.gd")

const RESOLUTION: Vector2i = Vector2i(1920, 1080)
## Los primeros fotogramas compilan sombreadores: no se miden.
const WARMUP_SECONDS: float = 2.0
const SEED: int = 7
const LEVELS: Dictionary[String, GraphicsQuality.Level] = {
	"low": GraphicsQuality.Level.LOW, "medium": GraphicsQuality.Level.MEDIUM,
	"high": GraphicsQuality.Level.HIGH,
}

var _out: String = "user://bench"
var _seconds: float = 14.0
var _shots: Array[int] = []
var _race: RaceView
var _quality: String = "high"
var _hud: bool = true
var _tour: bool = false
var _view: PackedFloat64Array = PackedFloat64Array()
var _elapsed: float = 0.0
var _frame: PackedFloat32Array = PackedFloat32Array()
var _gpu: PackedFloat32Array = PackedFloat32Array()
var _cpu: PackedFloat32Array = PackedFloat32Array()
var _draws: int = 0
var _triangles: int = 0


func _ready() -> void:
	var options: RaceOptions = RaceOptions.new()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		elif argument.begins_with("--seconds="):
			_seconds = argument.trim_prefix("--seconds=").to_float()
		elif argument.begins_with("--paint="):
			options.paint = argument.trim_prefix("--paint=").to_int()
		elif argument == "--category=air":
			options.category = VehicleState.Category.AIR
		elif argument.begins_with("--shots="):
			for value: String in argument.trim_prefix("--shots=").split(","):
				_shots.append(value.to_int())
		elif argument.begins_with("--quality="):
			_quality = argument.trim_prefix("--quality=")
		elif argument == "--no-hud":
			_hud = false
		elif argument == "--tour":
			_tour = true
		elif argument.begins_with("--view="):
			_view = argument.trim_prefix("--view=").split_floats(",")
		elif argument != "--bench":
			push_warning("Argumento desconocido: %s" % argument)
	DirAccess.make_dir_recursive_absolute(_out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_window().size = RESOLUTION
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	options.autopilot = true
	options.race_seed = SEED
	var audio: AudioDirector = AudioDirector.new()
	add_child(audio)
	_race = RaceView.new()
	_race.options = options
	_race.audio = audio
	add_child(_race)
	GraphicsQuality.apply(get_viewport(), LEVELS[_quality])
	if _tour:
		get_tree().call_group(&"track_ambience", &"start_tour")
	if _view.size() == 6:
		var camera: Camera3D = Camera3D.new()
		add_child(camera)
		camera.look_at_from_position(Vector3(_view[0], _view[1], _view[2]),
				Vector3(_view[3], _view[4], _view[5]))
		camera.make_current()
	elif not _view.is_empty():
		push_warning("--view necesita seis números")
	if not _hud:
		for layer: Node in _race.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).hide()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed > WARMUP_SECONDS:
		var viewport: RID = get_viewport().get_viewport_rid()
		_frame.append(delta * 1000.0)
		_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		_draws = maxi(_draws, int(Performance.get_monitor(
				Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		_triangles = maxi(_triangles, int(Performance.get_monitor(
				Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	if not _shots.is_empty() and _race.source.state.tick >= _shots[0]:
		_capture(_shots.pop_front())
	if _elapsed > _seconds and _shots.is_empty():
		_report()


func _capture(tick: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join("tick_%04d.png" % tick))


func _report() -> void:
	set_process(false)
	print(JSON.stringify({
		"resolution": "%dx%d" % [get_viewport().get_texture().get_width(),
				get_viewport().get_texture().get_height()],
		"quality": _quality,
		"gpu": RenderingServer.get_video_adapter_name(),
		"frames": _frame.size(),
		"frame_ms": _summary(_frame),
		"render_gpu_ms": _summary(_gpu),
		"render_cpu_ms": _summary(_cpu),
		"draw_calls_max": _draws,
		"triangles_max": _triangles,
		"video_mb": snappedf(Performance.get_monitor(
				Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
	}))
	get_tree().quit()


static func _summary(values: PackedFloat32Array) -> Dictionary:
	if values.is_empty():
		return {}
	var sorted: PackedFloat32Array = values.duplicate()
	sorted.sort()
	return {
		"p50": snappedf(sorted[sorted.size() / 2], 0.01),
		"p99": snappedf(sorted[int((sorted.size() - 1) * 0.99)], 0.01),
	}
