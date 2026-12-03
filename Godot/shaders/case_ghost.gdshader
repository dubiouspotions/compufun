// A see-through ghost of a part in an open case (OpenCase): it shows through the pieces that lie on its
// place, but not through the case's walls, as it draws only where the line to the camera leaves the
// case through its open side.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, blend_mix, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0, 1.0, 1.0, 0.25);
/** From world space to the case's own space, where the open side faces +Y. */
uniform mat4 world_to_case;
/** The inside of the case in its own space: x and z between the walls' inner faces, y up to their rim. */
uniform vec3 inside_min;
uniform vec3 inside_max;
/** Off: the ghost shows through the walls too. */
uniform bool behind_walls = true;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (behind_walls) {
		vec3 at = (world_to_case * vec4(world_position, 1.0)).xyz;
		vec3 eye = (world_to_case * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
		if (at.y < inside_max.y) {
			vec2 rim = eye.y > inside_max.y ? mix(at.xz, eye.xz, (inside_max.y - at.y) / (eye.y - at.y)) : vec2(1e9);
			if (any(lessThan(rim, inside_min.xz)) || any(greaterThan(rim, inside_max.xz))) {
				discard;
			}
		}
	}
	ALBEDO = color.rgb;
	ALPHA = color.a;
}
