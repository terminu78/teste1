class_name Limits
extends RefCounted
## Limites e validadores de segurança. Todo dado vindo de arquivo, importação
## ou usuário passa por aqui antes de entrar no modelo.

const MAX_JSON_BYTES := 8 * 1024 * 1024
const MAX_IMAGE_FILE_BYTES := 16 * 1024 * 1024
const MAX_IMAGE_DIM := 4096
const IMPORT_MAX_DIM := 2048 # imagens maiores são reduzidas ao importar
const MAX_PIECES := 512
const MAX_IMAGES := 2000        # imagens num projeto, contando os quadros
const MAX_GIF_BYTES := 48 * 1024 * 1024
const MAX_GIF_FRAMES := 300
const MAX_PINS := 40            # pinos de distorção por peça
const MAX_LAYERS := 64
const MAX_SCREWS := 256
const MAX_BLOCKS := 200
const MAX_CLIPS := 64
const MAX_FRAMES := 3600
const MAX_DEPTH := 64
const MAX_DYNAMIC := 64         # peças com física ao mesmo tempo
const MAX_BAKE_KEYS := 100000   # chaves geradas ao gravar a física
const MAX_COLLISION_GROUP := 8
const MAX_COORD := 100000.0
const MAX_NAME := 64
const MAX_EXPORT_SHEET_PIXELS := 8192 * 8192
const MAX_EXPORT_SHEET_SIDE := 16384
const MAX_PROJECT_FILE := 256 * 1024 * 1024 # .animador, compactado ou não
const MAX_PROJECT_PIXELS := 256 * 1024 * 1024 # soma das imagens de um .animador
const MAX_EXPORT_BYTES := 256 * 1024 * 1024 # o navegador guarda o arquivo na memória
const IMAGE_EXTENSIONS := ["png", "webp", "jpg", "jpeg", "gif"]


static func valid_id(s: Variant) -> bool:
	if typeof(s) != TYPE_STRING:
		return false
	var str: String = s
	if str.is_empty() or str.length() > 32:
		return false
	for i in str.length():
		var c := str.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95
		if not ok:
			return false
	return true


static func clean_name(s: Variant, fallback := "Sem nome") -> String:
	if typeof(s) != TYPE_STRING:
		return fallback
	var out := ""
	for i in mini((s as String).length(), MAX_NAME):
		var c := (s as String).unicode_at(i)
		if c >= 32 and c != 127:
			out += char(c)
	out = out.strip_edges()
	return out if not out.is_empty() else fallback


static func is_num(v: Variant) -> bool:
	return (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT) and is_finite(float(v))


static func num(v: Variant, default: float, lo: float, hi: float) -> float:
	if not is_num(v):
		return default
	return clampf(float(v), lo, hi)


static func vec2(v: Variant, default: Vector2) -> Vector2:
	if typeof(v) == TYPE_ARRAY and (v as Array).size() == 2 and is_num(v[0]) and is_num(v[1]):
		return Vector2(clampf(float(v[0]), -MAX_COORD, MAX_COORD), clampf(float(v[1]), -MAX_COORD, MAX_COORD))
	return default


## Nome de pasta seguro: só letras, números, '_' e '-'. Nunca contém '/', '..' ou '.'.
static func safe_dir_name(s: String) -> String:
	var out := ""
	for i in mini(s.length(), 48):
		var c := s.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45
		out += char(c) if ok else "_"
	return out if not out.is_empty() else "projeto"


## Caminho de imagem relativo ao projeto: "images/<arquivo>.png" e nada mais.
static func valid_image_path(s: Variant) -> bool:
	if typeof(s) != TYPE_STRING:
		return false
	var p: String = s
	if p.is_empty():
		return true # peça sem imagem (retângulo de teste)
	if not p.begins_with("images/") or p.contains("..") or p.contains("\\") or p.contains(":"):
		return false
	var file := p.trim_prefix("images/")
	if file.contains("/") or file.is_empty() or file.length() > 64:
		return false
	return file.get_extension().to_lower() in ["png"]
