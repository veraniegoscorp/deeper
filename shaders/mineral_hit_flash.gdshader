shader_type canvas_item;

uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 sprite_color = texture(TEXTURE, UV) * COLOR;
	sprite_color.rgb = mix(sprite_color.rgb, vec3(1.0), flash_amount);
	COLOR = sprite_color;
}
