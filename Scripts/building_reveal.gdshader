shader_type spatial;

// Material temporal usado mientras el edificio "se construye":
// todo lo que quede por encima de cut_world_y no se dibuja.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_col : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool use_texture = true;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float cut_world_y = 1000000.0;

varying float world_y;


void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz.y;
}


void fragment() {
	if (world_y > cut_world_y) {
		discard;
	}

	vec4 color = albedo_col;
	if (use_texture) {
		color *= texture(albedo_tex, UV);
	}

	ALBEDO = color.rgb;
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
}
