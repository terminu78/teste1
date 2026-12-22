extends SceneTree
## Gera data/characters/luna.tres:
##   godot --headless --path . --script res://tools/build_placeholder.gd
## ATENÇÃO: sobrescreve ajustes feitos à mão no .tres.

const OUTPUT := "res://data/characters/luna.tres"
const OUTLINE := 7.0
const SKIN := Color("f6c9a4")
const SKIN_DARK := Color("d98f78")
const HAIR := Color("6e3b30")
const HAIR_DARK := Color("4e2826")
const SUIT := Color("7b4690")
const SUIT_LIGHT := Color("9360a8")
const LILAC := Color("bfa3e3")
const LILAC_DARK := Color("8f70b8")
const JACKET := Color("43264f")
const RED := Color("b3223f")
const RED_DARK := Color("7f1531")
const INK := Color("1f0f26")

var _layers: Array[CharacterLayer] = []


func _initialize() -> void:
	_body()
	_arms()
	_head()
	var data := CharacterData.new()
	data.display_name = "Luna"
	data.age = 25
	data.idle = IdleProfile.new()
	data.layers = _layers
	var errors := data.validate()
	var error := ResourceSaver.save(data, OUTPUT) if errors.is_empty() else ERR_INVALID_DATA
	print("luna.tres: %s %s" % [error_string(error), errors])
	quit(0 if error == OK else 1)


func _body() -> void:
	_layer("body", "", Vector2(0, -700), 0, [])
	for side: int in [-1, 1]:
		var suffix := "l" if side < 0 else "r"
		_layer("thigh_" + suffix, "body", Vector2(150 * side, -610), 2, [
			_smooth(_flip([[8, -600], [150, -680], [290, -610], [303, -500], [268, -385], [212, -290], [98, -290], [50, -385], [10, -500]], side), SUIT),
			_line(_flip([[262, -560], [270, -490], [250, -420]], side), SUIT_LIGHT, 14),
		])
		_layer("boot_" + suffix, "thigh_" + suffix, Vector2(155 * side, -320), 3, [
			_smooth(_flip([[92, -330], [218, -330], [220, -210], [186, -100], [222, -40], [232, -4], [150, 4], [84, -4], [92, -60], [104, -120], [88, -210]], side), JACKET),
			_smooth(_flip([[78, -352], [155, -340], [232, -352], [230, -282], [155, -268], [80, -282]], side), RED),
		])
	_layer("torso", "body", Vector2(0, -740), 5, [
		_smooth(_sym([[70, -1122], [188, -1088], [205, -1000], [188, -900], [158, -800], [190, -720]]), SUIT),
	])
	_layer("tunic", "body", Vector2(0, -770), 7, [
		_smooth(_sym([[80, -790], [160, -790], [245, -700], [302, -590], [300, -520], [150, -490]]), SUIT_LIGHT),
		_line(PackedVector2Array([Vector2(-120, -740), Vector2(-165, -640), Vector2(-175, -530)]), SUIT, 6),
		_line(PackedVector2Array([Vector2(120, -740), Vector2(165, -640), Vector2(175, -530)]), SUIT, 6),
	])
	_layer("neck", "torso", Vector2(0, -1100), 8, [
		_smooth(_sym([[44, -1230], [46, -1140], [96, -1105], [60, -1065]]), SKIN),
		_line(PackedVector2Array([Vector2(-40, -1168), Vector2(0, -1150), Vector2(40, -1168)]), SKIN_DARK, 12),
	])
	_layer("waist", "torso", Vector2(0, -800), 9, [
		_smooth(_sym([[90, -880], [176, -880], [158, -805], [168, -765], [80, -750]]), LILAC_DARK),
		_smooth(_sym([[90, -790], [160, -796], [170, -758], [85, -742]]), RED),
	])
	_layer("bust", "torso", Vector2(0, -960), 10, [
		_smooth(_sym([[60, -1062], [135, -1072], [215, -1015], [238, -930], [190, -850], [90, -832]]), LILAC),
		_line(PackedVector2Array([Vector2(0, -1050), Vector2(0, -950), Vector2(0, -845)]), LILAC_DARK, 5),
		_line(PackedVector2Array([Vector2(-185, -868), Vector2(-90, -850), Vector2(0, -862), Vector2(90, -850), Vector2(185, -868)]), LILAC_DARK, 6),
	])
	_layer("jacket", "torso", Vector2(0, -1090), 11, [
		_smooth(_flip([[84, -1122], [190, -1098], [250, -1020], [264, -900], [226, -800], [186, -806], [204, -900], [176, -1010], [100, -1066]], -1), JACKET),
		_smooth(_flip([[84, -1122], [190, -1098], [250, -1020], [264, -900], [226, -800], [186, -806], [204, -900], [176, -1010], [100, -1066]], 1), JACKET),
	])


