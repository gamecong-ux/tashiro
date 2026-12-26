extends "res://tests/test_case.gd"
## 実際のシーンへ入力イベントを送り、操作と状態管理を確かめる。

const SCENE := "res://scenes/prototype/armor_break_prototype.tscn"

var game: ArmorBreakPrototype


func _new_game() -> void:
	if game:
		game.free()
	game = (load(SCENE) as PackedScene).instantiate()
	root.add_child(game)
	# 時間はテスト側で進める。
	game.set_process(false)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	await process_frame


func _step(count := 1, delta := 1.0 / 60.0) -> void:
	for i in count:
		game._process(delta)


func _send(event: InputEvent) -> void:
	# ヘッドレスの仮想ウィンドウは大きさが異なるため、画面座標のまま直接渡す。
	root.push_input(event, true)


func _move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	_send(event)


func _button(index: MouseButton, pressed: bool, point := Vector2(480, 600)) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	event.position = point
	event.global_position = point
	_send(event)


func _click(point := Vector2(480, 600)) -> void:
	_button(MOUSE_BUTTON_LEFT, true, point)
	_button(MOUSE_BUTTON_LEFT, false, point)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		_send(event)


func _field() -> ArmorField:
	return game.get_node("Armor").field


func _until(condition: Callable, limit := 3000) -> bool:
	for i in limit:
		if condition.call():
			return true
		_step()
	return false


func test_starts_waiting() -> void:
	await _new_game()
	check(not game.flying and _field().hardness() == 1, "起動時は発射待ち")
	_key(KEY_1)
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_RIGHT, false)
	check(not game.flying, "廃止した操作に反応しない")


func test_hardness_setting() -> void:
	await _new_game()
	_field().unlock_next()
	check(_field().hardness() == 2, "初期値では Layer 2 は2発")
	game.tuning.set_value("hardness_step", 3.0)
	check(_field().hardness() == 4, "設定が反映される")
	_key(KEY_R)
	check(_field().hardness() == 1 and _field().hardness_step == 3, "リセットしても設定は維持")


## 装甲と天井の間は弾が通れる広さが要る。狭いと、解放時に抜け出した弾が触れたまま折り返して体をすり抜ける。
func test_ball_fits_above_armor() -> void:
	await _new_game()
	var y := PLAY_RECT.position.y + BallPath.BALL_RADIUS
	for layer in ArmorField.LAYER_COUNT:
		for x in range(30, 930, 2):
			check(not _field().overlaps_ball(Vector2(x, y)), "天井との隙間が狭い x=%d" % x)
		_field().unlock_next()


func test_hold_fires_only_once() -> void:
	await _new_game()
	_move(Vector2(480, 100))
	_button(MOUSE_BUTTON_LEFT, true)
	check(game.balls.size() == 1, "押した瞬間に1発")
	for i in 90:
		_move(Vector2(480 + i, 100))
		_step()
		check(game.balls.size() <= 1, "長押しで追加の弾が出た")
	_until(func() -> bool: return not game.flying)
	_step(60)
	check(not game.flying, "押したままでも、戻った後に撃ち直さない")
	_button(MOUSE_BUTTON_LEFT, false)
	_step(5)
	check(not game.flying, "離しても発射しない")


func test_each_click_fires() -> void:
	await _new_game()
	game.tuning.set_value("ball_speed", 200.0)
	# 装甲に当たらない横の方向へ撃つ。
	_move(Vector2(150, 500))
	for i in 5:
		_click()
		check(game.balls.size() == i + 1, "クリックごとに1発")
		_step(3)
	for i in range(1, 5):
		check_near(game.balls[i - 1].position().distance_to(game.balls[i].position()), 10.0, 0.01, "先の弾は撃ち直されない")
	_key(KEY_R)
	check(game.balls.is_empty(), "リセットで全弾を回収")


