shader_type canvas_item;
// Reflective capsule paddle. Uniforms are driven by the game.
uniform vec4 accent : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float shift = 0.0;        // reflection slide with paddle position
uniform float laser = 0.0;        // 0..1 cannons glow
uniform float magnet = 0.0;       // 0..1 magnetic field
uniform float hurt = 0.0;         // 0..1 red flash
uniform float pulse = 0.0;

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void fragment() {
	vec2 px = 1.0 / max(fwidth(UV), vec2(0.00001));
	vec2 p = (UV - 0.5) * px;
	vec2 hs = px * 0.5 - vec2(1.0);
	float d = sd_round_box(p, hs, hs.y);
	float mask = 1.0 - smoothstep(-0.8, 0.7, d);
	float v = UV.y;
	// chrome: sky/ground reflection bands that slide with the paddle
	float refl = 0.5 + 0.5 * sin(UV.x * 9.0 + shift * 14.0);
	float horizon = smoothstep(0.38, 0.55, v);
	vec3 sky = mix(vec3(0.75, 0.9, 1.0), vec3(0.25, 0.4, 0.7), v * 1.6);
	vec3 ground = mix(vec3(0.16, 0.14, 0.22), vec3(0.04, 0.04, 0.08), (v - 0.5) * 2.0);
	vec3 col = mix(sky, ground, horizon);
	col += vec3(0.25) * refl * (1.0 - horizon) * 0.5;
	// energy strip
	float strip = 1.0 - smoothstep(px.y * 0.07, px.y * 0.07 + 1.4, abs(p.y + px.y * 0.04));
	float edge_fade = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	float flow = 0.7 + 0.3 * sin(UV.x * 24.0 - TIME * 6.0);
	col = mix(col, accent.rgb * 1.3, strip * edge_fade * (0.6 + 0.4 * flow));
	// top specular line
	col += vec3(1.0) * (1.0 - smoothstep(0.0, 1.8, abs(d + px.y * 0.36))) * 0.45 * smoothstep(0.5, 0.2, v);
	// rim light in accent colour
	col = mix(col, accent.rgb, (1.0 - smoothstep(0.0, 2.4, -d)) * 0.7);
	// end caps glow
	float cap = smoothstep(0.1, 0.0, UV.x) + smoothstep(0.9, 1.0, UV.x);
	col += accent.rgb * cap * 0.35;
	// laser cannons
	float cannon = (1.0 - smoothstep(0.0, px.y * 0.2, length(p - vec2(-hs.x * 0.74, -px.y * 0.28)))) + (1.0 - smoothstep(0.0, px.y * 0.2, length(p - vec2(hs.x * 0.74, -px.y * 0.28))));
	col = mix(col, vec3(1.0, 0.45, 0.3) * 1.5, clamp(cannon, 0.0, 1.0) * laser);
	// magnet field shimmer
	col += vec3(0.4, 0.7, 1.0) * magnet * (0.15 + 0.15 * sin(UV.x * 40.0 + TIME * 9.0)) * (1.0 - smoothstep(0.0, 6.0, -d));
	col = mix(col, vec3(1.0, 0.2, 0.2), hurt * 0.55);
	col += vec3(1.0) * pulse * 0.25;
	COLOR = vec4(col, mask);
}
