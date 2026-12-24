class_name FrameExporter
extends Node
## Exporta a animação: GIF, MP4, PNGs num .zip, folha de sprites ou o frame
## atual. GIF e MP4 são codificados pelo navegador (web/video.js) ou, no
## computador, pelo animador_video (NativeVideo).
## Desenha com o mesmo Stage do editor, sem fundo, guias nem seleção, e com a
## física e o balanço calculados em passos fixos: o resultado é sempre igual,
## qualquer que seja a velocidade do aparelho.

signal progress(done: int, total: int)

enum Format { GIF, MP4, ZIP, SHEET, CURRENT }

const SIM_FPS := 60.0 # passos por segundo da simulação entre frames
const UNPREMULTIPLY := "shader_type canvas_item;
render_mode blend_disabled, unshaded;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = c.a > 0.0 ? vec4(c.rgb / c.a, c.a) : vec4(0.0);
}"

var cancelled := false

var _project: AnimProject
var _clip: AnimClip
var _stage: Stage
var _out: SubViewport
var _world: PhysicsWorld
var _pose := {}
var _js_cb: JavaScriptObject # precisa ficar referenciado enquanto o JS puder chamar


static func output_size(canvas: Vector2i, scale: float) -> Vector2i:
	return Vector2i((Vector2(canvas) * scale).round()).max(Vector2i.ONE)


## GIF e MP4 dependem de web/video.js ou do animador_video.
static func has_video() -> bool:
	if not OS.has_feature("web"):
		return NativeVideo.path() != ""
	var win := JavaScriptBridge.get_interface("window")
	return win != null and win.animadorVideo != null


## Colunas e linhas da folha, o mais quadrada possível. Vector2i.ZERO = não cabe.
static func sheet_grid(count: int, cell: Vector2i) -> Vector2i:
	if count < 1 or cell.x < 1 or cell.y < 1:
		return Vector2i.ZERO
	var cols := clampi(ceili(sqrt(float(count) * cell.y / cell.x)), 1, count)
	var rows := ceili(float(count) / cols)
	var px := Vector2i(cols * cell.x, rows * cell.y)
	if px.x > Limits.MAX_EXPORT_SHEET_SIDE or px.y > Limits.MAX_EXPORT_SHEET_SIDE or px.x * px.y > Limits.MAX_EXPORT_SHEET_PIXELS:
		return Vector2i.ZERO
	return Vector2i(cols, rows)


## Corrotina (use `await`), com o nó já na árvore. `source` é o palco do editor.
## opts = {format, scale, background: Color, loop_sway: bool, scene: bool (padrão: sim)}
## Retorna {"name", "mime", "bytes"} ou {"error": texto}.
func run(source: Stage, opts: Dictionary) -> Dictionary:
	_project = source.project
	_clip = source.clip
	if _project.pieces.is_empty():
		return {"error": "Não há peças para exportar"}
	var size := output_size(_project.canvas, opts["scale"])
	if size.x > Limits.MAX_IMAGE_DIM or size.y > Limits.MAX_IMAGE_DIM:
		return {"error": "Tamanho grande demais"}
	var bg: Color = opts["background"]
	if opts["format"] == Format.MP4: # vídeo não tem transparência e exige medidas pares
		size = (size - size % 2).max(Vector2i(16, 16))
		if bg.a < 1.0:
			bg = Color.WHITE
	_build(source, size, bg, opts.get("scene", true))
	# no modo econômico a tela só desenha quando algo muda, e a espera travaria
	var saver := OS.low_processor_usage_mode
	OS.low_processor_usage_mode = false
	var res: Dictionary
	match opts["format"]:
		Format.CURRENT: res = await _current(int(source.frame))
		Format.SHEET: res = await _sheet(size, opts["loop_sway"])
		Format.ZIP: res = await _zip(opts["loop_sway"])
		_: res = await _video(opts["format"] == Format.MP4, size, bg.a < 1.0 and (_project.scene == "" or not opts.get("scene", true)), opts["loop_sway"])
	OS.low_processor_usage_mode = saver
	return {"error": "Exportação cancelada"} if cancelled else res


