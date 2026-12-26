class_name BallPath
extends RefCounted
## 弾の軌道計算。実際の弾の移動と予測表示の両方がこのクラスを使う。

const BALL_RADIUS := 8.0
## 反射後、この距離まで装甲に触れない向きを選ぶ。
## 同じ衝突で続けて装甲が削れることと、弾が装甲に埋まることを防ぐ。
const CLEARANCE := 8.0
## 接触セルの手前で弾を止めるための余裕。
const CONTACT_MARGIN := 0.01
## 装甲で反射した弾が真横に近い向きになり、永久に戻らなくなるのを防ぐ下限。
const MIN_VERTICAL := 0.1
## 反射時に弾を表面から離す量（px）の候補。小さい順に試す。
const PUSH_STEPS: Array[float] = [0.0, 1.0, 2.0, 3.0, 4.0]
const MAX_EVENTS := 48

enum Kind { WALL, ARMOR, LINE }


class PathEvent:
	extends RefCounted
	var kind := Kind.WALL
	var distance := INF
	## 衝突時の弾の中心。
	var position := Vector2.ZERO
	## 弾が触れた地点（破壊円の中心）。
	var contact := Vector2.ZERO
	var out_dir := Vector2.ZERO
	## 反射後の出発点。装甲では表面からわずかに離れることがある。
	var out_position := Vector2.ZERO


class Prediction:
	extends RefCounted
	var points := PackedVector2Array()
	## 最後の点が装甲への着弾か。違えば下まで戻る軌道。
	var hits_armor := false
	var out_dir := Vector2.ZERO


## 次に起きる衝突を求める。play_rect は壁の内側、line_y は下方向の判定線（弾の中心）。
static func next_event(field: ArmorField, play_rect: Rect2, origin: Vector2, dir: Vector2, line_y: float) -> PathEvent:
	var event := PathEvent.new()
	event.out_dir = dir
	var left := play_rect.position.x + BALL_RADIUS
	var right := play_rect.end.x - BALL_RADIUS
	var top := play_rect.position.y + BALL_RADIUS

	if dir.x < 0.0:
		event.distance = maxf((left - origin.x) / dir.x, 0.0)
		event.out_dir = Vector2(-dir.x, dir.y)
	elif dir.x > 0.0:
		event.distance = maxf((right - origin.x) / dir.x, 0.0)
		event.out_dir = Vector2(-dir.x, dir.y)
	if dir.y < 0.0:
		var d := maxf((top - origin.y) / dir.y, 0.0)
		if d < event.distance:
			event.distance = d
			event.out_dir = Vector2(dir.x, -dir.y)
	elif dir.y > 0.0:
		var d := maxf((line_y - origin.y) / dir.y, 0.0)
		if d <= event.distance:
			event.distance = d
			event.kind = Kind.LINE
			event.out_dir = dir

	var armor_distance := field.trace(origin, dir, event.distance)
	if armor_distance < event.distance:
		event.kind = Kind.ARMOR
		event.distance = maxf(armor_distance - CONTACT_MARGIN, 0.0)
		event.position = origin + dir * event.distance
		var normal := field.hit_normal()
		if normal == Vector2.ZERO:
			normal = -dir
		event.contact = event.position - normal * BALL_RADIUS
		event.out_position = event.position
		_reflect_off_armor(field, event, dir, normal)
		return event

	event.position = origin + dir * event.distance
	event.position.x = clampf(event.position.x, left, right)
	event.position.y = maxf(event.position.y, top)
	event.contact = event.position
	event.out_position = event.position
	return event


## 次に装甲へ当たるか、line_y に届くまでの軌道。
static func predict(field: ArmorField, play_rect: Rect2, origin: Vector2, dir: Vector2, line_y: float) -> Prediction:
	var result := Prediction.new()
	result.points.append(origin)
	for i in MAX_EVENTS:
		var event := next_event(field, play_rect, origin, dir, line_y)
		result.points.append(event.position)
		result.out_dir = event.out_dir
		result.hits_armor = event.kind == Kind.ARMOR
		if event.kind != Kind.WALL:
			break
		origin = event.out_position
		dir = event.out_dir
	return result


## 反射後の向き（out_dir）と出発点（out_position）を決める。
static func _reflect_off_armor(field: ArmorField, event: PathEvent, dir: Vector2, normal: Vector2) -> void:
	var candidate := dir
	for i in 6:
		if candidate.dot(normal) < 0.0:
			candidate = candidate.bounce(normal)
		else:
			# 浅くかすめて向きが決まらない場合。表面から少しだけ離す。
			candidate = (candidate + normal * 0.12).normalized()
		candidate = _keep_vertical(candidate)
		# 斜面はセルの階段なので、表面に接したままだと同じ段差へ再接触する。
		# 正しい反射方向を保つため、向きではなく出発点を法線方向へわずかにずらす。
		for push: float in PUSH_STEPS:
			var start := event.position + normal * push
			if not field.overlaps_ball(start) and field.trace(start, candidate, CLEARANCE) == INF:
				event.out_dir = candidate
				event.out_position = start
				return
		if field.trace(event.position, candidate, CLEARANCE) != INF:
			normal = field.hit_normal()
	# 狭い隙間などで向きが決まらないときは、通ってきた道を戻る。
	event.out_dir = -dir


static func _keep_vertical(dir: Vector2) -> Vector2:
	if absf(dir.y) >= MIN_VERTICAL:
		return dir.normalized()
	var y := -MIN_VERTICAL if dir.y < 0.0 else MIN_VERTICAL
	var x := sqrt(1.0 - MIN_VERTICAL * MIN_VERTICAL)
	return Vector2(-x if dir.x < 0.0 else x, y)
