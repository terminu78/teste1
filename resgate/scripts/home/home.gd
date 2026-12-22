class_name Home
extends Node2D
## A casa: papel de parede, móveis comprados, telefone, cozinha, visitas e o namorado no quarto.
## Tudo que ela faz aqui usa o mesmo botão do café (E no teclado).

signal menu_wanted(id: String, slot: int) ## fone, cozinha, porta, decorar, quarto
signal purse_changed
signal lovers_near(on: bool) ## os dois ao alcance de um abraço

const BUSY := 78.0
const HUG_REACH := 130.0

var level: Level
var guests: Array[Guest] = []
var carrying := -1
var near := {} ## ponto de interação ao alcance: {id, slot, at}
var boyfriend: AnimatedSprite2D
var buddy: Buddy ## o namorado, quando é ele que se joga
var couple: Couple ## os dois abraçados
var _love_tip := Hint.tip(0.0)
var _points: Array[Dictionary] = []
var _decor: Array[Sprite2D] = []
var _marks: Array[Sprite2D] = []
var _tray := Sprite2D.new()
var _tip := Hint.tip(0.0)


func _ready() -> void:
	z_index = 0
	for p: Array in [["porta", 1.9, 14, "SAIR"], ["fone", 4.4, 14, "TELEFONE"], ["cozinha", 26.0, 14, "COZINHA"]]:
		_points.append({"id": p[0], "slot": 0, "at": Vector2(p[1], p[2]) * Level.T, "text": p[3]})
	_thing("porta", Vector2(1.9, 14), 0.68)
	_thing("telefone", Vector2(4.4, 14), 0.6)
	_thing("fogao", Vector2(24.7, 14), 0.68)
	_thing("geladeira", Vector2(27.1, 14), 0.7)
	_thing("tapete", Vector2(7.6, 8.15), 0.8)
	for i in Pantry.SPOTS.size():
		var s: Array = Pantry.SPOTS[i]
		var at := Vector2(s[0], s[1]) * Level.T
		var piece := Sprite2D.new()
		add_child(piece)
		_decor.append(piece)
		var mark := Sprite2D.new()
		mark.texture = Sprites.item("marca")
		mark.scale = Vector2(0.55, 0.55)
		mark.position = at - Vector2(0, 0.0 if s[2] else 30.0)
		add_child(mark)
		_marks.append(mark)
		_points.append({"id": "decorar", "slot": i, "at": Vector2(at.x, 8.0 * Level.T if at.y < 8.5 * Level.T else 14.0 * Level.T), "text": "DECORAR"})
	boyfriend = Sprites.make("namorado", "livre", Vector2(120, 326))
	boyfriend.position = Vector2(8.6, 8) * Level.T
	boyfriend.z_index = 3
	add_child(boyfriend)
	level.boyfriend = boyfriend
	_points.append({"id": "quarto", "slot": 0, "at": boyfriend.position, "text": "BRINCAR"})
	_tray.scale = Vector2(0.7, 0.7)
	_tray.z_index = 7
	add_child(_tray)
	add_child(_tip)
	add_child(_love_tip)
	_love_tip.visible = false
	for i in Pantry.FRIENDS.size():
		if Game.friends >> i & 1:
			_arrive(i)
	refresh()


func _thing(item: String, at: Vector2, size: float) -> void:
	var s := Sprite2D.new()
	s.texture = Sprites.item(item)
	s.scale = Vector2(size, size)
	s.position = at * Level.T - Vector2(0, s.texture.get_height() * size * 0.5 - 3.0)
	add_child(s)


