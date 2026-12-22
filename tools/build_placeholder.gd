extends SceneTree
## Gera a arte provisória (PNG) e os dados da personagem. Precisa de janela (não use --headless):
##   godot --path . --script res://tools/build_placeholder.gd -- bake
##   godot --headless --path . --import
##   godot --headless --path . --script res://tools/build_placeholder.gd -- data
## ATENÇÃO: sobrescreve art/leticia e data/characters/leticia.tres.
## Os perfis em data/springs só são criados se não existirem.

const ART := "res://art/leticia/"
const OUTPUT := "res://data/characters/leticia.tres"
const SPRINGS := "res://data/springs/"
const MARGIN := 3
const SUPERSAMPLE := 2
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


var _art: Array[Dictionary] = []
var _bones: Array[BoneData] = []
var _springs: Dictionary[String, SpringProfile] = {}
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_body()
	_arms()
	_head()
	var args := OS.get_cmdline_user_args()
	if args.has("bake"):
		for item in _art:
			await _bake(item)
	elif args.has("data"):
		_write_data()
	else:
		printerr("Informe -- bake ou -- data")
		_failed = true
	quit(1 if _failed else 0)


func _layer(id: String, order: int, shapes: Array) -> void:
	_art.append({"id": id, "order": order, "shapes": shapes})


func _bounds(item: Dictionary) -> Rect2i:
	var box := Rect2(item.shapes[0].points[0], Vector2.ZERO)
	for shape: Dictionary in item.shapes:
		for point: Vector2 in shape.points:
			box = box.merge(Rect2(point, Vector2.ZERO).grow(shape.outline * 0.5))
	var start := Vector2i(box.position.floor()) - Vector2i.ONE * MARGIN
	return Rect2i(start, Vector2i(box.end.ceil()) + Vector2i.ONE * MARGIN - start)


func _bake(item: Dictionary) -> void:
	var box := _bounds(item)
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.size = box.size * SUPERSAMPLE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var canvas := Node2D.new()
	canvas.scale = Vector2.ONE * SUPERSAMPLE
	canvas.position = -Vector2(box.position) * SUPERSAMPLE
	viewport.add_child(canvas)
	for shape: Dictionary in item.shapes:
		if not shape.line:
			var fill := Polygon2D.new()
			fill.polygon = shape.points
			fill.color = shape.color
			canvas.add_child(fill)
		if shape.outline > 0.0:
			var line := Line2D.new()
			line.points = shape.points
			line.closed = not shape.line
			line.width = shape.outline
			line.default_color = shape.color if shape.line else INK
			line.joint_mode = Line2D.LINE_JOINT_ROUND
			line.begin_cap_mode = Line2D.LINE_CAP_ROUND
			line.end_cap_mode = Line2D.LINE_CAP_ROUND
			canvas.add_child(line)
	root.add_child(viewport)
	await process_frame
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(box.size.x, box.size.y, Image.INTERPOLATE_BILINEAR)
	# O viewport transparente devolve cor já multiplicada pelo alfa; desfaz para o PNG.
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.0 and pixel.a < 1.0:
				image.set_pixel(x, y, Color(pixel.r / pixel.a, pixel.g / pixel.a, pixel.b / pixel.a, pixel.a))
	if image.save_png(ART + item.id + ".png") != OK:
		_failed = true
	viewport.queue_free()


func _write_data() -> void:
	_define_springs()
	_define_bones()
	var data := CharacterData.new()
	data.display_name = "Letícia"
	data.age = 25
	data.idle = IdleProfile.new()
	data.bones = _bones
	_define_zones(data)
	_define_expressions(data)
	_define_reactions(data)
	for item in _art:
		var layer := CharacterLayer.new()
		layer.id = item.id
		layer.texture = load(ART + item.id + ".png")
		layer.texture_origin = _bounds(item).position
		layer.draw_order = item.order
		_bind(layer)
		data.layers.append(layer)
	var errors := data.validate()
	var error := ResourceSaver.save(data, OUTPUT) if errors.is_empty() else ERR_INVALID_DATA
	_failed = error != OK
	print("leticia.tres: %s %s" % [error_string(error), errors])


