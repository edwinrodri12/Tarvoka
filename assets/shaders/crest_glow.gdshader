shader_type canvas_item;
render_mode blend_add;

// A crest as light behind a title: round, without the square of its own plate.
uniform vec2 box = vec2(1.0); // Size of the picture on the screen.
varying vec2 at;

void vertex() {
	at = VERTEX / box - 0.5;
}

void fragment() {
	vec4 ink = texture(TEXTURE, UV);
	COLOR = vec4(ink.rgb * ink.a * COLOR.a * (1.0 - smoothstep(0.32, 0.49, length(at))), 1.0);
}
