class_name PredictionView
extends Node2D
## 予測軌道の表示。計算は BallPath.predict() が行い、ここは描くだけ。

const PATH_COLOR := Color("8fe3ff")
const BAR_COLOR := Color("ffe08a")
const MISS_COLOR := Color("ff6b6b")
const BOUNCE_LENGTH := 45.0

var _paths: Array[Dictionary] = []
var _landing := Vector2.INF
var _landing_caught := false


func clear() -> void:
	_paths.clear()
	_landing = Vector2.INF
	queue_redraw()


func add_path(points: PackedVector2Array, armor_index: int, out_dir: Vector2, color: Color) -> void:
	_paths.append({ "points": points, "armor_index": armor_index, "out_dir": out_dir, "color": color })
	queue_redraw()


func set_landing(point: Vector2, caught: bool) -> void:
	_landing = point
	_landing_caught = caught
	queue_redraw()


func _draw() -> void:
	for path in _paths:
		_draw_path(path)
	if _landing != Vector2.INF:
		var color := BAR_COLOR if _landing_caught else MISS_COLOR
		draw_arc(_landing, BallPath.BALL_RADIUS + 3.0, 0.0, TAU, 24, color, 2.5, true)
		draw_line(_landing + Vector2(0, 14), _landing + Vector2(0, 34), color, 2.5)


func _draw_path(path: Dictionary) -> void:
	var points: PackedVector2Array = path.points
	var hit: int = path.armor_index
	var color: Color = path.color
	for i in range(1, points.size()):
		if points[i - 1].distance_squared_to(points[i]) < 1.0:
			continue
		# 装甲に当たるまでは明るく、その先（落下地点まで）は控えめに。
		if hit < 0 or i <= hit:
			draw_dashed_line(points[i - 1], points[i], Color(color, 0.85), 2.0, 9.0)
		else:
			draw_line(points[i - 1], points[i], Color(color, 0.2), 1.5)
	if hit >= 0:
		draw_arc(points[hit], BallPath.BALL_RADIUS, 0.0, TAU, 24, color, 2.0, true)
		if hit == points.size() - 1:
			draw_line(points[hit], points[hit] + path.out_dir * BOUNCE_LENGTH, Color(color, 0.45), 2.0)
