class_name PixelView
extends Node2D
## Pixelização da folha inteira (cenário e peças), igual no palco e na
## exportação. Desenha pequeno e amplia: quanto maior o pixel, mais leve.
## Cada pixel é a média de até 4x4 amostras, para não cintilar em movimento.

const SIZES := [64, 48, 32, 24, 16, 12, 8, 6, 4, 3, 2, 1] # lado do pixel na folha; 1 = lisa
const SAMPLES := 4
const CODE := "shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
uniform vec2 cells;
uniform int samples;
void fragment() {
	ivec2 at = ivec2(clamp(floor(UV * cells), vec2(0.0), cells - 1.0)) * samples;
	vec4 sum = vec4(0.0);
	for (int y = 0; y < samples; y++) {
		for (int x = 0; x < samples; x++) {
			sum += texelFetch(TEXTURE, at + ivec2(x, y), 0);
		}
	}
	COLOR = sum / float(samples * samples);
}"

static var _shader: Shader

var pen := Node2D.new() # as peças são desenhadas aqui pelo palco
var back := Backdrop.new()
var _port := SubViewport.new()
var area := Vector2.ZERO    # folha arredondada para cima, em pixels inteiros
var _canvas := Vector2.ZERO


func _init() -> void:
	show_behind_parent = true
	_port.transparent_bg = true
	_port.disable_3d = true
	_port.gui_disable_input = true
	_port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_port)
	_port.add_child(back)
	_port.add_child(pen)
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = _shader


static func cells(canvas: Vector2i, block: int) -> Vector2i:
	return Vector2i((Vector2(canvas) / block).ceil())


func setup(canvas: Vector2i, block: int, scene: String) -> void:
	var n := cells(canvas, block)
	var k := mini(block, SAMPLES)
	_port.size = n * k
	area = Vector2(n * block)
	_canvas = canvas
	pen.scale = Vector2.ONE * k / block
	back.scale = pen.scale
	back.size = area # sem borda vazia no último pixel
	back.scene = scene
	(material as ShaderMaterial).set_shader_parameter("cells", Vector2(n))
	(material as ShaderMaterial).set_shader_parameter("samples", k)
	refresh()


## Chamar sempre que a folha mudar: fora isso a placa não trabalha.
func refresh() -> void:
	pen.queue_redraw()
	_port.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()


func _draw() -> void:
	var tex := _port.get_texture()
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, _canvas), Rect2(Vector2.ZERO, _canvas / area * Vector2(_port.size)))
