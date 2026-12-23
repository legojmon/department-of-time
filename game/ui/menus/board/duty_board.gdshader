// A hardboard clipboard with a duty form on it, lit from the upper right like the street behind
// it: board with a worn, rounded edge, two carbon copies showing under the form, and the form
// itself, whose loose lower corner has lifted a little. Drawn by DutyBoard over a rectangle that
// is larger than the form by `margin_px` on every side; the form is always axis-aligned, so the
// text on it stays sharp.
shader_type canvas_item;

#include "res://ui/shaders/ui_noise.gdshaderinc"

uniform vec2 size_px = vec2(600.0, 520.0);
uniform float margin_px = 90.0;
// How far the board reaches past the form: left, top, right, bottom.
uniform vec4 board_reach = vec4(26.0, 46.0, 26.0, 30.0);
uniform vec3 paper_tone : source_color = vec3(0.885, 0.878, 0.835);
uniform vec3 copy_tone : source_color = vec3(0.70, 0.70, 0.675);
uniform vec3 board_tone : source_color = vec3(0.205, 0.192, 0.178);
// Offset of the board and the copies against the form, in pixels: they lie deeper.
uniform vec2 parallax = vec2(0.0);
uniform float band_px = 0.0;
uniform vec4 band_color : source_color = vec4(0.157, 0.376, 0.392, 1.0);
uniform float lift_px = 62.0;
uniform float seed = 0.0;

const vec2 LIT_FROM = vec2(0.72, -0.69);

float rect_shadow(vec2 p, vec2 box, float soft) {
	float d = ui_rect_sdf(p, box, 3.0);
	return 1.0 - smoothstep(-soft * 0.4, soft, d);
}

vec2 turned(vec2 p, vec2 about, float angle) {
	vec2 q = p - about;
	return vec2(q.x * cos(angle) + q.y * sin(angle), q.y * cos(angle) - q.x * sin(angle)) + about;
}

// Short curled strands, a few to the centimetre.
float strands(vec2 p, float cell) {
	vec2 at = floor(p / cell);
	float found = 0.0;
	for (int i = -1; i <= 1; i++) {
		for (int j = -1; j <= 1; j++) {
			vec2 c = at + vec2(float(i), float(j));
			float pick = ui_hash(c + vec2(17.0, 5.0));
			if (pick < 0.62) {
				continue;
			}
			vec2 middle = (c + vec2(ui_hash(c + 3.1), ui_hash(c + 7.7))) * cell;
			float turn = ui_hash(c + 11.3) * 3.1416;
			vec2 rel = p - middle;
			vec2 q = vec2(rel.x * cos(turn) + rel.y * sin(turn), rel.y * cos(turn) - rel.x * sin(turn));
			float reach = cell * (0.22 + 0.4 * ui_hash(c + 19.0));
			q.y += q.x * q.x / reach * (ui_hash(c + 23.0) - 0.5) * 1.6;
			float strand = (1.0 - smoothstep(0.25, 0.95, abs(q.y))) * (1.0 - smoothstep(reach * 0.7, reach, abs(q.x)));
			found += strand * (pick > 0.81 ? 1.0 : -0.8);
		}
	}
	return found;
}

vec3 sheet_surface(vec2 p, vec3 tone, float shift) {
	vec2 s = p + vec2(shift * 37.0, shift * 91.0);
	float tooth = ui_value_noise(s * 0.95) - 0.5;
	float cloud = ui_fbm(s * 0.021) - 0.5;
	float laid = ui_value_noise(vec2(s.x * 0.04, s.y * 0.9)) - 0.5;
	return tone * (1.0 + 0.034 * tooth + 0.050 * cloud + 0.014 * laid + 0.040 * strands(s, 27.0));
}

