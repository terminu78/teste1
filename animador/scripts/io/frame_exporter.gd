class_name FrameExporter
extends RefCounted
## Exportação de frames: sequência PNG e spritesheet. Só grava em
## user://exports/<nome seguro>/ — nunca em caminho escolhido por dado externo.

const ROOT := "user://exports"


static func export_dir(name: String) -> String:
	return "%s/%s" % [ROOT, Limits.safe_dir_name(name)]


## Pura e testável: junta imagens do mesmo tamanho numa grade.
static func build_spritesheet(frames: Array[Image], columns: int) -> Image:
	if frames.is_empty():
		return null
	columns = clampi(columns, 1, frames.size())
	var w := frames[0].get_width()
	var h := frames[0].get_height()
	var rows := ceili(float(frames.size()) / columns)
	if w <= 0 or h <= 0 or w * columns * h * rows > Limits.MAX_EXPORT_SHEET_PIXELS:
		return null
	var sheet := Image.create(w * columns, h * rows, false, Image.FORMAT_RGBA8)
	for i in frames.size():
		var f := frames[i]
		if f.get_width() != w or f.get_height() != h:
			return null
		f.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(f, Rect2i(0, 0, w, h), Vector2i((i % columns) * w, (i / columns) * h))
	return sheet


## Corrotina: use com `await`. `render_frame` é um Callable(frame:int) que
## desenha aquele frame; `viewport` é o SubViewport que o contém.
## Retorna a lista de arquivos gravados (vazia em caso de erro).
static func export_png_sequence(viewport: SubViewport, render_frame: Callable, length: int, out_name: String) -> PackedStringArray:
	var saved := PackedStringArray()
	var dir := export_dir(out_name)
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return saved
	length = clampi(length, 1, Limits.MAX_FRAMES)
	for f in length:
		render_frame.call(f)
		await RenderingServer.frame_post_draw
		var img := viewport.get_texture().get_image()
		var path := "%s/frame_%04d.png" % [dir, f]
		if img == null or img.save_png(path) != OK:
			return PackedStringArray()
		saved.append(path)
	return saved
