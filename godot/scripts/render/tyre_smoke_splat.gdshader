shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// One soft, lumpy splat per smoke particle. Alpha stays zero so the premul
// blend sums density instead of covering what is already in the buffer.
// R: density, G: young density, B: density high enough to clear the roofs.
uniform sampler2D billow_noise : filter_linear, repeat_enable;
uniform float density_scale = 0.125;
varying vec4 data;

void vertex() {
	data = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r2 = dot(q, q);
	if (r2 >= 1.0) {
		discard;
	}
	float core = 1.0 - r2;
	core *= core;
	vec2 nuv = q * 0.30 + vec2(data.x, fract(data.x * 7.31));
	float lump = texture(billow_noise, nuv).g * 0.65 + texture(billow_noise, nuv * 2.1 + 0.37).a * 0.35;
	float shape = max(core * (0.30 + 1.40 * lump) - 0.10 * (1.0 - core), 0.0);
	float d = shape * data.y * density_scale;
	COLOR = vec4(d, d * data.z, d * smoothstep(0.45, 0.75, data.w), 0.0);
}
