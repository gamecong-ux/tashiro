class_name HitEffects
extends Node2D
## 着弾時の演出。破壊円の輪郭・閃光と、壊した層の色の破片を1ノードで描く。

const LIFE := 0.4
const LAYER_COLORS: Array[Color] = [Color("a9c1d6"), Color("ffb14d"), Color("e673ff"), Color("ff7f8f")]
const BASE_COLOR := Color("fff2a8")
const SHARDS_PER_LAYER := 8
const BLOCK_COLOR := Color("8fe3ff")
const BLOCK_RADIUS := 14.0
## 階層を壊したときの演出。
const BREAK_LIFE := 0.8
const BREAK_SHARDS := 90
const WAVE_RADIUS := 420.0

var _rings: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _waves: Array[Dictionary] = []


func burst(center: Vector2, radius: float, result: Dictionary) -> void:
	var exposed: bool = result.exposed > 0
	_rings.append({ "center": center, "radius": radius, "age": 0.0, "color": BASE_COLOR if exposed else Color.WHITE, "exposed": exposed })
	for layer in ArmorField.LAYER_COUNT:
		if result.removed[layer] == 0:
			continue
		for i in SHARDS_PER_LAYER:
			var direction := Vector2.from_angle(randf() * TAU)
			_shards.append({
				"position": center + direction * radius * randf_range(0.2, 0.9),
				"velocity": direction * randf_range(60.0, 200.0),
				"size": randf_range(2.0, 4.5),
				"age": 0.0,
				"life": LIFE,
				"color": LAYER_COLORS[layer],
			})
	queue_redraw()


## 無敵時間中に弾を跳ね返したときの小さな光。
func block(center: Vector2) -> void:
	_rings.append({ "center": center, "radius": BLOCK_RADIUS, "age": 0.0, "color": BLOCK_COLOR, "exposed": false })
	queue_redraw()


## 階層を壊した瞬間。体全体から破片が飛び散り、着弾点から衝撃波が広がる。
func break_layer(center: Vector2, field: ArmorField, layer: int) -> void:
	_waves.append({ "center": center, "age": 0.0, "color": LAYER_COLORS[layer] })
	for i in BREAK_SHARDS:
		var point := field.position + Vector2(randf(), randf()) * field.size
		if not field.is_solid_at(point):
			continue
		_shards.append({
			"position": point,
			"velocity": (point - center).normalized() * randf_range(120.0, 380.0) + Vector2(0.0, -120.0),
			"size": randf_range(4.0, 9.0),
			"age": 0.0,
			"life": BREAK_LIFE,
			"color": LAYER_COLORS[layer],
		})
	queue_redraw()


func clear() -> void:
	_waves.clear()
	_rings.clear()
	_shards.clear()
	queue_redraw()


func is_empty() -> bool:
	return _rings.is_empty() and _shards.is_empty() and _waves.is_empty()


func advance(delta: float) -> void:
	if is_empty():
		return
	for ring in _rings:
		ring.age += delta
	for wave in _waves:
		wave.age += delta
	for shard in _shards:
		shard.age += delta
		shard.velocity.y += 500.0 * delta
		shard.position += shard.velocity * delta
	_rings = _rings.filter(func(ring: Dictionary) -> bool: return ring.age < LIFE)
	_shards = _shards.filter(func(shard: Dictionary) -> bool: return shard.age < shard.life)
	_waves = _waves.filter(func(wave: Dictionary) -> bool: return wave.age < BREAK_LIFE)
	queue_redraw()


func _draw() -> void:
	for ring in _rings:
		var t: float = ring.age / LIFE
		var color: Color = ring.color
		draw_circle(ring.center, ring.radius, Color(color, 0.4 * maxf(1.0 - t * 3.0, 0.0)))
		draw_arc(ring.center, ring.radius, 0.0, TAU, 48, Color(color, 1.0 - t), 2.5, true)
		if ring.exposed:
			draw_arc(ring.center, ring.radius * (1.0 + t * 0.35), 0.0, TAU, 48, Color(color, 0.7 * (1.0 - t)), 2.0, true)
	for shard in _shards:
		var side: float = shard.size
		draw_rect(Rect2(shard.position - Vector2.ONE * side * 0.5, Vector2.ONE * side), Color(shard.color, 1.0 - shard.age / shard.life))
	for wave in _waves:
		var t: float = wave.age / BREAK_LIFE
		draw_arc(wave.center, WAVE_RADIUS * sqrt(t), 0.0, TAU, 96, Color(wave.color, 1.0 - t), 6.0 * (1.0 - t) + 1.0, true)
