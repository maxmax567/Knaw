extends SceneTree
## Benchmark reproducible de carga y runtime.
## Ejecutar tras importar recursos: godot --headless --path . --script tests/profile_performance.gd
## Reporta JSON por escenario para poder comparar revisiones en la misma máquina.

const MainScript := preload("res://scripts/main.gd")
const MapBuilderScript := preload("res://scripts/map_builder.gd")
const MAP_PATHS := [
    "res://maps/arena.map",
    "res://maps/ciudad.map",
    "res://maps/range.map",
    "res://maps/distrito_aurora.map",
    "res://maps/distrito_metro.map",
    "res://maps/astillero_07.map",
]
const SCENARIOS := [
    {"name": "arena_0_bots", "map": "res://maps/arena.map", "bots": 0},
    {"name": "arena_8_bots", "map": "res://maps/arena.map", "bots": 8},
    {"name": "arena_14_bots", "map": "res://maps/arena.map", "bots": 14},
    {"name": "astillero_14_bots", "map": "res://maps/astillero_07.map", "bots": 14},
]
const TRIALS := 3
const WARMUP_PHYSICS_FRAMES := 120
const SAMPLE_PHYSICS_FRAMES := 300
const FIXED_SEED := 12639471
const NAVMESH_WAIT_LIMIT_USEC := 90000000

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    Engine.max_fps = 0
    var version: Dictionary = Engine.get_version_info()
    print("KNAW_PROFILE_META " + JSON.stringify({
        "godot": version.get("string", "unknown"),
        "os": OS.get_name(),
        "cpu": OS.get_processor_name(),
        "logical_threads": OS.get_processor_count(),
        "physics_ticks_per_second": Engine.physics_ticks_per_second,
        "trials": TRIALS,
        "warmup_physics_frames": WARMUP_PHYSICS_FRAMES,
        "sample_physics_frames_per_trial": SAMPLE_PHYSICS_FRAMES,
        "seed": FIXED_SEED,
        "monitor_units": "TIME_* values converted from seconds to milliseconds",
    }))
    _profile_map_builds()
    for scenario in SCENARIOS:
        await _profile_runtime_scenario(scenario)
    print("KNAW_PROFILE_DONE")
    quit()

func _profile_map_builds() -> void:
    for map_path in MAP_PATHS:
        var warmup_builder: Node3D = MapBuilderScript.new()
        warmup_builder.build(map_path)
        warmup_builder.free()
        var times_ms: Array[float] = []
        var latest_info: Dictionary = {}
        for trial in range(TRIALS):
            var builder: Node3D = MapBuilderScript.new()
            var start_usec: int = Time.get_ticks_usec()
            latest_info = builder.build(map_path)
            times_ms.append(float(Time.get_ticks_usec() - start_usec) / 1000.0)
            builder.free()
        var tokenizer: Node3D = MapBuilderScript.new()
        var expanded_lines: PackedStringArray = tokenizer.expand_includes(map_path, [])
        var token_start_usec: int = Time.get_ticks_usec()
        for _pass in range(2):
            for line in expanded_lines:
                tokenizer.tokenize(line)
        var two_tokenize_passes_ms: float = float(Time.get_ticks_usec() - token_start_usec) / 1000.0
        tokenizer.free()
        print("KNAW_PROFILE_MAP " + JSON.stringify({
            "map": map_path.get_file(),
            "build_ms": _summarize(times_ms),
            "two_tokenize_passes_ms": two_tokenize_passes_ms,
            "geometry_count": latest_info.get("geometry_count", 0),
            "static_batch_count": latest_info.get("static_batch_count", 0),
            "static_batch_sources": latest_info.get("static_batch_sources", 0),
            "static_instanced_sources": latest_info.get("static_instanced_sources", 0),
            "static_merged_batches": latest_info.get("static_merged_batches", 0),
        }))

