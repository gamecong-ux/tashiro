extends "res://tests/test_case.gd"
## 反射・すり抜け・予測の計算。

const LINE_Y := 642.0


func test_bar_angles() -> void:
	for spec: Array in [[0.0, 0.0], [-80.0, -70.0], [80.0, 70.0], [40.0, 35.0], [-20.0, -17.5], [88.0, 70.0]]:
		var dir := BallPath.bar_direction(480.0 + spec[0], 480.0, 160.0, 70.0)
		check_near(rad_to_deg(Vector2.UP.angle_to(dir)), spec[1], 0.01, "接触位置 %.0f の反射角" % spec[0])
	var previous := -INF
	for x in range(-80, 81):
		var angle := Vector2.UP.angle_to(BallPath.bar_direction(x, 0.0, 160.0, 70.0))
		check(angle > previous, "反射角が連続的に増えない")
		previous = angle


func test_flat_surface_reflects_like_mirror() -> void:
	var field := solid_field()
	for degrees in range(-60, 61, 5):
		var dir := Vector2.UP.rotated(deg_to_rad(degrees))
		var event := BallPath.next_event(field, PLAY_RECT, Vector2(480, 520), dir, LINE_Y)
		check(event.kind == BallPath.Kind.ARMOR, "底面に当たる")
		check(event.out_dir.is_equal_approx(Vector2(dir.x, -dir.y)), "%d度: 平面で鏡面反射しない %s" % [degrees, event.out_dir])
		check_near(event.contact.y, 490.0, 0.1, "着弾点は装甲の表面")


func test_slopes_reflect_close_to_mirror() -> void:
	# 斜面や、浅い角度の衝突でも、鏡面反射から大きく外れない（来た道へ戻されない）。
	var errors: Array[float] = []
	for slope in range(5, 90, 7):
		var normal := Vector2.DOWN.rotated(deg_to_rad(slope))
		var field := _slope_field(normal)
		for incidence in range(-75, 76, 6):
			var dir := (-normal).rotated(deg_to_rad(incidence))
			var target := Vector2(480, 280) + normal * BallPath.BALL_RADIUS
			var event := BallPath.next_event(field, Rect2(-2000, -2000, 5000, 5000), target - dir * 60.0, dir, 3000.0)
			if event.kind != BallPath.Kind.ARMOR:
				check(false, "斜面 %d度に当たらない" % slope)
				continue
			var ideal := dir.bounce(normal)
			if absf(ideal.y) < 0.15:
				continue
			errors.append(absf(rad_to_deg(event.out_dir.angle_to(ideal))))
	errors.sort()
	var median := errors[errors.size() / 2]
	print("  斜面の反射誤差: 中央値 %.1f度, 95%% %.1f度, 最大 %.1f度" % [median, errors[int(errors.size() * 0.95)], errors[-1]])
	check(median < 5.0, "反射誤差の中央値が大きい")
	check(errors[-1] < 25.0, "反射が大きく外れた")


func _slope_field(normal: Vector2) -> ArmorField:
	var image := Image.create_empty(280, 210, false, Image.FORMAT_RGBA8)
	for y in 210:
		for x in 280:
			if (Vector2(x + 0.5, y + 0.5) * 2.0 - Vector2(280, 210)).dot(normal) <= 0.0:
				image.set_pixel(x, y, Color.WHITE)
	var field := ArmorField.new()
	field.setup([image, image, image] as Array[Image], Vector2(200, 70), Vector2(560, 420), BallPath.BALL_RADIUS)
	return field


func test_walls() -> void:
	var field := solid_field(Rect2(400, 300, 20, 20))
	var event := BallPath.next_event(field, PLAY_RECT, Vector2(100, 600), Vector2(-1, -1).normalized(), LINE_Y)
	check(event.kind == BallPath.Kind.WALL and event.position.x == 28.0 and event.out_dir.x > 0.0, "左壁")
	event = BallPath.next_event(field, PLAY_RECT, Vector2(900, 600), Vector2(1, -1).normalized(), LINE_Y)
	check(event.position.x == 932.0 and event.out_dir.x < 0.0, "右壁")
	event = BallPath.next_event(field, PLAY_RECT, Vector2(480, 100), Vector2.UP, LINE_Y)
	check(event.position.y == 28.0 and event.out_dir.y > 0.0, "上壁")