func _define_springs() -> void:
	# rigidez, amortecimento, massa, deslocamento, rotação, reação ao corpo, inclinação
	_spring("hair", [70, 6, 1, 6, 9, 1.0, 0.8])
	_spring("hair_tip", [45, 4, 1, 8, 16, 1.2, 1.0])
	_spring("fringe", [140, 10, 1, 4, 3, 0.6, 0.5])
	_spring("earring", [60, 3, 1, 0, 28, 1.0, 1.0])
	_spring("bust", [170, 13, 1, 7, 0, 0.6, 0.7])
	_spring("thigh", [260, 18, 1, 4, 0, 0.5, 0.6])
	_spring("jacket", [90, 8, 1, 6, 5, 0.9, 0.7])
	_spring("cheek", [260, 9, 1, 10, 0, 0.2, 0.2])
	_spring("tunic", [75, 7, 1, 10, 0, 0.9, 0.8])


func _spring(id: String, values: Array) -> void:
	var path := SPRINGS + id + ".tres"
	if not ResourceLoader.exists(path):
		var profile := SpringProfile.new()
		profile.id = id
		for i in SpringProfile.TUNABLE.size():
			profile.set_checked(SpringProfile.TUNABLE[i], values[i])
		if ResourceSaver.save(profile, path) != OK:
			_failed = true
	_springs[id] = load(path)


func _define_bones() -> void:
	_bone("body", "", Vector2(0, -700))
	_bone("torso", "body", Vector2(0, -760))
	_bone("neck", "torso", Vector2(0, -1100))
	_bone("head", "neck", Vector2(0, -1200))
	_bone("face", "head", Vector2(0, -1280))
	_bone("nose", "face", Vector2(0, -1266))
	_bone("mouth", "face", Vector2(0, -1225))
	_bone("fringe", "head", Vector2(0, -1440), Vector2(0, 90), "fringe")
	for side: int in [-1, 1]:
		var s := "_l" if side < 0 else "_r"
		_bone("thigh" + s, "body", Vector2(150 * side, -610))
		_bone("thigh_soft" + s, "thigh" + s, Vector2(170 * side, -470), Vector2.ZERO, "thigh")
		_bone("shin" + s, "thigh" + s, Vector2(155 * side, -320))
		_bone("tunic" + s, "body", Vector2(190 * side, -520), Vector2.ZERO, "tunic")
		_bone("bust" + s, "torso", Vector2(118 * side, -945), Vector2.ZERO, "bust")
		_bone("jacket" + s, "torso", Vector2(235 * side, -1010), Vector2(-20 * side, 200), "jacket")
		_bone("arm" + s, "torso", Vector2(205 * side, -1055))
		_bone("forearm" + s, "arm" + s, Vector2(-365, -870) if side < 0 else Vector2(318, -840),
			Vector2(145, 115) if side < 0 else Vector2(22, 225))
		_bone("eye" + s, "face", Vector2(50 * side, -1305))
		_bone("iris" + s, "eye" + s, Vector2(50 * side, -1305))
		_bone("eyelid" + s, "eye" + s, Vector2(50 * side, -1332))
		_bone("cheek" + s, "head", Vector2(72 * side, -1250), Vector2.ZERO, "cheek")
		_bone("brow" + s, "face", Vector2(50 * side, -1351))
		_bone("earring" + s, "head", Vector2(122 * side, -1260), Vector2(0, 38), "earring")
		_bone("hair" + s, "head", Vector2(170 * side, -1330), Vector2(35 * side, 120), "hair")
		_bone("hair_tip" + s, "hair" + s, Vector2(205 * side, -1210), Vector2(20 * side, 110), "hair_tip")
		_bone("strand" + s, "head", Vector2(140 * side, -1385), Vector2(15 * side, 130), "hair")
		_bone("strand_tip" + s, "strand" + s, Vector2(155 * side, -1255), Vector2(25 * side, 120), "hair_tip")


func _bone(id: String, parent: String, pivot: Vector2, tip := Vector2.ZERO, spring := "") -> void:
	var bone := BoneData.new()
	bone.id = id
	bone.parent_id = parent
	bone.pivot = pivot
	bone.tip = tip
	bone.spring = _springs.get(spring)
	_bones.append(bone)


