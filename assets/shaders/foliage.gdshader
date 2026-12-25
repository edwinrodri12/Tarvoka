shader_type spatial;
render_mode world_vertex_coords, cull_disabled, shadows_disabled;

// Leaves and bark of every plant of the board. The mesh brings the shape, the
// colour and how deep each point lies inside the crown; the clumps of leaves
// are drawn here, so they stay sharp when the player comes closer.
// COLOR: colour of this point times the tint of this plant.
// UV: 1 on leaves and 0 on bark, and how much the wind moves the point.
// The broken stone of BattleStudioMountain3D: red and green lean the light,
// blue is dark between the clumps.
uniform sampler2D stone : filter_linear_mipmap, repeat_enable;
// Snow that never melts in this biome, 0 to 1.
uniform float frost = 0.0;
// What the weather leaves: colour, how much, and whether it is snow.
uniform vec4 sky = vec4(0.0);
uniform float snowfall = 0.0;
// Only with fog of war (BattleSight3D): what nobody sees now is darker.
// FOG: uniform sampler2D sight : filter_linear, repeat_disable;
// FOG: uniform vec4 sight_frame = vec4(0.0);
// 0 while the battery is being saved.
uniform float wind = 0.0;

varying vec3 place;
varying vec3 facing;
// Tile of an order: its colour over the plants that cover the ground.
varying vec4 mark;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float gust = 0.6 * sin(TIME * 1.1 + root.x * 0.45 + root.z * 0.30) + 0.4 * sin(TIME * 2.7 + root.x * 1.9 - root.z * 1.3);
	VERTEX.xz += vec2(0.8, 0.35) * gust * wind * UV.y;
	place = VERTEX;
	facing = NORMAL;
	mark = INSTANCE_CUSTOM;
}

void fragment() {
	vec3 normal = normalize(facing);
	float leaf = UV.x;
	vec3 above = texture(stone, place.xz * 0.85).rgb;
	vec3 front = texture(stone, vec2(place.x + place.z * 0.6, place.y) * 0.85 + vec2(0.31, 0.17)).rgb;
	float up = smoothstep(0.15, 0.65, normal.y * normal.y);
	vec3 clump = mix(front, above, up);
	float grain = smoothstep(0.02, 0.60, clump.b);
	vec3 paint = COLOR.rgb * mix(1.0, mix(0.60, 1.20, grain), 0.35 + 0.65 * leaf);
	vec2 lean = clump.rg * 2.0 - 1.0;
	normal = normalize(normal + mix(vec3(lean.x, lean.y, 0.0), vec3(lean.x, 0.0, lean.y), up) * 0.5 * leaf);
	// Snow lies on what looks up, more on top of a clump than between two.
	float lying = smoothstep(0.34, 0.90, normal.y + (grain - 0.5) * 0.65);
	paint = mix(paint, vec3(0.56, 0.61, 0.66), frost * smoothstep(0.42, 0.92, normal.y + (grain - 0.5) * 0.7));
	paint = mix(paint, sky.rgb, clamp(sky.a * mix(1.0, lying * 1.5, snowfall), 0.0, 0.95));
	// FOG: vec4 memory = texture(sight, place.xz * sight_frame.xy + sight_frame.zw);
	// FOG: paint *= mix(vec3(1.0), memory.rgb, memory.a);
	ALBEDO = mix(paint, mark.rgb, mark.a);
	ROUGHNESS = 0.95;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}

// As on the rock (mountain_rock.gdshader): each light becomes screen colour by
// itself, so the plain one breaks into black edges. Leaves also let some light
// through, so theirs reaches further round.
void light() {
	float lit = clamp((dot(NORMAL, LIGHT) + 0.45) / 1.45, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * lit * lit * 1.07 / PI;
}