func test_rapid_fire_shares_armor() -> void:
	for radius: float in [15.0, 40.0, 120.0]:
		await _new_game()
		seed(int(radius))
		game.tuning.set_value("break_radius", radius)
		_move(Vector2(480, 300))
		var most := 0
		# 階層の解放時に装甲の中にいた弾。抜けるまで重なりを許す。
		var escaping := {}
		var open := 1
		for i in 900:
			if i % 20 == 0:
				_move(Vector2(randf_range(150, 810), randf_range(60, 600)))
			if i % 4 == 0:
				_click()
			_step()
			most = maxi(most, game.balls.size())
			if _field().open_layers != open:
				open = _field().open_layers
				for ball in game.balls:
					escaping[ball] = true
			for ball in game.balls:
				if escaping.has(ball) and overlap_depth(_field(), ball.position()) <= 0.0:
					escaping.erase(ball)
				check(escaping.has(ball) or overlap_depth(_field(), ball.position()) < 3.0, "弾が装甲に埋まった")
				var fresh := BallPath.next_event(_field(), PLAY_RECT, ball.origin, ball.dir, ball.line_y)
				check(is_equal_approx(fresh.distance, ball.event.distance) and fresh.kind == ball.event.kind, "消えた装甲へ当たる予定が残った")
		check(_until(func() -> bool: return not game.flying, 6000), "全弾が戻る")
		print("  半径%d: 同時 最大%d発, 命中%d, 階層%d, 破壊率%d%%" % [radius, most, game.armor_hits, open, _field().total_ratio() * 100])
		if radius >= 40.0:
			check(open >= 2, "撃ち続ければ次の階層へ進める")


func test_rapid_fire_independent_of_frame_rate() -> void:
	var masks: Array[PackedByteArray] = []
	var hits: Array[int] = []
	for fps: int in [30, 60, 240]:
		await _new_game()
		_move(Vector2(520, 300))
		# 0.1秒ごとにクリックする。
		for i in 30:
			_click()
			_step(fps / 10, 1.0 / fps)
		masks.append(_field().mask.duplicate())
		hits.append(game.armor_hits)
	check(hits[0] > 10 and masks[0] == masks[1] and masks[1] == masks[2], "フレームレートで破壊結果が変わった: %s" % [hits])


func test_aim_and_recover() -> void:
	await _new_game()
	_move(Vector2(700, 400))
	var expected := (Vector2(700, 400) - ArmorBreakPrototype.LAUNCHER_POSITION).normalized()
	check(game.aim_dir.is_equal_approx(expected), "カーソル方向へ照準")
	_click(Vector2(700, 400))
	_step()
	check((game.balls[-1].position() - ArmorBreakPrototype.LAUNCHER_POSITION).normalized().is_equal_approx(expected), "照準どおりに発射")
	check(_until(func() -> bool: return not game.flying), "自動回収")
	check(_field().total_ratio() > 0.0, "回収後も破壊は維持")
	_click(Vector2(700, 400))
	check(game.flying, "再発射できる")
	_move(Vector2(480, 719))
	check(absf(rad_to_deg(Vector2.UP.angle_to(game.aim_dir))) <= 80.01, "真下や真横は狙えない")


func test_reset_repeatedly() -> void:
	await _new_game()
	var fresh := _field().mask.duplicate()
	game.tuning.set_value("break_radius", 77.0)
	for i in 30:
		_click()
		_until(func() -> bool: return game.armor_hits > 0)
		for j in i % 4 + 1:
			_key(KEY_R)
		check(_field().mask == fresh and _field().total_ratio() == 0.0, "装甲が初期化されない")
		check(not game.flying and game.armor_hits == 0, "弾が初期化されない")
		check(game.get_node("Effects").is_empty() and game.get_node("Armor").position == Vector2(335, 40), "演出が残った")
	check(game.tuning.break_radius == 77.0, "調整値は維持")