## Papel de parede, rodapé e janelas.
func _draw() -> void:
	var base := Color(Pantry.WALLS[Game.wall])
	for f: Array in [[2, 8], [9, 14]]:
		var r := Rect2(Level.T, f[0] * Level.T, (level.width - 2) * Level.T, (f[1] - f[0]) * Level.T)
		draw_rect(r, base)
		var x := r.position.x
		while x < r.end.x:
			draw_rect(Rect2(x, r.position.y, 32, r.size.y), base.lightened(0.06))
			x += 64.0
		draw_rect(Rect2(r.position.x, r.end.y - 22, r.size.x, 22), Color("fff0f6"))
		draw_rect(Rect2(r.position.x, r.end.y - 24, r.size.x, 4), Color("08070a"))
	for col in level.width: # vão da escada: a parede continua, mais escura
		if level.cell(col, 8) == "-":
			var gap := Rect2(col * Level.T, 8 * Level.T, Level.T, Level.T)
			draw_rect(gap, base.darkened(0.22))
			draw_rect(Rect2(gap.position, Vector2(32, Level.T)), base.darkened(0.17))
	for c: Vector2 in [Vector2(13, 3), Vector2(10.3, 9.7), Vector2(17.6, 9.7)]:
		var w := Rect2(c * Level.T, Vector2(150, 130))
		draw_rect(w.grow(10), Color("08070a"))
		draw_rect(w.grow(6), Color("fff0f6"))
		draw_rect(w, Color("2a1d5c"))
		draw_circle(w.position + Vector2(110, 34), 14.0, Color("fff3c4"))
		for i in 5:
			draw_rect(Rect2(w.position + Vector2(i * 30, 80 - (i * 37) % 40), Vector2(30, 50 + (i * 37) % 40)), Color("17103a"))
			draw_rect(Rect2(w.position + Vector2(i * 30 + 10, 100 - (i * 37) % 40), Vector2(7, 9)), Color("ffd35c"))
		draw_line(w.position + Vector2(75, 0), w.position + Vector2(75, 130), Color("fff0f6"), 7.0)
		draw_line(w.position + Vector2(0, 65), w.position + Vector2(150, 65), Color("fff0f6"), 7.0)


func refresh() -> void:
	queue_redraw()
	for i in Pantry.SPOTS.size():
		var s: Array = Pantry.SPOTS[i]
		var d: Array = Pantry.DECOR[Game.decor[i]]
		_marks[i].visible = d[0] == ""
		_decor[i].visible = d[0] != ""
		if d[0] == "":
			continue
		_decor[i].texture = Sprites.item(d[0])
		_decor[i].scale = Vector2.ONE * (0.8 if s[2] else 0.72)
		_decor[i].position = Vector2(s[0], s[1]) * Level.T - Vector2(0, 0.0 if s[2] else _decor[i].texture.get_height() * 0.36 - 3.0)
	_tray.visible = carrying >= 0
	if carrying >= 0:
		_tray.texture = Sprites.item(Pantry.FOODS[carrying][0])
	purse_changed.emit()


## Joga com ele ou volta para ela. Ela fica parada no lugar; ele sai de onde estava.
func swap() -> void:
	_part()
	var her := level.player
	if buddy == null:
		buddy = Buddy.new()
		buddy.level = level
		buddy.home = self
		buddy.position = boyfriend.position
		buddy.facing = -1.0
		level.add_child(buddy)
		boyfriend.visible = false
		her.benched = true
		her.hands.stop()
		level.focus = buddy
		level.floating_text("Minha vez!", buddy.global_position - Vector2(0, 190))
	else:
		boyfriend.position = buddy.position
		boyfriend.visible = true
		buddy.queue_free()
		buddy = null
		her.benched = false
		level.focus = null
		level.floating_text("Voltei.", her.global_position - Vector2(0, 150))
	level.effect("poof", (boyfriend.position if buddy == null else buddy.position) - Vector2(0, 80))
	Sfx.play("swing", 1.0)
	refresh()


## O desenho dele que está na casa: parado ou jogado.
func him() -> Node2D:
	return buddy if buddy != null else boyfriend


## Os dois no mesmo andar, em pé e perto.
func _can_hug() -> bool:
	var her := level.player
	if couple != null or carrying >= 0 or her.locked or her.dead or her.sleeping or her.rag.active or not her.is_on_floor():
		return false
	if buddy != null and (buddy.limp or not buddy.is_on_floor()):
		return false
	var d := him().global_position - her.global_position
	return absf(d.x) < HUG_REACH and absf(d.y) < 30.0


