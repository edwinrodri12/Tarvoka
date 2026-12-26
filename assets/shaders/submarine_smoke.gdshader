shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;
uniform float seed=0.0;
uniform float opacity=0.75;
uniform float phase=0.0;
varying vec3 art_point;
void vertex(){
    art_point=VERTEX;
    float rise=smoothstep(-0.48,0.42,VERTEX.z);
    VERTEX.x+=0.048*rise*sin(6.2831853*phase+seed+7.0*VERTEX.z);
    VERTEX.y+=0.038*rise*cos(6.2831853*phase+seed-6.0*VERTEX.z);
}
void fragment(){
    float edge=smoothstep(0.02,0.88,abs(dot(normalize(NORMAL),normalize(VIEW))));
    float cap=smoothstep(-0.52,-0.28,art_point.z)*(1.0-smoothstep(0.20,0.53,art_point.z));
    float tick=6.2831853*phase;
    float n=0.5+0.5*sin(14.0*art_point.x+seed+2.3*cos(11.0*art_point.z-tick))*cos(13.0*art_point.y-9.0*art_point.z+seed+tick);
    float broad=0.5+0.5*cos(7.0*art_point.x-6.0*art_point.y+5.0*art_point.z+seed-tick);
    float fine=0.5+0.5*cos(29.0*art_point.x+18.0*art_point.y-23.0*art_point.z+seed+tick);
    float density=clamp(0.38*n+0.52*broad+0.10*fine,0.0,1.0);
    ALBEDO=mix(vec3(0.12,0.145,0.17),vec3(0.45,0.47,0.49),density);
    ALPHA=opacity*edge*cap*(0.43+0.57*density);
}
