extends SceneTree
## Monta data/characters/leticia.tres a partir dos recortes de art/leticia:
##   python3 tools/cut_leticia.py
##   godot --headless --path . --import
##   godot --headless --path . --script res://tools/build_leticia.gd
## ATENÇÃO: sobrescreve ajustes feitos à mão no leticia.tres.
## Os perfis em data/springs só são criados se não existirem.
## Todas as coordenadas abaixo estão em pixels da imagem original.

const ART := "res://art/leticia/"
const OUTPUT := "res://data/characters/leticia.tres"
const SPRINGS := "res://data/springs/"
## Ponto do desenho que vira a origem da personagem (entre os pés) e escala na tela.
const ORIGIN := Vector2(535, 1388)
const SCALE := 1.08

var _data := CharacterData.new()
var _positions: Dictionary
var _springs: Dictionary[String, SpringProfile] = {}
var _pose_positions := {}
var _failed := false


func _initialize() -> void:
	_positions = JSON.parse_string(FileAccess.get_file_as_string(ART + "layers.json"))
	_data.display_name = "Letícia"
	_data.age = 25
	_data.idle = IdleProfile.new()
	_data.idle.lid_closed_scale = 1.85
	_data.idle.lid_open = 0.54
	_define_springs()
	_define_bones()
	_define_layers()
	_define_zones()
	_define_expressions(_data)
	_define_reactions(_data)
	_data.fist_point = _p(770, 345)
	_define_poses()
	_define_items()
	var errors := _data.validate()
	var error := ResourceSaver.save(_data, OUTPUT) if errors.is_empty() else ERR_INVALID_DATA
	print("leticia.tres: %s %s" % [error_string(error), errors])
	quit(1 if _failed or error != OK else 0)


func _p(x: float, y: float) -> Vector2:
	return (Vector2(x, y) - ORIGIN) * SCALE


func _define_springs() -> void:
	# rigidez, amortecimento, massa, deslocamento, rotação, reação ao corpo, inclinação
	_spring("hair", [70, 6, 1, 6, 7, 1.0, 0.8])
	_spring("hair_tip", [45, 4, 1, 8, 11, 1.2, 1.0])
	_spring("fringe", [140, 10, 1, 4, 3, 0.6, 0.5])
	_spring("bust", [170, 13, 1, 7, 0, 0.6, 0.7])
	_spring("thigh", [260, 18, 1, 4, 0, 0.5, 0.6])
	_spring("chain", [90, 6, 1, 7, 0, 1.0, 0.8])
	_spring("pendant", [55, 2.5, 1, 0, 32, 1.1, 1.0])
	_spring("cheek", [260, 9, 1, 10, 0, 0.2, 0.2])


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
	_bone("body", "", _p(535, 760))
	_bone("torso", "body", _p(556, 625))
	_bone("neck", "torso", _p(505, 365))
	_bone("head", "neck", _p(505, 338))
	_bone("face", "head", _p(540, 255))
	_bone("nose", "face", _p(518, 253))
	_bone("mouth", "face", _p(491, 287))
	_bone("eye_l", "face", _p(462, 210))
	_bone("eye_r", "face", _p(572, 210))
	_bone("iris_l", "eye_l", _p(462, 207))
	_bone("iris_r", "eye_r", _p(548, 207))
	_bone("eyelid_l", "eye_l", _p(462, 181))
	_bone("eyelid_r", "eye_r", _p(575, 181))
	_bone("cheek_l", "head", _p(478, 305), Vector2.ZERO, "cheek")
	_bone("cheek_r", "head", _p(588, 285), Vector2.ZERO, "cheek")
	_bone("fringe", "head", _p(560, 110), Vector2(0, 75), "fringe")
	_bone("strand_l", "head", _p(405, 130), Vector2(-10, 125), "hair")
	_bone("strand_tip_l", "strand_l", _p(395, 245), Vector2(-5, 110), "hair_tip")
	_bone("hair_r", "head", _p(655, 195), Vector2(8, 90), "hair")
	_bone("hair_tip_r", "hair_r", _p(664, 275), Vector2(5, 85), "hair_tip")
	_bone("bust_l", "torso", _p(522, 485), Vector2.ZERO, "bust")
	_bone("bust_r", "torso", _p(640, 478), Vector2.ZERO, "bust")
	_bone("arm_l", "torso", _p(455, 415))
	_bone("forearm_l", "arm_l", _p(262, 270))
	_bone("arm_r", "torso", _p(640, 440))
	_bone("forearm_r", "arm_r", _p(696, 575), (Vector2(646, 672) - Vector2(696, 575)) * SCALE)
	_bone("thigh_soft_l", "body", _p(420, 800), Vector2.ZERO, "thigh")
	_bone("thigh_soft_r", "body", _p(645, 830), Vector2.ZERO, "thigh")
	_bone("chain", "body", _p(445, 655), Vector2.ZERO, "chain")
	_bone("pendant", "chain", _p(489, 662), Vector2(0, 70), "pendant")


