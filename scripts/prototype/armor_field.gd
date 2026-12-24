class_name ArmorField
extends RefCounted
## 多層装甲の破壊状態と衝突判定。
##
## CELL px 四方のセルごとに「残っている装甲層」をビットで保持する。
##   bit0 = Layer 1（外部） / bit1 = Layer 2（内部） / bit2 = Layer 3（最終）
## 描画（シェーダー）も衝突判定も同じ [member mask] を参照するため、両者はずれない。
## Layer 4（下地）は判定を持たないので、このクラスでは扱わない。

const CELL := 2.0
const LAYER_COUNT := 3
## 格子の外周に設ける空きセル。法線計算などが配列外を参照しないための余白。
const PAD := 10
const NORMAL_RADIUS_CELLS := 8
const ALPHA_THRESHOLD := 0.5

enum { UNKNOWN, FREE, BLOCKED }

var position := Vector2.ZERO
var size := Vector2.ZERO
var ball_radius := 8.0
var width := 0
var height := 0
var mask := PackedByteArray()
var totals := PackedInt32Array([0, 0, 0])
var remaining := PackedInt32Array([0, 0, 0])

var _initial_mask := PackedByteArray()
## 「弾の中心がそのセルにあると装甲に触れるか」の遅延計算キャッシュ。
var _blocked := PackedByteArray()
var _ball_offsets := PackedInt32Array()
var _normal_offsets: Array[Vector2i] = []
var _hit_x := 0
var _hit_y := 0


## 画像のアルファ値から装甲を作る。images は上の層から順に LAYER_COUNT 枚。
## 画像の解像度は任意で、常に field_size へ引き伸ばして扱う。
func setup(images: Array[Image], field_position: Vector2, field_size: Vector2, radius: float) -> void:
	position = field_position
	size = field_size
	ball_radius = radius
	var cells_x := int(field_size.x / CELL)
	var cells_y := int(field_size.y / CELL)
	width = cells_x + PAD * 2
	height = cells_y + PAD * 2
	_initial_mask = PackedByteArray()
	_initial_mask.resize(width * height)
	totals = PackedInt32Array([0, 0, 0])
	for layer in LAYER_COUNT:
		var image := images[layer]
		var scale_x := float(image.get_width()) / cells_x
		var scale_y := float(image.get_height()) / cells_y
		for y in cells_y:
			var row := (y + PAD) * width + PAD
			var py := int((y + 0.5) * scale_y)
			for x in cells_x:
				if image.get_pixel(int((x + 0.5) * scale_x), py).a > ALPHA_THRESHOLD:
					_initial_mask[row + x] |= 1 << layer
					totals[layer] += 1
	_build_offsets()
	reset()


func reset() -> void:
	mask = _initial_mask.duplicate()
	remaining = totals.duplicate()
	_blocked = PackedByteArray()
	_blocked.resize(width * height)


## 予測計算用の複製。元の装甲には影響しない。
func clone() -> ArmorField:
	var copy := ArmorField.new()
	copy.position = position
	copy.size = size
	copy.ball_radius = ball_radius
	copy.width = width
	copy.height = height
	copy.totals = totals
	copy._initial_mask = _initial_mask
	copy._ball_offsets = _ball_offsets
	copy._normal_offsets = _normal_offsets
	copy.mask = mask.duplicate()
	copy.remaining = remaining.duplicate()
	copy._blocked = _blocked.duplicate()
	return copy


## center を中心とする円内の各セルから、最上位の層を1層だけ取り除く。
## 戻り値: { removed: 層ごとの破壊セル数, exposed: 下地が露出したセル数 }
func carve(center: Vector2, radius: float) -> Dictionary:
	var removed := PackedInt32Array([0, 0, 0])
	var exposed := 0
	var cx := (center.x - position.x) / CELL + PAD
	var cy := (center.y - position.y) / CELL + PAD
	var r := radius / CELL
	var y0 := maxi(ceili(cy - r - 0.5), 0)
	var y1 := mini(floori(cy + r - 0.5), height - 1)
	for y in range(y0, y1 + 1):
		var dy := y + 0.5 - cy
		var half := sqrt(maxf(r * r - dy * dy, 0.0))
		var x0 := maxi(ceili(cx - half - 0.5), 0)
		var x1 := mini(floori(cx + half - 0.5), width - 1)
		var row := y * width
		for i in range(row + x0, row + x1 + 1):
			var bits := mask[i]
			if bits == 0:
				continue
			var top := bits & -bits
			bits ^= top
			mask[i] = bits
			removed[top >> 1] += 1
			if bits == 0:
				exposed += 1
	for layer in LAYER_COUNT:
		remaining[layer] -= removed[layer]
	if exposed > 0:
		_invalidate_blocked(cx, cy, r)
	return { "removed": removed, "exposed": exposed }


func layer_ratio(layer: int) -> float:
	if totals[layer] == 0:
		return 0.0
	return 1.0 - float(remaining[layer]) / totals[layer]


func total_ratio() -> float:
	var total := 0
	var left := 0
	for layer in LAYER_COUNT:
		total += totals[layer]
		left += remaining[layer]
	return 0.0 if total == 0 else 1.0 - float(left) / total


