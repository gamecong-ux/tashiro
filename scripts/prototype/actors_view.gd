class_name ActorsView
extends Node2D
## 弾と発射台の表示。

var ball_positions := PackedVector2Array()
var launcher_position := Vector2.ZERO
var aim_dir := Vector2.UP


func _draw() -> void:
	draw_line(launcher_position, launcher_position + aim_dir * 34.0, Color("b5ffe4"), 12.0)
	draw_circle(launcher_position, 20.0, Color("4fd1a5"))
	draw_circle(launcher_position, 12.0, Color("0d2b24"))
	for ball_position in ball_positions:
		draw_circle(ball_position, BallPath.BALL_RADIUS, Color.WHITE)
		draw_arc(ball_position, BallPath.BALL_RADIUS - 1.0, 0.0, TAU, 24, Color("ff9d2e"), 2.0, true)
