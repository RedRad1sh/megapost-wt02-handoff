shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float seconds = 0.0;
uniform float horizon_end = 2300.0;
varying vec4 plume;
varying vec2 swirl;

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t*t*(3.0-2.0*t);
	return mix(mix(hash21(cell), hash21(cell+vec2(1.0,0.0)), t.x),
		mix(hash21(cell+vec2(0.0,1.0)), hash21(cell+1.0), t.x), t.y);
}
void vertex() {
	vec3 mouth = MODEL_MATRIX[3].xyz;
	vec3 flow = MODEL_MATRIX[1].xyz;
	float span = length(flow);
	float seed = INSTANCE_CUSTOM.y;
	float period = INSTANCE_CUSTOM.z;
	bool dump = flow.y < -0.5*span;
	float life = dump ? 5.6 : 8.0 + 3.8*seed;
	float age = fract(seconds/life + INSTANCE_CUSTOM.x);
	// Sample the valve at birth. Air already in flight keeps drifting after shutoff.
	float born = seconds - age*life;
	float valve = fract((born-INSTANCE_CUSTOM.w)/period);
	float gate = smoothstep(0.0,0.032,valve) * (1.0-smoothstep(dump ? 0.067 : 0.26,dump ? 0.102 : 0.38,valve));
	float phase = seed*59.0 + born*0.85;
	vec3 gust = vec3(0.23+0.07*sin(born*0.36), 0.0, -0.12+0.05*cos(born*0.42));
	vec3 eddy = vec3(cos(phase),0.35*sin(phase),sin(phase*1.23));
	vec3 pos = mouth + flow * (age*(1.39-0.39*age));
	pos += span * (gust*age*age + 0.092*eddy*age);
	if (abs(flow.y)<0.1*span) pos.y += span*0.38*age*age;
	float radius = span * (0.043 + age*(0.19+0.04*cos(phase)));
	vec3 ray = pos-CAMERA_POSITION_WORLD;
	float dist = max(0.001,length(ray));
	float haze = 1.0 + 1.85*smoothstep(0.0,0.62,-ray.y/dist)
		+ 1.2*(1.0-smoothstep(-500.0,450.0,pos.y)) + 0.55*smoothstep(1100.0,1700.0,pos.y);
	float fade = exp(-dist*0.00073*haze)*(1.0-smoothstep(0.73*horizon_end,horizon_end,dist));
	fade *= smoothstep(1.35*radius,3.5*radius,dist) * smoothstep(6.0,26.0,dist);
	float density = gate*fade*smoothstep(0.0,0.052,age)*(1.0-smoothstep(0.31,1.0,age));
	plume = vec4(density, age, seed, cos(phase));
	swirl = vec2(phase*0.14,seed*28.0-age*0.73);
	vec4 center = VIEW_MATRIX*vec4(pos,1.0);
	// Face the viewer even when looking directly up into the discharge.
	vec2 projected = (mat3(VIEW_MATRIX)*flow).xy/span;
	vec2 shape = VERTEX.xy + projected*dot(VERTEX.xy,projected)*(0.67-0.61*age);
	center.xy += shape * (density>0.001 ? radius*2.0 : 0.0);
	POSITION = PROJECTION_MATRIX*center;
}
void fragment() {
	vec2 q = UV*2.0-1.0;
	vec2 p = q*1.68 + swirl;
	float n = 0.59*noise2(p)+0.29*noise2(2.22*p+plume.y)+0.12*noise2(4.73*p-2.0*plume.y);
	float edge = max(0.0,1.0-dot(q,q));
	float body = edge*smoothstep(0.04,0.73,edge+0.79*(n-0.5));
	float value = 0.76 + n*0.32 + plume.w*0.045 - q.y*0.09;
	vec3 tint = mix(vec3(0.31,0.38,0.41),vec3(0.59,0.68,0.70),plume.z)*value;
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(tint) : tint;
	ALPHA = plume.x * body * (0.205+0.255*n);
}
