extends Node
## Preferências do aparelho. O progresso do jogo terá um SaveManager próprio (etapa 4).

signal economy_mode_changed(enabled: bool)

const DEFAULT_PATH := "user://settings.cfg"
## Aumente para pedir a verificação de idade novamente a todos.
const AGE_GATE_VERSION := 1

var path := DEFAULT_PATH
var economy_mode := false
var age_gate_passed := false


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	economy_mode = false
	age_gate_passed = false
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return
	# Só aceita valores do tipo esperado; qualquer outra coisa volta ao padrão seguro.
	var economy: Variant = config.get_value("performance", "economy_mode", false)
	if economy is bool:
		economy_mode = economy
	var gate: Variant = config.get_value("age_gate", "passed_version", 0)
	if gate is int:
		age_gate_passed = gate == AGE_GATE_VERSION


func save_settings() -> Error:
	var config := ConfigFile.new()
	config.set_value("performance", "economy_mode", economy_mode)
	config.set_value("age_gate", "passed_version", AGE_GATE_VERSION if age_gate_passed else 0)
	var error := config.save(path)
	if error != OK:
		push_warning("Não foi possível salvar as preferências: %s" % error_string(error))
	return error


func set_economy_mode(enabled: bool) -> void:
	if enabled == economy_mode:
		return
	economy_mode = enabled
	save_settings()
	economy_mode_changed.emit(enabled)


func mark_age_gate_passed() -> void:
	age_gate_passed = true
	save_settings()
