class_name PrototypeHud
extends PanelContainer
## 検証用UI。状態の表示と調整値の変更だけを行う。

const LAYER_NAMES := ["Layer 1 外部装甲", "Layer 2 内部装甲", "Layer 3 最終装甲"]
const HELP := {
	false: "マウス横移動: バー\n左クリック: 発射\n右クリック長押し: 倍速\n1 / 2: モードA / B　　R: リセット",
	true: "マウス: 照準\n左クリック: 発射\n1 / 2: モードA / B　　R: リセット",
}

var _tuning: PrototypeTuning
var _mode_label: Label
var _status_label: Label
var _help_label: Label
var _bars: Array[ProgressBar] = []
var _bar_labels: Array[Label] = []
var _sliders := {}
var _value_labels := {}
var _toggles := {}


func setup(tuning: PrototypeTuning) -> void:
	_tuning = tuning
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	add_child(box)

	_mode_label = _label(box, 19, Color("ffe08a"))
	_status_label = _label(box, 14)
	box.add_child(HSeparator.new())
	for i in 4:
		_add_ratio_row(box, LAYER_NAMES[i] if i < 3 else "全体", HitEffects.LAYER_COLORS[i] if i < 3 else Color("7fe0a8"))
	box.add_child(HSeparator.new())
	for key: String in PrototypeTuning.SLIDERS:
		_add_slider(box, key)
	for key: String in PrototypeTuning.TOGGLES:
		var toggle := CheckBox.new()
		toggle.name = "Toggle_" + key
		toggle.text = PrototypeTuning.TOGGLES[key]
		toggle.focus_mode = Control.FOCUS_NONE
		toggle.add_theme_font_size_override("font_size", 14)
		toggle.toggled.connect(func(on: bool) -> void: _tuning.set_value(key, on))
		box.add_child(toggle)
		_toggles[key] = toggle
	var button := Button.new()
	button.name = "RestoreDefaults"
	button.text = "調整値を初期値に戻す"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_tuning.restore_defaults)
	box.add_child(button)
	box.add_child(HSeparator.new())
	_help_label = _label(box, 14, Color("b9c6d3"))

	_tuning.changed.connect(_sync_controls)
	_sync_controls()


func set_ratios(field: ArmorField) -> void:
	for i in 4:
		var ratio := field.layer_ratio(i) if i < 3 else field.total_ratio()
		_bars[i].value = ratio * 100.0
		_bar_labels[i].text = "%.1f%%" % (ratio * 100.0)


func set_status(mode_b: bool, flying: bool, game_speed: float) -> void:
	_mode_label.text = "モードB：直接発射型" if mode_b else "モードA：王道ブロック崩し型"
	_help_label.text = HELP[mode_b]
	_status_label.text = "%s ／ ゲーム速度 %.1f倍 ／ FPS %d\n弾速 %d px/秒 ／ 破壊半径 %d px" % [
		"飛行中" if flying else "発射待ち", game_speed, Engine.get_frames_per_second(),
		roundi(_tuning.ball_speed * game_speed), roundi(_tuning.break_radius)]


func _label(parent: Control, font_size: int, color := Color.WHITE) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _add_ratio_row(box: Control, title: String, color: Color) -> void:
	var row := HBoxContainer.new()
	box.add_child(row)
	var title_label := _label(row, 14)
	title_label.text = title
	title_label.custom_minimum_size.x = 122
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size.y = 12
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)
	var track := StyleBoxFlat.new()
	track.bg_color = Color("333d4d")
	bar.add_theme_stylebox_override("background", track)
	row.add_child(bar)
	var value := _label(row, 14)
	value.custom_minimum_size.x = 56
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bars.append(bar)
	_bar_labels.append(value)


func _add_slider(box: Control, key: String) -> void:
	var spec: Array = PrototypeTuning.SLIDERS[key]
	var row := HBoxContainer.new()
	box.add_child(row)
	var title := _label(row, 14)
	title.text = spec[0]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_value_labels[key] = _label(row, 14, Color("8fe3ff"))
	var slider := HSlider.new()
	slider.name = "Slider_" + key
	slider.min_value = spec[1]
	slider.max_value = spec[2]
	slider.step = spec[3]
	# 1/2/Rキーやホイールの誤操作で値が変わらないようにする。
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	slider.value_changed.connect(func(value: float) -> void: _tuning.set_value(key, value))
	box.add_child(slider)
	_sliders[key] = slider


func _sync_controls() -> void:
	for key: String in _sliders:
		_sliders[key].set_value_no_signal(_tuning.get(key))
		_value_labels[key].text = PrototypeTuning.SLIDERS[key][4] % _tuning.get(key)
	for key: String in _toggles:
		_toggles[key].set_pressed_no_signal(_tuning.get(key))
