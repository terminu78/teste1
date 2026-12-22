extends Node
## Preferências, progresso e controles. O save é JSON puro (nunca objetos),
## com versão, checksum, cópia de segurança e campos validados.

signal touch_changed

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1
const SODAS := ["D", "M", "N", "B", "?"] ## os 5 refrigerantes do final bom
const LIVES := 3
const MAX_LIVES := 9
const MAX_BYTES := 4096
const KEYS := {
	"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN],
	"jump": [KEY_SPACE, KEY_Z], "attack": [KEY_J, KEY_X], "dash": [KEY_K, KEY_C, KEY_SHIFT],
	"walk": [KEY_Q],
	"heal": [KEY_L, KEY_E], "look": [KEY_V], "ragdoll": [KEY_R], "sleep": [KEY_F], "pause": [KEY_ESCAPE, KEY_P],
}
const PAD := {
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT, "up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
	"jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X, "dash": JOY_BUTTON_RIGHT_SHOULDER, "heal": JOY_BUTTON_B, "ragdoll": JOY_BUTTON_Y, "sleep": JOY_BUTTON_BACK, "pause": JOY_BUTTON_START,
}
const AXES := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "up": [JOY_AXIS_LEFT_Y, -1.0], "down": [JOY_AXIS_LEFT_Y, 1.0]}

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
var sodas := 0 ## refrigerantes achados, um bit cada; só o game over ou o final bom esvaziam
var touch := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	if event is InputEventScreenTouch:
		now = true
	elif event is InputEventKey or event is InputEventJoypadButton or (event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION):
		now = false
	if now != touch:
		touch = now
		touch_changed.emit()


## Corações dourados permanentes: um por sonho vencido.
func gold() -> int:
	var n := 0
	for i in 5:
		n += (dreams >> i) & 1
	return n


func soda_count() -> int:
	var n := 0
	for i in SODAS.size():
		n += (sodas >> i) & 1
	return n


func next_phase() -> void:
	phase += 1
	checkpoint = -1
	save()


## O que a segunda chance devolve se ela acordar.
func snapshot() -> Dictionary:
	return {"phase": phase, "checkpoint": checkpoint, "deaths": deaths, "time": time, "balloons": balloons, "sodas": sodas}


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


func encode() -> String:
	var body := JSON.stringify({"music": music_on, "sfx": sfx_on, "checkpoint": checkpoint,
		"deaths": deaths, "time": snappedf(time, 0.01), "best": snappedf(best_time, 0.01), "dreams": dreams, "lives": lives, "balloons": balloons, "phase": phase, "sodas": sodas})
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
	var extra := {"dreams": 0.0, "lives": float(LIVES), "balloons": 0.0, "phase": 0.0, "sodas": 0.0}
	if not d.has("phase"): # recorde de quando o jogo só tinha uma fase
		d.best = 0.0
	for key: String in extra:
		var v: Variant = d.get(key, extra[key])
		if not v is float or not is_finite(v):
			return {}
		extra[key] = v
	return {"phase": clampi(int(extra.phase), 0, 1), "sodas": clampi(int(extra.sodas), 0, 31), "dreams": clampi(int(extra.dreams), 0, 31), "lives": clampi(int(extra.lives), 1, MAX_LIVES), "balloons": clampi(int(extra.balloons), 0, 255), "music": d.music, "sfx": d.sfx, "checkpoint": clampi(int(d.checkpoint), -1, 99),
		"deaths": clampi(int(d.deaths), 0, 99999), "time": clampf(d.time, 0.0, 359999.0), "best": clampf(d.best, 0.0, 359999.0)}


static func clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return "" if f == null or f.get_length() > MAX_BYTES else f.get_as_text()
