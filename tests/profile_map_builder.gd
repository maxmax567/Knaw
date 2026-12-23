extends SceneTree
## Benchmark A/B enfocado al tiempo CPU de MapBuilder.build(), sin render ni bake runtime.
## Ejecutar tras importar: godot --headless --path . --script tests/profile_map_builder.gd

const MapBuilderScript := preload("res://scripts/map_builder.gd")
const MAPS := [
    "res://maps/arena.map",
    "res://maps/ciudad.map",
    "res://maps/range.map",
    "res://maps/distrito_aurora.map",
    "res://maps/distrito_metro.map",
    "res://maps/astillero_07.map",
]
const WARMUP_BUILDS := 1
const TRIALS := 7

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var version: Dictionary = Engine.get_version_info()
    print("KNAW_MAP_BENCH_META " + JSON.stringify({
        "godot": version.get("string", "unknown"),
        "os": OS.get_name(),
        "cpu": OS.get_processor_name(),
        "trials": TRIALS,
        "warmup_builds": WARMUP_BUILDS,
        "timer": "Time.get_ticks_usec; build only; headless",
    }))
    for map_path in MAPS:
        var latest_info: Dictionary = {}
        for _warmup in range(WARMUP_BUILDS):
            var warmup_builder: Node3D = MapBuilderScript.new()
            latest_info = warmup_builder.build(map_path)
            warmup_builder.free()
        var times_ms: Array[float] = []
        for _trial in range(TRIALS):
            var builder: Node3D = MapBuilderScript.new()
            var started_usec: int = Time.get_ticks_usec()
            latest_info = builder.build(map_path)
            times_ms.append(float(Time.get_ticks_usec() - started_usec) / 1000.0)
            builder.free()
        print("KNAW_MAP_BENCH_RESULT " + JSON.stringify({
            "map": map_path.get_file(),
            "build_ms": _summarize(times_ms),
            "geometry_count": int(latest_info.get("geometry_count", 0)),
            "static_batch_count": int(latest_info.get("static_batch_count", 0)),
            "static_batch_sources": int(latest_info.get("static_batch_sources", 0)),
            "static_instanced_sources": int(latest_info.get("static_instanced_sources", 0)),
            "static_merged_batches": int(latest_info.get("static_merged_batches", 0)),
        }))
    print("KNAW_MAP_BENCH_DONE")
    quit()

func _summarize(values: Array[float]) -> Dictionary:
    var sorted_values := values.duplicate()
    sorted_values.sort()
    var total := 0.0
    for value in sorted_values:
        total += value
    var median_index: int = sorted_values.size() / 2
    var p95_index: int = clampi(int(ceil(float(sorted_values.size()) * 0.95)) - 1, 0, sorted_values.size() - 1)
    return {
        "count": sorted_values.size(),
        "median": sorted_values[median_index],
        "mean": total / float(sorted_values.size()),
        "p95": sorted_values[p95_index],
        "min": sorted_values[0],
        "max": sorted_values[-1],
    }
