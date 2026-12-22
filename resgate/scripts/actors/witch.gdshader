shader_type canvas_item;
// Dá vida a um desenho parado: rabo, ponta do chapéu e respiração. Medidas em pixels da textura.
uniform vec2 tail = vec2(105.0, 330.0); // base do rabo
uniform float tail_edge = 92.0; // o rabo fica à esquerda daqui
uniform float mood = 1.0; // agitação

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

vec2 swing(vec2 p, vec2 at, float a) {
	vec2 d = p - at;
	return at + vec2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a));
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 p = UV * size;
	float w = smoothstep(tail_edge, tail_edge - 60.0, p.x) * smoothstep(170.0, 200.0, p.y) * smoothstep(380.0, 350.0, p.y);
	p = swing(p, tail, w * (0.09 * sin(TIME * 2.6 * mood) + 0.05 * sin(TIME * 4.3 * mood + p.y * 0.02)));
	float h = smoothstep(105.0, 45.0, p.x) * smoothstep(90.0, 70.0, p.y);
	p = swing(p, vec2(110.0, 60.0), h * 0.12 * sin(TIME * 2.1 + 1.0));
	p.y += 2.2 * sin(TIME * 2.2 * mood) * (1.0 - smoothstep(180.0, 330.0, p.y)); // respira
	COLOR = texture(TEXTURE, p / size) * tint;
}