func _embrace() -> void:
	var her := level.player
	var d := him().global_position.x - her.global_position.x
	couple = Couple.new()
	couple.level = level
	couple.side = 1.0 if d >= 0.0 else -1.0
	couple.far = clampf(absf(d), Couple.GAP, HUG_REACH)
	couple.position = Vector2(clampf((him().global_position.x + her.global_position.x) / 2.0, 2.2 * Level.T, (level.width - 2.2) * Level.T), her.global_position.y)
	couple.finished.connect(_part)
	couple.kissed.connect(func() -> void:
		var order := guests.duplicate()
		order.shuffle()
		for i in order.size(): # um de cada vez, para dar tempo de ler
			order[i].react(couple.global_position, 0.25 + i * 0.4))
	her.velocity = Vector2.ZERO
	her.hands.stop()
	her.locked = true
	her.visible = false
	him().visible = false
	level.add_child(couple)


## Fim do abraço: cada um volta ao seu desenho, lado a lado.
func _part() -> void:
	if couple == null:
		return
	var her := level.player
	her.global_position.x = couple.position.x - couple.side * 34.0
	him().global_position.x = couple.position.x + couple.side * 34.0
	her.facing = couple.side
	her.visible = true
	her.locked = false
	him().visible = true
	her.reset_physics_interpolation()
	him().reset_physics_interpolation()
	couple.queue_free()
	couple = null


## Visita revidando: empurra quem se joga, sem tirar vida. Falso se errou.
func struck(area: Rect2, from: Vector2, heavy: bool) -> bool:
	var push := 1.0 if actor().global_position.x >= from.x else -1.0
	if buddy != null:
		return area.intersects(Rect2(buddy.global_position + Vector2(-26, -140), Vector2(52, 140))) and buddy.shove(push, heavy)
	return area.intersects(level.player.hurtbox()) and level.player.shove(push, heavy)


## Quem está sendo jogado agora.
func actor() -> CharacterBody2D:
	return buddy if buddy != null else level.player


func _physics_process(_delta: float) -> void:
	var her := level.player
	if her == null:
		return
	if couple != null:
		her.locked = true
		_tip.visible = false
		_love_tip.visible = false
		if Input.is_action_just_pressed("amor"):
			couple.again()
		elif Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("dash"):
			_part()
		return
	var close := _can_hug()
	lovers_near.emit(close)
	_love_tip.visible = close
	if close:
		_love_tip.text = "ABRAÇAR: " + ("botão AMOR" if Game.touch else "G")
		_love_tip.position = Vector2((him().global_position.x + her.global_position.x) / 2.0 - 150.0, her.global_position.y - 228.0)
		if Input.is_action_just_pressed("amor"):
			_embrace()
			return
	if Input.is_action_just_pressed("trocar") and not her.locked and not her.sleeping and not her.rag.active and her.is_on_floor():
		swap()
	var p := actor()
	for q in _points: # brincar: com ela, quando se joga com ele
		if q.id == "quarto":
			q.at = her.global_position if buddy != null else boyfriend.position
	_tray.position = p.global_position + Vector2(p.facing * 34.0, -96.0)
	near = {}
	if not her.locked and not her.sleeping and not (buddy != null and buddy.limp):
		near = _find(p.global_position)
	_tip.visible = not near.is_empty()
	if near.is_empty():
		return
	var at: Vector2 = near.at
	_tip.text = "%s: %s" % [near.text, "botão amarelo" if Game.touch else "E"]
	_tip.position = Vector2(at.x - 150.0, p.global_position.y - 200.0)
	if buddy != null and near.id == "servir_ele":
		near = {}
		_tip.visible = false
		return
	if Input.is_action_just_pressed("heal") and p.is_on_floor():
		use(near)


