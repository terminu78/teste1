extends Node
## Preferências, progresso e controles. O save é JSON puro (nunca objetos),
## com versão, checksum, cópia de segurança e campos validados.

signal touch_changed

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1
const SODAS := ["D", "M", "N", "B", "?"] ## 5 refrigerantes em cada fase; todos levam ao final bom
const PHASES := 4
const SODA_TOTAL := 20
const LIVES := 3
const MAX_LIVES := 9
const MAX_BYTES := 4096
const ZOOM_REST := 0.2 ## câmera normal
const KEYS := {
	"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN],
	"jump": [KEY_SPACE, KEY_Z], "attack": [KEY_J, KEY_X], "dash": [KEY_K, KEY_C, KEY_SHIFT],
	"walk": [KEY_Q], "zoom_in": [KEY_EQUAL, KEY_KP_ADD], "zoom_out": [KEY_MINUS, KEY_KP_SUBTRACT], "zoom_rest": [KEY_0, KEY_KP_0],
	"heal": [KEY_L, KEY_E], "look": [KEY_V], "ragdoll": [KEY_R], "sleep": [KEY_F],
	"call_0": [KEY_1, KEY_KP_1], "call_1": [KEY_2, KEY_KP_2], "call_2": [KEY_3, KEY_KP_3], "call": [], "call_next": [], "pause": [KEY_ESCAPE, KEY_P], "trocar": [KEY_TAB, KEY_T], "amor": [KEY_G],
}
const PAD := {
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT, "up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
	"jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "dash": JOY_BUTTON_RIGHT_SHOULDER, "heal": JOY_BUTTON_B, "ragdoll": JOY_BUTTON_Y, "sleep": JOY_BUTTON_BACK, "call": JOY_BUTTON_LEFT_SHOULDER, "pause": JOY_BUTTON_START, "trocar": JOY_BUTTON_RIGHT_STICK, "amor": JOY_BUTTON_LEFT_SHOULDER,
}
const AXES := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0], "call_next": [JOY_AXIS_TRIGGER_LEFT, 1.0]}

const MOUSE := {"hand_l": MOUSE_BUTTON_LEFT, "hand_r": MOUSE_BUTTON_RIGHT}

var music_on := true
var sfx_on := true
var checkpoint := -1 ## -1: começo da fase
var deaths := 0
var time := 0.0
var best_time := 0.0
var dreams := 0 ## sonhos vencidos, um bit cada; vale para sempre, até em fuga nova
var lives := LIVES ## acabou, é fim de jogo
var balloons := 0 ## balões de vida já pegos nesta fuga, um bit cada
var phase := 0 ## fase atual, a partir de 0
var finished := false ## já viu o final bom: os sabores revelam o nome
var sodas := 0 ## refrigerantes achados, um bit cada (5 por fase); só o game over ou o final bom esvaziam
var given := 0 ## refris já dados para ela em casa, mesmos bits de sodas
var bond := 0 ## brincadeiras abertas, um bit por letra; vale para sempre
var love := 0 ## nível de dengo
var purse := 0 ## moedas de casa
var home := false ## já chegou em casa
var witch_sorry := false ## a bruxa pediu desculpas
var mother := false ## a sogra fez as pazes
var friends := 0 ## quem está de visita, um bit por amigo de Pantry.FRIENDS
var owned := 0 ## decoração comprada, um bit por item de Pantry.DECOR
var decor: Array[int] = [] ## item em cada lugar de Pantry.SPOTS
var wall := 0
var squash := 0.5 ## barras dos minigames: amassado e balanço, 0 a 1
var sway := 0.5
var zoom := ZOOM_REST ## 0 a 1; ver lens()
var _save_soon := false
var touch := false
var finger := Vector2.ZERO ## dedo que guia a mão, em pixels da tela


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	decor.resize(Pantry.SPOTS.size())
	touch = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	for action: String in KEYS:
		InputMap.add_action(action, 0.45)
		for key: Key in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
		if PAD.has(action):
			var pad := InputEventJoypadButton.new()
			pad.button_index = PAD[action]
			InputMap.action_add_event(action, pad)
		if AXES.has(action):
			var axis := InputEventJoypadMotion.new()
			axis.axis = AXES[action][0]
			axis.axis_value = AXES[action][1]
			InputMap.action_add_event(action, axis)
	for action: String in MOUSE:
		InputMap.add_action(action)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE[action]
		InputMap.action_add_event(action, click)
	load_save()


## Mostra botões na tela só para quem toca; teclado ou controle os esconde.
func _input(event: InputEvent) -> void:
	var now := touch
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_F11 or (event.physical_keycode == KEY_ENTER and event.alt_pressed)):
		full_screen()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		now = true
	elif event is InputEventKey or event is InputEventJoypadButton or (event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION):
		now = false
	if now != touch:
		touch = now
		touch_changed.emit()


func full_screen() -> void:
	var w := get_window()
	w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


