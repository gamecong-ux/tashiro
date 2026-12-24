extends SceneTree
## 仮素材（オリジナルのメカ風イラスト4枚）を生成する。
## 実行: godot --headless --path . --script res://tools/generate_placeholder_art.gd

const OUT := "res://assets/prototype/"
const SILHOUETTE := "M200,14 L360,14 L388,56 L388,106 L420,96 L520,106 L552,156 L552,304 L502,336 L470,304 L452,410 L108,410 L90,304 L58,336 L8,304 L8,156 L40,106 L140,96 L172,106 L172,56 Z"


func _init() -> void:
	_save("layer_1_outer", "#5f7488", "#2b3947", _outer())
	_save("layer_2_inner", "#c8702a", "#5a2a10", _inner())
	_save("layer_3_final", "#5a2f96", "#1f0d40", _final())
	_save("layer_4_base", "#f3e3c3", "#2f8f86", _base())
	quit()


func _save(file: String, fill: String, edge: String, body: String) -> void:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="560" height="420" viewBox="0 0 560 420">'
	svg += '<defs><clipPath id="c"><path d="%s"/></clipPath></defs>' % SILHOUETTE
	svg += '<path d="%s" fill="%s"/><g clip-path="url(#c)">%s</g>' % [SILHOUETTE, fill, body]
	svg += '<path d="%s" fill="none" stroke="%s" stroke-width="5" stroke-linejoin="round" clip-path="url(#c)"/></svg>' % [SILHOUETTE, edge]
	var image := Image.new()
	var error := image.load_svg_from_string(svg, 2.0)
	if error == OK:
		error = image.save_png(OUT + file + ".png")
	print(file, ": ", error_string(error), " ", image.get_size())


func _poly(points: String, fill: String, stroke := "none", w := 0) -> String:
	return '<polygon points="%s" fill="%s" stroke="%s" stroke-width="%d"/>' % [points, fill, stroke, w]


func _circle(x: float, y: float, r: float, fill: String, stroke := "none", w := 0) -> String:
	return '<circle cx="%s" cy="%s" r="%s" fill="%s" stroke="%s" stroke-width="%d"/>' % [x, y, r, fill, stroke, w]


func _line(d: String, stroke: String, w: int) -> String:
	return '<path d="%s" fill="none" stroke="%s" stroke-width="%d"/>' % [d, stroke, w]


## Layer 1: 青灰色の重装甲板とリベット、警戒縞。
func _outer() -> String:
	var s := ""
	s += _poly("200,14 360,14 388,56 388,106 172,106 172,56", "#74899d", "#2b3947", 4)
	s += _poly("196,54 364,54 350,82 210,82", "#1a232c", "#2b3947", 3)
	s += _poly("204,60 270,60 262,74 214,74", "#ff4b3a") + _poly("356,60 290,60 298,74 346,74", "#ff4b3a")
	s += _poly("8,156 40,106 140,96 156,200 90,304 8,304", "#8097ab", "#2b3947", 4)
	s += _poly("552,156 520,106 420,96 404,200 470,304 552,304", "#8097ab", "#2b3947", 4)
	s += _poly("172,112 388,112 404,200 280,250 156,200", "#6d8396", "#2b3947", 4)
	s += _poly("156,206 276,256 276,410 108,410 92,304", "#566a7d", "#2b3947", 4)
	s += _poly("404,206 284,256 284,410 452,410 468,304", "#566a7d", "#2b3947", 4)
	for i in 14:
		s += _poly("%d,372 %d,372 %d,396 %d,396" % [100 + i * 28, 114 + i * 28, 102 + i * 28, 88 + i * 28], "#e8c23a")
	for p: Vector2 in [Vector2(36, 150), Vector2(122, 122), Vector2(30, 280), Vector2(100, 268), Vector2(190, 132),
			Vector2(280, 128), Vector2(280, 226), Vector2(150, 240), Vector2(130, 340), Vector2(250, 280), Vector2(250, 350)]:
		for x: float in [p.x, 560.0 - p.x]:
			s += _circle(x, p.y, 6, "#c3d0db", "#2b3947", 2)
	return s


