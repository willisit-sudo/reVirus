shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// Retain depth testing against opaque ship and terrain. Transparent glow
// must not write its own depth and clip neighbouring sparks.
void fragment(){
	float r=length(UV*2.-1.);
	float hot=step(.5,COLOR.a);
	vec3 glow=mix(COLOR.rgb,vec3(1.,.14+.33*COLOR.g,.025)*.51,hot);
	vec3 core=mix(COLOR.rgb,vec3(1.,.67,.22)*.84,hot);
	float halo=1.-smoothstep(.02,.94,r);
	ALBEDO=glow*halo*halo+core*(1.-smoothstep(.02,mix(.45,.22,hot),r));
	ALPHA=1.;
}