## O que está mais perto. Com comida na mão, quem tem fome vem antes dos móveis.
func _find(at: Vector2) -> Dictionary:
	var best := BUSY
	var out := {}
	if carrying >= 0:
		for g in guests:
			var d := absf(g.global_position.x - at.x)
			if d < best and absf(g.global_position.y - at.y) < 50.0:
				best = d
				out = {"id": "servir", "guest": g, "at": g.global_position, "text": "ACORDAR" if g.out else "SERVIR"}
		if not out.is_empty():
			return out
	for q in _points:
		var d := absf((q.at as Vector2).x - at.x)
		if d < best and absf((q.at as Vector2).y - at.y) < 50.0:
			best = d
			out = q
	if not out.is_empty() and out.id == "quarto" and carrying >= 0:
		return {"id": "servir_ele", "at": out.at, "text": "SERVIR"}
	return out


func use(q: Dictionary) -> void:
	match q.id:
		"servir":
			var tip := (q.guest as Guest).feed(carrying)
			carrying = -1
			Game.earn(tip)
			if tip > 0:
				level.floating_text("+%d moedas" % tip, actor().global_position - Vector2(0, 170))
			refresh()
		"servir_ele":
			carrying = -1
			level.floating_text("Casa comigo. De novo.", boyfriend.global_position - Vector2(0, 190))
			for i in 4:
				heart(level, boyfriend.global_position + Vector2(randf_range(-40, 40), -150))
			Sfx.play("heal")
			refresh()
		_:
			menu_wanted.emit(q.id, q.get("slot", 0))


func call_friend(i: int) -> void:
	if Game.friends >> i & 1:
		Game.friends &= ~(1 << i)
		for g in guests.duplicate():
			if g.who == i:
				guests.erase(g)
				g.leave()
	elif guests.size() < Pantry.PARTY:
		Game.friends |= 1 << i
		var g := _arrive(i)
		g.position.x = 2.2 * Level.T
		g._goal = randf_range(6.0, 22.0) * Level.T
		level.effect("poof", g.position - Vector2(0, 60))
		g.say(Pantry.FRIENDS[i].says[0])
	Game.save()
	music()


func _arrive(i: int) -> Guest:
	var g := Guest.new()
	g.who = i
	g.level = level
	g.home = self
	g.position = Vector2(randf_range(6.0, 23.0), 14) * Level.T
	level.add_child(g)
	guests.append(g)
	return g


## Com o DJ em casa, vira festa.
func music() -> void:
	Sfx.music("parque" if Game.friends >> Pantry.DJ & 1 else "sonho")


func cook(i: int) -> bool:
	if not Game.pay(Pantry.FOODS[i][2]):
		return false
	carrying = i
	Sfx.play("lamp", 1.4)
	refresh()
	return true


## Compra uma vez, usa para sempre.
func decorate(slot: int, item: int) -> bool:
	var d: Array = Pantry.DECOR[item]
	if item > 0 and (d[3] != Pantry.SPOTS[slot][2] or not Pantry.unlocked(item)):
		return false
	if item > 0 and Game.owned >> item & 1 == 0:
		if not Game.pay(d[2]):
			return false
		Game.owned |= 1 << item
	Game.decor[slot] = item
	Game.save()
	refresh()
	level.effect("poof", _marks[slot].global_position - Vector2(0, 30))
	Sfx.play("slam", 1.5)
	return true


static func heart(where: Node, at: Vector2) -> void:
	var h := Sprite2D.new()
	h.texture = Sprites.item("amor")
	h.scale = Vector2(0.6, 0.6)
	h.position = at
	h.z_index = 8
	where.add_child(h)
	var tw := h.create_tween().set_parallel()
	tw.tween_property(h, "position", at + Vector2(randf_range(-40, 40), randf_range(-130, -70)), 0.9)
	tw.tween_property(h, "modulate:a", 0.0, 0.5).set_delay(0.4)
	tw.chain().tween_callback(h.queue_free)
