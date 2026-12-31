shader_type canvas_item;
render_mode unshaded;
uniform sampler2D atlas : repeat_enable, filter_linear;
uniform vec2 centre;
uniform float radius;
void fragment(){
	vec2 d=UV*2.-1.;
	float r=length(d);
	if(r>1.) discard;
	vec2 uv=(centre+d*r*vec2(1.,-1.)*radius+.5)/256.;
	vec3 tile=texture(atlas,uv).rgb;
	float height=(1.-tile.r)*7.97;
	float west=texture(atlas,uv-vec2(.00390625,0.)).r;
	float north=texture(atlas,uv+vec2(0.,.00390625)).r;
	float light=clamp((tile.r*2.-north-west)*6.,-.28,.22);
	vec3 land=mix(vec3(.15,.49,.29),vec3(.69,.82,.38),smoothstep(.2,1.65,height));
	land+=light;
	vec3 ocean=mix(vec3(.035,.22,.36),vec3(.08,.55,.65),smoothstep(.0,.14,height));
	vec3 col=mix(ocean,vec3(.98,.83,.55),smoothstep(.06,.16,height));
	col=mix(col,land,smoothstep(.16,.3,height));
	col=mix(col,vec3(.98,.32,.09),smoothstep(.15,.63,tile.g));
	col*=1.-.23*smoothstep(.74,1.,r);
	float grid=min(abs(r-.5),min(abs(d.x),abs(d.y)));
	col+=vec3(.13)*(1.-smoothstep(.001,.009,grid));
	// The chart mask is discrete even though terrain is filtered.
	ivec2 cell=ivec2(floor(fract(uv)*256.));
	float coverage=texelFetch(atlas,cell,0).a;
	COLOR=vec4(mix(vec3(.008,.018,.032),col,coverage),1.);
}