## Layer 2: 銅色の内部機構。歯車と配管。
func _inner() -> String:
	var s := ""
	for i in 12:
		s += _line("M0,%d H560" % (i * 36 + 16), "#a85618", 6)
	for x: int in [120, 200, 360, 440]:
		s += _line("M%d,0 V420" % x, "#7a3a12", 16) + _line("M%d,0 V420" % (x - 2), "#f0a860", 5)
	for g: Vector3 in [Vector3(280, 200, 74), Vector3(70, 210, 50), Vector3(490, 210, 50), Vector3(280, 58, 38), Vector3(200, 340, 44), Vector3(360, 340, 44)]:
		for i in 10:
			var a := TAU * i / 10.0
			s += _circle(g.x + cos(a) * g.z, g.y + sin(a) * g.z, g.z * 0.17, "#ffd27a", "#5a2a10", 2)
		s += _circle(g.x, g.y, g.z, "#ffd27a", "#5a2a10", 4)
		s += _circle(g.x, g.y, g.z * 0.62, "#b4551c", "#5a2a10", 4)
		s += _circle(g.x, g.y, g.z * 0.24, "#3a1a0a", "#ffd27a", 3)
	return s


## Layer 3: 紫の最終装甲。六角格子と発光回路。
func _final() -> String:
	var s := ""
	for row in 11:
		for column in 12:
			var x := column * 52 + (26 if row % 2 else 0)
			var y := row * 45
			s += _poly("%d,%d %d,%d %d,%d %d,%d %d,%d %d,%d" % [x, y - 28, x + 24, y - 14, x + 24, y + 14, x, y + 28, x - 24, y + 14, x - 24, y - 14], "#6d3cb4" if (row + column) % 3 else "#8450d0", "#2a1256", 3)
	for d: String in ["M280,14 V130", "M280,270 V410", "M210,200 H120 L80,160 V110", "M350,200 H440 L480,160 V110",
			"M225,245 L160,310 V410", "M335,245 L400,310 V410", "M120,200 L70,250 V320", "M440,200 L490,250 V320"]:
		s += _line(d, "#d02bd8", 9) + _line(d, "#ffc4ff", 3)
	s += _poly("280,120 350,160 350,240 280,280 210,240 210,160", "#2a1256", "#ff6cff", 6)
	s += _poly("280,150 324,175 324,225 280,250 236,225 236,175", "#ff5cf0", "#ffffff", 4)
	return s


## Layer 4: 破壊できない下地。クリーム色と青緑の小さな機械（本番イラストの代わり）。
func _base() -> String:
	var s := ""
	for i in 9:
		s += _circle(280, 210, 330 - i * 34, "#f3e3c3" if i % 2 else "#e4f0d8")
	s += '<rect x="196" y="28" width="168" height="84" rx="30" fill="#ffffff" stroke="#2f8f86" stroke-width="6"/>'
	s += _circle(244, 66, 13, "#2f8f86") + _circle(316, 66, 13, "#2f8f86")
	s += _circle(248, 62, 4, "#ffffff") + _circle(320, 62, 4, "#ffffff")
	s += _line("M262,88 Q280,102 298,88", "#2f8f86", 5)
	s += '<rect x="176" y="126" width="208" height="230" rx="46" fill="#ffffff" stroke="#2f8f86" stroke-width="6"/>'
	s += '<rect x="40" y="140" width="92" height="140" rx="40" fill="#a8dcd2" stroke="#2f8f86" stroke-width="6"/>'
	s += '<rect x="428" y="140" width="92" height="140" rx="40" fill="#a8dcd2" stroke="#2f8f86" stroke-width="6"/>'
	s += _circle(280, 226, 62, "#ffe27a", "#2f8f86", 6)
	s += '<path d="M280,262 C230,226 246,190 280,212 C314,190 330,226 280,262 Z" fill="#f0605a"/>'
	for i in 5:
		s += _circle(216 + i * 32, 326, 8, "#2f8f86" if i % 2 else "#f0605a")
	s += '<rect x="196" y="372" width="168" height="24" rx="12" fill="#a8dcd2" stroke="#2f8f86" stroke-width="4"/>'
	return s
