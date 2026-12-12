shader_type spatial;
render_mode diffuse_burley, specular_disabled;

#include "res://world/city/CityAir.gdshaderinc"

uniform vec3 clearance_center = vec3(0.0);
uniform float clearance_radius = 0.0;

varying vec3 world_position;
varying vec2 panel_position;
varying flat vec4 treatment;

void vertex() {
	vec3 box_center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if (clearance_radius > 0.0 && length(box_center.xz - clearance_center.xz) < clearance_radius) {
		VERTEX = vec3(0.0);
	}
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	panel_position = vec2(
		abs(NORMAL.x) > 0.5 ? VERTEX.z * length(MODEL_MATRIX[2].xyz) : VERTEX.x * length(MODEL_MATRIX[0].xyz),
		world_position.y
	);
	treatment = INSTANCE_CUSTOM;
	if (abs(NORMAL.y) > 0.5) {
		treatment.a = 0.0;
	}
}

void fragment() {
	// Большие пятна в мировых метрах, одинаковые на блоках любых размеров.
	vec3 metro = world_position * 0.045;
	float grain = sin(metro.x + sin(metro.z * 1.17)) * sin(metro.y * 0.73);
	float streaks = sin(metro.x * 2.19 + metro.z * 1.37 + sin(metro.y * 0.25));
	float detail_weight = 1.0 - smoothstep(0.15, 0.8, length(fwidth(metro)));
	ALBEDO = COLOR.rgb * (1.0 + (grain * 0.085 + streaks * 0.035) * detail_weight);
	if (treatment.a > 0.0) {
		float ribbed = step(0.75, treatment.a);
		vec2 bays = panel_position / vec2(mix(14.4, 5.6, ribbed), 5.8);
		vec2 recess = abs(fract(bays) - 0.5);
		vec2 spread = max(fwidth(bays), vec2(0.02));
		vec2 edge = vec2(mix(0.46, 0.31, ribbed), mix(0.14, 0.30, ribbed));
		vec2 aperture = 1.0 - smoothstep(edge - spread, edge + spread, recess);
		float readable = 1.0 - smoothstep(0.34, 1.0, length(spread));
		float row = floor(panel_position.y / 46.4);
		float dark = 0.48 + 0.19 * sin(row * 4.11 + floor(bays.x) * 0.57);
		ALBEDO *= 1.0 - dark * aperture.x * aperture.y * readable;
	}
	ROUGHNESS = 0.92;
	if (treatment.r > 0.0) {
		float phase = TIME * 0.095 + treatment.b;
		float x = world_position.x/360.0-phase;
		float train = 1.0 - smoothstep(0.035, 0.14, abs(fract(x) - 0.5));
		train = mix(train,0.175,smoothstep(0.025,0.16,fwidth(x)));
		EMISSION = COLOR.rgb * treatment.r * mix(1.0, 0.25 + train * 1.60, treatment.g);
	}

	// Силуэты за основным городом видны дальше обычных чанков.
	vec3 air_ray = world_position - CAMERA_POSITION_WORLD;
	float air_dist = length(air_ray);
	float air_y = air_ray.y / max(air_dist,0.001);
	float air_k = 0.00023 * (1.0 + 1.35*smoothstep(0.0,0.60,-air_y));
	float air_t = exp(-max(air_dist-12.0,0.0)*air_k)*(1.0-smoothstep(4550.0,5980.0,air_dist));
	ALBEDO *= air_t;
	EMISSION = EMISSION*air_t + city_air(air_y)*(1.0-air_t);
}
