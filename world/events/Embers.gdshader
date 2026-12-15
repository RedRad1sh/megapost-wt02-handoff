shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

// Tapered tongues use a real curved surface, visible from the decks above.
varying float heat;
varying float clock;
void vertex() {
	float h = clamp(VERTEX.y + 0.5,0.0,1.0);
	vec3 p = MODEL_MATRIX[3].xyz;
	float t = TIME*5.4 + dot(p.xz,vec2(7.7,13.0));
	float lift = 0.85+0.17*sin(t)+0.13*sin(2.43*t);
	VERTEX.xz *= 1.22-0.94*h;
	VERTEX.xz += h*h*vec2(sin(t-h*6.1)*0.42+0.26,0.27*cos(1.43*t-4.5*h));
	VERTEX.y = h*lift-0.5;
	heat = h;
	clock = t;
}
void fragment() {
	float edge = clamp(dot(NORMAL,VIEW),0.0,1.0);
	float roll = 0.74+0.24*sin(15.0*heat-clock*2.1+NORMAL.x*3.4);
	vec3 core = mix(vec3(2.35,1.39,0.55),vec3(1.4,0.27,0.062),smoothstep(0.12,0.76,heat));
	ALBEDO = core;
	ALPHA = roll*edge*(1.0-smoothstep(0.45,1.0,heat));
}
