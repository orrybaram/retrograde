extends RefCounted
class_name ControlLock

const SWEEP := &"sweep"
const CLAMP := &"clamp"
const RELEASE := &"release"

static var _locked := {}


static func lock(ids: Array) -> void:
	for id in ids:
		_locked[id] = true


static func unlock(ids: Array) -> void:
	for id in ids:
		_locked.erase(id)


static func clear() -> void:
	_locked.clear()


static func any() -> bool:
	return not _locked.is_empty()


static func allows(id: StringName) -> bool:
	return not _locked.has(id)
