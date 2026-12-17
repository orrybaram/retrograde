extends RefCounted
class_name Loc


static func t(key: StringName) -> String:
	return Names.fill(String(TranslationServer.translate(key)))


static func tf(key: StringName, args: Variant) -> String:
	return t(key) % args


static func fmt(key: StringName, vars: Dictionary) -> String:
	return t(key).format(vars)
