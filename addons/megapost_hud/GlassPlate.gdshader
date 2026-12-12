shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 plate_size = vec2(1.0);
uniform vec4 edge_tint : source_color = vec4(0.69, 0.81, 0.89, 1.0);

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
}

void fragment() {
	vec2 uv = local_px / max(plate_size, vec2(1.0));
	vec3 background = textureLod(scene, SCREEN_UV, 1.45).rgb;
	float luminance = dot(background, vec3(0.2126, 0.7152, 0.0722));
	float absorption = mix(0.22, 0.57, smoothstep(0.18, 0.67, luminance));
	vec3 glass = mix(background, vec3(0.028, 0.044, 0.063), absorption);

	float fade_x = 1.0 - smoothstep(0.57, 1.0, uv.x);
	float fade_y = 1.0 - smoothstep(0.55, 1.0, uv.y);
	float veil = (0.76 * fade_x + 0.08) * (0.73 + 0.27 * fade_y);

	float left_edge = 1.0 - smoothstep(0.55, 1.30, local_px.x);
	float top_edge = 1.0 - smoothstep(0.55, 1.30, local_px.y);
	float corner = max(left_edge * (1.0 - smoothstep(8.0, 34.0, local_px.y)),
			top_edge * (1.0 - smoothstep(18.0, 74.0, local_px.x)));
	float hairline = max(left_edge * fade_y, top_edge * fade_x);
	float edge = max(0.43 * corner, 0.09 * hairline);

	float opacity = veil + edge * (1.0 - veil);
	vec3 finish = mix(glass, edge_tint.rgb, edge / max(opacity, 0.001));
	COLOR = vec4(finish, opacity);
}
