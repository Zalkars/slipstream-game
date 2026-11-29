shader_type canvas_item;
render_mode unshaded;

uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform float sweep = -1.0;

void fragment() {
	// CanvasItem's fragment COLOR already includes the texture and modulation.
	vec4 ink = COLOR;
	float band = exp(-pow((UV.x + UV.y * 0.26 - sweep) * 19.0, 2.0));
	float white_surface = smoothstep(0.25, 0.65, min(ink.r, min(ink.g, ink.b)));
	ink.rgb = mix(ink.rgb, vec3(1.0), band * white_surface * 0.52);
	COLOR = vec4(ink.rgb, ink.a * reveal);
}