func _arms() -> void:
	# Lado esquerdo da tela: mão na cintura. Lado direito: braço solto.
	_layer("arm_l", "torso", Vector2(-205, -1055), 6, [
		_limb([Vector2(-215, -1045), Vector2(-300, -955), Vector2(-370, -865)], [58, 48, 38], SKIN)])
	_layer("forearm_l", "arm_l", Vector2(-365, -870), 15, [
		_limb([Vector2(-335, -915), Vector2(-372, -858), Vector2(-290, -790), Vector2(-215, -752)], [44, 46, 36, 32], RED),
		_line(PackedVector2Array([Vector2(-232, -768), Vector2(-196, -752)]), RED_DARK, 5),
		_line(PackedVector2Array([Vector2(-240, -748), Vector2(-204, -734)]), RED_DARK, 5)])
	_layer("arm_r", "torso", Vector2(205, -1055), 6, [
		_limb([Vector2(215, -1045), Vector2(285, -940), Vector2(318, -835)], [58, 48, 38], SKIN)])
	_layer("forearm_r", "arm_r", Vector2(318, -840), 15, [
		_limb([Vector2(304, -885), Vector2(326, -800), Vector2(342, -690), Vector2(340, -610)], [44, 42, 32, 33], RED),
		_line(PackedVector2Array([Vector2(330, -618), Vector2(328, -588)]), RED_DARK, 5),
		_line(PackedVector2Array([Vector2(348, -618), Vector2(348, -588)]), RED_DARK, 5)])
	for side: int in [-1, 1]:
		var suffix := "l" if side < 0 else "r"
		_layer("sleeve_" + suffix, "arm_" + suffix, Vector2(205 * side, -1055), 14, [
			_smooth(_flip([[165, -1105], [225, -1108], [292, -1045], [326, -965], [270, -925], [216, -945], [178, -1020]], side), JACKET)])


