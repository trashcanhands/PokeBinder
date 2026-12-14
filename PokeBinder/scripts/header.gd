extends Control

var busy := false
var compact := false
var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(0, 84 if compact else 112)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var hinge_y := h * 0.6
	var step_x: float = maxf(w * 0.42, 300.0) if compact else minf(w * 0.42, 540.0)
	var line := PackedVector2Array([
		Vector2(0, h - 3),
		Vector2(step_x, h - 3),
		Vector2(step_x + 48, hinge_y),
		Vector2(w, hinge_y),
	])
	draw_polyline(line, Color("#7a1010"), 5.0, true)

	var k: float = 0.72 if compact else 1.0
	var lens := Vector2(58, 54) * k
	draw_circle(lens, 47 * k, Color("#7a1010"))
	draw_circle(lens, 44 * k, Color("#f4f4f4"))
	draw_circle(lens, 38 * k, Color("#2a2a2a"))
	var blue := Color("#1976d2")
	if busy:
		blue = blue.lerp(Color("#9fd8ff"), absf(sin(_t * 6.0)))
	draw_circle(lens, 33 * k, blue)
	draw_circle(lens + Vector2(-11, -11) * k, 9 * k, Color(1, 1, 1, 0.75))

	var lights := [Color("#e53935"), Color("#fdd835"), Color("#43a047")]
	for i in 3:
		var p := Vector2(130 + i * 30, 20) * k
		var col: Color = lights[i]
		if busy and i == 0 and fmod(_t, 0.5) > 0.25:
			col = col.lightened(0.55)
		if not busy and i == 2:
			col = col.lightened(0.2)
		draw_circle(p, 11 * k, Color("#2a2a2a"))
		draw_circle(p, 8 * k, col)

	for i in 4:
		var x := w - 26 * k - i * 16 * k
		draw_line(Vector2(x, 16 * k), Vector2(x, 46 * k), Color("#7a1010"), 5.0 * k)

	var font := get_theme_default_font()
	draw_string(font, Vector2(124, 74) * k, "SILAS'S POKéDEX", HORIZONTAL_ALIGNMENT_LEFT, -1, int(34 * k), Color.WHITE)
	draw_string(font, Vector2(127, 100) * k, "CARD BINDER", HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * k), Color("#ffd6d6"))
