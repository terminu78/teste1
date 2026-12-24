class_name ExportDialog
extends ColorRect
## Tela de exportação. Cobre o editor: o projeto não muda enquanto é exportado.

signal closed

const SCALES := [0.25, 0.5, 1.0, 2.0]
const FORMATS := ["GIF animado", "Vídeo MP4", "Frames em PNG (.zip)", "Folha de sprites (um PNG)", "Só o frame atual (PNG)"]
const BACKGROUNDS := [["Transparente", Color(0, 0, 0, 0)], ["Branco", Color.WHITE], ["Verde (chroma key)", Color(0, 1, 0)]]

var stage: Stage
var exporter: FrameExporter
var result := {}
var format: OptionButton
var scale_box: OptionButton
var back: OptionButton
var loop_sway: CheckBox
var _scales := []
var _form: VBoxContainer
var _info: Label
var _go: Button
var _close: Button


func _init(source: Stage) -> void:
	stage = source
	color = Color(0.1, 0.1, 0.13, 0.97)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sc := ScrollContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 520
	center.add_child(box)
	_form = VBoxContainer.new()
	box.add_child(_form)
	format = _option("Formato", FORMATS)
	var canvas := stage.project.canvas
	var names := []
	for s in SCALES:
		var px := FrameExporter.output_size(canvas, s)
		if maxi(px.x, px.y) <= Limits.MAX_IMAGE_DIM:
			_scales.append(s)
			names.append("%d%% (%d x %d)" % [s * 100, px.x, px.y])
	scale_box = _option("Tamanho", names)
	scale_box.select(_scales.find(1.0))
	var backs := BACKGROUNDS.map(func(b): return b[0])
	# construção sem cenário por trás continua com fundo transparente
	var scenery := stage.project.scene != "" or stage.project.blocks.any(func(b): return b.shown)
	if scenery:
		backs.append("Cenário")
	back = _option("Fundo", backs)
	back.select(backs.size() - 1 if scenery else 0)
	if not FrameExporter.has_video():
		format.set_item_disabled(FrameExporter.Format.GIF, true)
		format.set_item_disabled(FrameExporter.Format.MP4, true)
		format.select(FrameExporter.Format.ZIP)
	loop_sway = CheckBox.new()
	loop_sway.text = "Emendar o balanço (animação em loop)"
	loop_sway.custom_minimum_size.y = 56
	_form.add_child(loop_sway)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.y = 60
	box.add_child(_info)
	_go = _button(box, "Exportar", start)
	_close = _button(box, "Fechar", close)
	for o: OptionButton in [format, scale_box]:
		o.item_selected.connect(func(_i): _refresh())
	_refresh()


func _option(label: String, items: Array) -> OptionButton:
	var l := Label.new()
	l.text = label
	_form.add_child(l)
	var o := OptionButton.new()
	for i in items:
		o.add_item(i)
	o.custom_minimum_size.y = 60
	o.get_popup().add_theme_constant_override("v_separation", 24) # espaço para o dedo
	_form.add_child(o)
	return o


func _button(box: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 72
	b.pressed.connect(cb)
	box.add_child(b)
	return b


func _has_soft() -> bool:
	var pr := stage.project
	return pr.physics.sway > 0.0 and pr.pieces.values().any(func(p): return p.mesh != null and p.mesh.has_soft())


func _refresh() -> void:
	var c := stage.clip
	loop_sway.visible = format.selected != FrameExporter.Format.CURRENT and _has_soft() and not stage.project.physics.enabled
	_go.disabled = false
	var mp4 := format.selected == FrameExporter.Format.MP4
	back.set_item_disabled(0, mp4) # vídeo não tem transparência
	if mp4 and back.selected == 0:
		back.select(1)
	_info.text = "%d frames a %d FPS (%.1f s)" % [c.length, c.fps, float(c.length) / c.fps]
	if format.selected == FrameExporter.Format.CURRENT:
		_info.text = "Frame %d, como está no editor (sem física nem balanço)" % int(stage.frame)
	elif format.selected == FrameExporter.Format.SHEET:
		var g := FrameExporter.sheet_grid(c.length, FrameExporter.output_size(stage.project.canvas, _scales[scale_box.selected]))
		_go.disabled = g == Vector2i.ZERO
		_info.text += ", %d colunas x %d linhas" % [g.x, g.y] if g != Vector2i.ZERO else ". Folha grande demais: escolha um tamanho menor ou o .zip"


func start() -> void:
	if exporter != null:
		return
	if not result.is_empty(): # já exportado: o botão entrega o mesmo arquivo de novo
		_info.text = FrameExporter.deliver(result)
		return
	var loop := loop_sway.visible and loop_sway.button_pressed
	_form.visible = false
	_go.visible = false
	_close.text = "Cancelar"
	_info.text = "Preparando..."
	exporter = FrameExporter.new()
	add_child(exporter)
	exporter.progress.connect(func(d, t): _info.text = ("Exportando %d de %d. Deixe esta aba aberta." if OS.has_feature("web") else "Exportando %d de %d") % [d, t])
	var res := await exporter.run(stage, {"format": format.selected, "scale": _scales[scale_box.selected],
		"background": BACKGROUNDS[back.selected if back.selected < BACKGROUNDS.size() else 0][1], "loop_sway": loop, "scene": back.selected >= BACKGROUNDS.size()})
	exporter.queue_free()
	exporter = null
	_close.text = "Fechar"
	_go.visible = true
	if res.has("error"):
		_form.visible = true
		_refresh()
		_info.text = res["error"]
		return
	result = res
	_go.text = "Baixar de novo" if OS.has_feature("web") else "Salvar outra cópia"
	_info.text = "%s (%s)" % [FrameExporter.deliver(res), String.humanize_size(res["size"] if res.has("js") else res["bytes"].size())]


## Durante a exportação cancela e volta às opções; parado, fecha.
func close() -> void:
	if exporter != null:
		exporter.cancelled = true
		return
	closed.emit()
	queue_free()
