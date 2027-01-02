shader_type spatial;

// One material for a whole unit (tools/bake_unit_art.gd). A tank of four
// hundred pieces is one draw call, standing or moving: colour and finish travel
// in the vertices and each moving part is carried here.
// COLOR.rgb: colour. COLOR.a: number of its finish. UV2.x: number of its moving
// part, 0 for what goes with the whole. UV2.y: a digit in base five for each
// version of the mesh. In a lighter one a panel, a band or a bolt may sink into
// what is under it: it is taken for that many steps closer than it is, one less
// than the digit, and is always seen whole (LEVELS, LIFT and LIFT_PIXELS in
// tools/unit_art_bench.gd). Layer 0 of both pictures is blank.
uniform vec4 finishes[128]; // metallic, roughness, specular, lacquer (whole part of 255, then its roughness)
uniform vec4 extras[128]; // colour of the nation + 1, colour of its light + 1, strength of the light, picture
uniform vec4 paints[64];
// Three rows for each part: how far it is now from where it rests. A part that
// is not to be seen is all zeros. Not read while nothing has moved.
uniform vec4 moves[288];
uniform bool still = true;
// A wreck: the colour of what is left of it, and 1.
uniform vec4 burnt = vec4(0.0);
// Bare metal under chipped paint: the last channel of a picture says how much.
uniform vec3 metal = vec3(0.0);
uniform sampler2DArray pictures : source_color, filter_linear_mipmap, repeat_enable;
// Slope of the surface, then what multiplies its roughness and its metallic.
uniform sampler2DArray bumps : filter_linear_mipmap, repeat_enable;

varying flat vec3 finish;
varying flat vec2 lacquer;
varying flat vec3 light;
varying flat float layer;

vec3 linear(vec3 c, bool ready) {
	return ready ? c : mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	int part = int(UV2.x + 0.5);
	if (part > 0 && !still) {
		vec4 a = moves[part * 3 - 3];
		vec4 b = moves[part * 3 - 2];
		vec4 c = moves[part * 3 - 1];
		vec4 at = vec4(VERTEX, 1.0);
		VERTEX = vec3(dot(a, at), dot(b, at), dot(c, at));
		NORMAL = normalize(vec3(dot(cross(b.xyz, c.xyz), NORMAL), dot(cross(c.xyz, a.xyz), NORMAL), dot(cross(a.xyz, b.xyz), NORMAL)) + vec3(0.0, 1e-9, 0.0));
		TANGENT = normalize(vec3(dot(a.xyz, TANGENT), dot(b.xyz, TANGENT), dot(c.xyz, TANGENT)) + vec3(1e-9, 0.0, 0.0));
		BINORMAL = normalize(vec3(dot(a.xyz, BINORMAL), dot(b.xyz, BINORMAL), dot(c.xyz, BINORMAL)) + vec3(0.0, 0.0, 1e-9));
	}
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float pixel = 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y) * (PROJECTION_MATRIX[3][3] > 0.5 ? 1.0 : -seen.z);
	// Only for the eye: a camera has twenty layers, a light has them all, and
	// what comes nearer to the light would be in its own shadow.
	if (CAMERA_VISIBLE_LAYERS < uint(1048576)) {
		int steps = int(UV2.y + 0.5);
		float height = 0.001;
		// In perspective the engine takes each version twice as soon.
		pixel *= PROJECTION_MATRIX[3][3] > 0.5 ? 1.0 : 2.0;
		if (pixel > 0.0118) {
			steps /= pixel < 0.0237 ? 5 : (pixel < 0.0396 ? 25 : (pixel < 0.0793 ? 125 : 625));
			height = min(pixel * 0.6, 0.06);
		}
		seen.z += float(steps % 5 - 1) * height;
	}
	POSITION = PROJECTION_MATRIX * seen;
	// The shape that throws the shadow has no colours.
	int number = min(int(COLOR.a * 255.0 + 0.5), 127);
	vec4 body = finishes[number];
	vec4 extra = extras[number];
	int paint = int(extra.x + 0.5);
	int glow = int(extra.y + 0.5);
	COLOR.rgb = linear(COLOR.rgb, OUTPUT_IS_SRGB);
	if (paint > 0) {
		COLOR.rgb *= linear(paints[paint - 1].rgb, OUTPUT_IS_SRGB);
	}
	light = glow > 0 ? linear(paints[glow - 1].rgb, OUTPUT_IS_SRGB) * extra.z : vec3(0.0);
	layer = extra.w;
	finish = body.rgb;
	lacquer = vec2(floor(body.a) / 255.0, fract(body.a) / 0.99);
}

void fragment() {
	vec3 colour = COLOR.rgb;
	vec2 surface = finish.rg;
	if (layer > 0.5) {
		vec4 picture = texture(pictures, vec3(UV, layer));
		vec4 bump = texture(bumps, vec3(UV, layer));
		colour = colour * picture.rgb + metal * picture.a;
		NORMAL_MAP = vec3(bump.rg, 1.0);
		surface *= bump.ab;
	}
	ALBEDO = burnt.a > 0.5 ? burnt.rgb : colour;
	METALLIC = burnt.a > 0.5 ? 0.0 : surface.r;
	ROUGHNESS = burnt.a > 0.5 ? 0.95 : surface.g;
	SPECULAR = burnt.a > 0.5 ? 0.5 : finish.b;
	CLEARCOAT = burnt.a > 0.5 ? 0.0 : lacquer.r;
	CLEARCOAT_ROUGHNESS = lacquer.g;
	EMISSION = burnt.a > 0.5 ? vec3(0.0) : light;
}