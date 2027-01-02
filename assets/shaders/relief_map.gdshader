shader_type canvas_item;
// The real terrain of a battle as a map in relief: woods tree by tree, rock
// with its shadow, shores and roads that join. One pixel of `ground` for each
// tile: 0 plain, 1 wood, 2 mountain, 3 water, 4 road; 8 more where it was seen
// before and 16 where nobody has been, whose kind is not told.
uniform sampler2D ground : filter_nearest, repeat_disable;
uniform vec2 tiles = vec2(16.0, 12.0);
uniform vec3 meadow : source_color = vec3(0.45, 0.58, 0.34);
uniform vec3 meadow_high : source_color = vec3(0.56, 0.66, 0.40);
uniform vec3 tree : source_color = vec3(0.15, 0.33, 0.20);
uniform vec3 rock : source_color = vec3(0.50, 0.51, 0.50);
uniform vec3 peak : source_color = vec3(0.86, 0.87, 0.86);
uniform vec3 sea : source_color = vec3(0.12, 0.38, 0.55);
uniform vec3 shallow : source_color = vec3(0.30, 0.62, 0.72);
uniform vec3 beach : source_color = vec3(0.82, 0.76, 0.56);
uniform vec3 road : source_color = vec3(0.79, 0.71, 0.51);

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

int raw(ivec2 cell) {
	cell = clamp(cell, ivec2(0), ivec2(tiles) - 1);
	return int(texelFetch(ground, cell, 0).r * 255.0 + 0.5);
}

int kind(ivec2 cell) {
	return raw(cell) % 8;
}

// How much of what is around a point is only remembered, and how much unknown.
vec2 fog(vec2 p) {
	ivec2 middle = ivec2(floor(p));
	vec2 found = vec2(0.0);
	float whole = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 cell = middle + ivec2(x, y);
			vec2 away = p - vec2(cell) - 0.5;
			float weight = exp(-dot(away, away) * 6.0);
			int state = raw(cell) / 8;
			whole += weight;
			if (state == 1) { found.x += weight; }
			else if (state == 2) { found.y += weight; }
		}
	}
	return smoothstep(vec2(0.35), vec2(0.65), found / whole);
}

// How much wood, rock and water there is around a point.
vec3 around(vec2 p) {
	ivec2 middle = ivec2(floor(p));
	vec3 found = vec3(0.0);
	float whole = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 cell = middle + ivec2(x, y);
			vec2 away = p - vec2(cell) - 0.5;
			float weight = exp(-dot(away, away) * 3.4);
			int what = kind(cell);
			whole += weight;
			if (what == 1) { found.x += weight; }
			else if (what == 2) { found.y += weight; }
			else if (what == 3) { found.z += weight; }
		}
	}
	return found / whole;
}

float height(vec2 p) {
	float rocky = smoothstep(0.30, 0.95, around(p).y);
	float ridge = 1.0 - abs(noise(p * 2.3 + 7.0) * 2.0 - 1.0);
	return rocky * (0.45 + 0.55 * ridge + 0.20 * noise(p * 6.0)) + 0.10 * noise(p * 0.7);
}

// How far the middle line of the road of this tile is.
float to_road(vec2 p) {
	ivec2 cell = ivec2(floor(p));
	float near = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 here = cell + ivec2(x, y);
			if (abs(x) + abs(y) > 1 || kind(here) != 4 || here != clamp(here, ivec2(0), ivec2(tiles) - 1)) { continue; }
			vec2 from = p - vec2(here) - 0.5;
			near = min(near, length(from));
			for (int side = 0; side < 4; side++) {
				ivec2 step_to = ivec2(0, 1 - 2 * (side % 2));
				if (side < 2) { step_to = step_to.yx; }
				ivec2 there = here + step_to;
				if (there == clamp(there, ivec2(0), ivec2(tiles) - 1) && kind(there) == 4) {
					vec2 way = vec2(step_to);
					near = min(near, length(from - way * clamp(dot(from, way), 0.0, 0.5)));
				}
			}
		}
	}
	return near;
}

void fragment() {
	vec2 p = UV * tiles;
	float soft = max(fwidth(p.x), fwidth(p.y));
	vec2 loose = p + (vec2(noise(p * 1.9), noise(p * 1.9 + 31.0)) - 0.5) * 0.42;
	vec3 near = around(loose);
	vec3 color = mix(meadow, meadow_high, noise(p * 0.55 + 3.0) * 0.7 + noise(p * 3.1) * 0.3);
	color = mix(color, mix(meadow, tree, 0.45), smoothstep(0.25, 0.70, near.x));
	// Rock, lit from the upper left.
	float here = height(loose);
	float lean = (height(loose + vec2(0.10, 0.0)) - here) + (height(loose + vec2(0.0, 0.10)) - here);
	float stone = smoothstep(0.34, 0.52, near.y);
	vec3 rocky = mix(rock, peak, smoothstep(0.72, 1.10, here));
	color = mix(color, rocky, stone);
	color *= 1.0 + clamp(lean * 1.9, -0.45, 0.38) * max(stone, 0.35);
	// Water, with its beach and a lighter edge.
	float wet = near.z;
	color = mix(color, beach, smoothstep(0.26, 0.40, wet));
	vec3 deep = mix(shallow, sea, smoothstep(0.50, 0.86, wet));
	deep *= 0.96 + 0.08 * noise(vec2(p.x * 2.0, p.y * 7.0));
	color = mix(color, deep, smoothstep(0.43, 0.43 + 0.05 + soft, wet));
	// Trees, one by one, each with its shadow.
	vec2 grove = p * 3.0;
	vec2 spot = floor(grove);
	float shade = 0.0;
	float crown = 0.0;
	float lit = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 at = spot + vec2(float(x), float(y));
			vec2 root = at + 0.5 + (vec2(hash(at), hash(at + 17.0)) - 0.5) * 0.55;
			if (kind(ivec2(floor(root / 3.0))) != 1 || root.x < 0.0 || root.y < 0.0) { continue; }
			float wide = 0.40 + 0.18 * hash(at + 5.0);
			vec2 off = grove - root;
			float edge = soft * 3.0;
			shade = max(shade, 1.0 - smoothstep(wide - edge, wide + edge + 0.08, length(off - vec2(0.20, 0.24))));
			float full = 1.0 - smoothstep(wide - edge, wide + edge, length(off));
			if (full > crown) { lit = clamp(0.5 - dot(off, vec2(0.7)) / wide * 0.5, 0.0, 1.0) * (0.85 + 0.3 * hash(at + 9.0)); }
			crown = max(crown, full);
		}
	}
	color = mix(color, color * 0.55, shade * 0.75);
	color = mix(color, mix(tree * 0.72, mix(tree, meadow_high, 0.42), lit), crown);
	// Roads and bridges.
	float line = to_road(p);
	color = mix(color, road * 0.45, 1.0 - smoothstep(0.22, 0.22 + soft * 1.5 + 0.02, line));
	color = mix(color, road, 1.0 - smoothstep(0.155, 0.155 + soft * 1.5 + 0.01, line));
	// A trace of the tiles, so that distances can be counted.
	vec2 border = abs(fract(p + 0.5) - 0.5);
	color *= 1.0 - 0.13 * (1.0 - smoothstep(0.0, soft * 1.3, min(border.x, border.y))) * step(soft, 0.14);
	vec2 hidden = fog(p);
	color = mix(color, color * 0.34, max(hidden.x, hidden.y));
	COLOR = vec4(mix(color, vec3(0.035, 0.063, 0.110), hidden.y), 1.0);
}