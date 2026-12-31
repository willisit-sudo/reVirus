shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
uniform vec3 eye;
uniform vec3 scroll;
uniform bool surround;
uniform float lift;
uniform float remaining;
uniform sampler2D atlas : repeat_enable, filter_linear;
varying vec3 point;
varying vec3 facet;
varying vec4 paint;
void vertex(){
	// The original player faces have their own category. The camera
	// follows that hull, while world coordinates stay fixed to terrain.
	if(COLOR.a<.78 || COLOR.a>.91) VERTEX+=scroll*vec3(-1.,1.,1.);
	else VERTEX.y+=lift;
	VERTEX-=CUSTOM0.xyz*remaining;
	point=VERTEX;
	facet=NORMAL;
	paint=COLOR;
}
float hash21(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.103,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float terrain_noise(vec2 p,float period){
	vec2 a=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash21(mod(a,period)),hash21(mod(a+vec2(1.,0.),period)),f.x),
		mix(hash21(mod(a+vec2(0.,1.),period)),hash21(mod(a+1.,period)),f.x),f.y);
}
void fragment(){
	vec3 col=paint.rgb;
	vec3 N=normalize(facet);
	float range_z=surround ? length(point.xz) : -point.z;
	float fog=surround ? smoothstep(10.,47.,range_z) : smoothstep(5.,79.,range_z)*.94;
	vec2 ground=vec2(point.x,-point.z)+eye.xz;
	// Filter landscape detail by its projected footprint. Compute
	// derivatives before branching so both eyes use defined gradients.
	float span=max(length(dFdx(ground)),length(dFdy(ground)));
	float grain_filter=1.-smoothstep(.011,.036,span);
	float fine_filter=1.-smoothstep(.09,.32,span);
	float wave_filter=1.-smoothstep(.08,.26,span);
	float edge=min(.09,.5*fwidth(point.y));
	float infected=texture(atlas,(ground+1.)/256.).g;
	if(paint.a<.6 || (paint.a<.75 && (infected>.01 || texture(atlas,(floor(ground)+1.5)/256.).g>.5))){
		// Interpolated world coordinates keep detail fixed as the camera moves.
		vec2 p=vec2(point.x,-point.z)+eye.xz;
		float h=5.375+point.y-eye.y;
		float patches=terrain_noise(p*.5,128.);
		float fine=mix(.5,terrain_noise(p*4.,1024.),fine_filter);
		float grain=(terrain_noise(p*32.,8192.)-.5)*grain_filter*(1.-smoothstep(9.,34.,range_z));
		float shore=h+.026*(fine-.5)+.012*(patches-.5);
		vec3 grass=mix(vec3(.075,.385,.24),vec3(.57,.78,.25),patches*.8+fine*.2);
		grass+=.046*grain+.025*(paint.g-.55);
		vec3 rock=mix(vec3(.32,.36,.37),vec3(.69,.62,.48),patches);
		grass=mix(grass,rock,smoothstep(.07,.31,1.-N.y+fine*.045));
		vec3 sand=mix(vec3(.73,.55,.31),vec3(.99,.84,.56),smoothstep(.015,.15,shore));
		sand+=.045*(fine+grain);
		col=mix(sand,grass,smoothstep(.17,.31,shore+.14*(patches-.5)));
		if(shore<.083+edge){
			float wave=wave_filter*(sin(p.y*10.+TIME*1.6+sin(p.x*3.))+sin(p.y*16.-TIME*1.1+p.x*1.6)+sin(p.x*5.+p.y*6.+TIME));
			float ripple=smoothstep(1.76,2.9,wave)*(1.-smoothstep(10.,33.,range_z));
			vec3 sea=mix(vec3(.018,.54,.59),vec3(.025,.27,.51),smoothstep(3.,36.,range_z));
			sea+=.021*wave+.066*patches+vec3(.59,.78,.87)*ripple;
			float wash=.037+.009*sin(TIME*2.+p.x*2.+p.y)+.006*wave;
			sea=mix(sea,vec3(.17,.78,.73),smoothstep(.008-edge,.045+edge,shore)*.8);
			col=mix(sea,col,smoothstep(wash-.008,wash+.009,shore));
			col=mix(col,vec3(.91,1.,.95),(1.-smoothstep(.002,.016+edge,abs(shore-wash)))*(.52+.36*fine)*(.016/(.016+edge)));
		}
		if(infected>.01){
			// A warm, branching infection with a luminous growing margin.
			float cells=terrain_noise(p*2.,512.);
			float spores=mix(.5,terrain_noise(p*11.,2816.),1.-smoothstep(.035,.11,span));
			float field=infected+.26*(fine-.5)+.18*(cells-.5);
			float veins=1.-smoothstep(.01,.078,abs(cells+.16*spores-.56));
			vec3 rust=mix(vec3(.32,.065,.095),vec3(.96,.32,.065),.7*fine+.3*spores);
			rust+=vec3(.46,.25,.04)*fine_filter*veins*(.87+.13*sin(2.*TIME+cells*6.));
			rust+=vec3(.45,.32,.08)*(1.-smoothstep(.32,.59,field));
			col=mix(col,rust,smoothstep(.21-min(span*.3,.15),.39+min(span*.3,.15),field));
		}
	} else if(paint.a<.75){
		col*=.92;
	} else {
		col=mix(col,vec3(.04,.36,.21),step(max(col.r,col.b)+.12,col.g)*.16);
		col=mix(col,vec3(.95,.31,.09),step(.9,col.r)*step(.9,col.g)*(1.-step(.2,col.b))*.48);
	}
	NORMAL=surround ? mat3(VIEW_MATRIX)*N : N;
	ALBEDO=col*(1.-fog);
	EMISSION=ALBEDO*vec3(.45,.51,.58)+fog*(surround ? vec3(.29,.65,.75) : vec3(.94,.84,.71));
	if(paint.a>.75){
		// Bright instrument glass and running lights stay visible in shadow.
		float glow=smoothstep(.72,.92,paint.b)*smoothstep(.72,.92,paint.g)*(1.-smoothstep(.35,.6,paint.r));
		EMISSION+=ALBEDO*(.14+glow*.84);
	}
}
void light(){
	DIFFUSE_LIGHT+=vec3(.79,.72,.61)*max(dot(NORMAL,LIGHT),0.)*ATTENUATION;
}
