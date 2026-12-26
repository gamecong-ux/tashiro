extends "res://tests/test_case.gd"
## 装甲の破壊処理。

const ALL_LAYERS := (1 << ArmorField.LAYER_COUNT) - 1


func test_carve_is_circular() -> void:
	var field := solid_field()
	var center := Vector2(480, 280)
	field.carve(center, 40.0)
	for y in range(field.position.y + 1, 490, 2):
		for x in range(field.position.x + 1, 760, 2):
			var broken := field.bits_at(Vector2(x, y)) != ALL_LAYERS
			check(broken == (center.distance_to(Vector2(x, y)) <= 40.0), "円の内外と破壊が不一致 (%d, %d)" % [x, y])


func test_one_hit_removes_one_layer_each() -> void:
	var field := solid_field()
	for current in ArmorField.LAYER_COUNT:
		field.carve(Vector2(460, 280), 40.0)
		var before := field.mask.duplicate()
		# 半分重なる位置でも、削れるのは今の階層だけ。
		var result := field.carve(Vector2(490, 280), 40.0)
		for layer in ArmorField.LAYER_COUNT:
			check((result.removed[layer] > 0) == (layer == current), "今の階層以外が削れた")
		for i in before.size():
			if before[i] != field.mask[i]:
				check((before[i] ^ field.mask[i]) == 1 << current, "別の階層が削れた")
		var below := ALL_LAYERS & ~((2 << current) - 1)
		check(field.bits_at(Vector2(475, 280)) == below and field.bits_at(Vector2(525, 280)) == below, "すぐ下の階層が露出")
		field.unlock_next()
		field.pass_time(ArmorField.INVINCIBLE_TIME)


func test_locked_layer_is_untouchable() -> void:
	var field := solid_field()
	var center := Vector2(480, 280)
	field.carve(center, 60.0)
	for i in 5:
		check(_removed_total(field.carve(center, 60.0)) == 0, "未解放の階層は壊れない")
	check(field.bits_at(center) == ALL_LAYERS - 1 and field.layer_ratio(1) == 0.0, "Layer 2 は残っている")
	check(not field.is_solid_at(center) and not field.overlaps_ball(center), "未解放の階層に当たり判定がある")
	# 穴の中は通り抜け、外側の Layer 1 には当たる。
	check_near(field.trace(center, Vector2.UP, 500.0), 60.0 - BallPath.BALL_RADIUS, 3.0, "穴の縁までの距離")


func test_unlock_at_ninety_percent() -> void:
	# 100×100セルの装甲を1列ずつ壊し、90%ちょうどで解放されることを確かめる。
	var field := solid_field(Rect2(200, 200, 200, 200))
	var unlock_ratio := -1.0
	var previous := 0.0
	for x in range(180, 420):
		var result := field.carve(Vector2(x - 1000, 300), 1005.0)
		if result.unlocked:
			check(unlock_ratio < 0.0, "解放は1回だけ通知される")
			unlock_ratio = field.layer_ratio(0)
			var broken: float = previous + result.removed[0] / 10000.0
			check(previous < 0.9 and broken >= 0.9 and broken < 0.93, "90%%ちょうどで解放されない: %f" % broken)
			check(unlock_ratio == 1.0 and field.bits_at(Vector2(399, 399)) == ALL_LAYERS - 1, "残り1割の Layer 1 が自動で消える")
			check(field.layer_ratio(1) == 0.0, "解放した一撃では Layer 2 は壊れない")
			check(field.is_solid_at(Vector2(250, 300)), "解放で当たり判定が付く")
			break
		check(field.open_layers == 1, "早すぎる解放")
		previous = field.layer_ratio(0)
	check(unlock_ratio >= 0.9, "解放されない")
	var blocked := field.carve(Vector2(250, 300), 20.0)
	check(blocked.blocked and blocked.removed[1] == 0, "解放直後は無敵")
	field.pass_time(0.99)
	check(field.carve(Vector2(250, 300), 20.0).blocked, "1秒たつまで無敵")
	field.pass_time(0.02)
	check(field.carve(Vector2(250, 300), 20.0).removed[1] > 0, "無敵が切れた後は Layer 2 が壊れる")


func test_hardness_per_layer() -> void:
	for step in 4:
		var field := solid_field()
		field.hardness_step = step
		for layer in ArmorField.LAYER_COUNT:
			var needed := 1 + layer * step
			check(field.hardness() == needed, "Layer %d の硬さ" % (layer + 1))
			for i in range(1, needed + 1):
				check(field.is_solid_at(Vector2(480, 280)), "壊れるまでは弾が当たる")
				var removed := _removed_total(field.carve(Vector2(480, 280), 40.0))
				check((removed > 0) == (i == needed), "%d発目で壊れた/壊れない (硬さ %d)" % [i, needed])
			check(not field.is_solid_at(Vector2(480, 280)), "必要数で穴が開く")
			field.unlock_next()
			field.pass_time(ArmorField.INVINCIBLE_TIME)
			check(field.damage.count(0) == field.damage.size(), "傷は次の階層へ持ち越さない")


