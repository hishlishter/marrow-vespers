shader_type canvas_item;
render_mode unshaded, blend_mix;

// Subtle drifting fog drawn between the world and the interface.
// u_mist fades the whole effect in and out (0 = off, 1 = on).

uniform float u_time = 0.0;
uniform float u_mist = 0.0;
uniform float u_cave = 0.0;
uniform vec4 u_fog : source_color = vec4(0.26, 0.17, 0.34, 1.0);
uniform float u_aspect = 1.777;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = UV * vec2(u_aspect, 1.0);
	float t = u_time;
	// Three layers of mist drifting at slightly different speeds and directions.
	float n1 = fbm(p * 2.7 + vec2(t * 0.022, t * 0.011));
	float n2 = fbm(p * 4.6 + vec2(-t * 0.034, t * 0.016) + vec2(5.2, 1.3));
	float n3 = fbm(p * 1.4 + vec2(t * 0.009, -t * 0.007) + vec2(11.7, 3.9));
	float wisps = smoothstep(0.36, 0.80, n1 * 0.55 + n2 * 0.45);
	// Thicker towards the edges and the floor, thin over the middle of the room.
	vec2 c = (UV - vec2(0.5)) * vec2(1.0, 1.12);
	float edge = smoothstep(0.30, 0.74, length(c));
	float low = smoothstep(0.25, 1.0, UV.y);
	float cave = u_cave * u_mist;
	float amt = (0.035 + 0.13 * wisps * (0.6 + 0.4 * n3) + 0.13 * edge + 0.045 * low) * u_mist;
	// The cave variant is denser at the rim and darker overall, reducing
	// visibility without hiding the player's immediate candlelight completely.
	amt += cave * (0.09 + 0.17 * edge + 0.055 * low + 0.045 * wisps);
	vec3 col = mix(u_fog.rgb * 0.70, u_fog.rgb * 1.22, wisps);
	col *= 1.0 - 0.30 * cave;
	COLOR = vec4(col, clamp(amt, 0.0, 0.72));
}