func _profile_runtime_scenario(scenario: Dictionary) -> void:
    var startup_times: Array[float] = []
    var process_samples: Array[float] = []
    var physics_samples: Array[float] = []
    var navigation_samples: Array[float] = []
    var node_samples: Array[float] = []
    var active_physics_samples: Array[float] = []
    var render_object_samples: Array[float] = []
    var render_primitive_samples: Array[float] = []
    var draw_call_samples: Array[float] = []
    var render_memory_samples: Array[float] = []
    var bake_wait_samples: Array[float] = []
    var nav_statuses: Array[String] = []
    var nav_polygon_counts: Array[int] = []
    var frame_over_16_67ms := 0
    var frame_over_33_33ms := 0
    for trial in range(TRIALS):
        seed(FIXED_SEED + trial)
        var app: Node = MainScript.new()
        root.add_child(app)
        await process_frame
        seed(FIXED_SEED + trial)
        var start_usec: int = Time.get_ticks_usec()
        app.call(
            "_on_start_game",
            str(scenario["map"]),
            "res://weapons/ak12.gmdl",
            "A",
            int(scenario["bots"]),
            1,
            [],
            {},
            "classic"
        )
        startup_times.append(float(Time.get_ticks_usec() - start_usec) / 1000.0)
        var map_builder: Node = app.get("map_builder")
        var bake_info: Dictionary = await _wait_for_navigation_bake(map_builder)
        bake_wait_samples.append(float(bake_info.get("wait_ms", 0.0)))
        nav_statuses.append(str(bake_info.get("status", "missing")))
        nav_polygon_counts.append(int(bake_info.get("polygon_count", 0)))
        for _frame in range(WARMUP_PHYSICS_FRAMES):
            await physics_frame
        for _frame in range(SAMPLE_PHYSICS_FRAMES):
            await physics_frame
            var frame_time_ms: float = float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0
            process_samples.append(frame_time_ms)
            physics_samples.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
            navigation_samples.append(float(Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS)) * 1000.0)
            node_samples.append(float(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
            active_physics_samples.append(float(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)))
            render_object_samples.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
            render_primitive_samples.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
            draw_call_samples.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
            render_memory_samples.append(float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
            if frame_time_ms > 16.67:
                frame_over_16_67ms += 1
            if frame_time_ms > 33.33:
                frame_over_33_33ms += 1
        app.queue_free()
        await process_frame
        await process_frame
    print("KNAW_PROFILE_RUNTIME " + JSON.stringify({
        "scenario": scenario["name"],
        "map": str(scenario["map"]).get_file(),
        "bots": scenario["bots"],
        "startup_ms": _summarize(startup_times),
        "navigation_bake_wait_ms": _summarize(bake_wait_samples),
        "frame_time_ms": _summarize(process_samples),
        "physics_process_ms": _summarize(physics_samples),
        "navigation_process_ms": _summarize(navigation_samples),
        "render_objects": _summarize(render_object_samples),
        "render_primitives": _summarize(render_primitive_samples),
        "render_draw_calls": _summarize(draw_call_samples),
        "render_video_memory_bytes": _summarize(render_memory_samples),
        "frames_over_16_67ms": frame_over_16_67ms,
        "frames_over_33_33ms": frame_over_33_33ms,
        "node_count": _summarize(node_samples),
        "physics_3d_active_objects": _summarize(active_physics_samples),
        "navmesh_status_by_trial": nav_statuses,
        "navmesh_polygon_count_by_trial": nav_polygon_counts,
    }))

func _wait_for_navigation_bake(map_builder: Node) -> Dictionary:
    if not is_instance_valid(map_builder):
        return {"wait_ms": 0.0, "status": "missing", "polygon_count": 0}
    var start_usec: int = Time.get_ticks_usec()
    var status := str(map_builder.get("navigation_status"))
    while status in ["pendiente", "parseando", "horneando"] and Time.get_ticks_usec() - start_usec < NAVMESH_WAIT_LIMIT_USEC:
        await physics_frame
        status = str(map_builder.get("navigation_status"))
    return {
        "wait_ms": float(Time.get_ticks_usec() - start_usec) / 1000.0,
        "status": status,
        "polygon_count": int(map_builder.get("navigation_polygon_count")),
    }

func _summarize(values: Array) -> Dictionary:
    if values.is_empty():
        return {"count": 0}
    var sorted_values: Array = values.duplicate()
    sorted_values.sort()
    var total := 0.0
    for value in values:
        total += float(value)
    var count: int = sorted_values.size()
    var median_index: int = count / 2
    var p95_index: int = clampi(int(ceil(float(count) * 0.95)) - 1, 0, count - 1)
    var p99_index: int = clampi(int(ceil(float(count) * 0.99)) - 1, 0, count - 1)
    return {
        "count": count,
        "mean": total / float(count),
        "median": float(sorted_values[median_index]),
        "p95": float(sorted_values[p95_index]),
        "p99": float(sorted_values[p99_index]),
        "max": float(sorted_values[count - 1]),
    }
