class_name PrototypeTuning
extends RefCounted
## ゲーム中に変更できる調整値。すべて試作用の仮値。

signal changed

const DEFAULTS := {
	"ball_speed": 500.0,
	"break_radius": 40.0,
	"hardness_step": 1,
	"show_prediction": true,
}

## スライダー定義: 表示名, 最小, 最大, 刻み, 表示書式
const SLIDERS := {
	"ball_speed": ["弾速", 200.0, 1200.0, 10.0, "%d px/秒"],
	"break_radius": ["破壊半径", 15.0, 120.0, 1.0, "%d px"],
	"hardness_step": ["階層ごとに増える硬さ", 0.0, 3.0, 1.0, "+%d 発"],
}

const TOGGLES := {
	"show_prediction": "予測軌道を表示",
}

var ball_speed: float
var break_radius: float
## 1階層深くなるごとに増える、同じ場所を壊すのに必要な命中数。
var hardness_step: int
var show_prediction: bool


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
