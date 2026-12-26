shader_type canvas_item;
// 装甲4層と下地を、残存層ビット（mask_tex）に従って重ねる。
// 衝突判定と同じデータを使い、セルの境目だけを滑らかに見せる。

uniform sampler2D layer_1 : source_color, filter_linear;
uniform sampler2D layer_2 : source_color, filter_linear;
uniform sampler2D layer_3 : source_color, filter_linear;
uniform sampler2D layer_4 : source_color, filter_linear;
uniform sampler2D layer_base : source_color, filter_linear;
uniform sampler2D mask_tex : filter_nearest;
uniform sampler2D damage_tex : filter_nearest;
uniform float hardness = 1.0;
uniform vec4 current_layer = vec4(1.0, 0.0, 0.0, 0.0); // 今壊せる階層だけ 1
uniform vec2 field_cells;
uniform float pad_cells;
uniform float flash = 0.0; // 階層を壊した瞬間の白い光
uniform float shield = 0.0; // 無敵時間中の青白い色

vec4 bits(ivec2 cell) {
	int value = int(round(texelFetch(mask_tex, cell, 0).r * 255.0));
	return vec4(float(value & 1), float((value >> 1) & 1), float((value >> 2) & 1), float((value >> 3) & 1));
}

// x, y, z, w = Layer 1〜4 の残り具合（0..1）
vec4 coverage(vec2 cell_pos) {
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

// 受けた傷の深さ（0..1）。セルの境目を滑らかにするが、既に壊れたセルは平均に含めない。
float damage_at(vec2 cell_pos) {
	vec2 p = cell_pos + pad_cells - 0.5;
	ivec2 base = ivec2(floor(p));
	vec2 f = fract(p);
	float total = 0.0;
	float weights = 0.0;
	for (int i = 0; i < 4; i++) {
		ivec2 offset = ivec2(i & 1, i >> 1);
		vec2 w = mix(1.0 - f, f, vec2(offset));
		float weight = w.x * w.y * dot(bits(base + offset), current_layer);
		total += weight * texelFetch(damage_tex, base + offset, 0).r * 255.0;
		weights += weight;
	}
	return weights > 0.0 ? total / (weights * hardness) : 0.0;
}

// 1層を重ねる。shade は、すぐ上の層がこの場所へ落とす影の濃さ。
vec4 add_layer(vec4 col, sampler2D tex, vec2 uv, float here, float shade, float rim) {
	vec4 layer = texture(tex, uv);
	layer.rgb = layer.rgb * (1.0 - 0.55 * shade) + rim * 0.35;
	return over(col, layer, here);
}

void fragment() {
	vec2 cell_pos = UV * field_cells;
	vec4 here = smoothstep(vec4(0.3), vec4(0.7), coverage(cell_pos));
	// 左上に残る上層が、露出した下層へ落とす影。穴の深さを見せる。
	vec4 shade = max(coverage(cell_pos + vec2(-1.5, -2.0)), coverage(cell_pos + vec2(-3.0, -4.0)) * 0.6) * (1.0 - here);
	// 破壊の縁。
	vec4 rim = here * (1.0 - coverage(cell_pos + vec2(1.2, 1.2)));

	// 絵の輪郭（もともと透明な側）には縁を付けない。脚の間のような狭い隙間も見落とさないよう刻んで調べる。
	for (int i = 1; i <= 3; i++) {
		vec2 rim_uv = UV + vec2(float(i)) / field_cells;
		rim *= vec4(texture(layer_1, rim_uv).a, texture(layer_2, rim_uv).a, texture(layer_3, rim_uv).a, texture(layer_4, rim_uv).a);
	}

	// 傷が深いほど今の階層を薄くし、下の階層を透かして見せる。
	here *= 1.0 - current_layer * damage_at(cell_pos);

	vec4 col = texture(layer_base, UV);
	col.rgb *= 1.0 - 0.55 * shade.w;
	col = add_layer(col, layer_4, UV, here.w, shade.z, rim.w);
	col = add_layer(col, layer_3, UV, here.z, shade.y, rim.z);
	col = add_layer(col, layer_2, UV, here.y, shade.x, rim.y);
	col = add_layer(col, layer_1, UV, here.x, 0.0, rim.x);
	col.rgb = mix(col.rgb, vec3(0.55, 0.85, 1.0), shield);
	col.rgb = mix(col.rgb, vec3(1.0), flash);
	COLOR = col;
}
