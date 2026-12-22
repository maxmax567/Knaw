extends Control

var series: Array[Dictionary] = []

func set_series(first_name: String, first_data: Dictionary, second_name: String, second_data: Dictionary) -> void:
	series = [
		{"name": first_name, "data": first_data, "color": Color(0.15, 0.78, 1.0)},
		{"name": second_name, "data": second_data, "color": Color(1.0, 0.58, 0.16)},
	]
	queue_redraw()

func damage_at(data: Dictionary, distance: float) -> float:
	var damage := float(data.get("damage", 0.0))
	var minimum := float(data.get("damage_min", damage))
	var start := float(data.get("falloff_start", 0.0))
	var finish := maxf(start + 0.01, float(data.get("falloff_end", start + 0.01)))
	if distance <= start:
		return damage
	if distance >= finish:
		return minimum
	return lerpf(damage, minimum, (distance - start) / (finish - start))

func _draw() -> void:
	if series.size() < 2 or size.x < 180.0 or size.y < 140.0:
		return
	var chart := Rect2(52.0, 38.0, size.x - 76.0, size.y - 76.0)
	if chart.size.x <= 0.0 or chart.size.y <= 0.0:
		return
	var max_distance := 1.0
	var max_damage := 1.0
	for entry in series:
		var data: Dictionary = entry["data"]
		max_distance = maxf(max_distance, float(data.get("falloff_end", 1.0)))
		max_damage = maxf(max_damage, float(data.get("damage", 1.0)))
		max_damage = maxf(max_damage, float(data.get("damage_min", 0.0)))
	var font: Font = ThemeDB.fallback_font
	var font_size := 12
	draw_rect(chart, Color(0.025, 0.045, 0.07, 0.95), true)
	for step in range(5):
		var y := chart.position.y + chart.size.y * float(step) / 4.0
		draw_line(Vector2(chart.position.x, y), Vector2(chart.end.x, y), Color(0.22, 0.29, 0.38), 1.0)
		var value := max_damage * (1.0 - float(step) / 4.0)
		draw_string(font, Vector2(5.0, y + 4.0), "%d" % roundi(value), HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Color(0.75, 0.82, 0.9))
	for step in range(5):
		var x := chart.position.x + chart.size.x * float(step) / 4.0
		draw_line(Vector2(x, chart.position.y), Vector2(x, chart.end.y), Color(0.13, 0.20, 0.29, 0.8), 1.0)
		draw_string(font, Vector2(x - 12.0, chart.end.y + 20.0), "%d m" % roundi(max_distance * float(step) / 4.0), HORIZONTAL_ALIGNMENT_LEFT, 48.0, font_size, Color(0.75, 0.82, 0.9))
	for index in range(series.size()):
		var entry: Dictionary = series[index]
		var color: Color = entry["color"]
		var label_x := 62.0 + float(index) * 220.0
		draw_line(Vector2(label_x, 16.0), Vector2(label_x + 22.0, 16.0), color, 3.0)
		draw_string(font, Vector2(label_x + 29.0, 20.0), str(entry["name"]), HORIZONTAL_ALIGNMENT_LEFT, 190.0, font_size, color)
		var data: Dictionary = entry["data"]
		var points := PackedVector2Array()
		for sample in range(49):
			var ratio := float(sample) / 48.0
			var distance := max_distance * ratio
			var damage := damage_at(data, distance)
			var point := Vector2(chart.position.x + ratio * chart.size.x, chart.end.y - clampf(damage / max_damage, 0.0, 1.0) * chart.size.y)
			points.append(point)
		draw_polyline(points, color, 2.5, true)
