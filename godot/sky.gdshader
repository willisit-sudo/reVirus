shader_type sky;
float haze(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	vec4 h = fract(sin(dot(cell,vec2(37.,59.))+vec4(0.,37.,59.,96.))*1731.);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void sky(){
	vec3 d = EYEDIR;
	float h = max(0.,d.y);
	vec3 tint = mix(vec3(.99,.87,.72),vec3(.31,.68,.87),smoothstep(-.035,.14,h));
	tint = mix(tint,vec3(.055,.30,.64),smoothstep(.11,.46,h));
	vec2 p = d.xz / max(h,.025);
	float mist = .58*haze(p)+.28*haze(2.4*p)+.14*haze(6.1*p);
	tint = mix(tint,vec3(1.,.975,.91),smoothstep(.49,.78,mist)*smoothstep(.035,.16,h)*.84);
	float sun = distance(d,normalize(vec3(.38,.158,-1.)));
	tint += vec3(1.,.72,.34)*(.54*exp(-11.*sun)+.21*exp(-3.*sun));
	tint = mix(tint,vec3(1.,1.,.95),1.-smoothstep(.026,.028,sun));
	COLOR = mix(vec3(.29,.65,.75),tint,smoothstep(-.044,0.,d.y));
}