func _bone(id: String, parent: String, pivot: Vector2, tip := Vector2.ZERO, spring := "") -> void:
	var bone := BoneData.new()
	bone.id = id
	bone.parent_id = parent
	bone.pivot = pivot
	bone.tip = tip
	bone.spring = _springs.get(spring)
	_data.bones.append(bone)


func _define_layers() -> void:
	_layer("shadow", "", -10).outfits.assign(["casual"])
	_layer("forearm_l", "forearm_l", 0)
	_layer("hair_back", "head", 1, Vector2i(8, 10), [
		_gradient("hair_r", _p(0, 195), _p(0, 285)), _gradient("hair_tip_r", _p(0, 270), _p(0, 355))])
	_layer("arm_r", "arm_r", 4)
	for id: String in ["torso", "torso_bath"]:
			_layer(id, "torso", 5, Vector2i(12, 14), [
			_radial("bust_l", _p(522, 485), Vector2(82, 78) * SCALE), _radial("bust_r", _p(640, 478), Vector2(82, 78) * SCALE)]).outfits.assign(["bath"] if id == "torso_bath" else ["casual"])
	_layer("feet", "body", 6).outfits.assign(["casual"])
	_layer("jeans", "body", 8, Vector2i(8, 14), [
		_radial("thigh_soft_l", _p(420, 800), Vector2(110, 160) * SCALE), _radial("thigh_soft_r", _p(645, 830), Vector2(80, 140) * SCALE)]).outfits.assign(["casual"])
	_layer("chain", "body", 9, Vector2i(8, 8), [
		_radial("chain", _p(452, 660), Vector2(100, 60) * SCALE), _gradient("pendant", _p(0, 664), _p(0, 690))]).outfits.assign(["casual"])
	_layer("forearm_r", "forearm_r", 12)
	var cheeks: Array = [_radial("cheek_l", _p(478, 305), Vector2(44, 44) * SCALE), _radial("cheek_r", _p(588, 285), Vector2(56, 56) * SCALE)]
	_layer("head", "head", 14, Vector2i(12, 12), cheeks)
	_layer("cheeks", "head", 15, Vector2i(8, 2), cheeks)
	for s: String in ["_l", "_r"]:
		_layer("eye" + s, "eye" + s, 16)
		_layer("iris" + s, "iris" + s, 17)
		_layer("eyelid" + s, "eyelid" + s, 18)
		_layer("eyelid_closed" + s, "eye" + s, 18)
	_layer("nose", "nose", 19)
	for id: String in ["mouth", "mouth_smile", "mouth_smirk", "mouth_happy", "mouth_laugh", "mouth_shy", "mouth_annoyed", "mouth_sleepy",
			"mouth_open", "mouth_chew", "mouth_chew_open", "mouth_kiss"]:
		_layer(id, "mouth", 19).variant_group = "mouth"
	_layer("hair_top", "head", 30, Vector2i(10, 6), [_radial("fringe", _p(565, 172), Vector2(75, 62) * SCALE)])
	_layer("hair_panel", "head", 31, Vector2i(4, 10), [
		_gradient("strand_l", _p(0, 140), _p(0, 250)), _gradient("strand_tip_l", _p(0, 235), _p(0, 345))])
	_layer("arm_l", "arm_l", 32)