func _bind(layer: CharacterLayer) -> void:
	var id := String(layer.id)
	var side := -1 if id.ends_with("_l") else 1
	var s := "_l" if side < 0 else "_r"
	match id.trim_suffix("_l").trim_suffix("_r"):
		"thigh":
			_mesh(layer, "thigh" + s, Vector2i(6, 8), [_radial("thigh_soft" + s, Vector2(165 * side, -470), Vector2(135, 150))])
		"boot":
			layer.base_bone = "shin" + s
		"tunic":
			_mesh(layer, "body", Vector2i(10, 7), [
				_radial("tunic_l", Vector2(-190, -490), Vector2(260, 240)), _radial("tunic_r", Vector2(190, -490), Vector2(260, 240))])
		"waist":
			layer.base_bone = "torso"
		"bust":
			_mesh(layer, "torso", Vector2i(12, 8), [
				_radial("bust_l", Vector2(-118, -945), Vector2(118, 108)), _radial("bust_r", Vector2(118, -945), Vector2(118, 108))])
		"jacket":
			_mesh(layer, "torso", Vector2i(4, 8), [_gradient("jacket" + s, Vector2(0, -1010), Vector2(0, -800))])
		"sleeve":
			layer.base_bone = "arm" + s
		"hair_back":
			_mesh(layer, "head", Vector2i(10, 8), [
				_radial("hair_l", Vector2(-200, -1230), Vector2(130, 150)), _radial("hair_r", Vector2(200, -1230), Vector2(130, 150)),
				_radial("hair_tip_l", Vector2(-225, -1120), Vector2(170, 140)), _radial("hair_tip_r", Vector2(225, -1120), Vector2(170, 140))])
		"strand":
			_mesh(layer, "head", Vector2i(2, 9), [
				_gradient("strand" + s, Vector2(0, -1370), Vector2(0, -1255)), _gradient("strand_tip" + s, Vector2(0, -1265), Vector2(0, -1130))])
		"hair_front":
			_mesh(layer, "head", Vector2i(6, 5), [_gradient("fringe", Vector2(0, -1430), Vector2(0, -1330))])
		"head":
			_mesh(layer, "head", Vector2i(12, 12), _cheeks())
		"cheeks":
			_mesh(layer, "head", Vector2i(10, 2), _cheeks())
		"mouth", "mouth_happy", "mouth_laugh", "mouth_shy", "mouth_annoyed", "mouth_sleepy":
			layer.base_bone = "mouth"
			layer.variant_group = "mouth"
		_:
			# Demais camadas usam o osso de mesmo nome.
			layer.base_bone = id


func _cheeks() -> Array:
	return [_radial("cheek_l", Vector2(-72, -1250), Vector2(62, 58)), _radial("cheek_r", Vector2(72, -1250), Vector2(62, 58))]


func _define_zones(data: CharacterData) -> void:
	_zone(data, "face", "head", Vector2(0, -1285), Vector2(112, 105), 2)
	_zone(data, "forehead", "head", Vector2(0, -1375), Vector2(85, 34), 4)
	_zone(data, "hair", "head", Vector2(0, -1445), Vector2(170, 75), 3).drag_profiles.assign(["hair", "fringe"])
	_zone(data, "belly", "torso", Vector2(0, -795), Vector2(140, 55), 6)
	_zone(data, "chest", "torso", Vector2(0, -950), Vector2(240, 115), 5).intimate = true
	_zone(data, "hips", "body", Vector2(0, -560), Vector2(305, 210), 5).intimate = true
	for side: int in [-1, 1]:
		var s := "_l" if side < 0 else "_r"
		_zone(data, "cheek", "head", Vector2(72 * side, -1250), Vector2(50, 46), 4).press_bone = "cheek" + s
		_zone(data, "hair", "head", Vector2(190 * side, -1240), Vector2(80, 150), 3).drag_profiles.assign(["hair", "hair_tip"])
		_zone(data, "shoulder", "arm" + s, Vector2(225 * side, -1050), Vector2(80, 65), 6)
		_zone(data, "hand", "forearm" + s, Vector2(-235, -765) if side < 0 else Vector2(340, -635), Vector2(62, 62), 7)


