class_name BallMotion
extends RefCounted
## 飛行中の弾。次の衝突を1度だけ計算し、そこまでの線分上を進む。
## フレームの刻み方や速度によって軌道が変わらない。

var field: ArmorField
var play_rect: Rect2
var dir := Vector2.UP
var line_y := 0.0
var event: BallPath.PathEvent
## 現在の線分の始点。
var origin := Vector2.ZERO

var _travelled := 0.0
## 階層の解放時に装甲の中におり、外へ抜けるまで衝突しない状態で出発したか。
var _escaping := false


func start(from: Vector2, direction: Vector2, target_line_y: float) -> void:
	origin = from
	dir = direction
	line_y = target_line_y
	_travelled = 0.0
	_escaping = field.overlaps_ball(from)
	event = BallPath.next_event(field, play_rect, from, direction, target_line_y)


func position() -> Vector2:
	return origin + dir * _travelled


## 次の衝突までの距離。
func gap() -> float:
	return event.distance - _travelled


## 次の衝突を越えない範囲で進む。
func move(distance: float) -> void:
	_travelled = minf(_travelled + distance, event.distance)


## 別の弾が装甲を削ったときに呼び、消えた装甲へ当たらないよう次の衝突を求め直す。
## 装甲は減るだけなので、装甲以外へ向かう弾の行き先は変わらない。
## ただし装甲から抜け出す途中の弾は、抜ける地点が変わりうるので現在地から求め直す。
func armor_changed() -> void:
	if _escaping:
		start(position(), dir, line_y)
	elif event.kind == BallPath.Kind.ARMOR:
		event = BallPath.next_event(field, play_rect, origin, dir, line_y)


## 新しい階層が当たり判定を持ったときに呼び、現在地から先の衝突を求め直す。
func layer_unlocked() -> void:
	start(position(), dir, line_y)


## 壁・装甲での反射後の線分へ移る。装甲を削った後に呼ぶこと。
func bounce() -> void:
	start(event.out_position, event.out_dir, line_y)