func _head() -> void:
	_layer("head", "neck", Vector2(0, -1200), 20, [
		_smooth(_sym([[80, -1440], [120, -1350], [110, -1265], [62, -1202], [22, -1182]]), SKIN),
		_line(PackedVector2Array([Vector2(-6, -1272), Vector2(4, -1262), Vector2(12, -1270)]), SKIN_DARK, 5)])
	_layer("hair_back", "head", Vector2(0, -1400), -5, [
		_smooth(_sym([[70, -1488], [150, -1440], [192, -1350], [205, -1250], [262, -1160], [205, -1100], [110, -1120]]), HAIR_DARK)])
	_layer("cheeks", "head", Vector2(0, -1250), 21, [
		_ellipse(Vector2(-74, -1252), Vector2(22, 13), Color(0.95, 0.45, 0.45, 0.35), 0),
		_ellipse(Vector2(74, -1252), Vector2(22, 13), Color(0.95, 0.45, 0.45, 0.35), 0)])
	_layer("mouth", "head", Vector2(0, -1225), 22, [
		_smooth(PackedVector2Array([Vector2(-36, -1232), Vector2(-10, -1236), Vector2(0, -1232), Vector2(10, -1236), Vector2(38, -1236), Vector2(14, -1213), Vector2(-14, -1212)]), Color("b8475f"), 0),
		_line(PackedVector2Array([Vector2(-40, -1234), Vector2(-14, -1226), Vector2(12, -1226), Vector2(44, -1240)]), INK, 5)])
	for side: int in [-1, 1]:
		var suffix := "l" if side < 0 else "r"
		var eye := Vector2(50 * side, -1305)
		_layer("eye_" + suffix, "head", eye, 22, [_ellipse(eye, Vector2(31, 24), Color("fffaf5"), 4)])
		_layer("iris_" + suffix, "eye_" + suffix, eye, 23, [
			_ellipse(eye + Vector2(0, 2), Vector2(16, 18), Color("7a4524"), 0),
			_ellipse(eye + Vector2(0, 2), Vector2(8, 9), INK, 0),
			_ellipse(eye + Vector2(5, -5), Vector2(5, 5), Color.WHITE, 0)])
		_layer("eyelid_" + suffix, "eye_" + suffix, eye + Vector2(0, -27), 24, [
			_ellipse(eye, Vector2(35, 27), Color("8c4a86"), 0),
			_line(PackedVector2Array([eye + Vector2(-36 * side, 0), eye + Vector2(-18 * side, 22), eye + Vector2(12 * side, 25), eye + Vector2(44 * side, -6)]), INK, 8)])
		_layer("brow_" + suffix, "head", eye + Vector2(0, -46), 25, [
			_line(PackedVector2Array([eye + Vector2(-26 * side, -40), eye + Vector2(8 * side, -52), eye + Vector2(40 * side, -38)]), HAIR_DARK, 9)])
		_layer("earring_" + suffix, "head", Vector2(120 * side, -1262), 26, [
			_ellipse(Vector2(122 * side, -1240), Vector2(12, 18), LILAC, 5)])
		_layer("strand_" + suffix, "head", Vector2(135 * side, -1390), 27, [
			_smooth(_flip([[112, -1400], [160, -1390], [176, -1300], [168, -1220], [205, -1140], [158, -1130], [132, -1200], [138, -1290]], side), HAIR)])
	_layer("hair_front", "head", Vector2(0, -1440), 28, [
		_smooth(PackedVector2Array([Vector2(-150, -1310), Vector2(-172, -1390), Vector2(-120, -1470), Vector2(0, -1500), Vector2(120, -1470), Vector2(172, -1390), Vector2(150, -1310), Vector2(112, -1360), Vector2(60, -1352), Vector2(20, -1378), Vector2(-30, -1350), Vector2(-70, -1374), Vector2(-112, -1350)]), HAIR),
		_line(PackedVector2Array([Vector2(-90, -1445), Vector2(-30, -1466), Vector2(40, -1466)]), Color("945544"), 12)])


func _layer(id: String, parent: String, pivot: Vector2, order: int, shapes: Array) -> void:
	var layer := CharacterLayer.new()
	layer.id = id
	layer.parent_id = parent
	layer.pivot = pivot
	layer.draw_order = order
	layer.shapes.assign(shapes)
	_layers.append(layer)


func _smooth(points: PackedVector2Array, color: Color, outline := OUTLINE) -> LayerShape:
	var shape := LayerShape.new()
	shape.points = points
	shape.color = color
	shape.outline_width = outline
	shape.outline_color = INK
	return shape


func _line(points: PackedVector2Array, color: Color, width: float) -> LayerShape:
	var shape := _smooth(points, color, width)
	shape.kind = LayerShape.Kind.LINE
	return shape


func _ellipse(center: Vector2, radius: Vector2, color: Color, outline: float) -> LayerShape:
	var shape := _smooth(PackedVector2Array(), color, outline)
	shape.kind = LayerShape.Kind.ELLIPSE
	shape.center = center
	shape.radius = radius
	return shape


## Contorno de um membro a partir da linha central e das larguras.
func _limb(path: Array, widths: Array, color: Color) -> LayerShape:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in path.size():
		var direction: Vector2 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var normal := direction.orthogonal() * float(widths[i])
		left.append(path[i] + normal)
		right.append(path[i] - normal)
	var last := path.size() - 1
	var tip: Vector2 = path[last] + (path[last] - path[last - 1]).normalized() * float(widths[last])
	left.append(tip)
	right.reverse()
	left.append_array(right)
	return _smooth(left, color)


func _flip(points: Array, side: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point: Array in points:
		result.append(Vector2(point[0] * side, point[1]))
	return result


## Espelha a metade direita para fechar uma forma simétrica.
func _sym(points: Array) -> PackedVector2Array:
	var result := _flip(points, 1)
	var other := _flip(points, -1)
	other.reverse()
	result.append_array(other)
	return result