func _build(source: Stage, size: Vector2i, background: Color, scene := true) -> void:
	_out = SubViewport.new()
	var inner := SubViewport.new()
	for v: SubViewport in [_out, inner]:
		v.size = size
		v.transparent_bg = true
		v.disable_3d = true
		v.gui_disable_input = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_out)
	_out.add_child(inner) # viewport filho é desenhado antes do pai
	_stage = Stage.new()
	_stage.set_process_unhandled_input(false)
	_stage.scale = Vector2(size) / Vector2(_project.canvas)
	_stage.setup_export(source, background, scene)
	inner.add_child(_stage)
	# o viewport guarda a cor já multiplicada pela transparência; sem desfazer
	# isso, o PNG teria bordas escuras
	var rect := TextureRect.new()
	rect.texture = inner.get_texture()
	rect.size = size
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = UNPREMULTIPLY
	rect.material = mat
	_out.add_child(rect)


# ---------- animação ----------
func _start(loop_sway: bool) -> String:
	if _project.physics.enabled:
		_world = PhysicsWorld.new()
		var err := _world.setup(_project, _clip, 0)
		if err != "":
			return err
	_solve(0.0)
	_stage.sway.update(_project, _clip, 0.0, _pose, 0.0)
	if loop_sway and _world == null: # uma volta antes, para o fim emendar no começo
		for f in range(1, _clip.length + 1):
			_advance(f)
	return ""


func _solve(f: float) -> void:
	if _world != null:
		_world.pose(_pose)
	else:
		_stage.rig.solve(_project, _clip, f, _pose)


## Leva a simulação do frame anterior até `f`.
func _advance(f: int) -> void:
	var n := maxi(1, ceili(SIM_FPS / _clip.fps))
	for i in n:
		var t := _clip.wrap_frame(f - 1 + float(i + 1) / n)
		if _world != null:
			_world.step_part(i, n)
		_solve(t)
		_stage.sway.update(_project, _clip, t, _pose, 1.0 / (_clip.fps * n))


func _render(f: int) -> Image:
	_stage.frame = f
	_stage.sim_pose = _pose
	_stage.queue_redraw()
	(_out.get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	_out.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var img := _out.get_texture().get_image()
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
	return img


# ---------- formatos ----------
func _base_name() -> String:
	return "animacao" if _project.name == "Sem título" else Limits.safe_dir_name(_project.name)


func _current(f: int) -> Dictionary:
	_solve(f)
	var img := await _render(f)
	if img == null:
		return {"error": "Falha ao desenhar o frame"}
	return _png(img, "%s_frame_%04d.png" % [_base_name(), f])


func _png(img: Image, file: String) -> Dictionary:
	var bytes := img.save_png_to_buffer()
	return {"error": "Falha ao gerar o PNG"} if bytes.is_empty() else {"name": file, "mime": "image/png", "bytes": bytes}


func _sheet(size: Vector2i, loop_sway: bool) -> Dictionary:
	var grid := sheet_grid(_clip.length, size)
	if grid == Vector2i.ZERO:
		return {"error": "Folha grande demais: escolha um tamanho menor ou o .zip"}
	var err := _start(loop_sway)
	if err != "":
		return {"error": err}
	var sheet := Image.create(grid.x * size.x, grid.y * size.y, false, Image.FORMAT_RGBA8)
	for f in _clip.length:
		if f > 0:
			_advance(f)
		var img := await _render(f)
		if cancelled:
			return {}
		if img == null:
			return {"error": "Falha ao desenhar o frame %d" % f}
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, size), Vector2i(f % grid.x, f / grid.x) * size)
		progress.emit(f + 1, _clip.length)
	await get_tree().process_frame # mostra 100% antes de compactar
	return _png(sheet, "%s_folha_%dx%d_de_%dx%dpx.png" % [_base_name(), grid.x, grid.y, size.x, size.y])


func _zip(loop_sway: bool) -> Dictionary:
	var err := _start(loop_sway)
	if err != "":
		return {"error": err}
	# pasta temporária: na web fica só na memória, não no armazenamento do site
	var path := OS.get_temp_dir().path_join("animador_%d.zip" % Time.get_ticks_usec())
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return {"error": "Não foi possível criar o .zip"}
	var res := {}
	var total := 0
	for f in _clip.length:
		if f > 0:
			_advance(f)
		var img := await _render(f)
		if cancelled:
			break
		var bytes := img.save_png_to_buffer() if img != null else PackedByteArray()
		total += bytes.size()
		if bytes.is_empty():
			res = {"error": "Falha ao desenhar o frame %d" % f}
		elif total > Limits.MAX_EXPORT_BYTES:
			res = {"error": "Arquivo grande demais: escolha um tamanho menor"}
		elif zip.start_file("frame_%04d.png" % f) != OK or zip.write_file(bytes) != OK or zip.close_file() != OK:
			res = {"error": "Falha ao gravar o .zip"}
		if not res.is_empty():
			break
		progress.emit(f + 1, _clip.length)
	var closed := zip.close()
	if res.is_empty() and not cancelled:
		var bytes := FileAccess.get_file_as_bytes(path) if closed == OK else PackedByteArray()
		res = {"error": "Falha ao gravar o .zip"} if bytes.is_empty() else {"name": _base_name() + "_frames.zip", "mime": "application/zip", "bytes": bytes}
	DirAccess.remove_absolute(path)
	return res


