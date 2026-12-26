class_name NetReader
extends RefCounted
## Lee un mensaje recibido sin salirse de sus límites. Un fallo deja failed en true
## y las lecturas siguientes devuelven cero.

var failed: bool = false

var _data: PackedByteArray
var _position: int = 0


func _init(data: PackedByteArray) -> void:
	_data = data


## Verdadero si todo se leyó bien y no sobran bytes.
func finished() -> bool:
	return not failed and _position == _data.size()


func u8() -> int:
	var at: int = _take(1)
	return 0 if at < 0 else _data.decode_u8(at)


func i8() -> int:
	var at: int = _take(1)
	return 0 if at < 0 else _data.decode_s8(at)


func u16() -> int:
	var at: int = _take(2)
	return 0 if at < 0 else _data.decode_u16(at)


func i16() -> int:
	var at: int = _take(2)
	return 0 if at < 0 else _data.decode_s16(at)


func u32() -> int:
	var at: int = _take(4)
	return 0 if at < 0 else _data.decode_u32(at)


func i32() -> int:
	var at: int = _take(4)
	return 0 if at < 0 else _data.decode_s32(at)


func f32() -> float:
	var at: int = _take(4)
	return 0.0 if at < 0 else _finite(_data.decode_float(at))


func f64() -> float:
	var at: int = _take(8)
	return 0.0 if at < 0 else _finite(_data.decode_double(at))


func bytes(count: int) -> PackedByteArray:
	var at: int = _take(count)
	return PackedByteArray() if at < 0 else _data.slice(at, at + count)


func vector3() -> Vector3:
	return Vector3(f32(), f32(), f32())


## Posición en 1/64 de unidad, hasta ±511.
func position16() -> Vector3:
	return Vector3(i16(), i16(), i16()) / NetWriter.POSITION_SCALE


## Entero en [minimum, maximum]; fuera de rango marca el fallo.
func ranged(value: int, minimum: int, maximum: int) -> int:
	if value < minimum or value > maximum:
		failed = true
		return minimum
	return value


func _finite(value: float) -> float:
	if not is_finite(value):
		failed = true
		return 0.0
	return value


func _take(count: int) -> int:
	if failed or count < 0 or _position + count > _data.size():
		failed = true
		return -1
	_position += count
	return _position - count
