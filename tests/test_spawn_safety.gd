extends SceneTree

const BotScript := preload("res://scripts/bot.gd")

var failures: Array[String] = []
var assertions := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	assertions += 1
	if not condition:
		failures.append(message)
		push_error("TEST FAILED: " + message)

func _run() -> void:
	_test_nearest_enemy_and_multiple_threats()
	_test_safe_radius()
	_test_deterministic_least_risky_fallback()
	_test_fallback_index_without_threats()
	_test_invalid_and_empty_inputs()
	if failures.is_empty():
		print("PASS: %d comprobaciones de spawn seguro" % assertions)
		quit(0)
	else:
		printerr("FAIL: %d/%d comprobaciones fallaron" % [failures.size(), assertions])
		quit(1)

func _test_nearest_enemy_and_multiple_threats() -> void:
	var spawns: Array = [
		{"position": Vector3(0.0, 0.0, 0.0), "yaw_deg": 0.0},
		{"position": Vector3(16.0, 0.0, 0.0), "yaw_deg": 45.0},
		{"position": Vector3(40.0, 0.0, 0.0), "yaw_deg": 90.0},
	]
	var threats: Array = [Vector3(2.0, 0.0, 0.0), Vector3(30.0, 0.0, 0.0)]
	var selected := BotScript.select_safe_spawn(spawns, threats)
	check(selected == spawns[1], "elige el spawn cuyo enemigo más cercano está más lejos entre los candidatos seguros")
	check(float(selected["yaw_deg"]) == 45.0, "la selección conserva el resto de los datos del spawn")

	var closer_threat_changes_choice: Array = [Vector3(16.0, 0.0, 0.0), Vector3(39.0, 0.0, 0.0)]
	selected = BotScript.select_safe_spawn(spawns, closer_threat_changes_choice)
	check(selected == spawns[0], "usa la amenaza más cercana de entre varios enemigos, no la distancia media")

func _test_safe_radius() -> void:
	var spawns: Array = [
		{"position": Vector3(11.9, 0.0, 0.0)},
		{"position": Vector3(12.0, 500.0, 0.0)},
	]
	var selected := BotScript.select_safe_spawn(spawns, [Vector3.ZERO])
	check(selected == spawns[1], "el radio seguro de 12 m incluye el límite y mide distancia horizontal")

func _test_deterministic_least_risky_fallback() -> void:
	var tie_spawns: Array = [
		{"position": Vector3(-5.0, 0.0, 0.0)},
		{"position": Vector3(5.0, 0.0, 0.0)},
	]
	var threats: Array = [Vector3.ZERO]
	var first := BotScript.select_safe_spawn(tie_spawns, threats, 1)
	var second := BotScript.select_safe_spawn(tie_spawns, threats, 1)
	check(first == tie_spawns[1] and second == tie_spawns[1], "sin puntos seguros desempata de forma repetible desde el índice fallback")
	var risk_spawns: Array = [
		{"position": Vector3.ZERO},
		{"position": Vector3(5.0, 0.0, 0.0)},
		{"position": Vector3(10.0, 0.0, 0.0)},
	]
	var least_risky := BotScript.select_safe_spawn(risk_spawns, threats)
	check(least_risky == risk_spawns[2], "si ningún punto cumple el radio, usa el punto de menor riesgo")

func _test_fallback_index_without_threats() -> void:
	var spawns: Array = [
		{"position": Vector3.ZERO},
		{"position": Vector3(20.0, 0.0, 0.0)},
		{"position": Vector3(40.0, 0.0, 0.0)},
	]
	check(BotScript.select_safe_spawn(spawns, [], 2) == spawns[2], "sin amenazas respeta el índice fallback")
	check(BotScript.select_safe_spawn(spawns, ["posición inválida"], 1) == spawns[1], "ignora amenazas inválidas y conserva el fallback")
	check(BotScript.select_safe_spawn(spawns, [], -1) == spawns[2], "normaliza índices fallback negativos determinísticamente")

func _test_invalid_and_empty_inputs() -> void:
	var malformed: Array = [
		null,
		{"position": "no es Vector3"},
		{"yaw_deg": 0.0},
		{"position": Vector3(3.0, 0.0, 0.0)},
	]
	var selected := BotScript.select_safe_spawn(malformed, [])
	check(selected == malformed[3], "omite entradas inválidas hasta encontrar un spawn utilizable")
	check(BotScript.select_safe_spawn([], [Vector3.ZERO]).is_empty(), "una lista de spawns vacía produce fallback vacío")
	check(BotScript.select_safe_spawn([null, {"position": "inválida"}], []).is_empty(), "si todas las entradas son inválidas produce fallback vacío")

	var original := malformed.duplicate(true)
	BotScript.select_safe_spawn(malformed, [Vector3.ZERO])
	check(malformed == original, "la selección no modifica la lista de spawns")
