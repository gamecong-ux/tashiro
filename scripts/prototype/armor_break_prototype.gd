class_name ArmorBreakPrototype
extends Node2D
## STEP 1 検証シーンの進行役。入力と弾の状態を扱う。

## 壁の内側。下辺は画面下端。
const PLAY_RECT := Rect2(20, 20, 920, 700)
## ここより右は調整用UI。
const PANEL_X := 960.0
const LAUNCHER_POSITION := Vector2(480, 670)
const LAUNCHER_MAX_ANGLE := 80.0
const RECOVERY_LINE_Y := 700.0
const MAX_DELTA := 0.1
const MAX_EVENTS_PER_STEP := 256

var tuning := PrototypeTuning.new()
## 飛行中の弾。
var balls: Array[BallMotion] = []
var flying: bool:
	get:
		return not balls.is_empty()
var aim_dir := Vector2.UP
## 通算の装甲衝突回数（リセットで0）。
var armor_hits := 0

var _using_ui := false

@onready var _armor: ArmorView = $Armor
@onready var _prediction_view: PredictionView = $Prediction
@onready var _effects: HitEffects = $Effects
@onready var _actors: ActorsView = $Actors
@onready var _hud: PrototypeHud = $UI/Hud


func _ready() -> void:
	_hud.setup(tuning)
	tuning.changed.connect(_apply_tuning)
	_apply_tuning()
	reset_stage()


func _process(delta: float) -> void:
	delta = minf(delta, MAX_DELTA)
	_advance_balls(tuning.ball_speed * delta)
	_effects.advance(delta)
	_armor.advance(delta)
	_update_views()


func _input(event: InputEvent) -> void:
	# 離した・動かしたことは、UIの上でも必ず受け取る。
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_using_ui = event.pressed and event.position.x >= PANEL_X
	elif event is InputEventMouseMotion and not _using_ui:
		if event.position.x < PANEL_X:
			_aim_at(event.position)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.position.x < PANEL_X:
		if event.button_index == MOUSE_BUTTON_LEFT:
			launch()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		reset_stage()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_using_ui = false


## クリック1回につき1発撃つ。飛行中の弾があっても撃てる。
func launch() -> void:
	var ball := BallMotion.new()
	ball.field = _armor.field
	ball.play_rect = PLAY_RECT
	ball.start(LAUNCHER_POSITION, aim_dir, RECOVERY_LINE_Y)
	balls.append(ball)


## 調整値は維持し、プレイ状態をすべて初期化する。
func reset_stage() -> void:
	_armor.field.reset()
	_armor.refresh()
	_armor.stop_effects()
	_effects.clear()
	armor_hits = 0
	balls.clear()
	_hud.set_ratios(_armor.field)
	_update_views()


func _apply_tuning() -> void:
	_armor.field.hardness_step = tuning.hardness_step


func _aim_at(point: Vector2) -> void:
	var limit := deg_to_rad(LAUNCHER_MAX_ANGLE)
	var to_mouse := point - LAUNCHER_POSITION
	if to_mouse.length_squared() > 1.0:
		aim_dir = Vector2.UP.rotated(clampf(Vector2.UP.angle_to(to_mouse), -limit, limit))


## 全弾を同時に進める。衝突は全弾を通じて起きる順に処理するので、破壊結果がフレームの刻みに左右されない。
func _advance_balls(distance: float) -> void:
	for i in MAX_EVENTS_PER_STEP:
		var next: BallMotion = null
		var step := distance
		for ball in balls:
			var gap := ball.gap()
			if gap < step or (next == null and gap <= step):
				next = ball
				step = gap
		for ball in balls:
			ball.move(step)
		_armor.field.pass_time(step / tuning.ball_speed)
		if next == null:
			return
		distance -= step
		_handle_event(next)


func _handle_event(ball: BallMotion) -> void:
	var event := ball.event
	match event.kind:
		BallPath.Kind.WALL:
			ball.bounce()
		BallPath.Kind.ARMOR:
			var unlocked := _hit_armor(event)
			ball.bounce()
			for other in balls:
				if other == ball:
					continue
				if unlocked:
					other.layer_unlocked()
				else:
					other.armor_changed()
		BallPath.Kind.LINE:
			balls.erase(ball)


## 戻り値は、この破壊で次の階層が解放されたか。
func _hit_armor(event: BallPath.PathEvent) -> bool:
	var broken_layer := _armor.field.open_layers - 1
	var result := _armor.field.carve(event.contact, tuning.break_radius)
	armor_hits += 1
	if result.blocked:
		_effects.block(event.contact)
		return false
	_armor.refresh()
	_armor.shake()
	_effects.burst(event.contact, tuning.break_radius, result)
	if result.unlocked:
		_armor.flash()
		_effects.break_layer(event.contact, _armor.field, broken_layer)
	_hud.set_ratios(_armor.field)
	return result.unlocked


func _update_views() -> void:
	# 飛行中も、次の弾を発射台に見せる。
	var positions := PackedVector2Array([LAUNCHER_POSITION])
	for ball in balls:
		positions.append(ball.position())
	_actors.ball_positions = positions
	_actors.launcher_position = LAUNCHER_POSITION
	_actors.aim_dir = aim_dir
	_actors.queue_redraw()
	_hud.set_status(balls.size())
	_hud.set_layer(_armor.field)
	_prediction_view.clear()
	if tuning.show_prediction:
		_prediction_view.show_path(BallPath.predict(_armor.field, PLAY_RECT, LAUNCHER_POSITION, aim_dir, RECOVERY_LINE_Y))
