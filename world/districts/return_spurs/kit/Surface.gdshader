shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 position_world;
varying flat vec2 surface_flags;

void vertex() {
	position_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	surface_flags = INSTANCE_CUSTOM.xy;
}

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0)), f.x), f.y);
}

float joint(float p, float interval, float width) {
	float distance_to_edge = abs(fract(p / interval + 0.5) - 0.5) * interval;
	float px = max(fwidth(p), 0.001);
	return (1.0 - smoothstep(width, width + px, distance_to_edge)) *
		(1.0 - smoothstep(width, width * 7.0, px));
}

void fragment() {
	vec3 normal_world = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec2 uv = abs(normal_world.y) > 0.67 ? position_world.xz :
		vec2(abs(normal_world.x) > abs(normal_world.z) ? position_world.z : position_world.x, position_world.y);
	float coarse = noise2(uv * vec2(0.41, 0.30));
	float runoff = noise2(uv * vec2(1.24, 0.063));
	float fine = noise2(uv * 17.0);
	float pixel_m = max(length(dFdx(uv)), length(dFdy(uv)));
	float filter_detail = 1.0 - smoothstep(0.010, 0.041, pixel_m);
	float chip = smoothstep(0.64, 0.84, fine * (0.73 + coarse * 0.46)) * filter_detail;
	float mineral = noise2(uv * 47.0);
	float pore = smoothstep(0.75, 0.91, mineral) * (1.0-smoothstep(0.0035,0.015,pixel_m));
	float panel = max(joint(uv.y, 2.85, 0.020), joint(uv.x + floor(uv.y / 2.85) * 1.14, 4.30, 0.015));
	if (surface_flags.x > 0.5) {
		panel = joint(uv.y, 3.5, 0.012) * 0.45;
	}
	float stain = smoothstep(0.59, 0.93, runoff * 0.66 + coarse * 0.46) * (1.0-smoothstep(0.24,0.92,pixel_m));
	ALBEDO = COLOR.rgb * (1.07 + (coarse - 0.5) * 0.29 - stain * 0.30 - chip * 0.18 - panel * 0.28);
	ALBEDO *= 1.0 - pore * 0.12;
	ROUGHNESS = mix(0.92, 0.68, step(0.5, surface_flags.x)) - coarse * 0.13;
	SPECULAR = 0.29;
	EMISSION = COLOR.rgb * surface_flags.y * 1.7;
	if (surface_flags.x > 0.87) {
		vec2 p = position_world.xz;
		float ripple = noise2(p * vec2(5.0, 39.0) + vec2(TIME * 0.18, TIME * 0.54));
		ripple = mix(ripple,0.5,smoothstep(0.005,0.018,pixel_m));
		float sheen = noise2(p * vec2(0.22, 0.41));
		ALBEDO = COLOR.rgb * (0.68 + 0.23 * sheen + 0.11 * ripple);
		EMISSION *= 0.75 + 0.24 * sheen + 0.06 * ripple;
		ROUGHNESS = 0.33;
	}
}
