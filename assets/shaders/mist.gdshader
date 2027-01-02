shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// Mist over the ground that the player has not explored: one sheet a little
// above it. It covers those tiles whole, whatever lies there, and laps over the
// known ones beside them in uneven tongues, never up to their middle. What is
// high counts as farther away: a mountain stands out of the mist.
// One dot per tile, 1 explored and 0 not, and where each one falls.
uniform sampler2D known : filter_nearest, repeat_disable;
uniform vec4 sight_frame = vec4(0.0);
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
// 0 while the battery is being saved.
uniform float drift = 0.0;
// How much light there is: less at night.
uniform float light = 1.0;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// How far, in tiles, are the nearest one without exploring and the nearest one
// explored: from 0 to a half. One that is being uncovered changes sides little
// by little.
vec2 border(vec2 at) {
	vec2 first = floor(at - 0.5);
	vec2 nearest = vec2(0.5);
	for (int i = 0; i < 4; i++) {
		vec2 tile = first + vec2(float(i & 1), float(i >> 1));
		float away = length(max(abs(at - tile - 0.5) - 0.5, vec2(0.0)));
		float seen = texelFetch(known, ivec2(tile), 0).r;
		nearest = min(nearest, vec2(mix(away, 0.5, seen), mix(0.5, away, seen)));
	}
	return nearest;
}

// Turned, so the two sizes of cloud never repeat together.
const mat2 TURN = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));

void fragment() {
	float flow = TIME * drift;
	float vast = texture(clouds, place.xz * 0.013 + vec2(0.0008, -0.0005) * flow + vec2(0.17, 0.43)).r;
	float wide = texture(clouds, place.xz * 0.047 + vec2(0.0028, 0.0011) * flow).r;
	float small = texture(clouds, TURN * place.xz * 0.122 + vec2(-0.0042, 0.0035) * flow + vec2(0.37, 0.61)).r;
	float puff = smoothstep(0.26, 0.76, wide * 0.50 + small * 0.30 + vast * 0.20);
	vec2 gap = border((place.xz * sight_frame.xy + sight_frame.zw) * vec2(textureSize(known, 0)));
	// Paler where it ends: more light comes through.
	float rim = 1.0 - smoothstep(0.0, 0.5, gap.y);
	ALBEDO = mix(vec3(0.150, 0.205, 0.260), vec3(0.370, 0.460, 0.545), clamp(puff * 0.72 + rim * 0.34, 0.0, 1.0)) * light;
	float reach = 0.04 + 0.25 * smoothstep(0.30, 0.70, small);
	ALPHA = 1.0 - smoothstep(reach, reach + 0.21, gap.x + 0.5 * max(0.0, place.y - 0.30));
}