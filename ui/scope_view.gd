class_name ScopeView
extends ColorRect
## The view through a scope: the tube around the lens, the shadow of an eye that is not
## exactly behind it, and the reticle. The black behind the tube is PlayerCamera's mask.

## Radius of the lens, compared to the shorter side of the screen.
const LENS: float = 0.46
const TUBE_SHADER: String = """
shader_type canvas_item;
uniform vec2 view = vec2(1280.0, 720.0);
uniform vec2 shift = vec2(0.0);
uniform float lens = 0.46;
void fragment() {
	float radius = min(view.x, view.y) * lens;
	vec2 at = (UV - 0.5) * view / radius;
	float away = length(at);
	float pixel = 1.5 / radius;
	float tube = smoothstep(1.0 - pixel, 1.0, away);
	// Light falls off softly towards the rim, and much more on the side the eye drifts to.
	float shade = smoothstep(0.86, 1.03, away) * 0.55;
	shade = max(shade, smoothstep(0.88, 1.12, length(at - shift)));
	// The eyepiece: a worn edge, a dark inner wall, and rubber that is out of focus.
	float light = 0.5 - 0.5 * at.y / max(away, 0.001) - 0.25 * at.x / max(away, 0.001);
	float edge = smoothstep(1.0, 1.008, away) * (1.0 - smoothstep(1.012, 1.03, away));
	float rubber = smoothstep(1.03, 1.10, away) * (1.0 - smoothstep(1.10, 1.42, away));
	vec3 metal = vec3(0.004) + vec3(0.17, 0.175, 0.18) * edge * (0.25 + light)
			+ vec3(0.040, 0.041, 0.044) * rubber * (0.3 + light);
	COLOR = vec4(metal * tube, max(tube, shade));
}
"""
const FOUR_WAYS: Array[Vector2] = [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]

var _controller: LocalController


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var tube: ShaderMaterial = ShaderMaterial.new()
	tube.shader = Shader.new()
	tube.shader.code = TUBE_SHADER
	tube.set_shader_parameter("lens", LENS)
	material = tube
	var reticle: Control = Control.new()
	reticle.mouse_filter = MOUSE_FILTER_IGNORE
	reticle.draw.connect(_draw_reticle.bind(reticle))
	add_child(reticle)
	reticle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	resized.connect(_fit)
	visibility_changed.connect(func() -> void: FrameGuard.through_lens = is_visible_in_tree())
	hide()
	_fit()


func _exit_tree() -> void:
	FrameGuard.through_lens = false


## Called every frame, after the camera has moved.
func show_view(controller: LocalController) -> void:
	_controller = controller
	visible = controller.camera.is_through_scope() and controller.fighter.alive
	if visible:
		(material as ShaderMaterial).set_shader_parameter("shift", controller.camera.lens_shift())
		(get_child(0) as Control).queue_redraw()


func _fit() -> void:
	(material as ShaderMaterial).set_shader_parameter("view", size)


## The 2x scope has a red dot in a ring, the 4x scope an arrow, the sniper fine hairs with
## marks. The shot goes to the middle: the dot, the tip of the arrow, the crossing.
func _draw_reticle(on: Control) -> void:
	if _controller == null:
		return
	var weapons: WeaponState = _controller.weapons
	var middle: Vector2 = size / 2.0
	var lens: float = minf(size.x, size.y) * LENS
	if Weapon.of(weapons.current()).optic:
		_draw_hairs(on, middle, lens)
	elif weapons.scope_item() == Item.SCOPE_2X:
		on.draw_arc(middle, lens * 0.15, 0.0, TAU, 64, UiTheme.RETICLE_LIT, 1.8, true)
		for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
			on.draw_line(middle + way * lens * 0.15, middle + way * lens * 0.2, UiTheme.RETICLE_LIT, 1.8, true)
		on.draw_circle(middle, 2.4, UiTheme.RETICLE_LIT, true, -1.0, true)
	else:
		_draw_arrow(on, middle, lens)
	if _controller.breath < 1.0: # How much breath is left.
		var from: Vector2 = middle + Vector2(-60.0, lens * 0.78)
		on.draw_line(from, from + Vector2.RIGHT * 120.0, Color(0.0, 0.0, 0.0, 0.5), 6.0)
		on.draw_line(from, from + Vector2.RIGHT * 120.0 * _controller.breath,
				UiTheme.ACCENT if _controller.holding_breath else UiTheme.MUTED, 4.0)


## Thin near the middle, so that they never hide a far head.
func _draw_hairs(on: Control, middle: Vector2, lens: float) -> void:
	for way: Vector2 in FOUR_WAYS:
		on.draw_line(middle + way * 5.0, middle + way * lens * 0.6, UiTheme.RETICLE, 1.4, true)
		on.draw_line(middle + way * lens * 0.6, middle + way * lens, UiTheme.RETICLE, 5.0, true)
		for mark: int in range(1, 5):
			on.draw_circle(middle + way * lens * 0.12 * mark, 2.2, UiTheme.RETICLE, true, -1.0, true)
	on.draw_circle(middle, 1.5, UiTheme.RETICLE_LIT, true, -1.0, true)


func _draw_arrow(on: Control, middle: Vector2, lens: float) -> void:
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		on.draw_line(middle + way * lens * 0.32, middle + way * lens, UiTheme.RETICLE, 2.2, true)
	for mark: int in range(1, 4):
		var at: Vector2 = middle + Vector2.DOWN * lens * (0.32 + 0.1 * mark)
		var half: Vector2 = Vector2.RIGHT * lens * (0.055 - 0.012 * mark)
		on.draw_line(at - half, at + half, UiTheme.RETICLE, 1.8, true)
	# A shape and not a line, because the corner of a thick line would be above the point.
	for side: float in [-1.0, 1.0]:
		var leg: PackedVector2Array = [middle, middle + Vector2(side * 15.0, 20.0),
				middle + Vector2(side * 15.0, 25.5), middle + Vector2(0.0, 5.5)]
		on.draw_colored_polygon(leg, UiTheme.RETICLE_LIT)
		on.draw_polyline(leg, UiTheme.RETICLE_LIT, 0.8, true)
