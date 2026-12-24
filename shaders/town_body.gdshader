shader_type spatial;
// The town look (Duff's locked art, Dec 21 2026): soft painted surfaces. Wrapped light with a warm edge,
// a sky-and-ground fill of its own (so scene ambient is off), fake reflections on metal only, no outlines.
// The moving version: for bodies on a skeleton. Normals ride on the bent surface. `flash` is the blink when a blow lands.
render_mode ambient_light_disabled;
uniform sampler2D t_col : source_color, filter_linear_mipmap;
uniform sampler2D t_orm : filter_linear_mipmap;
uniform sampler2D t_nrm : filter_linear_mipmap;
uniform vec3 sky : source_color = vec3(0.30, 0.42, 0.48);
uniform vec3 ground : source_color = vec3(0.20, 0.22, 0.18);
uniform float hemi = 0.22;
uniform vec3 rimc : source_color = vec3(0.62, 0.80, 0.86);
uniform float rim = 0.55;
instance uniform float flash = 0.0;
uniform float wrap = 0.28;
uniform vec3 term : source_color = vec3(1.0, 0.45, 0.30);
uniform float emit = 2.2;
uniform float refl = 0.9;

void fragment() {
	vec4 c = texture(t_col, UV);
	vec3 o = texture(t_orm, UV).rgb;
	vec3 nt = texture(t_nrm, UV).xyz * 2.0 - 1.0;
	NORMAL = normalize(TANGENT * nt.x + BINORMAL * nt.y + NORMAL * nt.z);
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ao = o.r;
	float nv = max(dot(NORMAL, VIEW), 0.0);
	vec3 h = mix(ground, sky, nw.y * 0.5 + 0.5);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	vec3 env = mix(ground * 0.7, sky * 1.2, smoothstep(-0.25, 0.35, r.y)) + vec3(1.0, 0.93, 0.8) * pow(max(dot(r, normalize(vec3(-0.35, 0.75, 0.55))), 0.0), mix(3.0, 26.0, 1.0 - o.g)) * 1.3;
	ALBEDO = c.rgb;
	ROUGHNESS = o.g;
	METALLIC = o.b;
	SPECULAR = 0.4;
	EMISSION = c.rgb * h * hemi * mix(0.35, 1.0, ao) * (1.0 - o.b * 0.6) + c.rgb * env * o.b * refl * ao * min(1.0, hemi * 2.4)
		+ rimc * rim * pow(1.0 - nv, 3.2) * (0.35 + 0.65 * clamp(nw.y * 0.5 + 0.6, 0.0, 1.0)) * ao * (0.25 + c.rgb) + c.rgb * c.a * emit
		+ vec3(1.0, 0.62, 0.34) * flash;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float d = clamp((nl + wrap) / (1.0 + wrap), 0.0, 1.0);
	d *= d * (3.0 - 2.0 * d) * 0.35 + 0.65;
	vec3 t = mix(vec3(1.0), term, smoothstep(0.45, 0.0, d) * 0.55);
	float sp = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), mix(160.0, 10.0, ROUGHNESS)) * mix(0.9, 0.0, clamp(ROUGHNESS * 1.15, 0.0, 1.0)) * step(0.0, nl);
	DIFFUSE_LIGHT += d * t * (1.0 - METALLIC * 0.45) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += sp * mix(vec3(1.0), ALBEDO * 2.2, METALLIC) * (1.0 + METALLIC * 1.6) * ATTENUATION * LIGHT_COLOR / PI;
}
