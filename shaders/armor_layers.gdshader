shader_type canvas_item;
// 装甲3層と下地を、残存層ビット（mask_tex）に従って重ねる。
// 衝突判定と同じデータを使い、セルの境目だけを滑らかに見せる。

uniform sampler2D layer_1 : source_color, filter_linear;
uniform sampler2D layer_2 : source_color, filter_linear;
uniform sampler2D layer_3 : source_color, filter_linear;
uniform sampler2D layer_4 : source_color, filter_linear;
uniform sampler2D mask_tex : filter_nearest;
uniform vec2 field_cells;
uniform float pad_cells;

vec3 bits(ivec2 cell) {
	int value = int(round(texelFetch(mask_tex, cell, 0).r * 255.0));
	return vec3(float(value & 1), float((value >> 1) & 1), float((value >> 2) & 1));
}

// x, y, z = Layer 1, 2, 3 の残り具合（0..1）
vec3 coverage(vec2 cell_pos) {
	vec2 p = clamp(cell_pos + pad_cells, vec2(1.0), field_cells + pad_cells * 2.0 - 1.0) - 0.5;
	ivec2 base = ivec2(floor(p));
	vec2 f = fract(p);
	return mix(
		mix(bits(base), bits(base + ivec2(1, 0)), f.x),
		mix(bits(base + ivec2(0, 1)), bits(base + ivec2(1, 1)), f.x),
		f.y);
}

vec4 over(vec4 below, vec4 above, float amount) {
	float a = above.a * amount;
	float out_a = a + below.a * (1.0 - a);
	vec3 rgb = out_a > 0.0 ? (above.rgb * a + below.rgb * below.a * (1.0 - a)) / out_a : vec3(0.0);
	return vec4(rgb, out_a);
}

void fragment() {
	vec2 cell_pos = UV * field_cells;
	vec3 here = smoothstep(vec3(0.3), vec3(0.7), coverage(cell_pos));
	// 左上に残る上層が、露出した下層へ落とす影。穴の深さを見せる。
	vec3 shade = max(coverage(cell_pos + vec2(-1.5, -2.0)), coverage(cell_pos + vec2(-3.0, -4.0)) * 0.6);
	// 破壊の縁。
	vec3 rim = here * (1.0 - coverage(cell_pos + vec2(1.2, 1.2)));

	// 絵の輪郭（もともと透明な側）には縁を付けない。
	vec2 rim_uv = UV + vec2(3.0) / field_cells;
	rim *= vec3(texture(layer_1, rim_uv).a, texture(layer_2, rim_uv).a, texture(layer_3, rim_uv).a);

	vec4 col = texture(layer_4, UV);
	col.rgb *= 1.0 - 0.55 * shade.z * (1.0 - here.z);
	vec4 l3 = texture(layer_3, UV);
	l3.rgb = l3.rgb * (1.0 - 0.55 * shade.y * (1.0 - here.y)) + rim.z * 0.35;
	col = over(col, l3, here.z);
	vec4 l2 = texture(layer_2, UV);
	l2.rgb = l2.rgb * (1.0 - 0.55 * shade.x * (1.0 - here.x)) + rim.y * 0.35;
	col = over(col, l2, here.y);
	vec4 l1 = texture(layer_1, UV);
	l1.rgb += rim.x * 0.35;
	col = over(col, l1, here.x);
	COLOR = col;
}
