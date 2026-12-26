shader_type spatial;
render_mode cull_disabled;

// One material for a whole baked building (tools/bake_battle_buildings.gd).
// Every finish of the Studio model travels in the vertices, so a building of
// a thousand pieces is one draw call. `paints` holds the nation colours and
// the lights; layer 0 of both arrays is blank.
// CUSTOM0 holds two whole numbers of 0..255 in each float (the renderer of
// Godot 4.3 reads only the first byte of the 8-bit formats): metallic and
// roughness, specular and light strength * 32, paint + 1 and light paint + 1,
// texture layer and 1 when two-sided.
uniform vec4 paints[32];
uniform sampler2DArray surfaces : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray bumps : filter_linear_mipmap, repeat_enable;

varying flat vec3 light;
varying flat float layer;
varying flat float two_sided;
varying flat vec3 finish;

vec2 pair(float packed) {
	float high = floor(packed / 256.0 + 0.001);
	return vec2(packed - high * 256.0, high);
}

vec3 linear(vec3 c, bool ready) {
	return ready ? c : mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	vec2 surface = pair(CUSTOM0.x) / 255.0;
	vec2 shine = pair(CUSTOM0.y);
	vec2 colours = pair(CUSTOM0.z);
	vec2 kind = pair(CUSTOM0.w);
	int paint = int(colours.x + 0.5);
	int glow = int(colours.y + 0.5);
	COLOR.rgb = linear(COLOR.rgb, OUTPUT_IS_SRGB);
	if (paint > 0) {
		COLOR.rgb *= linear(paints[paint - 1].rgb, OUTPUT_IS_SRGB);
	}
	light = glow > 0 ? linear(paints[glow - 1].rgb, OUTPUT_IS_SRGB) * shine.y / 32.0 : vec3(0.0);
	layer = floor(kind.x + 0.5);
	two_sided = kind.y;
	finish = vec3(surface, shine.x / 255.0);
}

void fragment() {
	if (!FRONT_FACING && two_sided < 0.5) {
		discard;
	}
	vec3 colour = COLOR.rgb;
	if (layer > 0.5) {
		colour *= texture(surfaces, vec3(UV, layer)).rgb;
		NORMAL_MAP = texture(bumps, vec3(UV, layer)).rgb;
	}
	ALBEDO = colour;
	METALLIC = finish.r;
	ROUGHNESS = finish.g;
	SPECULAR = finish.b;
	EMISSION = light;
}