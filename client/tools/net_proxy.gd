extends SceneTree
## Intermediario UDP que retrasa, desordena y pierde datagramas en ambos sentidos.
## Argumentos tras "--": --listen=N --target=HOST:PUERTO --delay-ms=N (por sentido)
## --jitter-ms=N --loss=PORCENTAJE --cut=INICIO,DURACIÓN (segundos desde el primer
## datagrama) --seed=N
## Cada segundo escribe lo recibido en total por sentido, sin cabeceras de IP y UDP.

var _listener: PacketPeerUDP = PacketPeerUDP.new()
var _target_host: String = "127.0.0.1"
var _target_port: int = 0
var _delay_usec: int = 0
var _jitter_usec: int = 0
var _loss: float = 0.0
var _cut_start: int = 0
var _cut_end: int = 0
var _first_usec: int = -1
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
## Socket hacia el servidor por cada origen "ip:puerto".
var _upstreams: Dictionary[String, PacketPeerUDP] = {}
var _clients: Dictionary[String, Array] = {}
## [vencimiento, origen, hacia el servidor, datos]
var _queue: Array[Array] = []
## Totales: bytes y datagramas hacia el servidor, y desde él.
var _totals: PackedInt64Array = [0, 0, 0, 0]
var _last_usec: int = 0
var _reported_usec: int = 0


func _initialize() -> void:
	var listen: int = 0
	_random.seed = 1
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		var value: String = parts[1] if parts.size() == 2 else ""
		match parts[0]:
			"--listen":
				listen = value.to_int()
			"--target":
				_target_host = value.get_slice(":", 0)
				_target_port = value.get_slice(":", 1).to_int()
			"--delay-ms":
				_delay_usec = int(value.to_float() * 1000.0)
			"--jitter-ms":
				_jitter_usec = int(value.to_float() * 1000.0)
			"--loss":
				_loss = value.to_float() / 100.0
			"--cut":
				_cut_start = int(value.get_slice(",", 0).to_float() * 1000000.0)
				_cut_end = _cut_start + int(value.get_slice(",", 1).to_float() * 1000000.0)
			"--seed":
				_random.seed = value.to_int()
			_:
				printerr("Argumento desconocido: %s" % argument)
				quit(2)
				return
	if listen <= 0 or _target_port <= 0 or _listener.bind(listen, "127.0.0.1") != OK:
		printerr("Faltan --listen y --target, o el puerto está ocupado")
		quit(2)
		return
	Engine.max_fps = 1000
	print(JSON.stringify({"event": "proxy_started", "pid": OS.get_process_id()}))


func _process(_delta: float) -> bool:
	var now: int = Time.get_ticks_usec()
	while _listener.get_available_packet_count() > 0:
		var data: PackedByteArray = _listener.get_packet()
		var ip: String = _listener.get_packet_ip()
		var port: int = _listener.get_packet_port()
		var origin: String = "%s:%d" % [ip, port]
		if not _upstreams.has(origin):
			var upstream := PacketPeerUDP.new()
			upstream.connect_to_host(_target_host, _target_port)
			_upstreams[origin] = upstream
			_clients[origin] = [ip, port]
		_accept(now, origin, true, data)
	for origin: String in _upstreams:
		var upstream: PacketPeerUDP = _upstreams[origin]
		while upstream.get_available_packet_count() > 0:
			_accept(now, origin, false, upstream.get_packet())
	var index: int = 0
	while index < _queue.size():
		var item: Array = _queue[index]
		if item[0] > now:
			index += 1
			continue
		_queue.remove_at(index)
		_deliver(now, item[1], item[2], item[3])
	if _first_usec >= 0 and now - _reported_usec >= 1000000:
		_reported_usec = now
		print(JSON.stringify({"event": "proxy_stats",
				"seconds": (_last_usec - _first_usec) / 1000000.0,
				"up_bytes": _totals[0], "up_packets": _totals[1],
				"down_bytes": _totals[2], "down_packets": _totals[3]}))
	return false


func _accept(now: int, origin: String, to_server: bool, data: PackedByteArray) -> void:
	if _first_usec < 0:
		_first_usec = now
	_last_usec = now
	var side: int = 0 if to_server else 2
	_totals[side] += data.size()
	_totals[side + 1] += 1
	if _is_cut(now) or _random.randf() < _loss:
		return
	var delay: int = _delay_usec + _random.randi_range(-_jitter_usec, _jitter_usec)
	_queue.append([now + maxi(0, delay), origin, to_server, data])


func _deliver(now: int, origin: String, to_server: bool, data: PackedByteArray) -> void:
	if _is_cut(now):
		return
	# Un destino que ya cerró su puerto devuelve un error: el datagrama se pierde.
	if to_server:
		_upstreams[origin].put_packet(data)
		return
	_listener.set_dest_address(_clients[origin][0], _clients[origin][1])
	_listener.put_packet(data)


func _is_cut(now: int) -> bool:
	var elapsed: int = now - _first_usec
	return elapsed >= _cut_start and elapsed < _cut_end
