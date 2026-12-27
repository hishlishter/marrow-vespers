shader_type canvas_item;
render_mode unshaded;

// Full-screen finish: saturation, soft contrast, a dithered vignette, the
// low-candle pulse on the frame edge, spell flashes and the shutter of floor
// tiles that closes over a room change. Mirrors the web POST_FS pass.

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec2 u_size = vec2(640.0, 360.0);
uniform vec4 u_wash = vec4(0.0, 0.0, 0.0, 0.0);
uniform float u_fade = 0.0;
uniform float u_pulse = 0.0;
uniform float u_sat = 1.14;
uniform float u_dawn = 0.0;
uniform float u_time = 0.0;

float bayer(vec2 p) {
	const float m[16] = float[16](
		0.0, 8.0, 2.0, 10.0,
		12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0,
		15.0, 7.0, 13.0, 5.0
	);
	ivec2 q = ivec2(mod(floor(p), 4.0));
	return m[q.y * 4 + q.x] / 16.0;
}

void fragment() {
	vec2 q = UV * u_size;
	vec3 c = texture(screen_texture, SCREEN_UV).rgb;
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, u_sat);
	c = mix(c, c * c * (3.0 - 2.0 * c), 0.3);
	// Dawn warms the whole hall as the bishop finally lets go.
	if (u_dawn > 0.0) {
		c = mix(c, c * vec3(1.12, 0.97, 0.84) + vec3(0.035, 0.02, 0.008), clamp(u_dawn, 0.0, 1.0) * 0.7);
	}
	// Banded, pixel-grid vignette.
	vec2 e = min(q, u_size - 1.0 - q) / (min(u_size.x, u_size.y) * 0.2);
	float k = min(1.0, pow(length(max(vec2(0.0), 1.0 - e)), 1.8));
	c *= 1.0 - 0.78 * floor(k * 8.0 + bayer(q)) / 8.0;
	// One candle left: the edges beat red with the monk's pulse.
	if (u_pulse > 0.0 && (q.x < 4.0 || q.y < 4.0 || q.x > u_size.x - 5.0 || q.y > u_size.y - 5.0)) {
		c = mix(c, vec3(0.5, 0.1, 0.11), u_pulse);
	}
	c = mix(c, u_wash.rgb, u_wash.a);
	// Rooms change through a shutter of floor-shaped tiles.
	if (u_fade > 0.0) {
		vec2 g = abs(fract(vec2(q.x + q.y * 2.0, q.y * 2.0 - q.x) / 44.0) - 0.5) * 2.0;
		float far = distance(q, u_size * 0.5) / length(u_size);
		float mask = clamp(u_fade * 1.7 - (0.5 - far) * 1.3, 0.0, 1.02) * 1.02;
		if (max(g.x, g.y) < mask || u_fade >= 1.0) {
			c = vec3(0.043, 0.031, 0.035);
		}
	}
	COLOR = vec4(c, 1.0);
}
