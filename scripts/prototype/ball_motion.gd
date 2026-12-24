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


func start(from: Vector2, direction: Vector2, target_line_y: float) -> void:
	origin = from
	dir = direction
	line_y = target_line_y
	_travelled = 0.0
	event = BallPath.next_event(field, play_rect, from, direction, target_line_y)


func position() -> Vector2:
	return origin + dir * _travelled


## distance だけ進む。次の衝突に届いたら余りの距離を、届かなければ -1 を返す。
func advance(distance: float) -> float:
	var gap := event.distance - _travelled
	if distance < gap:
		_travelled += distance
		return -1.0
	_travelled = event.distance
	return distance - gap


## 壁・装甲での反射後の線分へ移る。装甲を削った後に呼ぶこと。
func bounce() -> void:
	start(event.out_position, event.out_dir, line_y)
