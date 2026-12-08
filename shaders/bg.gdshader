shader_type canvas_item;
// Animated procedural backgrounds for the ten sectors (cheap: no texture lookups).
uniform vec4 c_top : source_color;
uniform vec4 c_bot : source_color;
uniform vec4 a1 : source_color;
uniform vec4 a2 : source_color;
uniform int style = 0;
uniform float t = 0.0;
uniform vec2 res = vec2(1080.0, 1920.0);
uniform float energy = 1.0;

float hash11(float p) { return fract(sin(p * 127.1) * 43758.5453); }
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}
// drifting soft particles on a jittered grid
float particles(vec2 uv, float scale, float speed, float size, vec2 dir) {
	vec2 g = uv * scale + dir * t * speed;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	float h = hash21(id);
	vec2 off = vec2(hash21(id + 3.1), hash21(id + 7.7)) - 0.5;
	float d = length(f - off * 0.6);
	float tw = 0.5 + 0.5 * sin(t * (1.0 + h * 3.0) + h * 40.0);
	return smoothstep(size, 0.0, d) * tw * step(0.55, h);
}

void fragment() {
	vec2 uv = UV;
	float asp = res.x / res.y;
	vec2 q = vec2((uv.x - 0.5) * asp, uv.y - 0.5);
	vec3 col = mix(c_top.rgb, c_bot.rgb, smoothstep(0.0, 1.0, uv.y));
	float e = energy;
	if (style == 0) {
		// aurora ribbons
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float y = 0.28 + fi * 0.14 + 0.07 * sin(q.x * (2.2 + fi) + t * (0.25 + 0.08 * fi) + fi * 2.0);
			float w = exp(-pow((uv.y - y) * (7.0 - fi), 2.0));
			col += mix(a1.rgb, a2.rgb, fi * 0.5) * w * (0.22 + 0.1 * sin(t * 0.4 + fi)) * e;
		}
		col += vec3(1.0) * particles(uv * vec2(asp, 1.0), 14.0, 0.02, 0.07, vec2(0.0, 1.0)) * 0.6;
	} else if (style == 1) {
		// rising embers + heat glow
		col += a1.rgb * exp(-pow((1.0 - uv.y) * 2.6, 2.0)) * 0.35 * e;
		float em = particles(uv * vec2(asp, 1.0), 10.0, 0.5, 0.12, vec2(0.0, 1.0));
		em += particles(uv * vec2(asp, 1.0), 18.0, 0.8, 0.1, vec2(0.0, 1.0)) * 0.7;
		col += mix(a1.rgb, a2.rgb, hash21(floor(uv * 10.0))) * em * 0.9;
		col += a1.rgb * vnoise(q * 4.0 + vec2(0.0, -t * 0.4)) * 0.07;
	} else if (style == 2) {
		// glasshouse: drifting light shafts and spores
		float shaft = smoothstep(0.55, 0.0, abs(sin((q.x + q.y * 0.4) * 5.0 + t * 0.15)));
		col += a1.rgb * shaft * 0.06 * e;
		col += a2.rgb * particles(uv * vec2(asp, 1.0), 12.0, 0.1, 0.1, vec2(0.3, 1.0)) * 0.7;
		col += a1.rgb * particles(uv * vec2(asp, 1.0), 20.0, 0.06, 0.08, vec2(-0.2, 1.0)) * 0.5;
	} else if (style == 3) {
		// deep ocean: caustics + bubbles
		float c1 = vnoise(q * 6.0 + vec2(t * 0.15, t * 0.1));
		float c2 = vnoise(q * 9.0 - vec2(t * 0.12, -t * 0.09));
		float caustic = smoothstep(0.6, 0.0, abs(c1 - c2)) * (1.0 - uv.y);
		col += a2.rgb * caustic * 0.18 * e;
		col += a1.rgb * particles(uv * vec2(asp, 1.0), 9.0, 0.25, 0.14, vec2(0.0, 1.0)) * 0.55;
	} else if (style == 4) {
		// chrome dunes: sun + dune bands
		float sun = exp(-length(q - vec2(0.15, -0.2)) * 5.0);
		col += a1.rgb * sun * 0.5 * e;
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float y = 0.62 + fi * 0.1 + 0.03 * sin(q.x * (3.0 + fi) + fi * 1.7 + t * 0.05);
			float m = smoothstep(y, y + 0.004, uv.y);
			col = mix(col, mix(c_bot.rgb * (0.55 - fi * 0.1), a2.rgb * 0.25, fi * 0.2), m);
		}
		col += a1.rgb * particles(uv * vec2(asp, 1.0), 16.0, 0.3, 0.06, vec2(1.0, 0.1)) * 0.35;
	} else if (style == 5) {
		// frost cathedral: falling snow + vertical arches
		float arch = smoothstep(0.02, 0.0, abs(fract(q.x * 3.0) - 0.5) - 0.46);
		col += a2.rgb * arch * 0.1 * (1.0 - uv.y);
		col += vec3(1.0) * particles(uv * vec2(asp, 1.0), 12.0, 0.18, 0.1, vec2(0.15, -1.0)) * 0.8;
		col += vec3(1.0) * particles(uv * vec2(asp, 1.0), 24.0, 0.28, 0.08, vec2(0.25, -1.0)) * 0.5;
	} else if (style == 6) {
		// void circuit: neon grid with data pulses
		vec2 g = uv * vec2(asp, 1.0) * 14.0;
		vec2 gf = abs(fract(g) - 0.5);
		float line = smoothstep(0.04, 0.0, min(gf.x, gf.y) - 0.46) * 0.5;
		float pulse = smoothstep(0.1, 0.0, abs(fract(g.y * 0.07 - t * 0.2 + hash21(floor(g.xx)) ) - 0.5) - 0.4);
		col += a1.rgb * line * 0.18 * e;
		col += a2.rgb * line * pulse * 0.45 * e;
		col += a1.rgb * exp(-length(q) * 2.0) * 0.08;
	} else if (style == 7) {
		// storm: churning clouds + lightning flashes
		float cl = vnoise(q * 3.0 + vec2(t * 0.1, 0.0)) * 0.6 + vnoise(q * 7.0 - vec2(t * 0.16, 0.0)) * 0.4;
		col += vec3(cl) * 0.12 * a2.rgb * e;
		float fl = pow(max(0.0, sin(t * 0.7) * sin(t * 1.3 + 1.0)), 24.0);
		col += a1.rgb * fl * 0.25 * smoothstep(0.7, 0.0, uv.y);
		col += a1.rgb * particles(uv * vec2(asp, 1.0), 10.0, 1.2, 0.05, vec2(-0.3, -1.0)) * 0.3;
	} else if (style == 8) {
		// ember orchard: drifting petals + warm haze
		col += a2.rgb * exp(-pow((uv.y - 0.85) * 3.0, 2.0)) * 0.2;
		float pt = particles(uv * vec2(asp, 1.0), 9.0, 0.22, 0.13, vec2(-0.5, -0.7));
		pt += particles(uv * vec2(asp, 1.0), 15.0, 0.34, 0.1, vec2(-0.6, -0.8)) * 0.8;
		col += mix(a1.rgb, a2.rgb, hash21(floor(uv * 9.0))) * pt * 0.85;
	} else {
		// zenith core: expanding rings + starfield
		float r = length(q);
		float ring = smoothstep(0.03, 0.0, abs(fract(r * 3.0 - t * 0.1) - 0.5) - 0.46);
		col += mix(a1.rgb, a2.rgb, fract(r * 2.0)) * ring * 0.14 * e;
		col += vec3(1.0) * particles(uv * vec2(asp, 1.0), 16.0, 0.02, 0.06, vec2(0.0, 1.0)) * 0.8;
		col += a2.rgb * exp(-r * 3.0) * 0.14;
	}
	// vignette
	col *= 1.0 - 0.45 * smoothstep(0.35, 1.0, length(q * vec2(1.0, 0.8)));
	COLOR = vec4(col, 1.0);
}