func _video(mp4: bool, size: Vector2i, transparent: bool, loop_sway: bool) -> Dictionary:
	if not has_video():
		return {"error": "Para GIF e MP4, o animador_video precisa estar na pasta do programa"}
	var err := _start(loop_sway)
	if err != "":
		return {"error": err}
	if not OS.has_feature("web"):
		return await _native(mp4, size, transparent)
	var js: JavaScriptObject = JavaScriptBridge.get_interface("window").animadorVideo
	var kind := "mp4" if mp4 else "gif"
	var r: Array = await _js_wait(func(cb): js.start(kind, size.x, size.y, _clip.fps, _clip.length, transparent, cb))
	err = str(r[0])
	for f in _clip.length:
		if err != "" or cancelled:
			break
		if f > 0:
			_advance(f)
		var img := await _render(f)
		if img == null:
			err = "Falha ao desenhar o frame %d" % f
			break
		js.frame(Marshalls.raw_to_base64(img.get_data()))
		while int(js.pending()) > 3 and not cancelled: # não acumula frames na memória
			await get_tree().process_frame
		err = str(js.error())
		progress.emit(f + 1, _clip.length)
	if err != "" or cancelled:
		js.cancel()
		return {"error": err}
	r = await _js_wait(func(cb): js.finish(cb))
	if str(r[0]) != "":
		js.cancel()
		return {"error": str(r[0])}
	return {"name": "%s.%s" % [_base_name(), kind], "js": true, "size": int(r[1])}


func _native(mp4: bool, size: Vector2i, transparent: bool) -> Dictionary:
	var kind := "mp4" if mp4 else "gif"
	var enc := NativeVideo.new()
	var err := enc.start(kind, size, _clip.fps, _clip.length, transparent)
	for f in _clip.length:
		if err != "" or cancelled:
			break
		if f > 0:
			_advance(f)
		var img := await _render(f)
		err = enc.frame(img) if img != null else "Falha ao desenhar o frame %d" % f
		progress.emit(f + 1, _clip.length)
	while err == "" and not cancelled and enc.running():
		await get_tree().process_frame
	if err == "" and not cancelled:
		err = enc.result_error()
	if err != "" or cancelled:
		enc.close()
		return {"error": err}
	var bytes := enc.take()
	if bytes.is_empty():
		return {"error": "Falha ao gravar o arquivo"}
	return {"name": "%s.%s" % [_base_name(), kind], "mime": "video/mp4" if mp4 else "image/gif", "bytes": bytes}


## Chama `fn(callback)` e espera o JavaScript responder.
func _js_wait(fn: Callable) -> Array:
	var got := []
	_js_cb = JavaScriptBridge.create_callback(func(args): got.append(args))
	fn.call(_js_cb)
	while got.is_empty():
		await get_tree().process_frame
	return got[0]


# ---------- entrega ----------
## Entrega o arquivo ao usuário. Retorna a mensagem de resultado.
static func deliver(res: Dictionary) -> String:
	if res.has("js"): # o arquivo está no navegador
		JavaScriptBridge.get_interface("window").animadorVideo.save(res["name"])
		return "Baixado: %s" % res["name"]
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(res["bytes"], res["name"], res["mime"])
		return "Baixado: %s" % res["name"]
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		dir = ProjectSettings.globalize_path("user://")
	var path := free_path(dir, res["name"])
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "Não foi possível salvar em %s" % dir
	f.store_buffer(res["bytes"])
	var ok := f.get_error() == OK
	f.close()
	return "Salvo em %s" % path if ok else "Falha ao salvar em %s" % path


## Nunca sobrescreve: nome.zip, nome (2).zip...
static func free_path(dir: String, file: String) -> String:
	var path := dir.path_join(file)
	var n := 2
	while FileAccess.file_exists(path):
		path = dir.path_join("%s (%d).%s" % [file.get_basename(), n, file.get_extension()])
		n += 1
	return path
