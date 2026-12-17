extends RefCounted


static func t(v: Variant) -> Variant:
	if v is Array:
		return v.map(func(x: Variant) -> Variant: return t(x))
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = t(v[k])
		return out
	return RadioLine.fill(v) if v is String or v is StringName else v