func _layer(id: String, bone: String, order: int, grid := Vector2i.ONE, bindings := []) -> CharacterLayer:
	var layer := CharacterLayer.new()
	layer.id = id
	layer.texture = load(ART + id + ".png")
	layer.texture_origin = _p(_positions[id][0], _positions[id][1])
	layer.texture_scale = Vector2.ONE * SCALE
	layer.draw_order = order
	# A sombra acompanha o corpo, sem osso próprio.
	layer.base_bone = bone if bone else "body"
	layer.grid = grid
	layer.bindings.assign(bindings)
	_data.layers.append(layer)
	return layer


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


func _define_poses() -> void:
	const R := PoseLayer.Role
	_data.poses[&"back"] = _pose("back", Vector2(576, 1403), SCALE, 1.0, [
		_pose_layer("back_shadow", R.GROUND, 0, Vector2(576, 1402)),
		_pose_layer("back_body", R.BODY, 10, Vector2(560, 1403)),
		_pose_layer("back_hair", R.SWAY, 20, Vector2(546, 110), 0.7)])
	var left := _pose_layer("split_leg_l", R.LEG, 8, Vector2(752, 704), -80.0)
	left.foot = Vector2(12, 806)
	var right := _pose_layer("split_leg_r", R.LEG, 7, Vector2(958, 712), 80.0)
	right.foot = Vector2(1582, 806)
	var chain := _pose_layer("split_chain", R.SWAY, 12, Vector2(790, 625), 0.5)
	chain.standing_degrees = -24.0
	_data.poses[&"split"] = _pose("split", Vector2(800, 820), 0.95, 0.68, [
		_pose_layer("split_shadow", R.GROUND, 0, Vector2(800, 806)), right, left,
		chain,
		_pose_layer("split_body", R.BODY, 14, Vector2(870, 850)),
		_pose_layer("split_head", R.SWAY, 16, Vector2(815, 350), 1.0),
		_pose_layer("split_lids", R.LIDS, 17, Vector2(815, 350), 0.0, "split_head")])


func _pose(id: String, origin: Vector2, scale: float, zoom: float, layers: Array) -> PoseData:
	var pose := PoseData.new()
	pose.id = id
	pose.origin = origin
	pose.scale = scale
	pose.camera_zoom = zoom
	pose.layers.assign(layers)
	return pose


func _pose_layer(id: String, role: PoseLayer.Role, order: int, pivot: Vector2, degrees := 0.0, parent := "") -> PoseLayer:
	const POSES := "res://art/leticia_poses/"
	if _pose_positions.is_empty():
		_pose_positions = JSON.parse_string(FileAccess.get_file_as_string(POSES + "layers.json"))
	var layer := PoseLayer.new()
	layer.id = id
	layer.texture = load(POSES + id + ".png")
	layer.offset = Vector2(_pose_positions[id][0], _pose_positions[id][1])
	layer.role = role
	layer.draw_order = order
	layer.pivot = pivot
	layer.degrees = degrees
	layer.parent_id = parent
	return layer


func _define_items() -> void:
	var catalog := ItemCatalog.new()
	# nutrição e se é favorita
	catalog.foods.assign([
		_item("coffee", ItemData.Kind.DRINK, 5, true), _item("cheese_bread", ItemData.Kind.FOOD, 20, false),
		_item("salad", ItemData.Kind.FOOD, 25, false), _item("pasta", ItemData.Kind.FOOD, 40, false),
		_item("brigadeiro", ItemData.Kind.FOOD, 12, true), _item("water", ItemData.Kind.DRINK, 3, false)])
	catalog.kiss = _item("lips", ItemData.Kind.KISS, 0, false)
	catalog.pillow = _item("pillow", ItemData.Kind.PILLOW, 0, false)
	catalog.sponge = _item("sponge", ItemData.Kind.SPONGE, 0, false)
	catalog.shower = _item("shower", ItemData.Kind.SHOWER, 0, false)
	catalog.foods[0].energy = 6
	if ResourceSaver.save(catalog, "res://data/items/catalog.tres") != OK:
		_failed = true


