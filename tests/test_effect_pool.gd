extends SceneTree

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
    var pool: Node = root.get_node_or_null("EffectPool")
    check(pool != null, "EffectPool está registrado como autoload")
    if pool == null:
        quit(1)
        return

    var tracer_material := StandardMaterial3D.new()
    tracer_material.albedo_color = Color.ORANGE
    var tracer := pool.call("spawn_tracer", Vector3.ZERO, Vector3(0.0, 0.0, -8.0), tracer_material, 0.05) as MeshInstance3D
    check(tracer != null and tracer.visible, "el pool crea y activa una trazadora")
    check(tracer != null and is_equal_approx((tracer.mesh as BoxMesh).size.z, 8.0), "la trazadora se dimensiona con su longitud")
    pool.call("_process", 0.06)
    check(not tracer.visible, "la trazadora se oculta al expirar y vuelve a caché")
    var tracer_again := pool.call("spawn_tracer", Vector3(1.0, 1.0, 1.0), Vector3(1.0, 1.0, -2.0), tracer_material, 0.05) as MeshInstance3D
    check(tracer_again == tracer, "la segunda trazadora reutiliza la misma instancia")
    check(is_equal_approx((tracer_again.mesh as BoxMesh).size.z, 3.0), "la instancia reutilizada se reconfigura")

    var shell_material := StandardMaterial3D.new()
    shell_material.albedo_color = Color.GOLD
    var shell := pool.call("spawn_shell", Vector3.ZERO, shell_material, Vector3(1.0, 1.0, 0.0), Vector3.ZERO, 0.2) as MeshInstance3D
    pool.call("_process", 0.1)
    check(shell.global_position.x > 0.09 and shell.global_position.y > 0.0, "el casquillo pooled conserva el movimiento balístico")
    pool.call("_process", 0.2)
    var shell_again := pool.call("spawn_shell", Vector3(4.0, 2.0, 1.0), shell_material, Vector3.ZERO, Vector3.ZERO, 0.2) as MeshInstance3D
    check(shell_again == shell, "los casquillos expirados se reutilizan")
    check(shell_again.global_position.is_equal_approx(Vector3(4.0, 2.0, 1.0)), "el casquillo reutilizado recibe su nueva posición")

    var impact_material := StandardMaterial3D.new()
    var impact := pool.call("spawn_impact", Vector3(2.0, 3.0, 4.0), impact_material, 0.1) as MeshInstance3D
    pool.call("_process", 0.11)
    var impact_again := pool.call("spawn_impact", Vector3.ZERO, impact_material, 0.1) as MeshInstance3D
    check(impact_again == impact, "los impactos expirados se reutilizan")

    var confetti := pool.call("spawn_confetti", Vector3(5.0, 0.0, 0.0), Color.CYAN) as GPUParticles3D
    check(confetti != null and confetti.emitting, "el pool activa partículas de ruptura")
    pool.call("_process", 1.5)
    check(not confetti.emitting and not confetti.visible, "las partículas completadas se desactivan y vuelven a caché")
    var confetti_again := pool.call("spawn_confetti", Vector3.ZERO, Color.RED) as GPUParticles3D
    check(confetti_again == confetti and confetti_again.emitting, "las partículas se reutilizan y reinician")

    var stats: Dictionary = pool.call("get_debug_stats")
    check(int(stats.get("created", {}).get("tracer", 0)) == 1, "solo se crea una instancia de trazadora en la prueba")
    check(int(stats.get("reused", {}).get("tracer", 0)) >= 1, "el contador confirma reutilización de trazadoras")

    if failures.is_empty():
        print("EFFECT POOL TESTS OK: %d assertions" % assertions)
        quit(0)
    else:
        printerr("EFFECT POOL TESTS FAILED: %d/%d assertions" % [failures.size(), assertions])
        for failure in failures:
            printerr(" - " + failure)
        quit(1)
