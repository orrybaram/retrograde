extends GdUnitTestSuite

const SKIPPED_DIRS: Array[String] = ["addons", "test", "dev", "reports", "playtests", "tools"]


func test_every_key_in_code_and_scenes_has_a_translation() -> void:
	var missing := PackedStringArray()
	var seen := 0
	for path in _files("res://"):
		var pattern := '&"([A-Z]+(?:_[A-Z0-9]+)+)"' if path.ends_with(".gd") else '= "([A-Z]+(?:_[A-Z0-9]+)+)"'
		for m in RegEx.create_from_string(pattern).search_all(FileAccess.get_file_as_string(path)):
			seen += 1
			var key := m.get_string(1)
			if String(TranslationServer.translate(key)) == key:
				missing.append("%s in %s" % [key, path])
	assert_int(seen).is_greater(400)
	assert_array(missing).is_empty()


func test_every_planet_type_has_a_name() -> void:
	for type in Planet.PlanetType.values():
		assert_str(PlanetScan.type_name(type)).not_contains("_")


func test_no_key_is_in_two_files() -> void:
	var owner := {}
	for file in DirAccess.get_files_at("res://assets/localization"):
		if not file.ends_with(".csv"):
			continue
		var csv := FileAccess.open("res://assets/localization/" + file, FileAccess.READ)
		csv.get_csv_line()
		while not csv.eof_reached():
			var key := csv.get_csv_line()[0]
			if key == "":
				continue
			assert_bool(owner.has(key)).override_failure_message("%s is in %s and %s" % [key, owner.get(key), file]).is_false()
			owner[key] = file


func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() in ["gd", "tscn", "tres"]:
			out.append(dir.path_join(file))
	for sub in DirAccess.get_directories_at(dir):
		if not sub.begins_with(".") and not sub in SKIPPED_DIRS:
			out.append_array(_files(dir.path_join(sub)))
	return out
