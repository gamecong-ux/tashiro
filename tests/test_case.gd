extends SceneTree
## テストの共通処理。test_ で始まるメソッドを順に実行し、失敗があれば終了コード1で終わる。

const PLAY_RECT := Rect2(20, 20, 920, 700)

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for method in get_method_list():
		if not method.name.begins_with("test_"):
			continue
		# 引数 +語 はその語を含むテストだけ、-語 は含まないテストだけを実行する（並列実行用）。
		var filter := "".join(OS.get_cmdline_user_args().slice(0, 1))
		if filter.begins_with("+") and not method.name.contains(filter.substr(1)):
			continue
		if filter.begins_with("-") and method.name.contains(filter.substr(1)):
			continue
		var before := _failures
		var checks_before := _checks
		@warning_ignore("redundant_await")
		await call(method.name)
		if _checks == checks_before:
			_failures += 1
			printerr("  検査が1件も実行されなかった")
		print("%s %s" % ["PASS" if _failures == before else "FAIL", method.name])
	print("%d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		if _failures <= 20:
			printerr("  NG: ", message)


func check_near(actual: float, expected: float, tolerance: float, message: String) -> void:
	check(absf(actual - expected) <= tolerance, "%s: %f (期待値 %f ± %f)" % [message, actual, expected, tolerance])


## 全面が不透明な長方形の装甲。全階層が1発で壊れる。
func solid_field(rect := Rect2(200, 70, 560, 420)) -> ArmorField:
	var image := Image.create_empty(int(rect.size.x / 2), int(rect.size.y / 2), false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var field := ArmorField.new()
	field.setup([image, image, image, image] as Array[Image], rect.position, rect.size, BallPath.BALL_RADIUS)
	field.hardness_step = 0
	return field


## 仮素材から作った装甲。
func art_field() -> ArmorField:
	var images: Array[Image] = []
	for file: String in ["layer_1_outer", "layer_2_inner", "layer_3_final", "layer_4_base"]:
		images.append((load("res://assets/prototype/%s.png" % file) as Texture2D).get_image())
	var field := ArmorField.new()
	field.setup(images, Vector2(200, 70), Vector2(560, 420), BallPath.BALL_RADIUS)
	return field


## 弾の円と、当たり判定のある残存セルが重なるかを、キャッシュを使わず総当たりで調べる。
func overlap_depth(field: ArmorField, center: Vector2) -> float:
	var depth := 0.0
	for y in range(-5, 6):
		for x in range(-5, 6):
			var point := center + Vector2(x, y) * ArmorField.CELL
			if not field.is_solid_at(point):
				continue
			var cell := ((point - field.position) / ArmorField.CELL).floor()
			var cell_center := field.position + (cell + Vector2(0.5, 0.5)) * ArmorField.CELL
			depth = maxf(depth, BallPath.BALL_RADIUS - cell_center.distance_to(center))
	return depth