func _item(id: String, kind: ItemData.Kind, nutrition: int, favorite: bool) -> ItemData:
	var item := ItemData.new()
	item.id = id
	item.kind = kind
	item.texture = load("res://art/items/%s.png" % id)
	item.nutrition = nutrition
	item.favorite = favorite
	return item


func _define_zones() -> void:
	_zone("face", "head", _p(545, 262), Vector2(92, 78), 2)
	_zone("forehead", "head", _p(503, 170), Vector2(34, 26), 4)
	_zone("cheek", "head", _p(590, 285), Vector2(44, 44), 4).press_bone = "cheek_r"
	_zone("cheek", "head", _p(474, 308), Vector2(26, 26), 4).press_bone = "cheek_l"
	_zone("hair", "head", _p(515, 90), Vector2(150, 75), 3).drag_profiles.assign(["fringe", "hair"])
	_zone("hair", "head", _p(400, 215), Vector2(66, 110), 3).drag_profiles.assign(["hair", "hair_tip"])
	_zone("hair", "head", _p(660, 285), Vector2(34, 80), 3).drag_profiles.assign(["hair", "hair_tip"])
	_zone("shoulder", "arm_l", _p(425, 385), Vector2(56, 52), 6)
	_zone("shoulder", "arm_l", _p(305, 290), Vector2(70, 70), 4)
	_zone("hand", "forearm_r", _p(648, 668), Vector2(48, 46), 7)
	_zone("hand", "forearm_r", _p(698, 600), Vector2(42, 52), 6)
	_zone("belly", "torso", _p(560, 592), Vector2(78, 34), 6)
	_zone("chest", "torso", _p(582, 462), Vector2(148, 92), 5).intimate = true
	_zone("hips", "body", _p(520, 800), Vector2(212, 200), 5).intimate = true


func _zone(id: String, bone: String, center: Vector2, radius: Vector2, priority: int) -> TouchZone:
	var zone := TouchZone.new()
	zone.id = id
	zone.bone_id = bone
	zone.center = center
	zone.radius = radius * SCALE
	zone.priority = priority
	_data.zones.append(zone)
	return zone


