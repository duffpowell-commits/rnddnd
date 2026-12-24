shader_type spatial;
// The soft bloom round a lamp or a candle: one sprite that always faces you. No screen effect.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 tone : source_color = vec3(1.0, 0.66, 0.34);
uniform float power = 0.4;
void vertex() { MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]); }
void fragment() { float r = length(UV * 2.0 - 1.0); float g = max(1.0 - r, 0.0); ALBEDO = tone * (g * g * 0.55 + pow(g, 6.0) * 1.2) * power; }