func test_damage_is_counted_per_place() -> void:
	var field := solid_field()
	field.hardness_step = 1
	field.unlock_next()
	check(field.carve(Vector2(480, 280), 40.0).blocked and field.damage.count(0) == field.damage.size(), "無敵時間中は傷も付かない")
	field.pass_time(ArmorField.INVINCIBLE_TIME)
	field.carve(Vector2(460, 280), 40.0)
	field.carve(Vector2(490, 280), 40.0)
	check(not field.is_solid_at(Vector2(475, 280)), "2発が重なった所だけ壊れる")
	check(field.is_solid_at(Vector2(425, 280)) and field.is_solid_at(Vector2(525, 280)), "1発だけの所は残る")
	field.reset()
	check(field.damage.count(0) == field.damage.size(), "リセットで傷が消える")


func test_ball_inside_when_unlocked_escapes() -> void:
	var field := solid_field()
	field.carve(Vector2(480, 280), 100.0)
	field.unlock_next()
	check(field.overlaps_ball(Vector2(480, 280)), "解放で装甲の中に入る")
	var event := BallPath.next_event(field, PLAY_RECT, Vector2(480, 280), Vector2.UP, 642.0)
	check(event.kind == BallPath.Kind.WALL and event.position.y == 28.0, "中の弾は装甲を壊さず外へ抜ける")


func test_ratios() -> void:
	var field := solid_field()
	check(field.total_ratio() == 0.0, "初期値 0")
	field.carve(Vector2(480, 280), 40.0)
	check_near(field.layer_ratio(0), PI * 1600.0 / (560.0 * 420.0), 0.0005, "Layer 1 破壊率")
	check(field.layer_ratio(1) == 0.0, "下層は 0 のまま")
	check_near(field.total_ratio(), field.layer_ratio(0) / ArmorField.LAYER_COUNT, 1e-6, "全体の破壊率")
	for layer in ArmorField.LAYER_COUNT:
		check(field.open_layers == layer + 1, "全面破壊1回につき1階層進む")
		var exposed: int = field.carve(Vector2(480, 280), 1000.0).exposed
		field.pass_time(ArmorField.INVINCIBLE_TIME)
		check((exposed > 0) == (layer == ArmorField.LAYER_COUNT - 1), "最後の階層を壊したときだけ下地が出る")
	check(field.total_ratio() == 1.0 and field.layer_ratio(ArmorField.LAYER_COUNT - 1) == 1.0, "全破壊で 1")
	check(field.mask.count(0) == field.mask.size(), "全破壊で残存なし")
	check(_removed_total(field.carve(Vector2(480, 280), 40.0)) == 0, "下地は壊れない")


func test_edges_and_outside() -> void:
	var field := solid_field()
	for point: Vector2 in [Vector2(200, 70), Vector2(760, 490), Vector2(200, 490), Vector2(760, 70), Vector2(480, 490)]:
		var share := 0.5 if point.x == 480 else 0.25
		var count: int = field.carve(point, 40.0).removed[0]
		check_near(count * 4.0, PI * 1600.0 * share, 60.0, "画像端の破壊面積")
	check(field.carve(Vector2(-500, -500), 40.0).removed[0] == 0, "範囲外は何もしない")
	check(field.bits_at(Vector2(0, 0)) == 0, "範囲外の参照")


func test_transparent_area_has_no_collision() -> void:
	var field := art_field()
	# 画像の左上（シルエット外）を縦に通過できる。
	check(field.trace(Vector2(225, 40), Vector2.DOWN, 90.0) == INF, "透過部分に判定がある")
	check(field.bits_at(Vector2(205, 75)) == 0, "透過部分に装甲がある")
	check(field.trace(Vector2(480, 640), Vector2.UP, 600.0) < INF, "不透明部分に当たらない")


func test_collision_matches_mask() -> void:
	var field := art_field()
	seed(7)
	for i in 60:
		if i == 30 and field.open_layers == 1:
			field.unlock_next()
			field.pass_time(ArmorField.INVINCIBLE_TIME)
		field.carve(Vector2(randf_range(200, 760), randf_range(70, 490)), randf_range(15, 90))
		# 判定キャッシュと、破壊状態を直接調べた結果が一致する。
		for j in 200:
			var cell := Vector2(randi_range(0, 279), randi_range(0, 209))
			var center := field.position + (cell + Vector2(0.5, 0.5)) * ArmorField.CELL
			check(field.overlaps_ball(center) == (overlap_depth(field, center) >= 0.0 and _touches(field, center)), "判定と破壊状態が不一致")


func test_reset_restores_everything() -> void:
	var field := art_field()
	var fresh := art_field()
	for i in 5:
		field.carve(Vector2(480, 280), 120.0)
	field.trace(Vector2(480, 640), Vector2.UP, 600.0)
	field.reset()
	check(field.open_layers == 1, "階層の解放も戻る")
	check(field.mask == fresh.mask and field.remaining == fresh.remaining, "初期状態と一致")
	check(field.trace(Vector2(480, 640), Vector2.UP, 600.0) == fresh.trace(Vector2(480, 640), Vector2.UP, 600.0), "判定も元通り")


func _removed_total(result: Dictionary) -> int:
	var total := 0
	for count: int in result.removed:
		total += count
	return total


func _touches(field: ArmorField, center: Vector2) -> bool:
	for y in range(-4, 5):
		for x in range(-4, 5):
			if x * x + y * y <= 16 and field.is_solid_at(center + Vector2(x, y) * ArmorField.CELL):
				return true
	return false
