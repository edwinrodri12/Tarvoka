shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform float density : hint_range(0.0,1.0) = 0.86;
uniform float phase = 0.0;
varying vec3 smoke_position;
varying vec3 smoke_normal;
varying float soot;
void vertex() {
    smoke_position = VERTEX;
    smoke_normal = NORMAL;
    soot = COLOR.r;
}
void fragment() {
    vec3 p = smoke_position;
    float h = clamp(p.y + 0.5, 0.0, 1.0);
    float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
    float edge = smoothstep(0.015, 0.62, facing);
    float eddy = sin(12.0*p.x + 9.0*p.y + 7.0*p.z + phase)
                * cos(11.0*p.z - 6.0*p.y - phase);
    float fine = sin(23.0*p.x - 17.0*p.y + 19.0*p.z + phase);
    float turbulence = clamp(0.83 + 0.13*eddy + 0.04*fine, 0.60, 1.0);
    float envelope = smoothstep(0.0, 0.16, h)
                   * (1.0 - 0.30*smoothstep(0.58, 1.0, h));
    float light = 0.5 + 0.5*dot(normalize(smoke_normal), normalize(vec3(-0.4,0.8,-0.3)));
    float shade = clamp(0.32 + 0.37*soot + 0.12*light + 0.05*eddy, 0.0, 1.0);
    // Preserve a dark source and a readable dispersed ash crown over dark sea.
    float ash = smoothstep(0.25, 0.85, h);
    vec3 cap = mix(vec3(0.33,0.35,0.38),vec3(0.49,0.51,0.53),ash);
    ALBEDO = mix(vec3(0.055,0.060,0.070),cap,shade);
    ALPHA = clamp(density * edge * turbulence * envelope, 0.0, 0.88);
}
