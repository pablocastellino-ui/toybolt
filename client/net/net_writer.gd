class_name NetWriter
extends RefCounted
## Arma un mensaje binario (little endian).

const POSITION_SCALE: float = 64.0
## Alcanza para ±255 u/s: una nave con turbo va a 193.
const VELOCITY_SCALE: float = 128.0

var _buffer: StreamPeerBuffer = StreamPeerBuffer.new()


func _init(message: int = -1) -> void:
	if message >= 0:
		u8(message)


func data() -> PackedByteArray:
	return _buffer.data_array


func u8(value: int) -> void:
	_buffer.put_u8(value)


func i8(value: int) -> void:
	_buffer.put_8(value)


func u16(value: int) -> void:
	_buffer.put_u16(value)


func i16(value: int) -> void:
	_buffer.put_16(value)


func u32(value: int) -> void:
	_buffer.put_u32(value)


func i32(value: int) -> void:
	_buffer.put_32(value)


func f32(value: float) -> void:
	_buffer.put_float(value)


func f64(value: float) -> void:
	_buffer.put_double(value)


func bytes(value: PackedByteArray) -> void:
	if not value.is_empty():
		_buffer.put_data(value)


func vector3(value: Vector3) -> void:
	f32(value.x)
	f32(value.y)
	f32(value.z)


func position16(value: Vector3) -> void:
	scaled16(value.x, POSITION_SCALE)
	scaled16(value.y, POSITION_SCALE)
	scaled16(value.z, POSITION_SCALE)


func scaled16(value: float, scale: float) -> void:
	i16(clampi(roundi(value * scale), -32767, 32767))
