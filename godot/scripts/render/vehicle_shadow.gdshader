shader_type canvas_item;
render_mode unshaded;

uniform vec3 planes[80];
uniform vec2 vertices[80];
uniform vec4 parts[10]; // first edge, edge count, rounding, penumbra
uniform int part_count = 0;
uniform vec2 box = vec2(100.0, 200.0);
uniform vec3 axles = vec3(-55.0, 55.0, 0.0);
uniform bool third_axle = false;
uniform float sun_strength = 0.0;
uniform float contact_strength = 0.4;
varying vec2 ground;

float rounded_box(vec2 p, vec2 half_size, float radius) {
	vec2 q = abs(p) - half_size + radius;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

void vertex() {
	ground = VERTEX;
}

void fragment() {
	float shadow = 0.0;
	for (int i = 0; i < 10; i++) {
		if (i >= part_count) { break; }
		vec4 part = parts[i];
		float distance_to_edge = -100000.0;
		for (int j = 0; j < 8; j++) {
			if (j >= int(part.y)) { break; }
			vec3 plane = planes[int(part.x) + j];
			distance_to_edge = max(distance_to_edge, dot(ground, plane.xy) - plane.z);
		}
		float feather = max(part.w, fwidth(distance_to_edge) * 0.75);
		// Half-plane distance is exact inside the convex silhouette. Outside,
		// find the nearest segment only in the edge band: this produces truly
		// round bumper corners instead of expanding a box with square corners.
		if (distance_to_edge > 0.0 && distance_to_edge < part.z + feather) {
			float nearest = 1e10;
			for (int j = 0; j < 8; j++) {
				if (j >= int(part.y)) { break; }
				vec2 a = vertices[int(part.x) + j];
				vec2 b = vertices[int(part.x) + ((j + 1) % int(part.y))];
				vec2 edge = b - a;
				vec2 v = ground - a;
				vec2 delta = v - edge * clamp(dot(v, edge) / max(dot(edge, edge), 0.0001), 0.0, 1.0);
				nearest = min(nearest, dot(delta, delta));
			}
			distance_to_edge = sqrt(nearest);
		}
		float coverage = 1.0 - smoothstep(-feather, feather, distance_to_edge - part.z);
		shadow = max(shadow, coverage);
	}
	// Restrained underbody occlusion; it stays centred while the sun moves.
	// The much tighter tyre contacts anchor the vehicle to the asphalt.
	float underbody = rounded_box(ground, box * vec2(0.38, 0.415), box.x * 0.13);
	float contact = (1.0 - smoothstep(-box.x * 0.05, box.x * 0.115, underbody)) * 0.72;
	for (int i = 0; i < 3; i++) {
		if (i == 2 && !third_axle) { break; }
		vec2 tyre = vec2(abs(ground.x) - box.x * 0.443, ground.y - axles[i]);
		float tyre_distance = rounded_box(tyre, box * vec2(0.060, 0.062), box.x * 0.025);
		contact = max(contact, 1.0 - smoothstep(-0.4, 1.8, tyre_distance));
	}
	float alpha = 1.0 - (1.0 - shadow * sun_strength) * (1.0 - contact * contact_strength);
	COLOR = vec4(0.018, 0.026, 0.042, alpha);
}
