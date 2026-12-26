class_name PrototypeHud
extends PanelContainer
## 検証用UI。状態の表示と調整値の変更だけを行う。

const LAYER_NAMES := ["Layer 1 コート", "Layer 2 カーディガン", "Layer 3 シャツ", "Layer 4 タンクトップ"]
const HELP := "マウス: 照準\n左クリック: 発射（続けて撃てる）\nR: リセット"

var _tuning: PrototypeTuning
var _status_label: Label
var _layer_label: Label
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

	_status_label = _label(box, 14)
	box.add_child(HSeparator.new())
	for i in ArmorField.LAYER_COUNT:
		_add_ratio_row(box, LAYER_NAMES[i], HitEffects.LAYER_COLORS[i])
	_add_ratio_row(box, "全体", Color("7fe0a8"))
	_layer_label = _label(box, 14, Color("ffe08a"))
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
	_label(box, 14, Color("b9c6d3")).text = HELP

	_tuning.changed.connect(_sync_controls)
	_sync_controls()


func set_ratios(field: ArmorField) -> void:
	for i in ArmorField.LAYER_COUNT + 1:
		var ratio := field.layer_ratio(i) if i < ArmorField.LAYER_COUNT else field.total_ratio()
		_bars[i].value = ratio * 100.0
		_bar_labels[i].text = "%.1f%%" % (ratio * 100.0)
		if i < ArmorField.LAYER_COUNT and i >= field.open_layers:
			_bar_labels[i].text = "未解放"


func set_layer(field: ArmorField) -> void:
	var text := "Layer %d：同じ場所に%d発で壊れる\n" % [field.open_layers, field.hardness()]
	if field.invincible_left > 0.0:
		text += "無敵中 あと%.1f秒" % field.invincible_left
	elif field.open_layers < ArmorField.LAYER_COUNT:
		text += "%d%% 壊すと次の階層へ" % roundi(ArmorField.UNLOCK_RATIO * 100.0)
	else:
		text += "最後の階層を破壊中"
	_layer_label.text = text


func set_status(ball_count: int) -> void:
	_status_label.text = "%s ／ FPS %d" % [
		"飛行中 %d発" % ball_count if ball_count > 0 else "発射待ち", Engine.get_frames_per_second()]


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
	title_label.custom_minimum_size.x = 150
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
