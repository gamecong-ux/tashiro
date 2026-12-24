class_name ArmorBreakPrototype
extends Node2D
## STEP 1 検証シーンの進行役。入力・弾の状態・モード切り替えを扱う。

enum Mode { BAR, LAUNCHER }

## 壁の内側。下辺は画面下端。
const PLAY_RECT := Rect2(20, 20, 920, 700)
## ここより右は調整用UI。
const PANEL_X := 960.0
const BAR_TOP := 650.0
const BAR_HEIGHT := 14.0
## 弾がバーに触れるときの中心の高さ。
const BAR_LINE_Y := BAR_TOP - BallPath.BALL_RADIUS
const LAUNCHER_POSITION := Vector2(480, 670)
const LAUNCHER_MAX_ANGLE := 80.0
const RECOVERY_LINE_Y := 700.0
const FALL_LINE_Y := 720.0 + BallPath.BALL_RADIUS
## 落下地点の予測で先読みする装甲衝突の回数。
const PREDICTED_ARMOR_HITS := 6
const MAX_DELTA := 0.1
const MAX_EVENTS_PER_FRAME := 64

var tuning := PrototypeTuning.new()
var mode := Mode.BAR
var flying := false
var bar_x := 480.0
var aim_dir := Vector2.UP
var ball_position := Vector2.ZERO
## 通算の装甲衝突回数（リセットで0）。
var armor_hits := 0

var _motion := BallMotion.new()
var _boost_held := false
var _using_ui := false
var _mouse_x := 480.0
## 弾がバーの線を通過し、もう取れない状態。
var _missed := false
var _flight_prediction: BallPath.Prediction
## _flight_prediction.points のうち、弾が次に到達する点の番号。
var _flight_index := 1

@onready var _armor: ArmorView = $Armor
@onready var _prediction_view: PredictionView = $Prediction
@onready var _effects: HitEffects = $Effects
@onready var _actors: ActorsView = $Actors
@onready var _hud: PrototypeHud = $UI/Hud


func _ready() -> void:
	_motion.field = _armor.field
	_motion.play_rect = PLAY_RECT
	_hud.setup(tuning)
	tuning.changed.connect(_on_tuning_changed)
	reset_stage()


func _process(delta: float) -> void:
	delta = minf(delta, MAX_DELTA)
	_move_bar()
	# 倍速は弾と演出の時間だけを速める。バーと照準はマウスに直結したまま。
	var scaled := delta * game_speed()
	if flying:
		_advance_ball(tuning.ball_speed * scaled)
	if not flying:
		ball_position = _ready_position()
	_effects.advance(scaled)
	_armor.advance(scaled)
	_update_views()


func _input(event: InputEvent) -> void:
	# 離した・動かしたことは、UIの上でも必ず受け取る。
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_using_ui = event.pressed and event.position.x >= PANEL_X
		elif event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
			_boost_held = false
	elif event is InputEventMouseMotion and not _using_ui:
		_mouse_x = event.position.x
		if event.position.x < PANEL_X:
			_aim_at(event.position)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.position.x < PANEL_X:
		if event.button_index == MOUSE_BUTTON_LEFT:
			launch()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_boost_held = true
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1, KEY_KP_1:
				set_mode(Mode.BAR)
			KEY_2, KEY_KP_2:
				set_mode(Mode.LAUNCHER)
			KEY_R:
				reset_stage()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_boost_held = false
		_using_ui = false


func game_speed() -> float:
	var boosting := mode == Mode.BAR and tuning.boost_enabled and _boost_held
	return tuning.boost_scale if boosting else 1.0


## 発射待ちのときだけ1発撃つ。飛行中は何もしない。
func launch() -> void:
	if flying:
		return
	_move_bar()
	flying = true
	_missed = false
	if mode == Mode.BAR:
		_motion.start(_ready_position(), Vector2.UP, BAR_LINE_Y)
	else:
		_motion.start(_ready_position(), aim_dir, RECOVERY_LINE_Y)
	ball_position = _motion.position()
	_refresh_flight_prediction()


## 装甲と調整値は維持し、弾だけ回収する。
func set_mode(new_mode: Mode) -> void:
	mode = new_mode
	_recall_ball()


## モードと調整値は維持し、プレイ状態をすべて初期化する。
func reset_stage() -> void:
	_armor.field.reset()
	_armor.refresh()
	_armor.stop_shake()
	_effects.clear()
	armor_hits = 0
	_recall_ball()
	_hud.set_ratios(_armor.field)


func _recall_ball() -> void:
	flying = false
	_missed = false
	_boost_held = false
	_flight_prediction = null
	ball_position = _ready_position()
	_update_views()


func _ready_position() -> Vector2:
	return Vector2(bar_x, BAR_LINE_Y) if mode == Mode.BAR else LAUNCHER_POSITION


func _move_bar() -> void:
	var half := tuning.bar_width * 0.5
	bar_x = clampf(_mouse_x, PLAY_RECT.position.x + half, PLAY_RECT.end.x - half)


