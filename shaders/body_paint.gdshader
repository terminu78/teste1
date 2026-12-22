shader_type canvas_item;
// A tinta balança onde há "física" pintada, menos onde há "dureza".
uniform sampler2D props : filter_linear;
uniform vec2 jiggle = vec2(0.0);

void fragment() {
	vec4 p = texture(props, UV);
	float soft = p.r * (1.0 - p.g);
	COLOR = texture(TEXTURE, UV - jiggle * soft);
}
