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


func test_starts_in_mode_a_waiting() -> void:
	await _new_game()
	check(game.mode == ArmorBreakPrototype.Mode.BAR and not game.flying, "モードAの発射待ち")
	_move(Vector2(300, 500))
	_step()
	check(game.bar_x == 300.0 and game.ball_position == Vector2(300, 642), "バーと弾がマウスに追従")
	_move(Vector2(2, 500))
	_step()
	check(game.bar_x == 100.0, "バーは壁を越えない")


func test_mode_a_full_cycle() -> void:
	await _new_game()
	_move(Vector2(480, 600))
	_step()
	_click()
	check(game.flying, "左クリックで発射")
	check(_until(func() -> bool: return game.armor_hits == 1), "装甲に当たる")
	check(_field().bits_at(Vector2(480, 470)) == 6, "着弾点の Layer 1 だけが壊れる")
	_move(Vector2(100, 600))
	check(_until(func() -> bool: return not game.flying), "落下後に回収")
	check(game.ball_position == Vector2(game.bar_x, 642), "バー上へ戻る")
	check(_field().total_ratio() > 0.0, "ミスしても破壊は維持")


func test_bar_returns_ball_by_contact_position() -> void:
	for offset: float in [-60.0, 0.0, 60.0]:
		await _new_game()
		_move(Vector2(480, 600))
		_step()
		_click()
		_until(func() -> bool: return game.armor_hits == 1)
		_move(Vector2(480 - offset, 600))
		check(_until(func() -> bool: return game._motion.dir.y < 0.0), "バーで跳ね返る")
		var angle := rad_to_deg(Vector2.UP.angle_to(game._motion.dir))
		check_near(angle, offset / 80.0 * 70.0, 1.0, "実シーンの反射角")


func test_clicks_do_not_duplicate_ball() -> void:
	for key: Key in [KEY_1, KEY_2]:
		await _new_game()
		_key(key)
		_move(Vector2(480, 400))
		_click()
		_step(5)
		var position := game.ball_position
		for i in 20:
			_click()
		check(game.ball_position == position, "連打で弾が撃ち直された")
		_step()
		check_near(game.ball_position.distance_to(position), 500.0 / 60.0, 0.01, "連打で速度が変わった")


func test_mode_b_aim_and_recover() -> void:
	await _new_game()
	_key(KEY_2)
	_move(Vector2(700, 400))
	var expected := (Vector2(700, 400) - ArmorBreakPrototype.LAUNCHER_POSITION).normalized()
	check(game.aim_dir.is_equal_approx(expected), "カーソル方向へ照準")
	_click(Vector2(700, 400))
	_step()
	check((game.ball_position - ArmorBreakPrototype.LAUNCHER_POSITION).normalized().is_equal_approx(expected), "照準どおりに発射")
	check(_until(func() -> bool: return not game.flying), "自動回収")
	check(game.ball_position == ArmorBreakPrototype.LAUNCHER_POSITION and _field().total_ratio() > 0.0, "発射台へ戻り破壊は維持")
	_click(Vector2(700, 400))
	check(game.flying, "再発射できる")
	_move(Vector2(480, 719))
	check(absf(rad_to_deg(Vector2.UP.angle_to(game.aim_dir))) <= 80.01, "真下や真横は狙えない")


func test_boost_speed_and_release() -> void:
	await _new_game()
	_move(Vector2(480, 600))
	_step()
	_click()
	_button(MOUSE_BUTTON_RIGHT, true)
	check(game.game_speed() == 2.0, "押している間は2倍")
	var y := game.ball_position.y
	_step()
	check_near(y - game.ball_position.y, 1000.0 / 60.0, 0.01, "弾が2倍進む")
	_move(Vector2(700, 600))
	_step()
	check(game.bar_x == 700.0, "倍速中もバーは等倍で追従")
	check(Engine.time_scale == 1.0, "エンジンの時間倍率は変えない")
	_button(MOUSE_BUTTON_RIGHT, false, Vector2(1100, 300))
	check(game.game_speed() == 1.0, "UI上で離しても通常速度へ戻る")
	game.tuning.set_value("boost_scale", 3.0)
	_button(MOUSE_BUTTON_RIGHT, true)
	check(game.game_speed() == 3.0, "倍率を変更できる")
	game.tuning.set_value("boost_enabled", false)
	check(game.game_speed() == 1.0, "OFFで無効")


