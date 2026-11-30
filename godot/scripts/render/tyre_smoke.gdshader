shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// Brake smoke composite. Particles are summed into a low-resolution density
// buffer; here the field gets road-anchored billow detail, sun self-shadowing
// along the light direction, gradient shading, ambient occlusion, scattering
// of headlights and lamps, a soft cast shadow, and occlusion by car bodies
// (smoke lifted over a roof stays visible on top of it).
uniform sampler2D density_tex : filter_linear, repeat_disable;
uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
uniform vec2 screen_size = vec2(720.0, 1560.0);
uniform float density_range = 8.0;
uniform float scroll = 0.0;
uniform float time = 0.0;
uniform int shadow_steps = 3;
uniform int detail_octaves = 2;
uniform bool use_ao = true;
uniform vec3 sun_direction = vec3(-0.3, -0.5, 0.8);
uniform vec2 cast_offset = vec2(10.0, 16.0);
uniform float sun_strength = 1.0;
uniform vec3 sun_colour = vec3(1.0, 0.97, 0.92);
uniform vec3 ambient_colour = vec3(1.0);
uniform int light_count = 0;
uniform vec4 light_positions[6];
uniform vec4 light_colours[6];
uniform vec2 light_lamps[6];
uniform int car_count = 0;
uniform vec4 car_boxes[12];
uniform float car_angles[12];
varying vec2 local;

float density(vec2 p) {
	return texture(density_tex, p / screen_size).r * density_range;
}

float beam(vec2 dv, vec2 side, vec2 forward, float reach) {
	float along = dot(dv, forward);
	float width = 7.0 + max(along, 0.0) * 0.15;
	float lateral = dot(dv, side) / width;
	return exp(-2.0 * lateral * lateral - max(along, 0.0) / (reach * 0.50))
		* smoothstep(-8.0, 15.0, along) * (1.0 - smoothstep(reach * 0.6, reach, along));
}

vec3 local_scatter(vec2 world) {
	vec3 result = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		if (i >= light_count) { break; }
		vec4 light = light_positions[i];
		vec4 colour = light_colours[i];
		vec2 dv = world - light.xy;
		float intensity;
		if (colour.a < 0.5) {
			vec2 side = vec2(cos(light.z), sin(light.z));
			vec2 forward = vec2(side.y, -side.x);
			float left = beam(dv + light_lamps[i], side, forward, light.w);
			float right = beam(dv - light_lamps[i], side, forward, light.w);
			intensity = left + right - left * right;
		} else {
			// Smoke scatters lamps much further than the asphalt pools reach.
			float radius = length(dv) / max(1.0, light.w * 0.9);
			intensity = 1.5 * (1.0 - smoothstep(0.8, 1.6, radius)) / (1.0 + radius * radius * 4.0);
		}
		result += colour.rgb * intensity;
	}
	return result;
}

float body_visibility(vec2 world) {
	float visibility = 1.0;
	for (int c = 0; c < 12; c++) {
		if (c >= car_count) { break; }
		vec4 body = car_boxes[c];
		vec2 delta = world - body.xy;
		float angle = car_angles[c];
		vec2 l = vec2(cos(angle) * delta.x + sin(angle) * delta.y, -sin(angle) * delta.x + cos(angle) * delta.y);
		float rounding = body.z * 0.18;
		vec2 edge = abs(l) - body.zw + rounding;
		float distance_to_body = length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0) - rounding;
		visibility *= smoothstep(-1.0, 2.0, distance_to_body);
	}
	return visibility;
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec4 buffer = texture(density_tex, local / screen_size);
	float visibility = body_visibility(local);
	// Over a car body only the smoke riding above the roof remains, a little
	// thinner where it streams over the glass and metal.
	float total = buffer.r * density_range;
	float raw = mix(min(buffer.b * density_range * 0.65, total), total, visibility);
	float young = buffer.g * density_range * raw / max(total, 0.001);
	float cast_raw = density(local - cast_offset) * visibility;
	vec4 result = vec4(0.0);
	if (raw > 0.004 || cast_raw > 0.004) {
		// Detail lives on the road, so the billows travel with the cloud
		// instead of sliding through it as the camera follows the car.
		vec2 road = vec2(local.x, local.y - scroll);
		vec2 drift = vec2(time * 5.0, -time * 8.0);
		float detail = texture(detail_noise, (road + drift) / 230.0).g * 0.58
			+ texture(detail_noise, (road - drift * 1.6) / 96.0).a * 0.30;
		if (detail_octaves > 2) {
			detail += (texture(detail_noise, (road + drift * 2.4) / 58.0).b - 0.5) * 0.14;
		}
		detail += 0.12;
		float thin = 1.0 - smoothstep(0.0, 2.6, raw);
		float d = max(raw * (0.35 + 1.15 * detail) - thin * (1.0 - detail) * 0.75, 0.0);
		float alpha = 1.0 - exp(-d * 0.95);

		vec2 to_sun = normalize(sun_direction.xy + vec2(0.0001));
		float depth = 0.0;
		for (int i = 0; i < 6; i++) {
			if (i >= shadow_steps) { break; }
			float reach = 9.0 + float(i) * float(i + 2) * 6.0;
			depth += density(local + to_sun * reach) * (0.55 + float(i) * 0.12);
		}
		float self_shadow = mix(0.35, 1.0, exp(-depth * 0.20));

		// Broad shape from the buffer gradient, fine creases from the detail.
		float e = 7.0;
		vec2 broad = vec2(density(local + vec2(e, 0.0)) - density(local - vec2(e, 0.0)),
			density(local + vec2(0.0, e)) - density(local - vec2(0.0, e)));
		vec2 fine = vec2(dFdx(d), dFdy(d));
		vec3 normal = normalize(vec3(-broad * 0.45 - fine * 1.1, 1.0));
		float wrap = clamp((dot(normal, sun_direction) + 0.35) / 1.35, 0.0, 1.0);

		float occlusion = 1.0;
		if (use_ao) {
			float around = density(local + vec2(26.0, 9.0)) + density(local - vec2(26.0, 9.0))
				+ density(local + vec2(-9.0, 26.0)) + density(local - vec2(-9.0, 26.0));
			occlusion = mix(1.0, exp(-around * 0.07), 0.75);
		} else {
			occlusion = mix(1.0, exp(-raw * 0.28), 0.75);
		}
		float crease = mix(0.62, 1.04, smoothstep(0.20, 0.90, detail));
		vec3 albedo = mix(vec3(0.80, 0.82, 0.85), vec3(0.95, 0.95, 0.95), clamp(young / max(raw, 0.001), 0.0, 1.0));
		// Lamps only stand out in the cloud once daylight fades.
		float daylight = dot(ambient_colour, vec3(0.30, 0.59, 0.11)) + sun_strength * 0.25;
		float lamp_gain = mix(1.0, 0.22, smoothstep(0.30, 0.95, daylight));
		vec3 light = (ambient_colour + vec3(0.05, 0.055, 0.07)) * (0.58 * occlusion * crease + 0.14)
			+ sun_colour * sun_strength * (0.18 + 0.82 * wrap) * self_shadow * crease
			+ local_scatter(local) * (0.65 + 0.35 * (1.0 - alpha)) * lamp_gain;
		vec3 smoke = albedo * light;

		float cast = (1.0 - exp(-cast_raw * 0.45)) * 0.20 * sun_strength * (1.0 - alpha);
		result = vec4(smoke * alpha, alpha + cast * (1.0 - alpha));
	}
	COLOR = result;
}