func _define_expressions(data: CharacterData) -> void:
	# A Letícia não tem sobrancelhas: olhos, boca e rubor fazem o trabalho.
	# boca, pálpebra, sobrancelha (altura, inclinação), rubor, riso, duração
	_expression(data, "neutral", "mouth", 0.54, 0, 0, 0.0, 0, 2)
	_expression(data, "happy", "mouth_happy", 0.34, 0, 0, 0.35, 0, 2.2)
	_expression(data, "content", "mouth_smile", 1.0, 0, 0, 0.5, 0, 2.2)
	_expression(data, "shy", "mouth_shy", 0.62, 0, 0, 1.0, 0, 2.6)
	_expression(data, "laugh", "mouth_laugh", 1.0, 0, 0, 0.55, 1.1, 1.6)
	_expression(data, "annoyed", "mouth_annoyed", 0.62, 0, 0, 0.15, 0, 2.4)
	_expression(data, "teasing", "mouth_smirk", 0.58, 0, 0, 0.6, 0, 2.6)
	_expression(data, "sleepy", "mouth_sleepy", 0.7, 0, 0, 0.1, 0, 2.6)
	_expression(data, "cheerful", "mouth_smile", 0.42, 0, 0, 0.2, 0, 2)
	# Usadas pelo código de alimentação e beijo.
	_expression(data, "eager", "mouth_open", 0.3, 0, 0, 0.25, 0, 2)
	_expression(data, "chewing", "mouth_chew", 0.5, 0, 0, 0.25, 0, 2)
	_expression(data, "chewing_open", "mouth_chew_open", 0.5, 0, 0, 0.25, 0, 2)
	_expression(data, "sipping", "mouth_chew_open", 0.72, 0, 0, 0.2, 0, 2)
	_expression(data, "asleep", "mouth_sleepy", 1.0, 0, 0, 0.1, 0, 2)
	_expression(data, "kissing", "mouth_kiss", 1.0, 0, 0, 1.0, 0, 1.8)
	data.mood_expressions = {
		MoodState.Mood.NEUTRAL: &"neutral", MoodState.Mood.HAPPY: &"cheerful",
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
	data.reactions.event_rules.assign([
		_rule("teasing", "POSE_BACK", 2, ["pose_back"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("cheerful", "POSE_FRONT", 1, ["pose_front"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("teasing", "POSE_BACK_TOUCHED", 2, ["pose_back_touched"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("content", "STRETCH", 2, ["stretch"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("sleepy", "STRETCH_TIRED", 1, ["stretch_tired"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("shy", "SPLIT_LOCKED", 1, ["split_locked"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("laugh", "SPLIT_UNLOCKED", 1, ["split_unlocked"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("content", "SPLIT_START", 2, ["split_start"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("cheerful", "SPLIT_END", 1, ["split_end"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("cheerful", "BATH_START", 2, ["bath_start"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("laugh", "BATH_SOAPED", 1, ["bath_soaped"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("happy", "BATH_DONE", 2, ["bath_done"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("sleepy", "SLEEP_START", 2, ["sleep_start"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("sleepy", "SLEEP_WOKEN", 1, ["sleep_woken"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("happy", "SLEEP_RESTED", 1, ["sleep_rested"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("cheerful", "SLEEP_NOT_TIRED", 1, ["sleep_not_tired"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("shy", "EAT_FULL", 2, ["eat_full"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("happy", "HELLO", 3, ["hello"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("happy", "FIRST_HELLO", 1, ["first_hello"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("cheerful", "NEED_HUNGER", 2, ["need_hunger"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("teasing", "NEED_HYGIENE", 1, ["need_hygiene"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("sleepy", "NEED_ENERGY", 1, ["need_energy"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("shy", "NEED_CARE", 2, ["need_care"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("teasing", "DODGE", 3, ["dodge"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("laugh", "PILLOW", 3, ["pillow_hit"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("teasing", "COUNTER", 2, ["pillow_counter"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("cheerful", "FIST_READY", 2, ["fist_ready"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("happy", "FIST_BUMP", 2, ["fist_bump"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("cheerful", "FIST_MISSED", 1, ["fist_missed"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("shy", "KISS_OFFER", 2, ["kiss_offer_cheek"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("annoyed", "KISS_ANNOYED", 1, ["kiss_cheek"], [], [MoodState.Mood.ANNOYED], 0, 100, ReactionRule.MoodEffect.CALM),
		_rule("annoyed", "KISS_ANNOYED", 1, ["kiss_forehead"], [], [MoodState.Mood.ANNOYED], 0, 100, ReactionRule.MoodEffect.CALM),
		_rule("annoyed", "KISS_ANNOYED", 1, ["kiss_hand"], [], [MoodState.Mood.ANNOYED], 0, 100, ReactionRule.MoodEffect.CALM),
		_rule("shy", "KISS_CHEEK_LOW", 2, ["kiss_cheek"], [], [], 0, 29, ReactionRule.MoodEffect.NONE),
		_rule("content", "KISS_CHEEK", 2, ["kiss_cheek"], [], [], 30, 100, ReactionRule.MoodEffect.NONE),
		_rule("content", "KISS_FOREHEAD", 2, ["kiss_forehead"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("shy", "KISS_HAND", 2, ["kiss_hand"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("kissing", "KISS_LIPS", 2, ["kiss_lips"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("laugh", "KISS_TICKLE", 1, ["kiss_tickle"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("content", "EAT_COFFEE", 2, ["eat_coffee"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("happy", "EAT_CHEESE_BREAD", 2, ["eat_cheese_bread"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("teasing", "EAT_SALAD", 2, ["eat_salad"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("happy", "EAT_PASTA", 2, ["eat_pasta"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("content", "EAT_BRIGADEIRO", 2, ["eat_brigadeiro"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
		_rule("cheerful", "EAT_WATER", 2, ["eat_water"], [], [], 0, 100, ReactionRule.MoodEffect.NONE),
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