## 指定座標に残っている層のビット。範囲外は 0。
func bits_at(point: Vector2) -> int:
	var x := floori((point.x - position.x) / CELL) + PAD
	var y := floori((point.y - position.y) / CELL) + PAD
	if x < 0 or y < 0 or x >= width or y >= height:
		return 0
	return mask[y * width + x]


## 弾の中心がその座標にあるとき、装甲に重なるか。
func overlaps_ball(point: Vector2) -> bool:
	var x := floori((point.x - position.x) / CELL) + PAD
	var y := floori((point.y - position.y) / CELL) + PAD
	if x < 0 or y < 0 or x >= width or y >= height:
		return false
	return _is_blocked(x, y)


## 弾の中心が通るセルを漏れなく順に調べ（DDA）、装甲に触れるまでの距離を返す。
## 当たらなければ INF。移動量に関係なく全セルを通るため、すり抜けは起きない。
func trace(origin: Vector2, dir: Vector2, max_dist: float) -> float:
	var px := (origin.x - position.x) / CELL + PAD
	var py := (origin.y - position.y) / CELL + PAD
	var dx := float(dir.x)
	var dy := float(dir.y)
	var t_min := 0.0
	var t_max := max_dist / CELL
	if absf(dx) < 1e-9:
		if px < 0.0 or px >= width:
			return INF
	else:
		var a := -px / dx
		var b := (width - px) / dx
		t_min = maxf(t_min, minf(a, b))
		t_max = minf(t_max, maxf(a, b))
	if absf(dy) < 1e-9:
		if py < 0.0 or py >= height:
			return INF
	else:
		var a := -py / dy
		var b := (height - py) / dy
		t_min = maxf(t_min, minf(a, b))
		t_max = minf(t_max, maxf(a, b))
	if t_min >= t_max:
		return INF

	var x := clampi(floori(px + dx * t_min), 0, width - 1)
	var y := clampi(floori(py + dy * t_min), 0, height - 1)
	var step_x := 1 if dx > 0.0 else -1
	var step_y := 1 if dy > 0.0 else -1
	var next_x := INF
	var next_y := INF
	var delta_x := INF
	var delta_y := INF
	if absf(dx) >= 1e-9:
		next_x = (x + (1 if dx > 0.0 else 0) - px) / dx
		delta_x = absf(1.0 / dx)
	if absf(dy) >= 1e-9:
		next_y = (y + (1 if dy > 0.0 else 0) - py) / dy
		delta_y = absf(1.0 / dy)

	# 開始地点が既に重なっている場合は、一度抜けるまで衝突とみなさない（埋まり防止の保険）。
	var escaping := _is_blocked(x, y)
	while true:
		var t: float
		if next_x < next_y:
			t = next_x
			x += step_x
			next_x += delta_x
		else:
			t = next_y
			y += step_y
			next_y += delta_y
		if t > t_max or x < 0 or y < 0 or x >= width or y >= height:
			return INF
		if _is_blocked(x, y):
			if not escaping:
				_hit_x = x
				_hit_y = y
				return maxf(t, 0.0) * CELL
		else:
			escaping = false
	return INF


## 直前の trace() が当たった場所の外向き法線。周囲の残存セルの重心から求める。
func hit_normal() -> Vector2:
	var sum := Vector2.ZERO
	for offset in _normal_offsets:
		var x := _hit_x + offset.x
		var y := _hit_y + offset.y
		if x >= 0 and y >= 0 and x < width and y < height and mask[y * width + x] != 0:
			sum -= Vector2(offset)
	return sum.normalized()


func _build_offsets() -> void:
	_ball_offsets = PackedInt32Array()
	_normal_offsets = []
	var r := ball_radius / CELL
	var reach := ceili(r)
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			if x * x + y * y <= r * r:
				_ball_offsets.append(y * width + x)
	for y in range(-NORMAL_RADIUS_CELLS, NORMAL_RADIUS_CELLS + 1):
		for x in range(-NORMAL_RADIUS_CELLS, NORMAL_RADIUS_CELLS + 1):
			if x * x + y * y <= NORMAL_RADIUS_CELLS * NORMAL_RADIUS_CELLS:
				_normal_offsets.append(Vector2i(x, y))


func _is_blocked(x: int, y: int) -> bool:
	var index := y * width + x
	var state := _blocked[index]
	if state != UNKNOWN:
		return state == BLOCKED
	state = FREE
	var reach := ceili(ball_radius / CELL)
	if x >= reach and y >= reach and x < width - reach and y < height - reach:
		for offset in _ball_offsets:
			if mask[index + offset] != 0:
				state = BLOCKED
				break
	_blocked[index] = state
	return state == BLOCKED


func _invalidate_blocked(cx: float, cy: float, r: float) -> void:
	var reach := r + ceili(ball_radius / CELL) + 1.0
	var x0 := maxi(floori(cx - reach), 0)
	var x1 := mini(ceili(cx + reach), width - 1)
	for y in range(maxi(floori(cy - reach), 0), mini(ceili(cy + reach), height - 1) + 1):
		var row := y * width
		for i in range(row + x0, row + x1 + 1):
			_blocked[i] = UNKNOWN