func _aim_at(point: Vector2) -> void:
	var limit := deg_to_rad(LAUNCHER_MAX_ANGLE)
	var to_mouse := point - LAUNCHER_POSITION
	if to_mouse.length_squared() > 1.0:
		aim_dir = Vector2.UP.rotated(clampf(Vector2.UP.angle_to(to_mouse), -limit, limit))


func _advance_ball(distance: float) -> void:
	for i in MAX_EVENTS_PER_FRAME:
		distance = _motion.advance(distance)
		if distance < 0.0:
			break
		_handle_event(_motion.event)
		if not flying:
			return
	ball_position = _motion.position()


func _handle_event(event: BallPath.PathEvent) -> void:
	match event.kind:
		BallPath.Kind.WALL:
			_motion.bounce()
			_flight_index += 1
		BallPath.Kind.ARMOR:
			_hit_armor(event)
			_motion.bounce()
			_refresh_flight_prediction()
		BallPath.Kind.LINE:
			_reach_line(event)


func _hit_armor(event: BallPath.PathEvent) -> void:
	var result := _armor.field.carve(event.contact, tuning.break_radius)
	armor_hits += 1
	_armor.refresh()
	_armor.shake()
	_effects.burst(event.contact, tuning.break_radius, result)
	_hud.set_ratios(_armor.field)


func _reach_line(event: BallPath.PathEvent) -> void:
	if mode == Mode.LAUNCHER or _missed:
		flying = false
		_flight_prediction = null
	elif BallPath.bar_catches(event.position.x, bar_x, tuning.bar_width):
		var dir := BallPath.bar_direction(event.position.x, bar_x, tuning.bar_width, tuning.max_angle)
		_motion.start(event.position, dir, BAR_LINE_Y)
		_refresh_flight_prediction()
	else:
		_missed = true
		_flight_prediction = null
		_motion.start(event.position, _motion.dir, FALL_LINE_Y)


func _on_tuning_changed() -> void:
	_refresh_flight_prediction()


## 飛行中の軌道は次に装甲・バーへ当たるまで変わらないので、変化したときだけ計算する。
func _refresh_flight_prediction() -> void:
	_flight_prediction = null
	_flight_index = 1
	if flying and not _missed and mode == Mode.BAR and tuning.show_prediction:
		_flight_prediction = BallPath.predict(_armor.field, PLAY_RECT, _motion.origin, _motion.dir,
				BAR_LINE_Y, PREDICTED_ARMOR_HITS, tuning.break_radius)


func _update_views() -> void:
	_actors.ball_position = ball_position
	_actors.show_bar = mode == Mode.BAR
	_actors.bar_rect = Rect2(bar_x - tuning.bar_width * 0.5, BAR_TOP, tuning.bar_width, BAR_HEIGHT)
	_actors.launcher_position = LAUNCHER_POSITION
	_actors.aim_dir = aim_dir
	_actors.boosting = flying and game_speed() > 1.0
	_actors.queue_redraw()
	_hud.set_status(mode == Mode.LAUNCHER, flying, game_speed())
	_draw_prediction()


func _draw_prediction() -> void:
	_prediction_view.clear()
	if not tuning.show_prediction:
		return
	if not flying:
		var dir := Vector2.UP if mode == Mode.BAR else aim_dir
		var line_y := BAR_LINE_Y if mode == Mode.BAR else RECOVERY_LINE_Y
		_show_path(_predict_to_armor(_armor.field, _ready_position(), dir, line_y), PredictionView.PATH_COLOR)
		return
	if _flight_prediction == null:
		return
	_show_path(_remaining_flight(), PredictionView.PATH_COLOR)
	if not _flight_prediction.reaches_line:
		return
	var landing := _flight_prediction.points[-1]
	var caught := BallPath.bar_catches(landing.x, bar_x, tuning.bar_width)
	_prediction_view.set_landing(landing, caught)
	if caught:
		var dir := BallPath.bar_direction(landing.x, bar_x, tuning.bar_width, tuning.max_angle)
		_show_path(_predict_to_armor(_flight_prediction.field, landing, dir, BAR_LINE_Y), PredictionView.BAR_COLOR)


func _predict_to_armor(field: ArmorField, origin: Vector2, dir: Vector2, line_y: float) -> BallPath.Prediction:
	return BallPath.predict(field, PLAY_RECT, origin, dir, line_y, 0, tuning.break_radius)


## 予測のうち、弾がまだ通っていない部分。
func _remaining_flight() -> BallPath.Prediction:
	var rest := BallPath.Prediction.new()
	var next := _flight_index
	rest.points.append(_motion.position())
	rest.points.append_array(_flight_prediction.points.slice(next))
	if _flight_prediction.armor_index >= next:
		rest.armor_index = _flight_prediction.armor_index - next + 1
	rest.out_dir = _flight_prediction.out_dir
	return rest


func _show_path(path: BallPath.Prediction, color: Color) -> void:
	_prediction_view.add_path(path.points, path.armor_index, path.out_dir, color)
