extends RefCounted
## Clase base de las pruebas: asserts que acumulan fallos.

var failures: PackedStringArray = PackedStringArray()
var assert_count: int = 0


func assert_true(condition: bool, message: String = "se esperaba true") -> void:
	assert_count += 1
	if not condition:
		failures.append(message)


func assert_equal(actual: Variant, expected: Variant, message: String = "") -> void:
	assert_true(actual == expected, "%s: se esperaba %s y se obtuvo %s" % [message, expected, actual])


func assert_near(actual: float, expected: float, margin: float, message: String) -> void:
	assert_true(absf(actual - expected) <= margin, "%s: %.3f, se esperaba %.3f"
			% [message, actual, expected])
