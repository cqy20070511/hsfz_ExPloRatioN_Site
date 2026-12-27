shader_type canvas_item;

uniform vec2 u_uv_center = vec2(0.5, 0.5);
uniform float u_uv_half_span = 0.123;

void fragment() {
	vec2 rel = UV - vec2(0.5);
	float dist = length(rel);
	float mask = smoothstep(0.5, 0.488, dist);
	vec2 map_uv = u_uv_center + rel * (2.0 * u_uv_half_span);
	vec4 col = texture(TEXTURE, map_uv);
	COLOR = vec4(col.rgb, col.a * mask);
}
