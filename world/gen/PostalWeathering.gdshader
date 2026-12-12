shader_type spatial;
render_mode diffuse_burley;

#include "res://world/city/CityAir.gdshaderinc"

uniform sampler2D aggregate : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_tint : source_color = vec4(0.42, 0.43, 0.44, 1.0);
uniform float surface_type = 0.0; // 0 wall, 1 deck, 2 metal, 3 stone trim, 4 worn paint
uniform float relief = 0.025;

varying vec3 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float groove(float coord, float pitch, float width) {
	float meters = abs(fract(coord / pitch + 0.5) - 0.5) * pitch;
	float px = max(fwidth(coord), 0.001);
	return (1.0 - smoothstep(width, width + px, meters)) * (1.0 - smoothstep(width, width * 6.0, px));
}

void fragment() {
	vec3 p = world_point;
	vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	float wall = 1.0 - smoothstep(0.42, 0.89, abs(wn.y));
	vec2 vertical = vec2(abs(wn.x) > abs(wn.z) ? p.z : p.x, p.y);
	vec2 uv = mix(p.xz, vertical, wall);
	vec3 patch = texture(aggregate, uv * 0.168 + p.y * 0.00021).rgb;
	vec3 fine = texture(aggregate, uv * 0.89 + vec2(0.24, 0.81)).rgb;
	float streak = texture(aggregate, vec2(vertical.x * 0.177, vertical.y * 0.018)).r;
	float seep = smoothstep(0.58, 0.87, streak + patch.r * 0.16);
	seep *= smoothstep(0.25, 0.72, patch.g) * 0.92;
	float course = floor((uv.y + 0.52) / 3.85);
	float horizont = groove(uv.y + 0.52, 3.85, 0.022);
	float vertical_joint = groove(uv.x + mod(course, 3.0) * 0.74, 5.40, 0.018);
	float deck_joints = max(groove(p.x + 0.67, 2.46, 0.024), groove(p.z - 0.39, 3.12, 0.024));
	float joints = max(horizont * 0.87, vertical_joint * 0.68);
	float edge_moss = smoothstep(0.63, 0.89, patch.r + 0.17 * fine.g) * deck_joints;
	if (surface_type > 0.5 && surface_type < 1.5) {
		joints = mix(deck_joints, joints, wall);
	}
	if (surface_type >= 1.5) {
		joints *= 0.20;
	}

	float pits = smoothstep(0.36, 0.86, fine.b);
	float pixel_m = max(length(dFdx(uv)), length(dFdy(uv)));
	float fine_fade = 1.0 - smoothstep(0.008, 0.075, pixel_m);
	float rough_grain = ((fine.g - 0.5) * 0.10 + (pits - 0.5) * 0.045) * fine_fade;
	float grime = (patch.r - 0.5) * 0.42 + (patch.g - 0.5) * 0.19;
	vec3 tone = base_tint.rgb * (1.0 + grime + rough_grain - joints * 0.34 - seep * wall * 0.48);
	if (surface_type > 0.5 && surface_type < 1.5) {
		tone = mix(tone, tone * vec3(0.59, 0.82, 0.51), edge_moss * 0.76);
		tone *= 1.0 - smoothstep(0.53, 0.76, patch.r) * 0.18;
	}
	if (surface_type > 1.5 && surface_type < 2.5) {
		float rust = smoothstep(0.49, 0.76, streak + fine.r * 0.12);
		tone = mix(tone, tone * vec3(1.25, 0.95, 0.82), rust * 0.34);
		METALLIC = 0.35;
	}
	if (surface_type > 3.5) {
		tone *= mix(0.38, 1.02, smoothstep(0.22, 0.52, fine.g));
	}

	float height = (fine.g * 0.16 + patch.g * 0.27 - joints * 0.34) * relief;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 sx = cross(dy, NORMAL);
	vec3 sy = cross(NORMAL, dx);
	float det = dot(dx, sx);
	vec3 slope = (1.0-smoothstep(0.016,0.14,pixel_m)) * sign(det) * (dFdx(height) * sx + dFdy(height) * sy);
	NORMAL = normalize(max(abs(det), 0.00000001) * NORMAL - slope);
	ALBEDO = max(tone, vec3(0.005));
	ROUGHNESS = clamp(0.79 + fine.g * 0.14 - patch.r * 0.15, 0.47, 0.94);

	// Силуэты за основным городом видны дальше обычных чанков.
	vec3 air_ray = world_point - CAMERA_POSITION_WORLD;
	float air_dist = length(air_ray);
	float air_y = air_ray.y / max(air_dist,0.001);
	float air_k = 0.00023 * (1.0 + 1.35*smoothstep(0.0,0.60,-air_y));
	float air_t = exp(-max(air_dist-12.0,0.0)*air_k)*(1.0-smoothstep(4550.0,5980.0,air_dist));
	ALBEDO *= air_t;
	EMISSION = EMISSION*air_t + city_air(air_y)*(1.0-air_t);
	SPECULAR = 0.4*air_t;
}
