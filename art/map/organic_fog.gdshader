shader_type canvas_item;

// Niebla de guerra orgánica y procedural para Zora (Ashbind · Estilo 2, OpenGL 3.3).
// Usa distancia suave entre regiones descubiertas vs no descubiertas modulada por ruido FBM
// para generar bordes difuminados de bruma/humo sin cortes poligonales duros.

uniform vec2 canvas_size = vec2(960.0, 540.0);
uniform float cam_zoom = 1.0;
uniform vec2 cam_pan = vec2(0.0, 0.0);
uniform int disc_count = 0;
uniform int undisc_count = 0;
uniform vec4 disc_nodes[80];   // xy = pos en pantalla (px), z = radio de despeje (px)
uniform vec4 undisc_nodes[80]; // xy = pos en pantalla (px), z = radio de cobertura (px)

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.52;
	for (int i = 0; i < 4; i++) {
		v += amp * vnoise(p);
		p = p * 2.03 + vec2(17.1, 31.7);
		amp *= 0.5;
	}
	return v;
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / max(0.001, k), 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

void fragment() {
	if (undisc_count <= 0) {
		COLOR = vec4(0.0);
	} else {
		vec2 px = UV * canvas_size;
		// Coordenadas estables al hacer pan/zoom para que las volutas de niebla acompañen al mapa
		float z_clamp = clamp(cam_zoom, 0.85, 2.2);
		vec2 world_noise_uv = ((px - canvas_size * 0.5 - cam_pan) / max(0.35, cam_zoom)) * 0.0095;
		float n1 = fbm(world_noise_uv);
		float n2 = fbm(world_noise_uv * 2.15 + vec2(4.3, -2.7));
		float n3 = fbm(world_noise_uv * 4.2 + vec2(-6.1, 3.4));
		float mist_warp = (n1 - 0.5) * 34.0 * z_clamp + (n2 - 0.5) * 14.0 * z_clamp;
		float blend_k = 36.0 * z_clamp;

		float d_disc = 99999.0;
		for (int i = 0; i < 80; i++) {
			if (i >= disc_count) {
				break;
			}
			float r = max(12.0, disc_nodes[i].z);
			float d = length(px - disc_nodes[i].xy) - r;
			d_disc = (i == 0) ? d : smin(d_disc, d, blend_k * 0.72);
		}

		float d_undisc = 99999.0;
		float d_undisc_min = 99999.0;
		for (int j = 0; j < 80; j++) {
			if (j >= undisc_count) {
				break;
			}
			float r = max(16.0, undisc_nodes[j].z);
			float d = length(px - undisc_nodes[j].xy) - r;
			d_undisc_min = min(d_undisc_min, d);
			d_undisc = (j == 0) ? d : smin(d_undisc, d, blend_k);
		}

		// Cobertura orgánica continua alrededor de las regiones sin descubrir (sin recortes ni bolitas)
		float feather_outer = 34.0 * z_clamp;
		float inside_undisc = 1.0 - smoothstep(-feather_outer * 0.45, feather_outer, d_undisc + mist_warp);

		// Transición suave entre frontera descubierta y no descubierta (borde difuminado orgánico)
		float frontier_feather = 26.0 * z_clamp;
		float undisc_wins = smoothstep(-frontier_feather, frontier_feather, (d_disc - d_undisc) + mist_warp * 0.9);

		float fog_mask = clamp(inside_undisc * undisc_wins, 0.0, 1.0);
		// Reasegurar opacidad total en el núcleo de regiones no descubiertas para no filtrar detalle
		float core_lock = 1.0 - smoothstep(-8.0, 16.0, d_undisc_min);
		fog_mask = max(fog_mask, core_lock * smoothstep(-10.0, 14.0, d_disc - d_undisc_min));

		// Paleta de bruma oscura grabada (tinta carbón + volutas ceniza/pizarra, sin bordes duros)
		vec3 col_deep = vec3(0.036, 0.040, 0.050);
		vec3 col_wisp = vec3(0.135, 0.142, 0.162);
		vec3 col_edge = vec3(0.21, 0.195, 0.175);
		float cloud_mix = clamp(n1 * 0.55 + n2 * 0.30 + n3 * 0.15, 0.0, 1.0);
		vec3 fog_rgb = mix(col_deep, col_wisp, smoothstep(0.24, 0.80, cloud_mix));
		// Halo sutil de bruma cálida justo en el borde difuminado de transición
		float rim = fog_mask * (1.0 - fog_mask) * 4.0;
		fog_rgb = mix(fog_rgb, col_edge, rim * 0.48);

		float alpha = fog_mask * 0.975;
		COLOR = vec4(fog_rgb, alpha);
	}
}
