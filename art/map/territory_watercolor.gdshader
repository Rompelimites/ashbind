shader_type canvas_item;
// Fusión tipo acuarela / tinta grabada para territorios poligonales de Mundus Cinerum.
// Compatible con GL Compatibility (PC, pantalla completa y móvil):
// - Muestrea directamente mundus_cinerum_relief.jpg en las mismas coordenadas locales que
//   engraved_parchment.gdshader para preservar luminancia, sombras y líneas de tinta carbón.
// - UV.x < 0.5: tinte de acuarela / Soft-Light (franja interior pegada a frontera).
// - UV.x >= 0.5: iluminación reactiva de parcela (selección, hover, atacable o disputa)
//   conservando intactas las líneas de tinta del relieve.
// - UV.y >= 0.5: territorio dinámico fuera de 0..1 (masa continental opaca grabada).

uniform sampler2D relief_tex : filter_linear_mipmap, repeat_disable;
uniform float relief_enabled = 1.0;
uniform vec4 relief_screen_rect = vec4(0.0, 0.0, 720.0, 520.0);

varying vec2 v_local_pos;

float soft_light_ch(float b, float s) {
	return (s < 0.5)
		? (b - (1.0 - 2.0 * s) * b * (1.0 - b))
		: (b + (2.0 * s - 1.0) * (sqrt(max(b, 0.0001)) - b));
}

vec3 blend_soft_light(vec3 base, vec3 blend) {
	return vec3(
		soft_light_ch(base.r, blend.r),
		soft_light_ch(base.g, blend.g),
		soft_light_ch(base.b, blend.b)
	);
}

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	vec4 vcol = COLOR;
	float strength = clamp(vcol.a, 0.0, 1.0);
	if (strength <= 0.002) {
		discard;
	}

	// Territorios dinámicos añadidos fuera de [0..1]: relleno sólido grabado
	if (UV.y >= 0.5 || relief_enabled < 0.5) {
		COLOR = vec4(vcol.rgb, strength);
	} else {
		vec2 r_pos = relief_screen_rect.xy;
		vec2 r_sz = max(relief_screen_rect.zw, vec2(1.0));
		vec2 r_uv = (v_local_pos - r_pos) / r_sz;

		// Mismo oscurecimiento base (0.86) que engraved_parchment.gdshader para continuidad exacta
		vec3 base = texture(relief_tex, clamp(r_uv, vec2(0.001), vec2(0.999))).rgb * 0.86;
		float luma = dot(base, vec3(0.299, 0.587, 0.114));

		// Máscara de preservación de tinta: mantiene trazos carbón y sombras profundas intactas
		float ink_keep = smoothstep(0.045, 0.21, luma);

		vec3 pigment = vcol.rgb;
		vec3 result;
		if (UV.x >= 0.5) {
			// Iluminación reactiva (selección / hover / atacable / disputa) conservando relieve y tinta
			vec3 lifted = mix(base * 1.18 + pigment * 0.28, blend_soft_light(base * 1.25, pigment), 0.55);
			// Las líneas de tinta permanecen nítidas incluso cuando la parcela se ilumina
			result = mix(base, lifted, ink_keep);
			COLOR = vec4(result, clamp(strength * (0.28 + 0.72 * ink_keep), 0.0, 0.92));
		} else {
			// Fusión acuarela/tinta grabada: multiplica sombras + Soft-Light en medios tonos
			vec3 stain_mul = base * mix(vec3(1.0), pigment * 1.55 + vec3(0.14), 0.72);
			vec3 stain_soft = blend_soft_light(base, mix(vec3(0.5), pigment, 0.92));
			vec3 watercolor = mix(stain_mul, stain_soft, 0.58);
			// Sutil refuerzo de croma sin lavar jamás el contraste del relieve
			result = mix(base, watercolor, ink_keep);
			COLOR = vec4(result, clamp(strength * (0.22 + 0.78 * ink_keep), 0.0, 0.90));
		}
	}
}
