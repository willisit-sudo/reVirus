shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform bool corners;
uniform bool aligned;
void fragment(){
	vec2 p=abs(UV*2.-1.);
	float hi=max(p.x,p.y), lo=min(p.x,p.y);
	float d=corners ? max(abs(hi-.84),.54-lo)
		: min(abs(length(p)-.57),max(lo,abs(hi-.72)-.18));
	if(aligned && !corners) d=min(d,length(p)*.42);
	vec3 tint=(aligned || corners) ? vec3(1.,.78,.25) : vec3(.24,1.,.75);
	ALBEDO=mix(tint,vec3(.002,.01,.02),smoothstep(.045,.08,d));
	ALPHA=1.-smoothstep(.09,.13,d);
}
