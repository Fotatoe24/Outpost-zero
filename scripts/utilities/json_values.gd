class_name JsonValues
extends RefCounted
## Checks for values read from JSON, which turns every number into a float.


static func is_whole_number(value: Variant) -> bool:
	return value is float and value == roundf(value) and absf(value) < 1e15


## Empty if the value is anything else than Base64.
static func read_base64(value: Variant) -> PackedByteArray:
	# Checked first, because decoding anything else reports an error.
	if not value is String or value.length() % 4 != 0:
		return PackedByteArray()
	if RegEx.create_from_string("^[A-Za-z0-9+/]+=*$").search(value) == null:
		return PackedByteArray()
	return Marshalls.base64_to_raw(value)
