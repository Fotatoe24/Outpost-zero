class_name JsonValues
extends RefCounted
## Checks for values read from JSON, which turns every number into a float.


static func is_whole_number(value: Variant) -> bool:
	return value is float and value == roundf(value) and absf(value) < 1e15