## Corações dourados permanentes: um por sonho vencido.
func gold() -> int:
	var n := 0
	for i in 5:
		n += (dreams >> i) & 1
	return n


func soda_count() -> int:
	var n := 0
	for i in SODA_TOTAL:
		n += (sodas >> i) & 1
	return n


func has_soda(i: int, at_phase := phase) -> bool:
	return sodas >> (at_phase * SODAS.size() + i) & 1 == 1


## Letra (0 a 4) do próximo refri guardado: primeiro as que abrem brincadeira nova. -1 se acabou.
func next_can() -> int:
	var spare := -1
	for i in SODAS.size():
		if can_bit(i) >= 0:
			if bond >> i & 1 == 0:
				return i
			spare = i if spare < 0 else spare
	return spare


func can_bit(i: int) -> int:
	for f in PHASES:
		var b := f * SODAS.size() + i
		if sodas >> b & 1 and given >> b & 1 == 0:
			return b
	return -1


func give_can(i: int) -> void:
	given |= 1 << can_bit(i)
	bond |= 1 << i
	save()


## Guarda daqui a pouco, uma vez só: para barras arrastadas.
func save_soon() -> void:
	if _save_soon:
		return
	_save_soon = true
	await get_tree().create_timer(0.6, true).timeout
	_save_soon = false
	save()


func earn(n: int) -> void:
	purse = clampi(purse + n, 0, 9999)
	save()


func pay(n: int) -> bool:
	if purse < n:
		return false
	purse -= n
	save()
	return true


## Game over sem acordar: perde os refris, não o que eles já abriram.
func lose_sodas() -> void:
	sodas = 0
	given = 0


## "Fase 1: M, ?" para cada fase com refrigerante faltando.
func missing_sodas() -> PackedStringArray:
	var out := PackedStringArray()
	for f in PHASES:
		var miss := PackedStringArray()
		for i in SODAS.size():
			if not has_soda(i, f):
				miss.append(SODAS[i])
		if not miss.is_empty():
			out.append("Fase %d: %s" % [f + 1, ", ".join(miss)])
	return out


func next_phase() -> void:
	phase += 1
	checkpoint = -1
	save()


## O que a segunda chance devolve se ela acordar.
func snapshot() -> Dictionary:
	return {"phase": phase, "checkpoint": checkpoint, "deaths": deaths, "time": time, "balloons": balloons, "sodas": sodas, "given": given}


func restore(kept: Dictionary) -> void:
	for key: String in kept:
		set(key, kept[key])
	lives = 1
	save()


## Fuga nova. Os refrigerantes já achados continuam.
func new_run() -> void:
	phase = 0
	checkpoint = -1
	deaths = 0
	time = 0.0
	lives = LIVES
	balloons = 0
	save()


func finish_run() -> void:
	if best_time <= 0.0 or time < best_time:
		best_time = time
	phase = 0
	checkpoint = -1
	lives = LIVES
	balloons = 0
	save()


func save() -> void:
	var text := encode()
	var tmp := FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	if tmp == null:
		return # navegador sem armazenamento: joga normalmente, só não guarda
	tmp.store_string(text)
	tmp.close()
	# só guarda como reserva um arquivo que ainda seja válido
	if not decode(_read(SAVE_PATH)).is_empty():
		DirAccess.copy_absolute(SAVE_PATH, SAVE_PATH + ".bak")
	DirAccess.rename_absolute(SAVE_PATH + ".tmp", SAVE_PATH)


func load_save() -> void:
	var data := decode(_read(SAVE_PATH))
	if data.is_empty():
		data = decode(_read(SAVE_PATH + ".bak"))
	if data.is_empty():
		return
	music_on = data.music
	sfx_on = data.sfx
	checkpoint = data.checkpoint
	deaths = data.deaths
	time = data.time
	best_time = data.best
	dreams = data.dreams
	lives = data.lives
	balloons = data.balloons
	phase = data.phase
	sodas = data.sodas
	finished = data.finished
	given = data.given
	bond = data.bond
	love = data.love
	purse = data.purse
	home = data.home
	witch_sorry = data.witch
	mother = data.mother
	friends = data.friends
	owned = data.owned
	wall = data.wall
	decor.assign(data.decor)
	squash = data.squash
	sway = data.sway
	zoom = data.zoom


## Aproximação da câmera: de 0,8 (longe) a 1,8 (perto).
func lens() -> float:
	return lerpf(0.8, 1.8, zoom)


func zoom_by(step: float) -> void:
	zoom = clampf(zoom + step, 0.0, 1.0)
	save_soon()


func encode() -> String:
	var body := JSON.stringify({"music": music_on, "sfx": sfx_on, "checkpoint": checkpoint,
		"deaths": deaths, "time": snappedf(time, 0.01), "best": snappedf(best_time, 0.01), "dreams": dreams, "lives": lives, "balloons": balloons, "phase": phase, "cans": sodas, "finished": 1 if finished else 0,
		"given": given, "bond": bond, "love": love, "purse": purse, "home": 1 if home else 0, "witch": 1 if witch_sorry else 0, "neide": 1 if mother else 0, "phases": PHASES, "friends": friends, "owned": owned, "wall": wall, "decor": decor, "squash": snappedf(squash, 0.01), "sway": snappedf(sway, 0.01), "zoom": snappedf(zoom, 0.01)})
	return JSON.stringify({"version": SAVE_VERSION, "body": body, "sha256": body.sha256_text()})


