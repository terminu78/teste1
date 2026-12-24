class_name NativeVideo
extends RefCounted
## GIF e MP4 na versão para computador: manda os frames ao animador_video
## (pc/video.c), que fica na pasta do programa. Na web quem faz isso é o
## navegador (web/video.js).

const ERRORS := {3: "A exportação foi interrompida", 4: "Sem espaço ou permissão para gravar", 5: "Arquivo grande demais: escolha um tamanho menor",
	6: "Não consegui gerar o MP4 nesse tamanho. Tente um menor ou exporte em GIF"}

## No Linux, o Godot 4.4 fecha a entrada padrão junto com este canal, e a exportação
## seguinte falharia: lá ele fica aberto até o programa sair.
static var _open_errs: Array[FileAccess] = []

var _pipe: FileAccess
var _err: FileAccess
var _pid := 0
var _file := ""


## Só o arquivo ao lado do programa; a variável de ambiente vale apenas nos testes.
static func path() -> String:
	if OS.has_feature("web") or OS.has_feature("mobile"):
		return ""
	var p := OS.get_environment("ANIMADOR_VIDEO") if OS.has_feature("editor") else \
		OS.get_executable_path().get_base_dir().path_join("animador_video" + (".exe" if OS.has_feature("windows") else ""))
	return p if p != "" and FileAccess.file_exists(p) else ""


func start(kind: String, size: Vector2i, fps: int, count: int, transparent: bool) -> String:
	_file = OS.get_temp_dir().path_join("animador_%d_%d.%s" % [OS.get_process_id(), Time.get_ticks_usec(), kind])
	var r := OS.execute_with_pipe(path(), [kind, _file, str(size.x), str(size.y), str(fps), str(count), "1" if transparent else "0"])
	if r.is_empty():
		return "Não consegui abrir o animador_video. Ele precisa ficar na mesma pasta do programa"
	_pipe = r["stdio"]
	_err = r["stderr"]
	if not OS.has_feature("windows"):
		_open_errs.append(_err)
	_pid = r["pid"]
	return ""


func frame(img: Image) -> String:
	if OS.is_process_running(_pid) and _pipe.store_buffer(img.get_data()):
		return ""
	for i in 100: # o motivo vem no código de saída, que pode demorar um instante
		if not running():
			break
		OS.delay_msec(10)
	var why := result_error() if not running() else ""
	return why if why != "" else ERRORS[4]


func running() -> bool:
	return OS.is_process_running(_pid)


func result_error() -> String:
	var code := OS.get_process_exit_code(_pid)
	if code > 255 and not OS.has_feature("windows"): # no Linux vem no formato do sistema
		code = code >> 8
	return "" if code == 0 else ERRORS.get(code, "Falha ao gerar o vídeo (%d)" % code)


func take() -> PackedByteArray:
	var b := FileAccess.get_file_as_bytes(_file)
	close()
	return b


func close() -> void:
	_pipe = null
	_err = null
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid) # só o que este objeto abriu
	_pid = 0
	if _file != "" and FileAccess.file_exists(_file):
		DirAccess.remove_absolute(_file)