func test_ball_passes_through_destroyed_area() -> void:
	var field := solid_field()
	for i in 21:
		for j in 3:
			field.carve(Vector2(480, 70 + i * 21), 40.0)
	var event := BallPath.next_event(field, PLAY_RECT, Vector2(480, 642), Vector2.UP, LINE_Y)
	check(event.kind == BallPath.Kind.WALL and event.position.y == 28.0, "穴を通って天井まで届く")
	event = BallPath.next_event(field, PLAY_RECT, Vector2(540, 642), Vector2.UP, LINE_Y)
	check(event.kind == BallPath.Kind.ARMOR, "残っている部分には当たる")


func test_motion_is_independent_of_step_size() -> void:
	# 1フレームの移動量を極端に変えても、同じ軌道・同じ破壊になる。
	var reference := _simulate(5, 3.0)
	for step: float in [0.7, 8.33, 41.7, 160.0, 2000.0]:
		var other := _simulate(5, step)
		check(other.trail == reference.trail, "刻み %.1f px で衝突地点が変わった" % step)
		check(other.field.mask == reference.field.mask, "刻み %.1f px で破壊結果が変わった" % step)


func test_prediction_matches_actual() -> void:
	seed(3)
	var landed := 0
	for i in 150:
		var field := art_field() if i % 30 == 0 else null
		if field:
			_shared = field
		_shared.carve(Vector2(randf_range(200, 760), randf_range(250, 490)), 40.0)
		var start := Vector2(randf_range(60, 900), LINE_Y)
		var dir := Vector2.UP.rotated(randf_range(-1.2, 1.2))
		var predicted := BallPath.predict(_shared, PLAY_RECT, start, dir, LINE_Y, 6, 40.0)
		var actual := _fly(_shared.clone(), start, dir, 40.0, 7.3, predicted.points.size() - 1)
		check(actual == predicted.points.slice(1), "予測と実際の衝突地点が違う")
		landed += int(predicted.reaches_line)
	check(landed > 50, "落下まで予測できた例が少なすぎる: %d" % landed)
	print("  150本中 %d 本を落下地点まで予測" % landed)


func test_calculation_time() -> void:
	var field := art_field()
	seed(1)
	for i in 40:
		field.carve(Vector2(randf_range(200, 760), randf_range(250, 490)), 40.0)
	for radius: float in [40.0, 120.0]:
		var worst := 0
		var total := 0
		for i in 200:
			var begin := Time.get_ticks_usec()
			BallPath.predict(field, PLAY_RECT, Vector2(randf_range(60, 900), LINE_Y), Vector2.UP.rotated(randf_range(-1.2, 1.2)), LINE_Y, 6, radius)
			var spent := Time.get_ticks_usec() - begin
			worst = maxi(worst, spent)
			total += spent
		print("  予測計算 半径%d: 平均 %.2f ms, 最大 %.2f ms" % [radius, total / 200000.0, worst / 1000.0])
		check(total / 200 < 16000, "予測が1フレームに収まらない")


var _shared: ArmorField


func _simulate(run_seed: int, step: float) -> Dictionary:
	seed(run_seed)
	var field := art_field()
	var trail := PackedVector2Array()
	for i in 12:
		var start := Vector2(randf_range(100, 860), LINE_Y)
		trail.append_array(_fly(field, start, Vector2.UP.rotated(randf_range(-1.0, 1.0)), 40.0, step, 200))
	return { "field": field, "trail": trail }


## BallMotion で step px ずつ進め、衝突地点を記録する。
func _fly(field: ArmorField, start: Vector2, dir: Vector2, radius: float, step: float, max_events: int) -> PackedVector2Array:
	var motion := BallMotion.new()
	motion.field = field
	motion.play_rect = PLAY_RECT
	motion.start(start, dir, LINE_Y)
	var trail := PackedVector2Array()
	while trail.size() < max_events:
		var rest := step
		while rest >= 0.0 and trail.size() < max_events:
			rest = motion.advance(rest)
			if rest < 0.0:
				break
			trail.append(motion.event.position)
			if motion.event.kind == BallPath.Kind.LINE:
				return trail
			if motion.event.kind == BallPath.Kind.ARMOR:
				field.carve(motion.event.contact, radius)
			motion.bounce()
	return trail
