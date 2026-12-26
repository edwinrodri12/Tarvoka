shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;
uniform float seed=0.0;
uniform float opacity=0.95;
uniform float phase=0.0;
varying vec3 art_point;
void vertex(){
    art_point=VERTEX;
    float tip=smoothstep(-0.32,0.50,VERTEX.z);
    VERTEX.x+=0.075*tip*sin(6.2831853*phase+seed*3.0+8.0*VERTEX.z);
    VERTEX.y+=0.055*tip*cos(6.2831853*phase-seed*2.0+6.0*VERTEX.z);
}
void fragment(){
    float height=clamp(art_point.z+0.5,0.0,1.0);
    float edge=smoothstep(0.025,0.67,abs(dot(normalize(NORMAL),normalize(VIEW))));
    float tick=6.2831853*phase;
    float bands=0.5+0.5*sin(13.0*art_point.x+9.0*art_point.y-20.0*height+seed*3.0+tick);
    float swirl=0.5+0.5*cos(17.0*art_point.x-11.0*art_point.y+15.0*height+seed*2.0-tick);
    float heat=clamp(0.72*(1.0-height)+0.24*bands+0.12*swirl,0.0,1.0);
    vec3 red=vec3(0.88,0.16,0.025);
    vec3 amber=vec3(1.0,0.49,0.065);
    vec3 yellow=vec3(1.0,0.94,0.54);
    ALBEDO=mix(mix(red,amber,smoothstep(0.12,0.60,heat)),yellow,smoothstep(0.56,0.98,heat));
    float flicker=0.67+0.33*smoothstep(0.12,0.76,0.60*bands+0.40*swirl);
    ALPHA=opacity*edge*(1.0-smoothstep(0.70,1.0,height))*flicker;
}
