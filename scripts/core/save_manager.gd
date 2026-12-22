extends Node
## Lê e grava o progresso com versão, checksum e cópia de segurança.
## O checksum detecta arquivo corrompido; não impede quem altera o APK de trapacear.

const VERSION := 1
const DEFAULT_PATH := "user://save.json"
const MAX_BYTES := 262144
const MAX_OFFLINE := 12 * 3600
const MAX_COINS := 9_999_999

var path := DEFAULT_PATH


## Sempre devolve dados válidos. `saved_at` 0 significa jogo novo.
func load_game() -> Dictionary:
	for candidate: String in [path, path + ".bak"]:
		var payload: Variant = _read(candidate)
		if payload is Dictionary:
			return sanitize(payload)
	return sanitize({})


func save_game(data: Dictionary) -> Error:
	var payload := JSON.stringify(sanitize(data))
	var text := JSON.stringify({"version": VERSION, "checksum": payload.sha256_text(), "payload": payload})
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	var error := file.get_error()
	file.close()
	# Só substitui o save atual depois de conferir o novo no disco.
	if error != OK or _read(temporary) == null:
		return ERR_FILE_CANT_WRITE
	if _read(path) != null:
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(temporary, path)


## Segundos fora do jogo. Relógio atrasado vale zero; adiantado, no máximo 12 h.
static func offline_seconds(saved_at: int, now: int) -> int:
	return 0 if saved_at <= 0 else clampi(now - saved_at, 0, MAX_OFFLINE)


## Mantém só campos conhecidos, com tipo e faixa corretos.
static func sanitize(data: Dictionary) -> Dictionary:
	var raw_needs: Variant = data.get("needs")
	var needs := {}
	for key in NeedsSystem.KEYS:
		var raw: Variant = raw_needs.get(String(key)) if raw_needs is Dictionary else null
		needs[String(key)] = _number(raw, NeedsSystem.START, 0.0, NeedsSystem.FULL)
	return {
		"saved_at": int(_number(data.get("saved_at"), 0.0, 0.0, 9_999_999_999.0)),
		"needs": needs,
		"affection": _number(data.get("affection"), 20.0, 0.0, 100.0),
		"agility": _number(data.get("agility"), 0.0, 0.0, 100.0),
		"coins": int(_number(data.get("coins"), 0.0, 0.0, MAX_COINS)),
		"sleeping": data.get("sleeping") is bool and data["sleeping"],
	}


static func _number(value: Variant, default: float, low: float, high: float) -> float:
	if (value is float or value is int) and is_finite(value):
		return clampf(value, low, high)
	return default


func _read(file_path: String) -> Variant:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return null
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or json.data is not Dictionary:
		return null
	var version: Variant = json.data.get("version")
	var payload: Variant = json.data.get("payload")
	if version is not float or version < 1 or version > VERSION or payload is not String:
		return null
	if payload.sha256_text() != json.data.get("checksum"):
		return null
	if json.parse(payload) != OK or json.data is not Dictionary:
		return null
	# Futuras versões convertem os dados antigos aqui, conforme `version`.
	return json.data