func test_boost_cleared_by_reset_switch_focus() -> void:
	await _new_game()
	for action: Callable in [
			func() -> void: _key(KEY_R),
			func() -> void: _key(KEY_1),
			func() -> void: _key(KEY_2),
			func() -> void: root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT),
			func() -> void: root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)]:
		game.set_mode(ArmorBreakPrototype.Mode.BAR)
		_click()
		_button(MOUSE_BUTTON_RIGHT, true)
		check(game.game_speed() == 2.0, "倍速中")
		action.call()
		game.mode = ArmorBreakPrototype.Mode.BAR
		check(game.game_speed() == 1.0, "倍速が残った")
		_button(MOUSE_BUTTON_RIGHT, false)
	_key(KEY_2)
	_button(MOUSE_BUTTON_RIGHT, true)
	check(game.game_speed() == 1.0, "モードBでは倍速にならない")
	_button(MOUSE_BUTTON_RIGHT, false)


func test_boost_keeps_same_trajectory() -> void:
	var masks: Array[PackedByteArray] = []
	for boost: bool in [false, true]:
		await _new_game()
		_move(Vector2(350, 600))
		_step()
		_click()
		if boost:
			_button(MOUSE_BUTTON_RIGHT, true)
		_until(func() -> bool: return game.armor_hits >= 1)
		_move(Vector2(320, 600))
		_until(func() -> bool: return game.armor_hits >= 2 or not game.flying)
		_button(MOUSE_BUTTON_RIGHT, false)
		check(game.armor_hits == 2, "バーで返して2回目が当たる")
		masks.append(_field().mask.duplicate())
	check(masks[0] == masks[1], "倍速で破壊結果が変わった")


func test_switch_mode_in_flight_keeps_state() -> void:
	await _new_game()
	game.tuning.set_value("ball_speed", 800.0)
	_click()
	_until(func() -> bool: return game.armor_hits == 1)
	var mask := _field().mask.duplicate()
	_key(KEY_2)
	check(game.mode == ArmorBreakPrototype.Mode.LAUNCHER and not game.flying, "弾を回収してBへ")
	check(_field().mask == mask and game.tuning.ball_speed == 800.0, "破壊状態と調整値を維持")
	_click()
	_step(3)
	_key(KEY_1)
	check(game.mode == ArmorBreakPrototype.Mode.BAR and not game.flying, "Aへ戻る")


func test_reset_repeatedly() -> void:
	await _new_game()
	var fresh := _field().mask.duplicate()
	_key(KEY_2)
	game.tuning.set_value("break_radius", 77.0)
	for i in 30:
		_click()
		_until(func() -> bool: return game.armor_hits > 0)
		for j in i % 4 + 1:
			_key(KEY_R)
		check(_field().mask == fresh and _field().total_ratio() == 0.0, "装甲が初期化されない")
		check(not game.flying and game.armor_hits == 0, "弾が初期化されない")
		check(game.get_node("Effects").is_empty() and game.get_node("Armor").position == Vector2(200, 70), "演出が残った")
	check(game.mode == ArmorBreakPrototype.Mode.LAUNCHER and game.tuning.break_radius == 77.0, "モードと調整値は維持")


