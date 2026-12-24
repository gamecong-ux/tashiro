class_name ActorsView
extends Node2D
## 弾・バー・発射台の表示。

var ball_position := Vector2.ZERO
var bar_rect := Rect2()
var show_bar := true
var launcher_position := Vector2.ZERO
var aim_dir := Vector2.UP
var boosting := false


func _draw() -> void:
	if show_bar:
		draw_rect(bar_rect, Color("4fd1a5"))
		draw_rect(bar_rect.grow_individual(0, 0, 0, -bar_rect.size.y * 0.6), Color("b5ffe4"))
		# 中央（真上に返る位置）の目印。
		var center := bar_rect.get_center()
		draw_rect(Rect2(center.x - 1.5, bar_rect.position.y, 3.0, bar_rect.size.y), Color("0d2b24"))
	else:
		draw_line(launcher_position, launcher_position + aim_dir * 34.0, Color("b5ffe4"), 12.0)
		draw_circle(launcher_position, 20.0, Color("4fd1a5"))
		draw_circle(launcher_position, 12.0, Color("0d2b24"))
	if boosting:
		draw_circle(ball_position, BallPath.BALL_RADIUS + 5.0, Color(1.0, 0.65, 0.2, 0.45))
	draw_circle(ball_position, BallPath.BALL_RADIUS, Color.WHITE)
	draw_arc(ball_position, BallPath.BALL_RADIUS - 1.0, 0.0, TAU, 24, Color("ff9d2e"), 2.0, true)
