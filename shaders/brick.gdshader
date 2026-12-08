shader_type canvas_item;
// Procedural brick materials. Vertex colour carries: rgb = base colour,
// a = (kind*16 + damage*4 + flash) / 255   (kind 0..8, damage 0..3, flash 0..3)
// kinds: 0 gel, 1 tough, 2 steel, 3 armor, 4 obsidian, 5 glass, 6 crystal, 7 explosive, 8 gift

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}
float sd_star(vec2 p, float r) {
	// 4-point sparkle star
	p = abs(p);
	float d = pow(p.x, 0.5) + pow(p.y, 0.5);
	return d - pow(r, 0.5);
}

void fragment() {
	float code = floor(COLOR.a * 255.0 + 0.5);
	float kind = floor(code / 16.0);
	float rest = code - kind * 16.0;
	float dmg = floor(rest / 4.0);
	float flash = rest - dmg * 4.0;
	vec3 base = COLOR.rgb;

	vec2 px = 1.0 / max(fwidth(UV), vec2(0.00001));
	vec2 p = (UV - 0.5) * px;
	vec2 hs = px * 0.5 - vec2(1.4);
	float rad = min(px.y * 0.24, 7.0);
	float d = sd_round_box(p, hs, rad);
	float mask = 1.0 - smoothstep(-0.8, 0.6, d);
	float inner = clamp(-d / max(px.y * 0.28, 2.0), 0.0, 1.0);   // 0 at rim -> 1 deep inside
	float v = UV.y;
	vec3 col = base;
	float alpha = 1.0;

	if (kind < 0.5) {
		// glossy gel
		col = mix(base * 1.32 + 0.05, base * 0.55, smoothstep(0.0, 1.0, v));
		col += base * 0.35 * (1.0 - inner);                         // luminous rim
		float gloss = smoothstep(0.52, 0.05, v) * smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
		col += vec3(1.0) * gloss * 0.26;
		col = mix(col, vec3(1.0), smoothstep(1.6, 0.0, abs(d + 1.2)) * 0.28 * (1.0 - v));
		col -= vec3(0.16) * smoothstep(0.8, 1.0, v) * inner;
	} else if (kind < 1.5) {
		// tough: framed panel with rivets
		col = mix(base * 1.1, base * 0.5, v);
		float frame = smoothstep(2.5, 3.5, -d) - smoothstep(5.5, 6.5, -d);
		col = mix(col, base * 0.28, frame * 0.8);
		float panel = smoothstep(6.0, 7.0, -d);
		col += panel * (vec3(0.14) * (1.0 - v) + base * 0.1);
		col += vec3(1.0) * smoothstep(0.5, 0.0, v) * panel * 0.12;
		vec2 rv = abs(p) - vec2(hs.x - 7.0, hs.y - 5.5);
		float rivet = 1.0 - smoothstep(1.2, 2.2, length(rv));
		col = mix(col, vec3(1.0, 1.0, 0.95), rivet * 0.55);
		col += base * 0.3 * (1.0 - inner);
	} else if (kind < 2.5) {
		// brushed steel with a travelling glint
		float br = vnoise(vec2(p.x * 0.035, p.y * 1.4));
		vec3 metal = mix(vec3(0.46, 0.5, 0.58), vec3(0.88, 0.92, 1.0), br * 0.6 + (1.0 - v) * 0.5);
		metal = mix(metal, base, 0.22);
		col = mix(metal, metal * 0.45, smoothstep(0.55, 1.0, v));
		float glint = smoothstep(0.1, 0.0, abs(fract(UV.x * 0.5 - UV.y * 0.25 - TIME * 0.18) - 0.5) - 0.38);
		col += vec3(1.0) * glint * 0.35 * inner;
		col = mix(col, base * 1.3, (1.0 - smoothstep(0.0, 2.2, -d - 0.6)) * 0.55);
		col -= vec3(0.2) * smoothstep(0.82, 1.0, v);
	} else if (kind < 3.5) {
		// armor: gunmetal plate with chevron trim in the brick colour
		vec3 gun = mix(vec3(0.20, 0.22, 0.27), vec3(0.06, 0.07, 0.1), v);
		float trim = smoothstep(2.0, 3.0, -d) - smoothstep(px.y * 0.3, px.y * 0.3 + 1.0, -d);
		float chev = step(0.5, fract((p.x + abs(p.y) * 1.3) * 0.11));
		col = gun;
		col = mix(col, mix(base * 0.35, base * 1.15, chev), trim);
		float plate = smoothstep(px.y * 0.3, px.y * 0.3 + 1.5, -d);
		col += plate * vec3(0.10, 0.11, 0.14) * (1.0 - v);
		float glint = smoothstep(0.12, 0.0, abs(fract(UV.x * 0.4 - UV.y * 0.2 - TIME * 0.12) - 0.5) - 0.38);
		col += vec3(0.8, 0.9, 1.0) * glint * 0.22 * plate;
		col += base * 0.4 * (1.0 - smoothstep(0.0, 1.6, -d));
	} else if (kind < 4.5) {
		// obsidian: indestructible
		col = mix(vec3(0.10, 0.07, 0.16), vec3(0.015, 0.012, 0.03), v);
		float sheen = smoothstep(0.2, 0.0, abs(fract(UV.x * 0.7 + UV.y * 0.5 - TIME * 0.09) - 0.5) - 0.28);
		col += vec3(0.5, 0.35, 0.9) * sheen * 0.42;
		float rim = 1.0 - smoothstep(0.0, 2.4, -d);
		col = mix(col, vec3(0.85, 0.62, 0.25), rim * 0.85);
		float rim2 = smoothstep(3.0, 4.0, -d) - smoothstep(4.5, 5.5, -d);
		col += vec3(0.5, 0.3, 0.9) * rim2 * 0.25;
		col += vec3(1.0, 0.95, 0.8) * smoothstep(0.45, 0.0, v) * 0.07;
	} else if (kind < 5.5) {
		// glass: nearly transparent with bright edges and diagonal glare
		float edge = 1.0 - smoothstep(0.0, 2.6, -d);
		float glare = smoothstep(0.16, 0.0, abs(UV.x * 1.0 - UV.y * 1.9 - 0.15 + sin(TIME * 0.6 + base.r * 5.0) * 0.04) - 0.1);
		float glare2 = smoothstep(0.09, 0.0, abs(UV.x - UV.y * 1.9 - 0.55) - 0.05);
		col = mix(base * 0.85, vec3(1.0), 0.25 + 0.4 * (1.0 - v));
		col = mix(col, vec3(1.0), edge * 0.7);
		alpha = 0.22 + edge * 0.7 + (glare * 0.4 + glare2 * 0.3) + 0.12 * (1.0 - v);
		col += vec3(1.0) * (glare + glare2) * 0.4;
	} else if (kind < 6.5) {
		// crystal: four facets with sparkle
		vec2 q = p / hs;
		bool horiz = abs(q.x) * (hs.x / hs.y) * 0.35 > abs(q.y);
		float shade;
		if (horiz) {
			shade = q.x < 0.0 ? 0.92 : 0.5;
		} else {
			shade = q.y < 0.0 ? 1.18 : 0.38;
		}
		col = base * shade + vec3(0.05, 0.08, 0.12);
		float ridge = 1.0 - smoothstep(0.0, 1.4, abs(abs(q.y) - abs(q.x) * (hs.x / hs.y) * 0.35) * hs.y * 0.5);
		col += vec3(1.0) * ridge * 0.35;
		float inner_d = sd_round_box(p, hs * 0.55, rad * 0.5);
		float facet2 = 1.0 - smoothstep(0.0, 1.2, abs(inner_d));
		col += vec3(1.0) * facet2 * 0.25;
		float tw = smoothstep(0.9, 1.0, sin(TIME * 2.2 + hash21(floor(UV * 3.0) + base.rg * 9.0) * 6.28));
		col += vec3(1.0) * tw * 0.35 * (1.0 - inner * 0.3);
		col = mix(col, vec3(1.0), (1.0 - smoothstep(0.0, 2.0, -d)) * 0.35);
		alpha = 0.94;
	} else if (kind < 7.5) {
		// explosive: hazard trim + pulsing core
		vec3 dark = mix(vec3(0.20, 0.04, 0.03), vec3(0.08, 0.01, 0.02), v);
		float band = smoothstep(px.y * 0.28, px.y * 0.28 + 1.0, abs(p.y) - px.y * 0.2 + 3.0);
		float stripes = step(0.5, fract((p.x + p.y) * 0.09));
		col = dark;
		col = mix(col, mix(vec3(0.9, 0.55, 0.05), vec3(0.1, 0.02, 0.0), stripes), band * 0.0 + (1.0 - smoothstep(0.0, 3.2, -d)) * 0.9);
		float pulse = 0.55 + 0.45 * sin(TIME * 6.0 + base.r * 12.0);
		float core = 1.0 - smoothstep(0.0, px.y * 0.36, length(p * vec2(0.55, 1.0)));
		col += mix(vec3(1.0, 0.25, 0.05), vec3(1.0, 0.95, 0.5), core) * core * (0.55 + 0.6 * pulse);
		col += vec3(1.0, 0.3, 0.1) * (1.0 - smoothstep(0.0, 8.0, length(p * vec2(0.4, 1.0)))) * 0.3 * pulse;
	} else {
		// gift: golden capsule with ribbon and sparkle star
		col = mix(vec3(1.0, 0.92, 0.55), vec3(0.85, 0.5, 0.12), v);
		float ribbon = 1.0 - smoothstep(px.y * 0.07, px.y * 0.07 + 1.2, abs(p.x));
		float ribbon2 = 1.0 - smoothstep(px.y * 0.09, px.y * 0.09 + 1.2, abs(p.y));
		col = mix(col, vec3(1.0, 0.3, 0.5) * (1.1 - 0.5 * v), max(ribbon, ribbon2) * 0.85);
		float st = 1.0 - smoothstep(0.0, 1.2, sd_star(p, px.y * (0.21 + 0.03 * sin(TIME * 5.0)) / 1.0) * 6.0);
		col = mix(col, vec3(1.0), st);
		col += vec3(1.0) * smoothstep(0.45, 0.0, v) * 0.18;
		col += vec3(1.0, 0.8, 0.3) * (1.0 - smoothstep(0.0, 2.2, -d)) * 0.4;
		col = mix(col, base, 0.12);
	}

	// damage: noise-vein cracks
	if (dmg > 0.5 && kind < 4.5) {
		float n = vnoise(p * 0.16 + vec2(base.r * 31.0, base.g * 17.0));
		float crack = 1.0 - smoothstep(0.0, 0.025 + 0.012 * dmg, abs(n - 0.5));
		col = mix(col, vec3(0.02, 0.02, 0.05), crack * min(0.35 + 0.22 * dmg, 0.9) * inner);
		col += vec3(1.0) * crack * 0.08;
	}
	// hit flash
	col = mix(col, vec3(1.0), flash * 0.2);
	COLOR = vec4(col, alpha * mask);
}
