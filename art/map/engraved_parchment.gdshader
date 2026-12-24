shader_type canvas_item;
// Carta oceánica y relieve continental grabado (Estilo 2 — Cómic oscuro / grabado).
// Compatible con GL Compatibility (PC, pantalla completa y móvil):
// - Integra la placa base de relieve continental (sin textos fijos) alineada 1:1 en espacio
//   de mundo con pan/zoom y get_map_bounds(), fundiendo suavemente sus bordes hacia el océano
//   procedural grabado para soportar expansiones territoriales fuera de 0..1.

uniform sampler2D relief_tex : filter_linear_mipmap, repeat_disable;
uniform float relief_enabled = 1.0;
uniform vec4 relief_screen_rect = vec4(0.0, 0.0, 720.0, 520.0);

uniform vec2 canvas_size = vec2(720.0, 520.0);
uniform vec2 bounds_offset = vec2(0.0, 0.0);
uniform vec2 bounds_scale = vec2(1.0, 1.0);
uniform vec2 cam_pan = vec2(0.0, 0.0);
uniform float cam_zoom = 1.0;

uniform vec4 ocean_deep : source_color = vec4(0.075, 0.105, 0.118, 1.0);
uniform vec4 ocean_mid : source_color = vec4(0.110, 0.148, 0.160, 1.0);
uniform vec4 edge_ink : source_color = vec4(0.040, 0.044, 0.048, 1.0);
uniform vec4 warm_parchment : source_color = vec4(0.145, 0.128, 0.106, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	vec2 safe_size = max(canvas_size, vec2(64.0));
	vec2 px = uv * safe_size;

	// Coordenadas de mundo reactivas a pan/zoom y get_map_bounds()
	float z = max(cam_zoom, 0.5);
	vec2 centered_uv = (uv - vec2(0.5)) / z + vec2(0.5) - (cam_pan / (safe_size * z));
	vec2 world_uv = bounds_offset + centered_uv * max(bounds_scale, vec2(0.25));
	vec2 world_px = (px - safe_size * 0.5 - cam_pan) / z + safe_size * 0.5;

	// 1. Océano grabado procedural infinito (base fuera de la placa de relieve)
	float swell_big = value_noise(world_uv * 4.2);
	float swell_mid = value_noise(world_uv * 11.5 + vec2(5.7, 3.1));
	float parchment_patina = value_noise(world_uv * 7.0 + vec2(13.2, 8.4));
	float grain = hash21(floor(px * 0.5)) * 2.0 - 1.0;

	vec3 col = mix(ocean_deep.rgb, ocean_mid.rgb, swell_big * 0.55 + swell_mid * 0.25);
	col = mix(col, warm_parchment.rgb, parchment_patina * 0.20);

	float wave_band = abs(fract((world_px.y + sin(world_px.x * 0.035) * 4.0) / 22.0) - 0.5);
	float wave_line = 1.0 - smoothstep(0.0, 0.045, wave_band);
	col = mix(col, ocean_mid.rgb * 1.18, wave_line * 0.075);

	// 2. Fusión de la placa de relieve continental grabada (alineada 1:1 al mundo)
	if (relief_enabled > 0.5) {
		vec2 r_pos = relief_screen_rect.xy;
		vec2 r_sz = max(relief_screen_rect.zw, vec2(1.0));
		vec2 r_uv = (px - r_pos) / r_sz;

		// Fundido suave en los 4 bordes oceánicos para eliminar cualquier costura
		float edge_x = smoothstep(0.0, 0.08, r_uv.x) * (1.0 - smoothstep(0.92, 1.0, r_uv.x));
		float edge_y = smoothstep(0.0, 0.08, r_uv.y) * (1.0 - smoothstep(0.92, 1.0, r_uv.y));
		float mask = clamp(edge_x * edge_y, 0.0, 1.0);

		if (mask > 0.001) {
			vec3 relief_rgb = texture(relief_tex, clamp(r_uv, vec2(0.001), vec2(0.999))).rgb;
			// Oscurecimiento sobrio Estilo 2 para que sellos, fronteras y rutas destaquen con nitidez
			relief_rgb *= 0.86;
			col = mix(col, relief_rgb, mask * 0.94);
		}
	}

	col += vec3(grain * 0.011);

	// 3. Viñeta de tinta oscura hacia los márgenes del lienzo
	vec2 v_pos = (uv - vec2(0.5)) * 2.0;
	float edge_dist = length(v_pos * vec2(0.95, 1.04));
	float vignette = smoothstep(0.46, 1.38, edge_dist);
	col = mix(col, edge_ink.rgb, vignette * 0.62);

	// 4. Tramado de grabado (cross-hatching) sutil en bordes
	float diag_a = abs(fract((px.x + px.y) / 14.0) - 0.5);
	float line_a = 1.0 - smoothstep(0.0, 0.070, diag_a);
	float diag_b = abs(fract((px.x - px.y) / 16.0) - 0.5);
	float line_b = 1.0 - smoothstep(0.0, 0.066, diag_b);

	float hatch = line_a * (0.025 + vignette * 0.13) + line_b * (vignette * 0.11);
	col = mix(col, vec3(0.020, 0.022, 0.024), clamp(hatch, 0.0, 0.30));

	COLOR = vec4(col, 1.0);
}
