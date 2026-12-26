class_name VideoImport
extends RefCounted
## Trecho de um vídeo -> quadros PNG, no mesmo formato de GifImport.read. No computador
## quem lê é o animador_video, num processo separado (pc/read_video.c); na web, o
## próprio navegador (web/import.js).

const EXTS: Array[String] = ["mp4", "webm", "m4v", "mov"]
const MAX_BYTES := 2000 * 1024 * 1024
const MAX_SECONDS := 60.0
const TIMEOUT := 180000 # ms sem nenhum quadro novo
const NO_OPEN := "Não consegui abrir esse vídeo. Tente converter para MP4 (H.264)"


static func is_video(name: String) -> bool:
	return EXTS.has(name.get_extension().to_lower())


static func available() -> bool:
	return OS.has_feature("web") or NativeVideo.path() != ""


static func _points() -> int:
	return GifImport.MAX_PIXELS / (2 if OS.has_feature("web") else 1)


## `source`: caminho (computador) ou número do vídeo guardado em web/import.js.
## `cut` = {"start", "seconds", "fps"}. Retorna o mesmo que GifImport.read.
static func read(project: AnimProject, dir: String, source: Variant, cut: Dictionary, step: Callable) -> Dictionary:
	var start := clampf(cut["start"], 0.0, 86000.0)
	var seconds := clampf(cut["seconds"], 0.1, MAX_SECONDS)
	var fps := clampi(cut["fps"], 1, 30)
	var out := Out.new(project, dir, fps)
	var err := ""
	if source is String:
		err = await _native(source, start, seconds, out, step)
	else:
		err = await _browser(int(source), start, seconds, out, step)
	if err == "" and out.files.is_empty():
		err = NO_OPEN
	if err != "":
		return {"error": err}
	return {"frames": out.files, "starts": out.starts, "time": float(out.count) / fps, "size": out.size, "fps": fps, "cut": out.more}


## Grava os quadros; os iguais ao anterior só ficam mais tempo na tela.
class Out:
	var files: Array[String] = []
	var starts := PackedFloat32Array()
	var size := Vector2i.ZERO
	var count := 0
	var more := false
	var _project: AnimProject
	var _dir := ""
	var _fps := 12
	var _last := PackedByteArray()

	func _init(project: AnimProject, dir: String, fps: int) -> void:
		_project = project
		_dir = dir
		_fps = fps

	func add(raw: PackedByteArray) -> String:
		if raw != _last:
			_last = raw
			var rel := "images/%s.png" % _project.new_id("q")
			if ProjectIO.save_image(_dir, rel, Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, raw)) != OK:
				return "Falha ao gravar as imagens. Falta espaço?"
			files.append(rel)
			starts.append(float(count) / _fps)
		count += 1
		return ""

	func fits(w: int, h: int) -> bool:
		size = Vector2i(w, h)
		return w > 0 and h > 0 and w <= Limits.MAX_IMAGE_DIM and h <= Limits.MAX_IMAGE_DIM


static func _native(path: String, start: float, seconds: float, out: Out, step: Callable) -> String:
	if NativeVideo.path() == "":
		return "Falta o animador_video na pasta do programa: ele lê os vídeos"
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_BYTES:
		return "Não consegui ler esse arquivo" if f == null else "Vídeo grande demais"
	f = null
	var temp := OS.get_temp_dir().path_join("animador_%d_%d.raw" % [OS.get_process_id(), Time.get_ticks_usec()])
	var pid := OS.create_process(NativeVideo.path(), ["read", ProjectSettings.globalize_path(path), temp, str(int(start * 1000)), str(int(seconds * 1000)),
		str(out._fps), str(Limits.MAX_GIF_FRAMES), str(_points())])
	if pid <= 0:
		return "Não consegui abrir o animador_video. Ele precisa ficar na mesma pasta do programa"
	var err := ""
	var seen := 0
	var since := Time.get_ticks_msec()
	var t := 0.0
	while OS.is_process_running(pid):
		var now := FileAccess.open(temp, FileAccess.READ)
		var got := now.get_length() if now != null else 0
		now = null
		if got != seen:
			seen = got
			since = Time.get_ticks_msec()
		t = minf(seen / (_points() * 4.0), 1.0) * 0.5
		if not await step.call(t):
			err = "Cancelado"
		elif Time.get_ticks_msec() - since > TIMEOUT:
			err = NO_OPEN
		if err != "":
			OS.kill(pid) # só o que foi aberto aqui
			OS.delay_msec(50)
			break
		OS.delay_msec(5)
	if err == "":
		var code := OS.get_process_exit_code(pid)
		if code > 255 and not OS.has_feature("windows"):
			code = code >> 8
		err = "" if code == 0 else ("Sem espaço ou permissão para gravar" if code == 4 else NO_OPEN)
	if err == "":
		err = await _take(temp, out, step, t)
	if FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
	return err


static func _take(temp: String, out: Out, step: Callable, from: float) -> String:
	var f := FileAccess.open(temp, FileAccess.READ)
	if f == null or f.get_length() < 24 or f.get_buffer(4) != "AVF1".to_ascii_buffer():
		return NO_OPEN
	var w := f.get_32()
	var h := f.get_32()
	var n := f.get_32()
	f.get_32()
	out.more = f.get_32() != 0
	if not out.fits(w, h) or n > Limits.MAX_GIF_FRAMES or f.get_length() < 24 + w * h * 4 * n:
		return NO_OPEN
	for i in n:
		var err := out.add(f.get_buffer(w * h * 4))
		if err != "":
			return err
		if not await step.call(lerpf(from, 1.0, float(i + 1) / n)):
			return "Cancelado"
	return ""


static func _browser(id: int, start: float, seconds: float, out: Out, step: Callable) -> String:
	var win := JavaScriptBridge.get_interface("window")
	if win == null or win.animadorFrames == null:
		return NO_OPEN
	# o navegador entrega um quadro por vez e só busca o próximo quando este foi gravado
	var box := {"new": false, "args": []}
	var cb := JavaScriptBridge.create_callback(func(args): box["args"] = args; box["new"] = true)
	win.animadorFrames(id, start, seconds, out._fps, Limits.MAX_GIF_FRAMES, _points(), cb)
	var err := ""
	var part := 0.0
	var since := Time.get_ticks_msec()
	while err == "":
		if not await step.call(part):
			err = "Cancelado"
			break
		if not box["new"]:
			if Time.get_ticks_msec() - since > 30000:
				err = NO_OPEN
			await (Engine.get_main_loop() as SceneTree).process_frame
			continue
		since = Time.get_ticks_msec()
		box["new"] = false
		var a: Array = box["args"] # [quadro ou null, largura, altura, i, total, tem mais]
		if a.size() < 6 or not (a[0] is JavaScriptObject) or not JavaScriptBridge.is_js_buffer(a[0]):
			if out.count == 0:
				err = NO_OPEN
			break
		var raw := JavaScriptBridge.js_buffer_to_packed_byte_array(a[0])
		if not out.fits(int(a[1]), int(a[2])) or raw.size() != out.size.x * out.size.y * 4 or out.count >= Limits.MAX_GIF_FRAMES:
			err = NO_OPEN
			break
		err = out.add(raw)
		out.more = bool(a[5])
		part = (float(a[3]) + 1.0) / maxf(float(a[4]), 1.0)
		if int(a[3]) + 1 >= int(a[4]):
			break
		win.animadorNext(true)
	win.animadorNext(false)
	return err
