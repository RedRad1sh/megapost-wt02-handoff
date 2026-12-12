// Цвет воздуха вычисляется по одному направлению для материалов и неба.
uniform vec3 fog_light : source_color = vec3(0.451, 0.507, 0.544);
uniform vec3 fog_dark : source_color = vec3(0.122, 0.153, 0.184);
uniform vec3 zenith : source_color = vec3(0.308, 0.365, 0.428);
uniform float down_start = 0.04;
uniform float down_end = -0.75;
vec3 city_air(float view_y) {
	float lower = 1.0 - smoothstep(down_end, down_start, view_y);
	return mix(mix(fog_light, zenith, smoothstep(0.02, 0.75, view_y)), fog_dark, lower);
}
