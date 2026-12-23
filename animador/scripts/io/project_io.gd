class_name ProjectIO
extends RefCounted
## Gravação/leitura local (offline). Pasta: user://projects/<nome>/
##   project.json        dados (JSON puro: nunca .tres/.res, que podem embutir código)
##   images/<id>.png     imagens reencodadas pelo app

const ROOT := "user://projects"


static func project_dir(dir_name: String) -> String:
	return "%s/%s" % [ROOT, Limits.safe_dir_name(dir_name)]


## Gravação atômica: escreve em .tmp e renomeia, para não corromper em caso de
## queda de bateria/app fechado no meio.
static func save(project: AnimProject, dir_name: String) -> Error:
	var dir := project_dir(dir_name)
	var err := DirAccess.make_dir_recursive_absolute(dir + "/images")
	if err != OK:
		return err
	var text := JSON.stringify(project.to_dict())
	if text.length() > Limits.MAX_JSON_BYTES:
		return ERR_FILE_CORRUPT
	var tmp := dir + "/project.json.tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.close()
	return DirAccess.rename_absolute(tmp, dir + "/project.json")


static func load_project(dir_name: String) -> Dictionary:
	var path := project_dir(dir_name) + "/project.json"
	if not FileAccess.file_exists(path):
		return {"project": null, "error": "Projeto não encontrado"}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"project": null, "error": "Não foi possível abrir"}
	if f.get_length() > Limits.MAX_JSON_BYTES:
		return {"project": null, "error": "Arquivo grande demais"}
	var text := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"project": null, "error": "JSON corrompido"}
	return AnimProject.from_dict(json.data)


## Importa uma imagem externa: confere tamanho/extensão/dimensões e a regrava
## como PNG limpo (descarta metadados e dados extras). Retorna o caminho
## relativo ("images/<id>.png") ou "" em caso de erro.
static func import_image(dir_name: String, src_path: String, piece_id: String) -> String:
	if not Limits.valid_id(piece_id) or not src_path.get_extension().to_lower() in Limits.IMAGE_EXTENSIONS:
		return ""
	if not FileAccess.file_exists(src_path) or _file_size(src_path) > Limits.MAX_IMAGE_FILE_BYTES:
		return ""
	var img := Image.load_from_file(src_path)
	if img == null or img.is_empty():
		return ""
	if img.get_width() > Limits.MAX_IMAGE_DIM or img.get_height() > Limits.MAX_IMAGE_DIM:
		return ""
	img.convert(Image.FORMAT_RGBA8)
	var rel := "images/%s.png" % piece_id
	DirAccess.make_dir_recursive_absolute(project_dir(dir_name) + "/images")
	if img.save_png(project_dir(dir_name) + "/" + rel) != OK:
		return ""
	return rel


static func load_texture(dir_name: String, rel: String) -> Texture2D:
	if not Limits.valid_image_path(rel) or rel.is_empty():
		return null
	var path := project_dir(dir_name) + "/" + rel
	if not FileAccess.file_exists(path) or _file_size(path) > Limits.MAX_IMAGE_FILE_BYTES:
		return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty() or img.get_width() > Limits.MAX_IMAGE_DIM or img.get_height() > Limits.MAX_IMAGE_DIM:
		return null
	return ImageTexture.create_from_image(img)


static func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 1 << 40
	var n := f.get_length()
	f.close()
	return n
