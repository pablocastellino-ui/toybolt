extends RefCounted
## Texto e importes que llegan de fuera: se muestran como texto simple y acotado.

## Monedas sin decimales (ISO 4217).
const WHOLE_CURRENCIES: Array[String] = ["CLP", "ISK", "JPY", "KRW", "PYG", "UGX", "VND"]


static func clean(value: Variant, max_length: int = 40) -> String:
	if not value is String:
		return ""
	var text: String = value
	var result: String = ""
	for index: int in mini(text.length(), max_length):
		var code: int = text.unicode_at(index)
		# Sin caracteres de control ni marcas que invierten el orden de lectura.
		if code < 32 or (code >= 127 and code < 160) or (code >= 0x202A and code <= 0x202E) \
				or (code >= 0x2066 and code <= 0x2069):
			result += " "
		else:
			result += text[index]
	if text.length() > max_length:
		result += "..."
	return result


## Importe en unidades mínimas: 199 con USD es "1,99 USD".
static func price(amount_minor: Variant, currency: Variant) -> String:
	var amount: int = int(amount_minor) if amount_minor is float or amount_minor is int else 0
	var code: String = clean(currency, 3)
	if WHOLE_CURRENCIES.has(code):
		return "%d %s" % [amount, code]
	return "%s%d,%02d %s" % ["-" if amount < 0 else "", absi(amount) / 100,
			absi(amount) % 100, code]
