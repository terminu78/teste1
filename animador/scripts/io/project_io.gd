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


## O projeto na tela é diferente do que está gravado? Vazio e nunca salvo não conta.
static func changed(project: AnimProject, dir_name: String) -> bool:
	var path := project_dir(dir_name) + "/project.json"
	if not FileAccess.file_exists(path):
		return not project.pieces.is_empty() or not project.blocks.is_empty() or project.photo != "" or project.base != null
	return FileAccess.get_file_as_string(path) != JSON.stringify(project.to_dict())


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


## Importa uma imagem externa (png/jpg/webp). Confere o tamanho do arquivo,
## inspeciona o cabeçalho antes de decodificar, reduz para no máximo
## Limits.IMPORT_MAX_DIM (poupa memória de vídeo) e regrava como PNG limpo
## (sem metadados nem dados extras). Retorna {"path": "images/<id>.png",
## "size": Vector2i} ou {} em caso de erro.
static func import_image(dir_name: String, src_path: String, piece_id: String) -> Dictionary:
	if not Limits.valid_id(piece_id) or not src_path.get_extension().to_lower() in Limits.IMAGE_EXTENSIONS:
		return {}
	return import_bytes(dir_name, _read_limited(src_path, Limits.MAX_IMAGE_FILE_BYTES), piece_id)


## Bytes de um GIF escolhido no computador (vazio = não abriu).
static func read_gif(path: String) -> PackedByteArray:
	return _read_limited(path, Limits.MAX_GIF_BYTES)


## Igual a import_image, para dados que já estão na memória (seletor da web).
static func import_bytes(dir_name: String, bytes: PackedByteArray, piece_id: String) -> Dictionary:
	if not Limits.valid_id(piece_id) or bytes.size() > Limits.MAX_IMAGE_FILE_BYTES:
		return {}
	var img := ImageSniffer.decode(bytes)
	if GifReader.is_gif(bytes): # aqui só o primeiro quadro; animado, ver GifImport
		var gif := GifReader.new()
		img = gif.next() if gif.open(bytes) == "" else null
	if img == null:
		return {}
	var longest := maxi(img.get_width(), img.get_height())
	if longest > Limits.IMPORT_MAX_DIM:
		var k := float(Limits.IMPORT_MAX_DIM) / longest
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	var rel := "images/%s.png" % piece_id
	DirAccess.make_dir_recursive_absolute(project_dir(dir_name) + "/images")
	_touch(dir_name, rel)
	if img.save_png(project_dir(dir_name) + "/" + rel) != OK:
		return {}
	return {"path": rel, "size": Vector2i(img.get_width(), img.get_height())}


## Número que muda quando o arquivo muda: quem guarda texturas só recarrega essas.
static var _count := 0
static var _touched := {}
static var _all := 0

static func stamp(dir_name: String, rel: String) -> int:
	return maxi(_touched.get(dir_name + "/" + rel, 0), _all)


static func _touch(dir_name: String, rel: String) -> void:
	_count += 1
	_touched[dir_name + "/" + rel] = _count


## Pastas trocadas de lugar: qualquer imagem pode ter mudado.
static func touch_all() -> void:
	_count += 1
	_all = _count
	_touched.clear()


static func load_image(dir_name: String, rel: String) -> Image:
	if rel.is_empty() or not Limits.valid_image_path(rel):
		return null
	return ImageSniffer.decode(_read_limited(project_dir(dir_name) + "/" + rel, Limits.MAX_IMAGE_FILE_BYTES))


static func save_image(dir_name: String, rel: String, img: Image) -> Error:
	if rel.is_empty() or not Limits.valid_image_path(rel) or img == null:
		return ERR_INVALID_PARAMETER
	DirAccess.make_dir_recursive_absolute(project_dir(dir_name) + "/images")
	_touch(dir_name, rel)
	return img.save_png(project_dir(dir_name) + "/" + rel)


static func load_texture(dir_name: String, rel: String) -> Texture2D:
	var img := load_image(dir_name, rel)
	return ImageTexture.create_from_image(img) if img != null else null


## Lê o arquivo inteiro só se tiver até `max_bytes`; senão devolve vazio.
static func _read_limited(path: String, max_bytes: int) -> PackedByteArray:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedByteArray()
	if f.get_length() > max_bytes:
		f.close()
		return PackedByteArray()
	var b := f.get_buffer(f.get_length())
	f.close()
	return b


## Bytes de uma imagem do projeto (para o histórico de desfazer). Vazio se não existir.
static func read_bytes(dir_name: String, rel: String) -> PackedByteArray:
	if rel.is_empty() or not Limits.valid_image_path(rel):
		return PackedByteArray()
	return _read_limited(project_dir(dir_name) + "/" + rel, Limits.MAX_IMAGE_FILE_BYTES)


static func write_bytes(dir_name: String, rel: String, bytes: PackedByteArray) -> Error:
	if rel.is_empty() or not Limits.valid_image_path(rel) or bytes.size() > Limits.MAX_IMAGE_FILE_BYTES:
		return ERR_INVALID_PARAMETER
	DirAccess.make_dir_recursive_absolute(project_dir(dir_name) + "/images")
	var f := FileAccess.open(project_dir(dir_name) + "/" + rel, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes)
	f.close()
	_touch(dir_name, rel)
	return OK


## Apaga imagens que nem peça nem cenário usa (sobras de desfazer). Chamar só ao abrir o projeto.
static func cleanup_orphans(project: AnimProject, dir_name: String) -> int:
	var used := {}
	for id in project.pieces:
		for rel in (project.pieces[id] as Piece).images():
			used[rel.trim_prefix("images/")] = true
	used[project.photo.trim_prefix("images/")] = true
	var d := DirAccess.open(project_dir(dir_name) + "/images")
	if d == null:
		return 0
	var n := 0
	for f in d.get_files():
		if f.get_extension() == "png" and not used.has(f) and d.remove(f) == OK:
			n += 1
	return n
