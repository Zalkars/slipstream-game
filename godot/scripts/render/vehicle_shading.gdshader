shader_type canvas_item;

uniform vec3 body_sun = vec3(0.0);

void fragment() {
	// Baked vehicle normal maps retain their panel shapes and local 2D lights.
	// Flat road props and painted primitives have a zero lateral normal.
	vec2 side = NORMAL.xy;
	float panel_shade = dot(side, side) * body_sun.z;
	float sun_shade = dot(side, body_sun.xy);
	COLOR.rgb *= 1.0 - panel_shade - sun_shade;
}
