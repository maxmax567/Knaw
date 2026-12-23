extends SceneTree

const MapBuilderScript := preload("res://scripts/map_builder.gd")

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
    var builder := MapBuilderScript.new()
    root.add_child(builder)

    var spot := SpotLight3D.new()
    spot.name = "spot_fixture"
    builder.add_child(spot)
    builder.named_objects["spot_fixture"] = spot
    var omni := OmniLight3D.new()
    omni.name = "omni_fixture"
    builder.add_child(omni)
    builder.named_objects["omni_fixture"] = omni

    builder.build_trigger(PackedStringArray([
        "trigger", "pos", "0", "0", "0", "size", "4", "3", "4",
        "on_enter", "light:spot_fixture:off",
    ]), 1)
    var areas: Array[Node] = builder.find_children("*", "Area3D", true, false)
    var body := Node3D.new()

    check(areas.size() == 1, "el builder crea el trigger de prueba")
    if areas.is_empty():
        body.free()
        builder.free()
        _finish()
        return

    var area := areas[0] as Area3D
    check(spot.visible and omni.visible, "ambas luces empiezan visibles")

    builder._on_trigger_body(body, area, "light:spot_fixture:off", false, "")
    check(not spot.visible, "el evento light:off apaga la spot")
    builder._on_trigger_body(body, area, "light:spot_fixture:on", false, "")
    check(spot.visible, "el evento light:on enciende la spot")
    builder._on_trigger_body(body, area, "light:spot_fixture:toggle", false, "")
    check(not spot.visible, "el evento light:toggle alterna la spot")
    builder._on_trigger_body(body, area, "light:spot_fixture:toggle", false, "")
    check(spot.visible, "el evento light:toggle puede volver a encender la spot")

    builder._on_trigger_body(body, area, "light:omni_fixture:off", false, "")
    check(not omni.visible, "light:off mantiene el control de omni")
    builder._on_trigger_body(body, area, "light:omni_fixture:on", false, "")
    check(omni.visible, "light:on mantiene el control de omni")
    builder._on_trigger_body(body, area, "light:omni_fixture:toggle", false, "")
    check(not omni.visible, "light:toggle mantiene el control de omni")

    body.free()
    builder.free()
    _finish()

func _finish() -> void:
    if failures.is_empty():
        print("TEST OK: %d assertions" % assertions)
        quit(0)
    else:
        printerr("TEST FAILED: %d/%d assertions" % [failures.size(), assertions])
        for failure in failures:
            printerr(" - " + failure)
        quit(1)
