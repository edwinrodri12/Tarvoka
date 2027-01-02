shader_type canvas_item;

// Behind the title of a chapter: dark, with the colour of whoever leads it at
// both sides.
uniform vec3 side : source_color = vec3(0.1, 0.2, 0.3);

void fragment() {
	float out_there = abs(UV.x - 0.5) * 2.0;
	vec3 shade = mix(vec3(0.024, 0.063, 0.098), side, out_there * out_there * (1.0 - 0.55 * abs(UV.x - UV.y)));
	// So dark, the steps between one tone and the next would be seen.
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
	COLOR = vec4(shade + grain / 200.0, 1.0);
}