func test_ui_does_not_trigger_game() -> void:
	await _new_game()
	var slider: HSlider = game.find_child("Slider_ball_speed", true, false)
	var rect := slider.get_global_rect()
	check(rect.position.x >= 960.0 and rect.end.x <= 1280.0, "UIは右側の領域に収まる")
	_move(Vector2(400, 600))
	_step()
	var aim := game.aim_dir
	_button(MOUSE_BUTTON_LEFT, true, rect.position + rect.size * Vector2(0.9, 0.5))
	_move(rect.position + rect.size * Vector2(0.8, 0.5))
	check(game.tuning.ball_speed > 900.0, "スライダーで弾速が変わる: %f" % game.tuning.ball_speed)
	_move(Vector2(500, 400))
	_step()
	check(game.aim_dir == aim, "スライダー操作中は照準が動かない")
	_button(MOUSE_BUTTON_LEFT, false, Vector2(500, 400))
	check(not game.flying, "UI操作で発射された")
	_click((game.find_child("Toggle_show_prediction", true, false) as Control).get_global_rect().get_center())
	check(not game.tuning.show_prediction, "チェックボックスが効く")
	_click((game.find_child("RestoreDefaults", true, false) as Control).get_global_rect().get_center())
	for key: String in PrototypeTuning.DEFAULTS:
		check(game.tuning.get(key) == PrototypeTuning.DEFAULTS[key], "%s が初期値に戻らない" % key)
	check(not game.flying, "UIのボタンで発射された")
	var hud: Control = game.get_node("UI/Hud")
	check(hud.get_combined_minimum_size().y <= 720.0, "UIが画面に収まる: %f" % hud.get_combined_minimum_size().y)


func test_displayed_prediction_matches_flight() -> void:
	await _new_game()
	seed(11)
	for shot in 60:
		_move(Vector2(randf_range(100, 860), randf_range(60, 600)))
		_step()
		var path: BallPath.Prediction = game.get_node("Prediction")._path
		var hits := game.armor_hits
		_click()
		var ball := game.balls[0]
		var last := Vector2.ZERO
		while game.flying and game.armor_hits == hits:
			last = ball.event.position
			_step()
		check(last == path.points[-1], "予測した地点に来ない")
		check(path.hits_armor == (game.armor_hits > hits), "予測と命中の有無が違う")
		check(_until(func() -> bool: return not game.flying), "弾が戻る")


func test_layer_break_effect_and_invincible_time() -> void:
	await _new_game()
	game.tuning.set_value("break_radius", 120.0)
	seed(2)
	for i in 3000:
		if i % 6 == 0:
			_move(Vector2(randf_range(250, 710), randf_range(60, 600)))
			_click()
		_step()
		if _field().open_layers == 2:
			break
	check(_field().open_layers == 2 and _field().invincible_left > 0.9, "解放直後から無敵")
	check(not game.get_node("Effects")._waves.is_empty() and game.get_node("Armor")._flash_left > 0.0, "階層破壊の演出が出る")
	var mask := _field().mask.duplicate()
	var hits := game.armor_hits
	while _field().invincible_left > 1.0 / 60.0:
		_click()
		_step()
		check(_field().mask == mask, "無敵時間中に壊れた")
	check(game.armor_hits > hits, "無敵時間中も弾は当たって跳ね返る")
	check(_until(func() -> bool:
		_click()
		return _field().layer_ratio(1) > 0.0, 600), "無敵が切れると壊れる")
	_key(KEY_R)
	check(_field().invincible_left == 0.0 and game.get_node("Effects").is_empty() and game.get_node("Armor")._flash_left == 0.0, "リセットで演出と無敵が消える")


func test_play_after_everything_destroyed() -> void:
	await _new_game()
	game.tuning.set_value("hardness_step", 0.0)
	for i in ArmorField.LAYER_COUNT:
		_field().carve(Vector2(480, 280), 1000.0)
		_field().pass_time(ArmorField.INVINCIBLE_TIME)
	_move(Vector2(480, 600))
	_step()
	_click()
	check(_until(func() -> bool: return game.balls[-1].dir.y > 0.0) and game.armor_hits == 0, "全破壊後は天井まで通過")
	_step(300)
	check(game.is_inside_tree(), "自動終了しない")
	_key(KEY_R)
	check(_field().open_layers == 1, "Rで階層も最初に戻る")
	check(_field().total_ratio() == 0.0, "Rで再試行できる")
	check(Engine.time_scale == 1.0 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "時間倍率とマウスは通常")
	game.free()
	game = null