func _zone(data: CharacterData, id: String, bone: String, center: Vector2, radius: Vector2, priority: int) -> TouchZone:
	var zone := TouchZone.new()
	zone.id = id
	zone.bone_id = bone
	zone.center = center
	zone.radius = radius
	zone.priority = priority
	data.zones.append(zone)
	return zone


func _define_expressions(data: CharacterData) -> void:
	# boca, pálpebra, altura e inclinação da sobrancelha, rubor, riso, duração
	_expression(data, "neutral", "mouth", 0.3, 0, 0, 0.4, 0, 2)
	_expression(data, "happy", "mouth_happy", 0.2, 7, 2, 0.55, 0, 2.2)
	_expression(data, "content", "mouth", 0.92, 4, 6, 0.65, 0, 2.2)
	_expression(data, "shy", "mouth_shy", 0.45, 4, 13, 1.0, 0, 2.6)
	_expression(data, "laugh", "mouth_laugh", 0.88, 9, 5, 0.75, 1.1, 1.6)
	_expression(data, "annoyed", "mouth_annoyed", 0.5, -7, -15, 0.45, 0, 2.4)
	_expression(data, "teasing", "mouth", 0.42, 8, -4, 0.8, 0, 2.6)
	_expression(data, "sleepy", "mouth_sleepy", 0.72, 1, 7, 0.4, 0, 2.6)
	data.mood_expressions = {
		MoodState.Mood.NEUTRAL: &"neutral", MoodState.Mood.HAPPY: &"happy",
		MoodState.Mood.SLEEPY: &"sleepy", MoodState.Mood.ANNOYED: &"annoyed",
	}


func _expression(data: CharacterData, id: String, mouth: String, lid: float, brow_raise: float, tilt: float, blush: float, wiggle: float, duration: float) -> void:
	var expression := ExpressionData.new()
	expression.id = id
	expression.mouth = mouth
	expression.lid = lid
	expression.brow_raise = brow_raise
	expression.brow_tilt = tilt
	expression.blush = blush
	expression.wiggle = wiggle
	expression.duration = duration
	data.expressions.append(expression)


