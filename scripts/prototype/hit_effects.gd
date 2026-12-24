class_name HitEffects
extends Node2D
## 着弾時の演出。破壊円の輪郭・閃光と、壊した層の色の破片を1ノードで描く。

const LIFE := 0.4
const LAYER_COLORS: Array[Color] = [Color("a9c1d6"), Color("ffb14d"), Color("e673ff")]
const BASE_COLOR := Color("fff2a8")
const SHARDS_PER_LAYER := 8

var _rings: Array[Dictionary] = []
var _shards: Array[Dictionary] = []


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
				"color": LAYER_COLORS[layer],
			})
	queue_redraw()


func clear() -> void:
	_rings.clear()
	_shards.clear()
	queue_redraw()


func is_empty() -> bool:
	return _rings.is_empty() and _shards.is_empty()


func advance(delta: float) -> void:
	if is_empty():
		return
	for ring in _rings:
		ring.age += delta
	for shard in _shards:
		shard.age += delta
		shard.velocity.y += 500.0 * delta
		shard.position += shard.velocity * delta
	_rings = _rings.filter(func(ring: Dictionary) -> bool: return ring.age < LIFE)
	_shards = _shards.filter(func(shard: Dictionary) -> bool: return shard.age < LIFE)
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
		draw_rect(Rect2(shard.position - Vector2.ONE * side * 0.5, Vector2.ONE * side), Color(shard.color, 1.0 - shard.age / LIFE))
