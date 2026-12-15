// Store orthonormal axes per draw / MultiMesh instance, not per fragment.
// A reflected part needs its handedness as well. Scale belongs in the UVs.
varying flat vec4 paint_x;
varying flat vec3 paint_z;

vec3 paint_scale(mat3 model) {
	return max(vec3(length(model[0]),length(model[1]),length(model[2])),vec3(0.000001));
}

vec3 paint_world(vec3 n, vec4 x, vec3 z) {
	return x.xyz*n.x + cross(z,x.xyz)*(n.y*x.w) + z*n.z;
}
