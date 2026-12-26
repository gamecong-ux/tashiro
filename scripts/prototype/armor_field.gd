class_name ArmorField
extends RefCounted
## 多層装甲の破壊状態と衝突判定。
##
## CELL px 四方のセルごとに「残っている装甲層」をビットで保持する。
##   bit0 = Layer 1（一番上） / bit1 = Layer 2 / bit2 = Layer 3 / bit3 = Layer 4
## 描画（シェーダー）も衝突判定も同じ [member mask] を参照するため、両者はずれない。
## 一番下の下地は判定を持たないので、このクラスでは扱わない。
##
## 上の階層を UNLOCK_RATIO 以上壊すまで、下の階層は解放されない。
## 未解放の階層は壊れず、弾も当たらずに通り抜ける。解放時、上の階層の残りは自動で消える。

const CELL := 2.0
## 壊せる階層の数。変えるときは armor_layers.gdshader も合わせる。
const LAYER_COUNT := 4
## 次の階層を解放するのに必要な破壊率。
const UNLOCK_RATIO := 0.9
## 解放された階層が壊れない時間（秒）。この間、弾は跳ね返るだけになる。
const INVINCIBLE_TIME := 1.0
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
var totals := PackedInt32Array()
var remaining := PackedInt32Array()
## 解放済みの階層数。上から順にこの数だけ壊せる。
var open_layers := 1
## 無敵時間の残り（秒）。
var invincible_left := 0.0
## 1階層深くなるごとに増える硬さ（必要な命中数）。
var hardness_step := 1
## 今の階層で、各セルが受けた命中数。壊れると 0 に戻る。描画の不透明度にも使う。
var damage := PackedByteArray()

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
	totals = PackedInt32Array()
	totals.resize(LAYER_COUNT)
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
	open_layers = 1
	invincible_left = 0.0
	damage = PackedByteArray()
	damage.resize(width * height)
	_blocked = PackedByteArray()
	_blocked.resize(width * height)


## center を中心とする円内の各セルへ1発分の傷を付け、硬さに達したセルの最上位の層を1層だけ取り除く。
## 未解放の階層は傷付かない。
## 戻り値: { removed: 円内で壊した層ごとのセル数, exposed: 下地が露出したセル数, unlocked: 次の階層を解放したか,
##   blocked: 無敵時間中で壊れなかったか }
func carve(center: Vector2, radius: float) -> Dictionary:
	var removed := PackedInt32Array()
	removed.resize(LAYER_COUNT)
	if invincible_left > 0.0:
		return { "removed": removed, "exposed": 0, "unlocked": false, "blocked": true }
	# 上の階層は解放時に消えているので、今壊せるのは解放済みのうち一番下の1層だけ。
	var layer := open_layers - 1
	var bit := 1 << layer
	var count := 0
	var needed := hardness()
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
			if bits & bit == 0:
				continue
			if damage[i] + 1 < needed:
				damage[i] += 1
				continue
			damage[i] = 0
			bits ^= bit
			mask[i] = bits
			count += 1
			if bits == 0:
				exposed += 1
	removed[layer] = count
	remaining[layer] -= count
	if count > 0:
		_invalidate_blocked(cx, cy, r)
	var unlocked := open_layers < LAYER_COUNT and layer_ratio(layer) >= UNLOCK_RATIO
	if unlocked:
		unlock_next()
	return { "removed": removed, "exposed": exposed, "unlocked": unlocked, "blocked": false }


## 残っている上の階層をすべて消し、次の階層を壊せるようにして当たり判定を持たせる。
func unlock_next() -> void:
	var locked := ~_open_mask()
	for i in mask.size():
		if mask[i] != 0:
			mask[i] &= locked
	for layer in open_layers:
		remaining[layer] = 0
	open_layers = mini(open_layers + 1, LAYER_COUNT)
	damage.fill(0)
	invincible_left = INVINCIBLE_TIME
	_blocked.fill(UNKNOWN)


## 今の階層で、同じ場所を壊すのに必要な命中数。
func hardness() -> int:
	return 1 + (open_layers - 1) * hardness_step


## 無敵時間を進める。
func pass_time(seconds: float) -> void:
	invincible_left = maxf(invincible_left - seconds, 0.0)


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


## 指定座標に、弾が当たる（解放済みの）装甲が残っているか。
func is_solid_at(point: Vector2) -> bool:
	return bits_at(point) & _open_mask() != 0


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

	# 開始地点が既に重なっている場合は、一度抜けるまで衝突とみなさない。
	# 階層が解放された瞬間に装甲の中を飛んでいた弾は、これにより外へ抜ける。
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
	var open := _open_mask()
	for offset in _normal_offsets:
		var x := _hit_x + offset.x
		var y := _hit_y + offset.y
		if x >= 0 and y >= 0 and x < width and y < height and mask[y * width + x] & open != 0:
			sum -= Vector2(offset)
	return sum.normalized()


func _open_mask() -> int:
	return (1 << open_layers) - 1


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
	var open := _open_mask()
	var reach := ceili(ball_radius / CELL)
	if x >= reach and y >= reach and x < width - reach and y < height - reach:
		for offset in _ball_offsets:
			if mask[index + offset] & open != 0:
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
