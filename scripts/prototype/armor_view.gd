class_name ArmorView
extends Node2D
## 装甲イラストの表示。透過PNGを差し替えるだけで絵を変更できる。
## 原点が画像の左上。ノードの位置を動かしても判定側（ArmorField）は動かない。

const SHAKE_TIME := 0.12
const SHAKE_PIXELS := 3.0
const FLASH_TIME := 0.35
const FLASH_STRENGTH := 0.75

@export var display_size := Vector2(560, 420)
## 上から順に ArmorField.LAYER_COUNT 枚。
@export var armor_textures: Array[Texture2D] = []
## 一番下の絵（下地）。破壊不可・衝突判定なし。
@export var base_texture: Texture2D

var field := ArmorField.new()

var _mask_texture: ImageTexture
var _damage_texture: ImageTexture
var _home := Vector2.ZERO
var _shake_left := 0.0
var _flash_left := 0.0


func _ready() -> void:
	_home = position
	var images: Array[Image] = []
	for texture in armor_textures:
		var image := texture.get_image()
		if image.is_compressed():
			image.decompress()
		images.append(image)
	field.setup(images, position, display_size, BallPath.BALL_RADIUS)
	_mask_texture = ImageTexture.create_from_image(_cell_image(field.mask))
	_damage_texture = ImageTexture.create_from_image(_cell_image(field.damage))
	var shader_material := material as ShaderMaterial
	for i in armor_textures.size():
		shader_material.set_shader_parameter("layer_%d" % (i + 1), armor_textures[i])
	shader_material.set_shader_parameter("layer_base", base_texture)
	shader_material.set_shader_parameter("mask_tex", _mask_texture)
	shader_material.set_shader_parameter("damage_tex", _damage_texture)
	shader_material.set_shader_parameter("field_cells", display_size / ArmorField.CELL)
	shader_material.set_shader_parameter("pad_cells", float(ArmorField.PAD))


func _draw() -> void:
	draw_texture_rect(base_texture, Rect2(Vector2.ZERO, display_size), false)


## 破壊状態を画面へ反映する。
func refresh() -> void:
	_mask_texture.update(_cell_image(field.mask))
	_damage_texture.update(_cell_image(field.damage))


func shake() -> void:
	_shake_left = SHAKE_TIME


func stop_shake() -> void:
	_shake_left = 0.0
	position = _home


## 階層を壊した瞬間に全体を1回だけ白く光らせる。
func flash() -> void:
	_flash_left = FLASH_TIME


func stop_effects() -> void:
	stop_shake()
	_flash_left = 0.0


func advance(delta: float) -> void:
	_flash_left = maxf(_flash_left - delta, 0.0)
	var shader_material := material as ShaderMaterial
	shader_material.set_shader_parameter("hardness", float(field.hardness()))
	var current := Vector4.ZERO
	current[field.open_layers - 1] = 1.0
	shader_material.set_shader_parameter("current_layer", current)
	shader_material.set_shader_parameter("flash", FLASH_STRENGTH * _flash_left / FLASH_TIME)
	# 無敵時間中は青白く、ゆっくり1往復だけ明滅させる。
	var shield := field.invincible_left / ArmorField.INVINCIBLE_TIME
	shader_material.set_shader_parameter("shield", 0.0 if shield <= 0.0 else 0.3 + 0.12 * cos(shield * TAU))
	if _shake_left <= 0.0:
		return
	_shake_left -= delta
	if _shake_left <= 0.0:
		stop_shake()
		return
	var strength := SHAKE_PIXELS * _shake_left / SHAKE_TIME
	position = _home + Vector2.from_angle(randf() * TAU) * strength


func _cell_image(cells: PackedByteArray) -> Image:
	return Image.create_from_data(field.width, field.height, false, Image.FORMAT_R8, cells)
