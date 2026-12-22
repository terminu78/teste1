class_name GameSession
extends Node
## Liga cuidados, humor e save. Grava ao pausar, ao sair e de tempos em tempos.

const AUTOSAVE := 30.0
const HINT_MIN := 40.0
const HINT_MAX := 80.0
const LOW := 30.0
const SLEEPY_BELOW := 20.0
const HAPPY_ABOVE := 75.0
const GESTURE_CARE: Dictionary[GestureRecognizer.Gesture, float] = {
	GestureRecognizer.Gesture.TAP: 1.0,
	GestureRecognizer.Gesture.LONG_PRESS: 2.0,
	GestureRecognizer.Gesture.STROKE: 3.0,
}
const KISS_CARE := 6.0
const PLAY_CARE := 4.0

@export var needs: NeedsSystem
@export var mood: MoodState
@export var touch: TouchSystem
@export var feed: FeedController
@export var kiss: KissController
@export var pillow: PillowController
@export var fist: FistBump
@export var bath: BathController
@export var sleep: SleepController
@export var tray: ItemTray
@export var poses: PoseController
@export var agility: AgilitySystem
@export var reactions: ReactionSystem

## Reservado para a loja (etapa 5).
var coins := 0
var _autosave := AUTOSAVE
var _hint := HINT_MIN
var _needs_mood := MoodState.Mood.NEUTRAL


func _ready() -> void:
	needs.changed.connect(func(_need: int, _value: float) -> void: _update_mood())
	touch.gesture_made.connect(_on_gesture)
	feed.eaten.connect(_on_eaten)
	kiss.kissed.connect(func(_place: StringName) -> void: needs.add(NeedsSystem.Need.CARE, KISS_CARE))
	fist.bumped.connect(func() -> void: needs.add(NeedsSystem.Need.CARE, PLAY_CARE))
	pillow.countered.connect(func() -> void: needs.add(NeedsSystem.Need.CARE, PLAY_CARE))
	bath.finished.connect(save)
	reactions.dodged.connect(func(_direction: Vector2) -> void: agility.add(AgilitySystem.DODGE))
	pillow.countered.connect(func() -> void: agility.add(AgilitySystem.PILLOW))
	poses.stretched.connect(save)
	tray.bath_pressed.connect(_toggle_bath)
	tray.sleep_pressed.connect(_toggle_sleep)
	_load.call_deferred()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST:
			save()
		NOTIFICATION_APPLICATION_RESUMED:
			_resume()


func save() -> void:
	if not is_node_ready() or _saved_at < 0:
		return
	_saved_at = int(Time.get_unix_time_from_system())
	var error := SaveManager.save_game({
		"saved_at": _saved_at,
		"needs": {
			"hunger": needs.value(NeedsSystem.Need.HUNGER), "hygiene": needs.value(NeedsSystem.Need.HYGIENE),
			"energy": needs.value(NeedsSystem.Need.ENERGY), "care": needs.value(NeedsSystem.Need.CARE),
		},
		"affection": mood.affection,
		"agility": agility.value,
		"coins": coins,
		"sleeping": needs.sleeping,
	})
	if error != OK:
		push_warning("Não foi possível salvar: %s" % error_string(error))


## -1 até o save ser carregado, para nunca gravar por cima dele antes disso.
var _saved_at := -1


func _load() -> void:
	var data := SaveManager.load_game()
	for need: NeedsSystem.Need in NeedsSystem.Need.values():
		needs.set_value(need, data.needs[String(NeedsSystem.KEYS[need])])
	mood.affection = data.affection
	coins = data.coins
	agility.restore(data.agility)
	_saved_at = data.saved_at
	if data.sleeping:
		sleep.start(false)
	_resume()
	_update_mood()
	if _saved_at == 0:
		reactions.trigger(&"first_hello")
	elif not sleep.active:
		reactions.trigger(&"hello")


func _resume() -> void:
	if _saved_at < 0:
		return
	var now := int(Time.get_unix_time_from_system())
	needs.advance(SaveManager.offline_seconds(_saved_at, now))
	_saved_at = now if _saved_at > 0 else 0


func _process(delta: float) -> void:
	_autosave -= delta
	if _autosave <= 0.0:
		_autosave = AUTOSAVE
		save()
	_hint -= delta
	if _hint <= 0.0:
		_hint = randf_range(HINT_MIN, HINT_MAX)
		var lowest := needs.lowest()
		if needs.value(lowest) < LOW and not _is_busy():
			reactions.trigger(StringName("need_" + NeedsSystem.KEYS[lowest]))


func _is_busy() -> bool:
	return poses.is_busy() or bath.active or sleep.active or feed.state != FeedController.State.IDLE \
		or pillow.is_countering() or fist.is_waiting()


func _toggle_bath() -> void:
	if bath.active:
		bath.stop()
		save()
	elif not _is_busy():
		bath.start()


func _toggle_sleep() -> void:
	if sleep.active:
		sleep.stop()
	elif not _is_busy():
		sleep.start()
	save()


func _on_gesture(_zone: TouchZone, gesture: GestureRecognizer.Gesture, _point: Vector2) -> void:
	if mood.current() != MoodState.Mood.ANNOYED:
		needs.add(NeedsSystem.Need.CARE, GESTURE_CARE.get(gesture, 0.0))


func _on_eaten(item: ItemData) -> void:
	needs.add(NeedsSystem.Need.HUNGER, item.nutrition)
	needs.add(NeedsSystem.Need.ENERGY, item.energy)
	save()


func _update_mood() -> void:
	var next := MoodState.Mood.NEUTRAL
	if needs.value(NeedsSystem.Need.ENERGY) < SLEEPY_BELOW:
		next = MoodState.Mood.SLEEPY
	elif needs.value(needs.lowest()) > HAPPY_ABOVE:
		next = MoodState.Mood.HAPPY
	if next != _needs_mood:
		_needs_mood = next
		mood.base_mood = next
