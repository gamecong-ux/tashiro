extends "res://tests/test_case.gd"
## 装甲の破壊処理。


func test_carve_is_circular() -> void:
	var field := solid_field()
	var center := Vector2(480, 280)
	field.carve(center, 40.0)
	for y in range(field.position.y + 1, 490, 2):
		for x in range(field.position.x + 1, 760, 2):
			var broken := field.bits_at(Vector2(x, y)) != 7
			check(broken == (center.distance_to(Vector2(x, y)) <= 40.0), "円の内外と破壊が不一致 (%d, %d)" % [x, y])


func test_one_hit_removes_one_layer_each() -> void:
	var field := solid_field()
	field.carve(Vector2(460, 280), 40.0)
	var before := field.mask.duplicate()
	# 半分重なる位置：重なりは Layer 2、残りは Layer 1 だけが削れる。
	field.carve(Vector2(490, 280), 40.0)
	for i in before.size():
		var lost := layers_left(before[i]) - layers_left(field.mask[i])
		if before[i] != field.mask[i]:
			check(lost == 1, "1回で %d 層削れた" % lost)
			check((before[i] ^ field.mask[i]) == (before[i] & -before[i]), "最上位以外の層が削れた")
	check(field.bits_at(Vector2(475, 280)) == 4, "重なりは Layer 3 が露出")
	check(field.bits_at(Vector2(525, 280)) == 6, "新しい部分は Layer 2 が露出")


func test_three_hits_expose_base() -> void:
	var field := solid_field()
	var expected := [6, 4, 0]
	for i in 3:
		var result := field.carve(Vector2(480, 280), 40.0)
		check(field.bits_at(Vector2(480, 280)) == expected[i], "%d回目の露出層" % (i + 1))
		check((result.exposed > 0) == (i == 2), "%d回目の下地露出通知" % (i + 1))
	var fourth := field.carve(Vector2(480, 280), 40.0)
	check(fourth.removed == PackedInt32Array([0, 0, 0]), "下地は壊れない")


func test_ratios() -> void:
	var field := solid_field()
	check(field.total_ratio() == 0.0, "初期値 0")
	field.carve(Vector2(480, 280), 40.0)
	check_near(field.layer_ratio(0), PI * 1600.0 / (560.0 * 420.0), 0.0005, "Layer 1 破壊率")
	check(field.layer_ratio(1) == 0.0 and field.layer_ratio(2) == 0.0, "下層は 0 のまま")
	check_near(field.total_ratio(), field.layer_ratio(0) / 3.0, 1e-6, "全体の破壊率")
	for i in 3:
		field.carve(Vector2(480, 280), 1000.0)
	check(field.total_ratio() == 1.0 and field.layer_ratio(2) == 1.0, "全破壊で 1")
	check(field.mask.count(0) == field.mask.size(), "全破壊で残存なし")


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
	check(field.mask == fresh.mask and field.remaining == fresh.remaining, "初期状態と一致")
	check(field.trace(Vector2(480, 640), Vector2.UP, 600.0) == fresh.trace(Vector2(480, 640), Vector2.UP, 600.0), "判定も元通り")


func test_clone_is_independent() -> void:
	var field := solid_field()
	var copy := field.clone()
	copy.carve(Vector2(480, 280), 40.0)
	check(field.bits_at(Vector2(480, 280)) == 7 and field.total_ratio() == 0.0, "予測用の破壊が本体へ漏れた")


func _touches(field: ArmorField, center: Vector2) -> bool:
	for y in range(-4, 5):
		for x in range(-4, 5):
			if x * x + y * y <= 16 and field.bits_at(center + Vector2(x, y) * ArmorField.CELL) != 0:
				return true
	return false
