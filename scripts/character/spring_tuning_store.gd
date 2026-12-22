class_name SpringTuningStore
extends RefCounted
## Guarda os ajustes feitos no celular (só em compilações de teste).
## No editor, grava direto nos .tres de data/springs.

const DEFAULT_PATH := "user://spring_tuning.cfg"
const MAX_BYTES := 65536

var path := DEFAULT_PATH


func load_into(profiles: Array[SpringProfile]) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return
	# JSON em vez de ConfigFile: só dados simples, nunca objetos.
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is not Dictionary:
		return
	for profile in profiles:
		var values: Variant = parsed.get(String(profile.id))
		if values is Dictionary:
			for property in SpringProfile.TUNABLE:
				if values.has(String(property)):
					profile.set_checked(property, values[String(property)])


func save(profiles: Array[SpringProfile]) -> Error:
	if OS.has_feature("editor") and path == DEFAULT_PATH:
		for profile in profiles:
			var error := ResourceSaver.save(profile)
			if error != OK:
				return error
		return OK
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_text(profiles))
	return file.get_error()


static func to_text(profiles: Array[SpringProfile]) -> String:
	var all := {}
	for profile in profiles:
		var values := {}
		for property in SpringProfile.TUNABLE:
			values[String(property)] = snappedf(profile.get(property), 0.01)
		all[String(profile.id)] = values
	return JSON.stringify(all, "  ")