## Devolve {} se o texto estiver corrompido, adulterado ou fora dos limites.
func decode(text: String) -> Dictionary:
	var parser := JSON.new()
	if text.is_empty() or parser.parse(text) != OK or not parser.data is Dictionary:
		return {}
	var box: Dictionary = parser.data
	if not box.get("body") is String or not box.get("version") is float or int(box.version) != SAVE_VERSION:
		return {}
	if box.get("sha256") is not String or box.body.sha256_text() != box.sha256:
		return {}
	if parser.parse(box.body) != OK or not parser.data is Dictionary:
		return {}
	var d: Dictionary = parser.data
	if not d.get("music") is bool or not d.get("sfx") is bool:
		return {}
	for key: String in ["checkpoint", "deaths", "time", "best"]:
		if not d.get(key) is float or not is_finite(d[key]):
			return {}
	# campos novos: um save antigo não os tem
	var extra := {"dreams": 0.0, "lives": float(LIVES), "balloons": 0.0, "phase": 0.0, "cans": 0.0, "sodas": 0.0, "finished": 0.0,
		"given": 0.0, "bond": 0.0, "love": 0.0, "purse": 0.0, "home": 0.0, "witch": 0.0, "neide": 0.0, "phases": 0.0, "friends": 0.0, "owned": 0.0, "wall": 0.0, "squash": 0.5, "sway": 0.5, "zoom": ZOOM_REST}
	for key: String in extra:
		var v: Variant = d.get(key, extra[key])
		if not v is float or not is_finite(v):
			return {}
		extra[key] = v
	if int(extra.phases) != PHASES: # recorde de quando o jogo tinha menos fases
		d.best = 0.0
	if not d.has("cans"): # antes eram 5 no jogo todo: D e M na fase 1, N, B e ? na fase 2
		var before := clampi(int(extra.sodas), 0, 31)
		extra.cans = float((before & 3) | (before >> 2) << 7)
	var cans := (1 << SODA_TOTAL) - 1
	var own := clampi(int(extra.owned), 0, (1 << Pantry.DECOR.size()) - 1)
	# decoração: lista curta de números; item de lugar errado ou não comprado vira vazio
	var room: Array[int] = []
	var raw: Variant = d.get("decor", [])
	if not raw is Array:
		return {}
	for i in Pantry.SPOTS.size():
		var v: Variant = raw[i] if i < raw.size() else 0.0
		if not v is float or not is_finite(v):
			return {}
		var k := clampi(int(v), 0, Pantry.DECOR.size() - 1)
		room.append(k if own >> k & 1 and Pantry.DECOR[k][3] == Pantry.SPOTS[i][2] else 0)
	# no máximo PARTY visitas, e a bruxa só depois das desculpas
	var party := 0
	var seats := Pantry.PARTY
	for i in Pantry.FRIENDS.size():
		if int(clampf(extra.friends, 0.0, 65535.0)) >> i & 1 and seats > 0 and (i != Pantry.WITCH or extra.witch > 0.0) and (i != Pantry.MOTHER or extra.neide > 0.0):
			party |= 1 << i
			seats -= 1
	return {"given": clampi(int(extra.given), 0, cans) & clampi(int(extra.cans), 0, cans), "bond": clampi(int(extra.bond), 0, 31), "love": clampi(int(extra.love), 0, 999), "purse": clampi(int(extra.purse), 0, 9999),
		"home": extra.home > 0.0, "witch": extra.witch > 0.0, "mother": extra.neide > 0.0, "friends": party, "owned": own, "wall": clampi(int(extra.wall), 0, Pantry.WALLS.size() - 1), "decor": room, "squash": clampf(extra.squash, 0.0, 1.0), "sway": clampf(extra.sway, 0.0, 1.0), "zoom": clampf(extra.zoom, 0.0, 1.0),
		"phase": clampi(int(extra.phase), 0, PHASES - 1), "sodas": clampi(int(extra.cans), 0, (1 << SODA_TOTAL) - 1), "finished": extra.finished > 0.0, "dreams": clampi(int(extra.dreams), 0, 31), "lives": clampi(int(extra.lives), 1, MAX_LIVES), "balloons": clampi(int(extra.balloons), 0, 65535), "music": d.music, "sfx": d.sfx, "checkpoint": clampi(int(d.checkpoint), -1, 99),
		"deaths": clampi(int(d.deaths), 0, 99999), "time": clampf(d.time, 0.0, 359999.0), "best": clampf(d.best, 0.0, 359999.0)}


static func clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return "" if f == null or f.get_length() > MAX_BYTES else f.get_as_text()