void fragment() {
	vec4 base = COLOR;
	vec2 full = size_px + vec2(2.0 * margin_px);
	vec2 p = UV * full - vec2(margin_px);
	float px = max(fwidth(p.x), 0.001);

	// The board.
	vec2 deep = p - parallax;
	vec2 board_size = size_px + board_reach.xy + board_reach.zw;
	vec2 b = deep + board_reach.xy;
	float board_d = ui_rect_sdf(b, board_size, 15.0);
	float board = 1.0 - smoothstep(-0.5 * px, 0.5 * px, board_d);
	// Its edge, seen on the two sides turned away from the light.
	float side_d = ui_rect_sdf(b - vec2(-2.0, 4.5), board_size, 15.0);
	float side = 1.0 - smoothstep(-0.5 * px, 0.5 * px, side_d);
	float cast = 0.52 * rect_shadow(b - vec2(-16.0, 24.0), board_size, 46.0);
	cast = max(cast, 0.62 * rect_shadow(b - vec2(-5.0, 9.0), board_size, 13.0));

	// Derivatives have to be taken outside the branches below.
	vec2 slope = vec2(dFdx(board_d), dFdy(board_d)) / px;
	float form_d = ui_rect_sdf(p, size_px, 1.0);
	vec2 form_slope = vec2(dFdx(form_d), dFdy(form_d));
	float form = 1.0 - smoothstep(-0.5 * px, 0.5 * px, form_d);
	vec3 col = vec3(0.0);
	float alpha = 0.0;
	// Most of the picture is the form; what lies under it is only worked out where it shows.
	if (form < 1.0) {
		vec2 g = deep * 0.5 + vec2(seed * 11.0);
		float fibre = ui_fbm(g * vec2(0.13, 0.10)) - 0.5;
		float pores = ui_value_noise(g * 1.7) - 0.5;
		float rub = ui_fbm(g * vec2(0.012, 0.016) + 4.0);
		vec3 board_col = board_tone * (1.0 + 0.30 * fibre + 0.20 * pores);
		board_col *= 0.80 + 0.40 * rub;
		vec2 across = b / board_size;
		board_col *= 0.72 + 0.62 * clamp(across.x * 0.55 + (1.0 - across.y) * 0.6, 0.0, 1.0);
		// Rounded edge: bright where it faces the light, handled bare in places.
		float rim = smoothstep(-4.0, -0.6, board_d);
		float facing = dot(slope, LIT_FROM);
		board_col *= 1.0 + rim * facing * 0.85;
		board_col += rim * smoothstep(0.45, 0.8, ui_fbm(g * 0.07 + 9.0)) * 0.05;
		col = mix(board_tone * 0.34, board_col, board);
		alpha = max(side, board);

		// Copies under the form, never quite square to it.
		vec2 middle = size_px * vec2(0.5, 0.0);
		for (int k = 2; k >= 1; k--) {
			float turn = k == 2 ? 0.0052 : -0.0034;
			vec2 q = turned(p - parallax * 0.4 * float(k), middle, turn) - vec2(k == 2 ? 1.5 : -1.0, float(k) * 2.4);
			float d = ui_rect_sdf(q, size_px, 1.5);
			float under = rect_shadow(q - vec2(-2.5, 3.5), size_px, 7.0) * 0.5;
			col *= 1.0 - under * board;
			float on = 1.0 - smoothstep(-0.5 * px, 0.5 * px, d);
			vec3 copy = sheet_surface(q, copy_tone * (k == 2 ? 0.86 : 1.0), seed + float(k));
			col = mix(col, copy, on);
			alpha = max(alpha, on);
		}
	}

	// The form. Its lower left corner has lifted: a soft shadow under it, a lit roll above it.
	float corner = (p.x + (size_px.y - p.y)) / 1.4142;
	float raised = 1.0 - smoothstep(0.0, lift_px * 1.7, corner);
	vec2 thrown = vec2(-2.0, 2.5) + vec2(-7.0, 9.0) * raised;
	float contact = rect_shadow(p - thrown, size_px, 4.0 + 13.0 * raised) * (0.62 - 0.16 * raised);
	col *= 1.0 - contact * (1.0 - form);
	vec3 page = vec3(0.0);
	if (form > 0.0) {
		page = sheet_surface(p, paper_tone, seed);
		if (band_px > 0.0) {
			float band = 1.0 - smoothstep(band_px - 0.5, band_px + 0.5, p.y);
			page = mix(page, band_color.rgb * (page / paper_tone), band);
		}
		// Light falls off away from the street; the clip shades the head of the page.
		vec2 at = p / size_px;
		float light = 0.845 + 0.105 * at.x + 0.10 * (1.0 - at.y);
		light *= 1.0 - 0.085 * smoothstep(0.62, 1.0, 1.0 - at.x) * at.y;
		float bend = corner / lift_px;
		light *= 1.0 + 0.055 * exp(-pow((bend - 0.55) * 2.6, 2.0)) - 0.09 * exp(-pow((bend - 1.45) * 2.0, 2.0));
		// Slack in a page held only at the top.
		light *= 1.0 + 0.012 * sin(at.y * 7.0 + at.x * 1.6 + seed) * smoothstep(0.1, 0.5, at.y);
		page *= light;
		page *= 1.0 - 0.10 * (1.0 - smoothstep(0.0, 9.0, -form_d)) * (0.4 + 0.9 * ui_value_noise(p * 0.07 + seed));
		page += (1.0 - smoothstep(0.4, 1.5, -form_d)) * 0.05 * step(0.0, dot(form_slope, LIT_FROM));
	}
	col = mix(col, page, form);
	alpha = max(alpha, form);

	col += (ui_hash(FRAGCOORD.xy) - 0.5) / 255.0;
	COLOR = vec4(mix(vec3(0.004, 0.006, 0.008), col, alpha), mix(cast, 1.0, alpha)) * base;
}
