class_name Arm
extends Node2D
## Braço dela em uma peça só: uma curva do ombro à mão, com contorno, manga e punho por cima.
## Estica e dobra sem mostrar corte. Usado pelas mãos guiadas e pelo abraço.

const STEPS := 14
const WIDTH := 12.0
const SIZE := 1.25 ## mão um pouco maior, de desenho animado

static var _skin: ImageTexture

var _line := Line2D.new()
var _sleeve: Sprite2D
var _fist: Sprite2D


func _ready() -> void:
	_line.texture = _profile()
	_line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	_line.width = WIDTH
	_line.joint_mode = Line2D.LINE_JOINT_ROUND
	var w := Curve.new()
	w.add_point(Vector2(0, 1.0))
	w.add_point(Vector2(0.55, 0.94))
	w.add_point(Vector2(1, 0.78))
	_line.width_curve = w
	add_child(_line)
	_sleeve = Limbs.make("manga")
	add_child(_sleeve)
	_fist = Limbs.make("mao")
	add_child(_fist)


## Corte do braço visto de lado: contorno, pele com sombra embaixo, contorno; bordas suaves.
static func _profile() -> ImageTexture:
	if _skin != null:
		return _skin
	var h := 48
	var img := Image.create_empty(4, h, false, Image.FORMAT_RGBA8)
	var ink := Color("08070a")
	var skin := Color("fcbfac")
	for y in h:
		var d := minf(y, h - 1 - y) / float(h) * WIDTH # distância da borda, em pixels do jogo
		var c := ink.lerp(skin if y < h * 0.72 else skin.darkened(0.07), smoothstep(1.3, 1.9, d))
		c.a = smoothstep(0.0, 0.5, d)
		for x in 4:
			img.set_pixel(x, y, c)
	_skin = ImageTexture.create_from_image(img)
	return _skin


## s: ombro, h: mão, no espaço do dono. bend: para que lado o cotovelo dobra (1 ou -1).
func reach(s: Vector2, h: Vector2, facing: float, near: bool, bend: float) -> void:
	z_index = 1 if near else -1
	modulate = Color.WHITE if near else Color(0.82, 0.78, 0.84)
	var l1 := Limbs.length("ombro", "cotovelo")
	var l2 := Limbs.length("cotovelo", "mao")
	var d := maxf(s.distance_to(h), 1.0)
	var k := maxf(1.0, d / (l1 + l2))
	var a := l1 * k
	var b := l2 * k
	var c := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var elbow := s + (h - s).normalized().rotated(acos(c) * bend) * a
	var pull := elbow * 1.5 - (s + h) * 0.25
	var way := (h - pull).normalized()
	var wrist := h - way * 7.0
	pull = elbow * 1.5 - (s + wrist) * 0.25
	var pts := PackedVector2Array()
	for i in STEPS + 1:
		var t := i / float(STEPS)
		pts.append(s.lerp(pull, t).lerp(pull.lerp(wrist, t), t))
	_line.points = pts
	Limbs.pose(_sleeve, "manga", s, pts[4], facing, 1.05, 1.12)
	Limbs.pose(_fist, "mao", wrist - way * 4.0, h + way * 3.0, facing, SIZE, SIZE)