func test_ui_does_not_trigger_game() -> void:
	await _new_game()
	var slider: HSlider = game.find_child("Slider_ball_speed", true, false)
	var rect := slider.get_global_rect()
	check(rect.position.x >= 960.0 and rect.end.x <= 1280.0, "UIは右側の領域に収まる")
	_move(Vector2(400, 600))
	_step()
	_button(MOUSE_BUTTON_LEFT, true, rect.position + rect.size * Vector2(0.9, 0.5))
	_move(rect.position + rect.size * Vector2(0.8, 0.5))
	check(game.tuning.ball_speed > 900.0, "スライダーで弾速が変わる: %f" % game.tuning.ball_speed)
	_move(Vector2(500, 400))
	_step()
	check(game.bar_x == 400.0, "スライダー操作中はバーが動かない")
	_button(MOUSE_BUTTON_LEFT, false, Vector2(500, 400))
	check(not game.flying, "UI操作で発射された")
	_button(MOUSE_BUTTON_RIGHT, true, Vector2(1100, 300))
	check(game.game_speed() == 1.0, "UI上の右クリックで倍速になった")
	_button(MOUSE_BUTTON_RIGHT, false, Vector2(1100, 300))
	for name: String in ["Toggle_show_prediction", "Toggle_boost_enabled"]:
		_click((game.find_child(name, true, false) as Control).get_global_rect().get_center())
	check(not game.tuning.show_prediction and not game.tuning.boost_enabled, "チェックボックスが効く")
	_click((game.find_child("RestoreDefaults", true, false) as Control).get_global_rect().get_center())
	for key: String in PrototypeTuning.DEFAULTS:
		check(game.tuning.get(key) == PrototypeTuning.DEFAULTS[key], "%s が初期値に戻らない" % key)
	check(not game.flying, "UIのボタンで発射された")
	var hud: Control = game.get_node("UI/Hud")
	check(hud.get_combined_minimum_size().y <= 720.0, "UIが画面に収まる: %f" % hud.get_combined_minimum_size().y)


func test_displayed_prediction_matches_flight() -> void:
	await _new_game()
	seed(11)
	var compared := 0
	for shot in 25:
		_move(Vector2(randf_range(100, 860), 600))
		_step()
		_click()
		for i in 6:
			if not game.flying or game._flight_prediction == null or not game._flight_prediction.reaches_line:
				break
			# 途中で倍速と弾速を変えても、落下地点は変わらない。
			var landing := game._flight_prediction.points[-1]
			if i % 2:
				_button(MOUSE_BUTTON_RIGHT, true)
			_step(3)
			game.tuning.set_value("ball_speed", randf_range(300, 1200))
			# 返した直後に同じフレームで壁へ当たると照合できないので、壁際は除き、中央側へ返す。
			_move(Vector2(landing.x + randf_range(0, 60) * signf(landing.x - 480.0), 600))
			if absf(landing.x - 480.0) > 400.0:
				break
			var start_prediction := game._flight_prediction
			check(start_prediction.points[-1] == landing, "調整値の変更で予測がずれた")
			check(_until(func() -> bool: return game._motion.origin == landing and game._motion.dir.y < 0.0, 2000), "予測した落下地点に来ない")
			_button(MOUSE_BUTTON_RIGHT, false)
			compared += 1
		_key(KEY_1)
	check(compared > 40, "比較数が少ない: %d" % compared)
	print("  落下地点を %d 回照合" % compared)


func test_play_after_everything_destroyed() -> void:
	await _new_game()
	for i in 3:
		_field().carve(Vector2(480, 280), 1000.0)
	_move(Vector2(480, 600))
	_step()
	_click()
	check(_until(func() -> bool: return game._motion.dir.y > 0.0) and game.armor_hits == 0, "全破壊後は天井まで通過")
	_step(300)
	check(game.is_inside_tree(), "自動終了しない")
	_key(KEY_R)
	check(_field().total_ratio() == 0.0, "Rで再試行できる")
	check(Engine.time_scale == 1.0 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "時間倍率とマウスは通常")
	game.free()
	game = null
