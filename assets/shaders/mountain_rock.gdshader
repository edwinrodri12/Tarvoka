shader_type spatial;
render_mode cull_disabled, shadows_disabled;

// Rock of the mountains. The mesh brings the shape and the colour of the real
// ground at every point; cracks, layers and what grows on the gentle slopes
// are worked out here, so they stay sharp when the player comes closer.
// COLOR: ground under this point and, in the rim, how much is left of it.
// UV: height over the ground and 1 where only the ground may show.
// Broken stone: red and green lean the light, blue is dark inside the cracks.
uniform sampler2D stone : filter_linear_mipmap_anisotropic, repeat_enable;
// From BattleStudioMountain3D.PALETTES. The renderer of the game lights the
// colours as they come, and level ground 1.6 times: nothing here may be near white.
uniform vec3 cliff;
uniform vec3 rock;
uniform vec3 summit;
uniform vec3 growth;
// How much grows over the rock, and up to which height.
uniform float cover = 0.8;
uniform float cover_top = 1.5;
uniform float layers = 0.12;
// What the weather leaves on the ground: colour, how much, and whether it is
// snow, which gathers on the gentle slopes and slides off the cliffs.
uniform vec4 sky = vec4(0.0);
uniform float snowfall = 0.0;
// Only with fog of war (BattleSight3D): what nobody sees now is darker.
// FOG: uniform sampler2D sight : filter_linear, repeat_disable;
// FOG: uniform vec4 sight_frame = vec4(0.0);

const float SCALE = 0.33;

varying vec3 place;
varying vec3 facing;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 normal = normalize(facing);
	float rise = UV.x;
	float open = clamp(UV.y, 0.0, 1.0);
	// Seen from the three sides, so no cliff is stretched.
	vec3 side = pow(abs(normal), vec3(3.0));
	side /= side.x + side.y + side.z;
	vec3 top = texture(stone, place.xz * SCALE).rgb;
	vec3 east = texture(stone, place.zy * SCALE + vec2(0.31, 0.17)).rgb;
	vec3 south = texture(stone, place.xy * SCALE + vec2(0.63, 0.44)).rgb;
	float stones = top.b * side.y + east.b * side.x + south.b * side.z;
	float grain = smoothstep(0.03, 0.42, stones);
	float wide = texture(stone, place.xz * 0.083 + vec2(0.37, 0.11)).r;
	float steep = 1.0 - normal.y;
	float bare = smoothstep(0.06, 0.30, steep + (grain - 0.6) * 0.14 + (wide - 0.5) * 0.30);
	bare = max(bare, smoothstep(cover_top - 0.45, cover_top + 0.35, rise + (wide - 0.5) * 0.9));
	bare = mix(1.0, bare, cover);
	vec3 face = mix(cliff, rock, 0.18 + 0.82 * grain);
	face *= 0.86 + 0.28 * stones + layers * sin(place.y * 11.0 + wide * 7.0 + place.x * 0.4);
	face = mix(face, summit, smoothstep(0.75, 1.75, rise + (wide - 0.5) * 0.9) * (0.35 + 0.65 * normal.y) * grain);
	vec3 low = mix(COLOR.rgb, growth, smoothstep(0.10, 0.55, rise)) * (0.86 + 0.16 * grain);
	ALBEDO = mix(mix(low, face, bare), COLOR.rgb, open);
	// The same light as the ground, so the grass at its foot matches.
	ROUGHNESS = 0.94;
	vec2 tilt_top = top.rg * 2.0 - 1.0;
	vec2 tilt_east = east.rg * 2.0 - 1.0;
	vec2 tilt_south = south.rg * 2.0 - 1.0;
	vec3 push = vec3(tilt_top.x, 0.0, tilt_top.y) * side.y + vec3(0.0, tilt_east.y, tilt_east.x) * side.x + vec3(tilt_south.x, tilt_south.y, 0.0) * side.z;
	normal = normalize(normal + push * (0.25 + 0.75 * bare) * (1.0 - open) * 0.55);
	// At the foot, as much snow as on the ground around; near the top, all of it.
	float held = mix(1.0, 1.5, smoothstep(0.25, 1.1, rise)) * smoothstep(0.38, 0.86, normal.y + (grain - 0.6) * 0.25);
	ALBEDO = mix(ALBEDO, sky.rgb, clamp(sky.a * mix(1.0, held, snowfall * (1.0 - open)), 0.0, 1.0));
	// FOG: vec4 memory = texture(sight, place.xz * sight_frame.xy + sight_frame.zw);
	// FOG: ALBEDO *= mix(vec3(1.0), memory.rgb, memory.a);
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	// RIM: ALPHA = COLOR.a;
}

// The renderer of the game turns each light into screen colour by itself, so
// the plain one jumps from shadow to half its strength in a couple of pixels:
// every face away from the sun had a torn black edge. This one starts sooner
// and grows slowly, and gives level ground the same light as its surroundings.
void light() {
	float lit = clamp((dot(NORMAL, LIGHT) + 0.3) / 1.3, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * lit * lit * 1.1 / PI;
}