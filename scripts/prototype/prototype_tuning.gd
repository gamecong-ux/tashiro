class_name PrototypeTuning
extends RefCounted
## ゲーム中に変更できる調整値。すべて試作用の仮値。

signal changed

const DEFAULTS := {
	"ball_speed": 500.0,
	"break_radius": 40.0,
	"bar_width": 160.0,
	"max_angle": 70.0,
	"boost_scale": 2.0,
	"show_prediction": true,
	"boost_enabled": true,
}

## スライダー定義: 表示名, 最小, 最大, 刻み, 表示書式
const SLIDERS := {
	"ball_speed": ["弾速", 200.0, 1200.0, 10.0, "%d px/秒"],
	"break_radius": ["破壊半径", 15.0, 120.0, 1.0, "%d px"],
	"bar_width": ["バーの幅", 60.0, 400.0, 5.0, "%d px"],
	"max_angle": ["最大反射角度", 30.0, 80.0, 1.0, "±%d°"],
	"boost_scale": ["倍速倍率", 1.0, 4.0, 0.1, "%.1f 倍"],
}

const TOGGLES := {
	"show_prediction": "予測軌道を表示",
	"boost_enabled": "倍速機能（右クリック長押し）",
}

var ball_speed: float
var break_radius: float
var bar_width: float
var max_angle: float
var boost_scale: float
var show_prediction: bool
var boost_enabled: bool


func _init() -> void:
	restore_defaults()


func set_value(key: String, value: Variant) -> void:
	if get(key) == value:
		return
	set(key, value)
	changed.emit()


func restore_defaults() -> void:
	for key: String in DEFAULTS:
		set(key, DEFAULTS[key])
	changed.emit()
