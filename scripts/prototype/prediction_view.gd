class_name PredictionView
extends Node2D
## 予測軌道の表示。計算は BallPath.predict() が行い、ここは描くだけ。

const PATH_COLOR := Color("8fe3ff")
const BOUNCE_LENGTH := 45.0

var _path: BallPath.Prediction


func clear() -> void:
	_path = null
	queue_redraw()


func show_path(path: BallPath.Prediction) -> void:
	_path = path
	queue_redraw()


func _draw() -> void:
	if _path == null:
		return
	var points := _path.points
	for i in range(1, points.size()):
		if points[i - 1].distance_squared_to(points[i]) >= 1.0:
			draw_dashed_line(points[i - 1], points[i], Color(PATH_COLOR, 0.85), 2.0, 9.0)
	if _path.hits_armor:
		draw_arc(points[-1], BallPath.BALL_RADIUS, 0.0, TAU, 24, PATH_COLOR, 2.0, true)
		draw_line(points[-1], points[-1] + _path.out_dir * BOUNCE_LENGTH, Color(PATH_COLOR, 0.45), 2.0)