func _define_reactions(data: CharacterData) -> void:
	data.reactions = ReactionSet.new()
	data.reactions.touch_rules.assign([
		_rule("annoyed", "ANNOYED", 3, ["hair", "cheek", "forehead", "face", "hand", "shoulder"], [GestureRecognizer.Gesture.REPEATED], [], 0, 100, ReactionRule.MoodEffect.ANNOY),
		_rule("happy", "FORGIVE", 2, ["hair"], [GestureRecognizer.Gesture.STROKE], [MoodState.Mood.ANNOYED], 0, 100, ReactionRule.MoodEffect.CALM),
		_rule("annoyed", "ANNOYED", 3, [], [], [MoodState.Mood.ANNOYED], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("sleepy", "SLEEPY", 3, [], [], [MoodState.Mood.SLEEPY], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("laugh", "TICKLE", 3, ["belly"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("shy", "CHEEK_HOLD", 2, ["cheek"], [GestureRecognizer.Gesture.LONG_PRESS, GestureRecognizer.Gesture.STROKE], [], 30, 100, ReactionRule.MoodEffect.NONE),
		_rule("shy", "CHEEK_SHY", 2, ["cheek"], [], [], 0, 29, ReactionRule.MoodEffect.NONE),
		_rule("happy", "CHEEK_HAPPY", 2, ["cheek"], [], [], 30, 100, ReactionRule.MoodEffect.NONE),
		_rule("shy", "FOREHEAD", 2, ["forehead"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("content", "HAIR_STROKE", 2, ["hair"], [GestureRecognizer.Gesture.STROKE, GestureRecognizer.Gesture.LONG_PRESS], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("happy", "HAIR", 2, ["hair"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("shy", "HAND", 2, ["hand"], [], [], 0, 29, ReactionRule.MoodEffect.NONE),
		_rule("happy", "HAND", 2, ["hand"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("content", "SHOULDER", 2, ["shoulder"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("happy", "FACE", 2, ["face"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
	])
	data.reactions.refusal_rules.assign([
		_rule("annoyed", "REFUSE_ANNOYED", 2, [], [], [MoodState.Mood.ANNOYED], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("teasing", "REFUSE_LOW", 3, [], [], [], 0, 49, ReactionRule.MoodEffect.NONE),
		_rule("teasing", "REFUSE_HIGH", 3, [], [], [], 50, 100, ReactionRule.MoodEffect.NONE),
	])


func _rule(expression: String, line: String, line_count: int, zones: Array, gestures: Array, moods: Array, low: int, high: int, effect: ReactionRule.MoodEffect) -> ReactionRule:
	var rule := ReactionRule.new()
	rule.expression = expression
	for i in line_count:
		rule.lines.append(StringName("LINE_%s_%d" % [line, i + 1]))
	rule.zones.assign(zones)
	rule.gestures.assign(gestures)
	rule.moods.assign(moods)
	rule.min_affection = low
	rule.max_affection = high
	rule.mood_effect = effect
	return rule


func _mesh(layer: CharacterLayer, bone: String, grid: Vector2i, bindings: Array) -> void:
	layer.base_bone = bone
	layer.grid = grid
	layer.bindings.assign(bindings)


func _radial(bone: String, center: Vector2, radius: Vector2) -> BoneBinding:
	var binding := BoneBinding.new()
	binding.bone_id = bone
	binding.center = center
	binding.radius = radius
	return binding


func _gradient(bone: String, start: Vector2, end: Vector2) -> BoneBinding:
	var binding := BoneBinding.new()
	binding.bone_id = bone
	binding.falloff = BoneBinding.Falloff.GRADIENT
	binding.start = start
	binding.end = end
	return binding


func _body() -> void:
	for side: int in [-1, 1]:
		var suffix := "l" if side < 0 else "r"
		_layer("thigh_" + suffix, 2, [
			_smooth(_flip([[8, -600], [150, -680], [290, -610], [303, -500], [268, -385], [212, -290], [98, -290], [50, -385], [10, -500]], side), SUIT),
			_line(_flip([[262, -560], [270, -490], [250, -420]], side), SUIT_LIGHT, 14),
		])
		_layer("boot_" + suffix, 3, [
			_smooth(_flip([[92, -330], [218, -330], [220, -210], [186, -100], [222, -40], [232, -4], [150, 4], [84, -4], [92, -60], [104, -120], [88, -210]], side), JACKET),
			_smooth(_flip([[78, -352], [155, -340], [232, -352], [230, -282], [155, -268], [80, -282]], side), RED),
		])
	_layer("torso", 5, [
		_smooth(_sym([[70, -1122], [188, -1088], [205, -1000], [188, -900], [158, -800], [190, -720]]), SUIT),
	])
	_layer("tunic", 7, [
		_smooth(_sym([[80, -790], [160, -790], [245, -700], [302, -590], [300, -520], [150, -490]]), SUIT_LIGHT),
		_line(PackedVector2Array([Vector2(-120, -740), Vector2(-165, -640), Vector2(-175, -530)]), SUIT, 6),
		_line(PackedVector2Array([Vector2(120, -740), Vector2(165, -640), Vector2(175, -530)]), SUIT, 6),
	])
	_layer("neck", 8, [
		_smooth(_sym([[44, -1230], [46, -1140], [96, -1105], [60, -1065]]), SKIN),
		_line(PackedVector2Array([Vector2(-40, -1168), Vector2(0, -1150), Vector2(40, -1168)]), SKIN_DARK, 12),
	])
	_layer("waist", 9, [
		_smooth(_sym([[90, -880], [176, -880], [158, -805], [168, -765], [80, -750]]), LILAC_DARK),
		_smooth(_sym([[90, -790], [160, -796], [170, -758], [85, -742]]), RED),
	])
	_layer("bust", 10, [
		_smooth(_sym([[60, -1062], [135, -1072], [215, -1015], [238, -930], [190, -850], [90, -832]]), LILAC),
		_line(PackedVector2Array([Vector2(0, -1050), Vector2(0, -950), Vector2(0, -845)]), LILAC_DARK, 5),
		_line(PackedVector2Array([Vector2(-185, -868), Vector2(-90, -850), Vector2(0, -862), Vector2(90, -850), Vector2(185, -868)]), LILAC_DARK, 6),
	])
	for side: int in [-1, 1]:
		_layer("jacket_" + ("l" if side < 0 else "r"), 11, [_smooth(_flip([[84, -1122], [190, -1098], [250, -1020], [264, -900], [226, -800], [186, -806], [204, -900], [176, -1010], [100, -1066]], side), JACKET)])


func _arms() -> void:
	# Lado esquerdo da tela: mão na cintura. Lado direito: braço solto.
	_layer("arm_l", 6, [
		_limb([Vector2(-215, -1045), Vector2(-300, -955), Vector2(-370, -865)], [58, 48, 38], SKIN)])
	_layer("forearm_l", 15, [
		_limb([Vector2(-335, -915), Vector2(-372, -858), Vector2(-290, -790), Vector2(-215, -752)], [44, 46, 36, 32], RED),
		_line(PackedVector2Array([Vector2(-232, -768), Vector2(-196, -752)]), RED_DARK, 5),
		_line(PackedVector2Array([Vector2(-240, -748), Vector2(-204, -734)]), RED_DARK, 5)])
	_layer("arm_r", 6, [
		_limb([Vector2(215, -1045), Vector2(285, -940), Vector2(318, -835)], [58, 48, 38], SKIN)])
	_layer("forearm_r", 15, [
		_limb([Vector2(304, -885), Vector2(326, -800), Vector2(342, -690), Vector2(340, -610)], [44, 42, 32, 33], RED),
		_line(PackedVector2Array([Vector2(330, -618), Vector2(328, -588)]), RED_DARK, 5),
		_line(PackedVector2Array([Vector2(348, -618), Vector2(348, -588)]), RED_DARK, 5)])
	for side: int in [-1, 1]:
		var suffix := "l" if side < 0 else "r"
		_layer("sleeve_" + suffix, 14, [
			_smooth(_flip([[165, -1105], [225, -1108], [292, -1045], [326, -965], [270, -925], [216, -945], [178, -1020]], side), JACKET)])


func _head() -> void:
	_layer("head", 20, [
		_smooth(_sym([[80, -1440], [120, -1350], [110, -1265], [62, -1202], [22, -1182]]), SKIN)])
	_layer("nose", 22, [_line(PackedVector2Array([Vector2(-6, -1272), Vector2(4, -1262), Vector2(12, -1270)]), SKIN_DARK, 5)])
	_layer("hair_back", -5, [
		_smooth(_sym([[70, -1488], [150, -1440], [192, -1350], [205, -1250], [262, -1160], [205, -1100], [110, -1120]]), HAIR_DARK)])
	_layer("cheeks", 21, [
		_ellipse(Vector2(-74, -1252), Vector2(22, 13), Color(0.95, 0.45, 0.45, 0.85), 0),
		_ellipse(Vector2(74, -1252), Vector2(22, 13), Color(0.95, 0.45, 0.45, 0.85), 0)])
	_layer("mouth", 22, [
		_smooth(PackedVector2Array([Vector2(-36, -1232), Vector2(-10, -1236), Vector2(0, -1232), Vector2(10, -1236), Vector2(38, -1236), Vector2(14, -1213), Vector2(-14, -1212)]), Color("b8475f"), 0),
		_line(PackedVector2Array([Vector2(-40, -1234), Vector2(-14, -1226), Vector2(12, -1226), Vector2(44, -1240)]), INK, 5)])
	_layer("mouth_happy", 22, [
		_smooth(PackedVector2Array([Vector2(-40, -1240), Vector2(0, -1232), Vector2(42, -1241), Vector2(26, -1210), Vector2(0, -1202), Vector2(-24, -1210)]), Color("7a2338"), 5),
		_line(PackedVector2Array([Vector2(-25, -1231), Vector2(0, -1226), Vector2(26, -1231)]), Color("fffaf5"), 8)])
	_layer("mouth_laugh", 22, [
		_smooth(PackedVector2Array([Vector2(-46, -1246), Vector2(0, -1240), Vector2(46, -1246), Vector2(34, -1206), Vector2(0, -1192), Vector2(-34, -1206)]), Color("7a2338"), 5),
		_line(PackedVector2Array([Vector2(-31, -1236), Vector2(0, -1232), Vector2(31, -1236)]), Color("fffaf5"), 10)])
	_layer("mouth_shy", 22, [
		_line(PackedVector2Array([Vector2(-22, -1228), Vector2(-10, -1222), Vector2(0, -1227), Vector2(10, -1222), Vector2(22, -1229)]), Color("b8475f"), 8)])
	_layer("mouth_annoyed", 22, [
		_line(PackedVector2Array([Vector2(-28, -1216), Vector2(-4, -1229), Vector2(26, -1222)]), Color("b8475f"), 9)])
	_layer("mouth_sleepy", 22, [_ellipse(Vector2(2, -1222), Vector2(11, 8), Color("7a2338"), 6)])
	for side: int in [-1, 1]:
		var suffix := "l" if side < 0 else "r"
		var eye := Vector2(50 * side, -1305)
		_layer("eye_" + suffix, 22, [_ellipse(eye, Vector2(31, 24), Color("fffaf5"), 4)])
		_layer("iris_" + suffix, 23, [
			_ellipse(eye + Vector2(0, 2), Vector2(16, 18), Color("7a4524"), 0),
			_ellipse(eye + Vector2(0, 2), Vector2(8, 9), INK, 0),
			_ellipse(eye + Vector2(5, -5), Vector2(5, 5), Color.WHITE, 0)])
		_layer("eyelid_" + suffix, 24, [
			_ellipse(eye, Vector2(35, 27), Color("8c4a86"), 0),
			_line(PackedVector2Array([eye + Vector2(-36 * side, 0), eye + Vector2(-18 * side, 22), eye + Vector2(12 * side, 25), eye + Vector2(44 * side, -6)]), INK, 8)])
		_layer("brow_" + suffix, 25, [
			_line(PackedVector2Array([eye + Vector2(-26 * side, -40), eye + Vector2(8 * side, -52), eye + Vector2(40 * side, -38)]), HAIR_DARK, 9)])
		_layer("earring_" + suffix, 26, [
			_ellipse(Vector2(122 * side, -1240), Vector2(12, 18), LILAC, 5)])
		_layer("strand_" + suffix, 27, [
			_smooth(_flip([[112, -1400], [160, -1390], [176, -1300], [168, -1220], [205, -1140], [158, -1130], [132, -1200], [138, -1290]], side), HAIR)])
	_layer("hair_front", 28, [
		_smooth(PackedVector2Array([Vector2(-150, -1310), Vector2(-172, -1390), Vector2(-120, -1470), Vector2(0, -1500), Vector2(120, -1470), Vector2(172, -1390), Vector2(150, -1310), Vector2(112, -1360), Vector2(60, -1352), Vector2(20, -1378), Vector2(-30, -1350), Vector2(-70, -1374), Vector2(-112, -1350)]), HAIR),
		_line(PackedVector2Array([Vector2(-90, -1445), Vector2(-30, -1466), Vector2(40, -1466)]), Color("945544"), 12)])


func _smooth(points: PackedVector2Array, color: Color, outline := OUTLINE) -> Dictionary:
	return {"points": _curve(points, true), "color": color, "outline": outline, "line": false}


func _line(points: PackedVector2Array, color: Color, width: float) -> Dictionary:
	return {"points": _curve(points, false), "color": color, "outline": width, "line": true}


func _ellipse(center: Vector2, radius: Vector2, color: Color, outline: float) -> Dictionary:
	var points := PackedVector2Array()
	for i in 48:
		points.append(center + Vector2.from_angle(TAU * i / 48) * radius)
	return {"points": points, "color": color, "outline": outline, "line": false}


func _curve(points: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var count := points.size()
	if count < 3:
		return points
	var result := PackedVector2Array()
	for i in (count if closed else count - 1):
		var a := points[(i - 1 + count) % count] if closed else points[maxi(i - 1, 0)]
		var d := points[(i + 2) % count] if closed else points[mini(i + 2, count - 1)]
		for step in 8:
			result.append(points[i].cubic_interpolate(points[(i + 1) % count], a, d, step / 8.0))
	if not closed:
		result.append(points[count - 1])
	return result


## Contorno de um membro a partir da linha central e das larguras.
func _limb(path: Array, widths: Array, color: Color) -> Dictionary:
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
