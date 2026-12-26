class_name ProjectFile
extends RefCounted
## Projeto num arquivo só (.animador = .zip com project.json e images/*.png),
## para backup e para levar a outro aparelho. O arquivo pode vir de qualquer
## lugar: tudo é conferido antes de tocar no projeto atual.

const EXT := "animador"


static func pack(project: AnimProject, dir_name: String) -> Dictionary:
	var json := JSON.stringify(project.to_dict()).to_utf8_buffer()
	if json.size() > Limits.MAX_JSON_BYTES:
		return {"error": "Projeto grande demais"}
	var path := _temp()
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return {"error": "Não foi possível criar o arquivo"}
	var ok := _put(zip, "project.json", json)
	for rel in _images(project):
		var b := ProjectIO.read_bytes(dir_name, rel)
		if not b.is_empty():
			ok = ok and _put(zip, rel, b)
	ok = zip.close() == OK and ok
	var bytes := FileAccess.get_file_as_bytes(path) if ok else PackedByteArray()
	DirAccess.remove_absolute(path)
	if bytes.is_empty():
		return {"error": "Falha ao gravar o arquivo"}
	if bytes.size() > Limits.MAX_PROJECT_FILE:
		return {"error": "Projeto grande demais"}
	var t := Time.get_datetime_string_from_system().replace(":", "").replace("T", "_").left(15)
	return {"name": "projeto_%s.%s" % [t, EXT], "mime": "application/octet-stream", "bytes": bytes}


## Valida o arquivo e só então troca o conteúdo de `dir_name`.
## Retorna {"project", "error"}; com erro, o projeto atual fica como estava.
static func unpack(bytes: PackedByteArray, dir_name: String) -> Dictionary:
	var sizes := entries(bytes)
	if not sizes.has("project.json") or sizes["project.json"] > Limits.MAX_JSON_BYTES:
		return _fail("Este arquivo não é um projeto do animador")
	var path := _temp()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return _fail("Sem espaço para abrir o projeto")
	f.store_buffer(bytes)
	f.close()
	var stage := dir_name + "_novo"
	_wipe(stage)
	var zip := ZIPReader.new()
	var res := _fail("Arquivo corrompido")
	if zip.open(path) == OK:
		res = _extract(zip, sizes, stage)
		zip.close()
	DirAccess.remove_absolute(path)
	if res["project"] != null and not _swap(stage, dir_name):
		res = _fail("Não foi possível gravar o projeto")
	_wipe(stage)
	return res


static func _extract(zip: ZIPReader, sizes: Dictionary, stage: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(zip.read_file("project.json").get_string_from_utf8()) != OK:
		return _fail("Arquivo corrompido")
	var res := AnimProject.from_dict(json.data)
	if res["project"] == null:
		return res
	var pixels := 0
	for rel in _images(res["project"]):
		if not sizes.has(rel):
			continue # peça sem imagem aparece como retângulo
		if sizes[rel] > Limits.MAX_IMAGE_FILE_BYTES:
			return _fail("Imagem grande demais no projeto")
		var b := zip.read_file(rel)
		var info := ImageSniffer.inspect(b)
		pixels += info.get("w", 0) * info.get("h", 0)
		if pixels > Limits.MAX_PROJECT_PIXELS:
			return _fail("Imagens demais no projeto")
		if ProjectIO.save_image(stage, rel, ImageSniffer.decode(b)) != OK:
			return _fail("Imagem inválida no projeto")
	if ProjectIO.save(res["project"], stage) != OK:
		return _fail("Não foi possível gravar o projeto")
	return res


## Nomes e tamanhos descompactados, lidos do índice do .zip ANTES de
## descompactar (evita arquivo pequeno que vira gigante). {} = inválido.
static func entries(b: PackedByteArray) -> Dictionary:
	if b.size() < 22 or b.size() > Limits.MAX_PROJECT_FILE:
		return {}
	var end := -1
	for i in range(b.size() - 22, maxi(b.size() - 22 - 65535, 0) - 1, -1):
		if b[i] == 0x50 and b.decode_u32(i) == 0x06054b50:
			end = i
			break
	if end < 0 or (end >= 20 and b.decode_u32(end - 20) == 0x07064b50): # sem fim ou zip64
		return {}
	var n := b.decode_u16(end + 10)
	var at := b.decode_u32(end + 16)
	var out := {}
	var total := 0
	if n > Limits.MAX_IMAGES + 16:
		return {}
	for i in n:
		if at + 46 > end or b.decode_u32(at) != 0x02014b50:
			return {}
		var size := b.decode_u32(at + 24)
		var len_name := b.decode_u16(at + 28)
		if at + 46 + len_name > end:
			return {}
		var file := b.slice(at + 46, at + 46 + len_name).get_string_from_utf8()
		total += size
		if out.has(file) or total > Limits.MAX_PROJECT_FILE:
			return {}
		out[file] = size
		at += 46 + len_name + b.decode_u16(at + 30) + b.decode_u16(at + 32)
	return out


static func _images(project: AnimProject) -> Array:
	var set := {}
	for id in project.pieces:
		for rel in (project.pieces[id] as Piece).images():
			if Limits.valid_image_path(rel):
				set[rel] = true
	if project.photo != "":
		set[project.photo] = true
	return set.keys()


static func _put(zip: ZIPPacker, file: String, bytes: PackedByteArray) -> bool:
	return zip.start_file(file) == OK and zip.write_file(bytes) == OK and zip.close_file() == OK


static func _temp() -> String:
	return OS.get_temp_dir().path_join("animproj_%d.zip" % Time.get_ticks_usec())


static func _fail(msg: String) -> Dictionary:
	return {"project": null, "error": msg}


static func _swap(from: String, to: String) -> bool:
	var a := ProjectIO.project_dir(from)
	var b := ProjectIO.project_dir(to)
	var old := to + "_antigo"
	_wipe(old)
	var had := DirAccess.dir_exists_absolute(b)
	if had and DirAccess.rename_absolute(b, ProjectIO.project_dir(old)) != OK:
		return false
	if DirAccess.rename_absolute(a, b) != OK:
		if had:
			DirAccess.rename_absolute(ProjectIO.project_dir(old), b)
		return false
	_wipe(old)
	ProjectIO.touch_all()
	return true


## Apaga uma pasta de projeto (só o que o app cria: project.json e images/).
static func _wipe(dir_name: String) -> void:
	var dir := ProjectIO.project_dir(dir_name)
	for sub in [dir + "/images", dir]:
		var d := DirAccess.open(sub)
		if d != null:
			for f in d.get_files():
				d.remove(f)
			DirAccess.remove_absolute(sub)
