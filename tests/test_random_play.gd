extends "res://tests/test_case.gd"
## 長時間のランダムプレイ。埋まり・すり抜け・破壊なしの衝突・多層貫通・脱出不能がないこと。
## 時間がかかるため、並列実行できるよう seed の範囲を引数で分ける（例: -- 0 6）。省略時は全12回。

const LINE_Y := 642.0


func test_long_random_play() -> void:
	var args := OS.get_cmdline_user_args()
	_play(range(int(args[0]), int(args[1])) if args.size() == 2 else range(12))


func _play(runs: Array) -> void:
	for run: int in runs:
		seed(100 + run)
		var field := art_field()
		var radius: float = [15.0, 25.0, 40.0, 120.0][run % 4]
		var origin := Vector2(randf_range(100, 860), LINE_Y)
		var dir := Vector2.UP.rotated(randf_range(-1.2, 1.2))
		var since_line := 0
		var max_since_line := 0
		# 階層の解放時に装甲の中にいた弾は、抜けるまでの1区間だけ重なりを許す。
		var escaping := false
		for i in 500:
			var event := BallPath.next_event(field, PLAY_RECT, origin, dir, LINE_Y)
			if not escaping:
				_check_segment(field, origin, event.position)
			escaping = false
			check(PLAY_RECT.grow(-7.9).has_point(event.position), "領域外へ出た %s" % event.position)
			since_line += 1
			if event.kind == BallPath.Kind.ARMOR:
				check(event.position.distance_to(origin) >= 0.5, "同じ場所で続けて衝突した")
				var before := field.mask.duplicate()
				var before_damage := field.damage.duplicate()
				field.pass_time(ArmorField.INVINCIBLE_TIME)
				var result := field.carve(event.contact, radius)
				escaping = result.unlocked
				var removed := 0
				for count: int in result.removed:
					removed += count
				check(removed > 0 or field.damage != before_damage, "当たったのに壊れも傷付きもしない")
				var changed := 0
				for c in before.size():
					if before[c] != field.mask[c]:
						changed += 1
				check(changed == removed or result.unlocked, "同一座標で複数層が削れた")
			check(absf(event.out_dir.y) >= 0.099, "真横に進んでいる")
			check_near(event.out_dir.length(), 1.0, 0.001, "向きの長さ")
			origin = event.out_position
			dir = event.out_dir
			if event.kind == BallPath.Kind.LINE:
				max_since_line = maxi(max_since_line, since_line)
				since_line = 0
				dir = Vector2.UP.rotated(deg_to_rad(randf_range(-70, 70)))
		max_since_line = maxi(max_since_line, since_line)
		check(max_since_line < 250, "弾が戻ってこない（%d回連続反射）" % max_since_line)
		print("  半径%d: 破壊率 %.0f%%, 戻るまでの最大反射数 %d" % [radius, field.total_ratio() * 100, max_since_line])


## 線分の途中で弾が装甲へ食い込んでいないか（セル1個分の丸めは許容）。
func _check_segment(field: ArmorField, from: Vector2, to: Vector2) -> void:
	var steps := maxi(int(from.distance_to(to) / 4.0), 1)
	for i in steps + 1:
		var depth := overlap_depth(field, from.lerp(to, float(i) / steps))
		check(depth <= 2.0, "装甲に %.1f px 食い込んだ" % depth)
