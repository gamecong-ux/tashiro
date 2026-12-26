extends SceneTree
## 同じポーズの立ち絵（背景透過、同じ大きさ）から、検証用の層の画像を作る。
## 実行: godot --headless --path . --script res://tools/build_character_layers.gd

## 上から順。最後の1枚は壊れない下地。
const SOURCES: Array[String] = ["coat", "cardigan", "shirt", "tanktop", "shorts"]
const DIR := "res://assets/prototype/character/"
## 表示サイズ 290×580 の2倍。
const OUTPUT_SIZE := Vector2i(580, 1160)
## コートの絵で煙草の煙だけがある範囲。煙は当たり判定を持たせず、下地に入れて常に見せる。
const SMOKE_AREAS: Array[Rect2i] = [Rect2i(0, 0, 320, 232), Rect2i(0, 232, 121, 6)]
## 下の層の絵で、吐いた煙が髪に重なる範囲。コートの絵の髪で置き換える。
const HAIR_PATCH := Rect2i(300, 225, 65, 65)
const OUTLINE_COLOR := Color("1d1416")
const OUTLINE_RADIUS := 2
## これより上（頭部）は髪の細かい隙間が多いので、輪郭線を足さない。
const OUTLINE_TOP := 290


func _init() -> void:
	var coat := _load("coat")
	var smoke := Image.create_empty(coat.get_width(), coat.get_height(), false, Image.FORMAT_RGBA8)
	for area in SMOKE_AREAS:
		smoke.blit_rect(coat, area, area.position)
		coat.fill_rect(area, Color.TRANSPARENT)
	var above := coat
	for i in SOURCES.size():
		var image := coat if i == 0 else _fit_under(_load(SOURCES[i]), above, coat)
		above = image
		if i == SOURCES.size() - 1:
			image.blend_rect(smoke, Rect2i(Vector2i.ZERO, smoke.get_size()), Vector2i.ZERO)
		_save("layer_%d_%s" % [i + 1, SOURCES[i]], image)
	quit()


func _load(file: String) -> Image:
	var image := Image.load_from_file(DIR + file + ".webp")
	image.convert(Image.FORMAT_RGBA8)
	return image


## 上の服を壊す前に下の服がはみ出して見えないよう、すぐ上の層の輪郭で切りそろえ、切り口に輪郭線を引く。
func _fit_under(image: Image, above: Image, coat: Image) -> Image:
	image.blit_rect(coat, HAIR_PATCH, HAIR_PATCH.position)
	var result := image.duplicate() as Image
	var bounds := Rect2i(Vector2i.ZERO, image.get_size())
	var cut: Array[Vector2i] = []
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			var limit := above.get_pixel(x, y).a
			if color.a > limit:
				result.set_pixel(x, y, Color(color, limit))
				if limit <= 0.5 and color.a > 0.5 and y >= OUTLINE_TOP:
					cut.append(Vector2i(x, y))
	for center in cut:
		for dy in range(-OUTLINE_RADIUS, OUTLINE_RADIUS + 1):
			for dx in range(-OUTLINE_RADIUS, OUTLINE_RADIUS + 1):
				var point := center + Vector2i(dx, dy)
				if bounds.has_point(point):
					result.set_pixelv(point, Color(OUTLINE_COLOR, result.get_pixelv(point).a))
	return result


func _save(file: String, image: Image) -> void:
	# resize は画像自体を書き換えるため、複製に対して行う。
	var output := image.duplicate() as Image
	output.fix_alpha_edges()
	output.resize(OUTPUT_SIZE.x, OUTPUT_SIZE.y, Image.INTERPOLATE_LANCZOS)
	print(file, ": ", error_string(output.save_png(DIR + file + ".png")))
