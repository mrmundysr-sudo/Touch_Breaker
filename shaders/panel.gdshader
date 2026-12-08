shader_type canvas_item;
// Glass UI panel: vertex colour rgb = tint, a = opacity. Corner radius from uniform.
uniform float radius = 18.0;
uniform vec4 glow : source_color = vec4(0.3, 0.9, 1.0, 1.0);
uniform float glow_amount = 0.5;
uniform float sheen = 1.0;

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}
void fragment() {
	vec2 px = 1.0 / max(fwidth(UV), vec2(0.00001));
	vec2 p = (UV - 0.5) * px;
	vec2 hs = px * 0.5 - vec2(1.0);
	float r = min(radius, min(hs.x, hs.y));
	float d = sd_round_box(p, hs, r);
	float mask = 1.0 - smoothstep(-0.8, 0.7, d);
	vec3 tint = COLOR.rgb;
	vec3 col = mix(tint * 1.25, tint * 0.55, UV.y);
	float rim = 1.0 - smoothstep(0.0, 2.2, -d);
	col = mix(col, glow.rgb, rim * glow_amount);
	col += glow.rgb * (1.0 - smoothstep(0.0, 14.0, -d)) * 0.08 * glow_amount;
	float sh = smoothstep(0.2, 0.0, abs(UV.x * 0.8 + UV.y * 0.6 - 0.5 - sin(TIME * 0.3) * 0.3) - 0.08);
	col += vec3(1.0) * sh * 0.06 * sheen;
	col += vec3(1.0) * smoothstep(0.35, 0.0, UV.y) * 0.05;
	COLOR = vec4(col, COLOR.a * mask * (0.82 + 0.18 * rim));
}
