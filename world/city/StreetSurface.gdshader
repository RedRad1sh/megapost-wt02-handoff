shader_type spatial;
render_mode diffuse_burley;
#include "res://world/city/CityAir.gdshaderinc"
#include "res://world/city/RigidSurface.gdshaderinc"
uniform sampler2D tex_metal : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm_metal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ink : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 mean_lin = vec4(0.147,0.085,0.060,0.155);
uniform bool rigid_surface = false;
varying vec3 paint_point;
varying vec3 wp;
varying vec3 wn;
varying flat float kind;

void vertex() {
	kind = INSTANCE_CUSTOM.r;
	vec3 scale_m = paint_scale(mat3(MODEL_MATRIX));
	vec3 n = NORMAL;
	if (UV2.x==1.0) {
		float cut = min(0.021,min(scale_m.x,min(scale_m.y,scale_m.z))*0.16);
		VERTEX += sign(VERTEX)*step(abs(VERTEX),vec3(0.475))*(vec3(0.05)-cut/scale_m);
		n *= scale_m;
	}
	wp = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	paint_x = vec4(1.0,0.0,0.0,1.0);
	paint_z = vec3(0.0,0.0,1.0);
	if (rigid_surface) {
		mat3 model = mat3(MODEL_MATRIX);
		paint_x = vec4(model[0]/scale_m.x,sign(determinant(model)));
		paint_z = model[2]/scale_m.z;
		paint_point = VERTEX*scale_m;
		wn = normalize(n/scale_m);
	} else {
		paint_point = wp;
		wn = normalize(mat3(MODEL_MATRIX)*(n/(scale_m*scale_m)));
	}
}

void fragment() {
	vec3 n = normalize(wn);
	int finish = int(UV2.x+0.5);
	bool paper = finish==4 || finish==5 || finish==7 || kind==4.0;
	bool film = finish==3;
	bool drum = finish==6;
	vec3 axis = abs(n);
	vec2 plane = axis.y>max(axis.x,axis.z) ? paint_point.xz : (axis.x>axis.z ? paint_point.zy : paint_point.xy);
	vec2 uv = (drum && axis.y<0.7) ? UV*vec2(2.0,1.0) : plane;
	vec3 ray = wp-CAMERA_POSITION_WORLD;
	float dist = length(ray);
	float close = 1.0-smoothstep(5.0,31.0,dist);
	float mean = OUTPUT_IS_SRGB ? 1.055*pow(max(mean_lin.z,0.0032),1.0/2.4)-0.055 : mean_lin.z;
	float wear = dot(texture(tex_metal,uv*0.65).rgb,vec3(0.30,0.55,0.15))/max(mean,0.003);
	float scuff = dot(texture(tex_metal,uv.yx*vec2(1.7,3.8)).rgb,vec3(0.30,0.55,0.15))/max(mean,0.003);
	vec3 col = COLOR.rgb;
	float bare = clamp(UV2.y*0.91+0.26*smoothstep(1.25,2.0,scuff),0.0,1.0)*close;
	if (drum) {
		vec2 tag = vec2((fract(UV.x+0.5)-0.5)*7.4+0.5,(0.606-UV.y)*4.5);
		float st = texture(ink,0.5+clamp(tag,vec2(0.005),vec2(0.995))*0.5).r;
		float band = 1.0-smoothstep(0.023,0.025,abs(UV.y-0.842));
		float stripe = 1.0-smoothstep(0.004,0.006,abs(UV.y-0.798));
		float chip = 1.0-0.83*smoothstep(1.09,1.55,scuff);
		col = mix(col,vec3(0.8,0.8,0.71),max(max(stripe,band),st)*chip*close);
		vec2 slip = (UV-vec2(0.18,0.585))*vec2(9.1,-6.1);
		float code = texture(ink,vec2(0.0,0.5)+0.5*clamp(slip,0.0,1.0)).r;
		float label = step(0.0,min(slip.x,slip.y))*step(max(slip.x,slip.y),1.0);
		col = mix(col,vec3(0.8,0.77,0.69)*(1.0-0.91*code),label*close*chip);
		col *= 0.54+0.46*smoothstep(0.012,0.26,UV.y);
	}
	if (finish==5 || finish==7) {
		vec2 tex = finish==5 ? UV*vec2(1.0,0.5) : vec2(0.0,0.5)+UV*0.5;
		col *= 1.0-0.91*texture(ink,tex).r*close;
	}
	if (finish==2) col = mix(col,vec3(0.49,0.53,0.54),0.63);
	col *= 1.0+close*clamp((wear-1.0)*0.43+(scuff-1.0)*0.21,-0.43,0.36)*(paper?0.34:1.0);
	if (!paper && !film) col = mix(col,vec3(0.55,0.58,0.56),bare*0.65);
	vec2 scratch = texture(nrm_metal,uv*0.65).rg*2.0-1.0;
	vec3 t = normalize(cross(axis.y<0.94 ? vec3(0,1,0) : vec3(0,0,1),n));
	n = normalize(n+(t*scratch.x+cross(n,t)*scratch.y)*close*(paper?0.08:0.23));
	if (rigid_surface) n = paint_world(n,paint_x,paint_z);
	NORMAL = normalize(mat3(VIEW_MATRIX)*n);
	float transmission = exp(-0.00073*max(dist-8.0,0.0));
	ALBEDO = col*transmission;
	ROUGHNESS = paper ? 0.89 : clamp((film?0.35:0.58)+0.13*(wear-1.0)-bare*0.24,0.27,0.83);
	METALLIC = paper || film ? 0.0 : (finish==2 ? 0.62 : 0.18+0.46*bare);
	EMISSION = (kind==5.0 ? 1.35*col : col*fog_light*0.59)*transmission+city_air(ray.y/max(dist,0.001))*(1.0-transmission);
}
