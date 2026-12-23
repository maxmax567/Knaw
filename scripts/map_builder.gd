extends Node3D
signal navigation_bake_finished(success: bool, polygon_count: int)
## MapBuilder: lee un archivo .map de texto (formato inventado, ver
## docs/MAP_FORMAT.md) y genera el nivel: ambiente (cielo, niebla, sol,
## musica), geometria, luces, particulas, sonido, rompibles, zonas,
## triggers, spawns por equipo y waypoints para los bots.
## Uso: var info: Dictionary = builder.build("res://maps/arena.map")
## info: name, meta, environment, spawns, waypoints, zones.

var materials: Dictionary = {}
var material_cache: Dictionary = {}
var geometry_mesh_cache: Dictionary = {}
var map_name := "Sin nombre"
var spawn_position := Vector3(0.0, 0.1, 30.0)
var spawn_yaw_deg := 0.0
var spawns: Dictionary = {"A": [], "B": []}
var waypoints: Array = []
var waypoint_ids: Dictionary = {}
var navigation_links: Array[Dictionary] = []
var pending_navigation_links: Array[Dictionary] = []
var navigation_region: NavigationRegion3D
var navigation_mesh: NavigationMesh
var navigation_source: NavigationMeshSourceGeometryData3D
var navigation_status := "pendiente"
var navigation_polygon_count := 0
var navigation_bake_started := false
var navigation_bake_generation := 0
var zones: Array = []
var objectives: Array[Area3D] = []
var geometry_count := 0
var pickup_count := 0
var static_batch_candidates: Array[Dictionary] = []
var static_batches_created := 0
var static_sources_batched := 0
var static_instanced_sources := 0
var static_merged_batches := 0
var diagnostics: Array[Dictionary] = []
var named_objects: Dictionary = {}
var environment: Dictionary = {}
var meta: Dictionary = {}
var flicker_lights: Array = []
var flicker_time := 0.0
var source_paths := PackedStringArray()
var source_line_numbers := PackedInt32Array()
var active_source_path := ""
var active_source_line := 0
var root_map_path := ""

const Sounds := preload("res://scripts/sounds.gd")
const BreakableScript := preload("res://scripts/breakable.gd")
const ObjectiveScript := preload("res://scripts/objective.gd")
const DoorScript := preload("res://scripts/door.gd")
const TrainingTargetScript := preload("res://scripts/training_target.gd")

const ALL_FACES := ["top", "bottom", "front", "back", "left", "right", "slope"]

func build(path: String) -> Dictionary:
    root_map_path = path.get_slice("#", 0)
    source_paths.clear()
    source_line_numbers.clear()
    materials.clear()
    material_cache.clear()
    geometry_mesh_cache.clear()
    spawns = {"A": [], "B": []}
    waypoints.clear()
    waypoint_ids.clear()
    navigation_links.clear()
    pending_navigation_links.clear()
    navigation_region = null
    navigation_mesh = null
    navigation_source = null
    navigation_status = "pendiente"
    navigation_polygon_count = 0
    navigation_bake_started = false
    navigation_bake_generation += 1
    zones.clear()
    objectives.clear()
    geometry_count = 0
    pickup_count = 0
    static_batch_candidates.clear()
    static_batches_created = 0
    static_sources_batched = 0
    static_instanced_sources = 0
    static_merged_batches = 0
    diagnostics.clear()
    named_objects.clear()
    map_name = "Sin nombre"
    spawn_position = Vector3(0.0, 0.1, 30.0)
    spawn_yaw_deg = 0.0
    environment.clear()
    meta.clear()
    flicker_lights.clear()
    if path.get_extension().to_lower() in ["tscn", "scn"]:
        return build_scene_map(path)
    var lines: PackedStringArray = expand_includes(path, [])
    if lines.is_empty():
        push_error("MapBuilder: no puedo abrir " + path)
        return result()
    var parsed_lines: Array[PackedStringArray] = []
    parsed_lines.resize(lines.size())
    # Primera pasada: nombre, spawns, waypoints y materiales.
    for i in range(lines.size()):
        set_source_context(i)
        var tokens: PackedStringArray = tokenize(lines[i])
        parsed_lines[i] = tokens
        if tokens.is_empty():
            continue
        match tokens[0]:
            "map":
                if tokens.size() > 1:
                    map_name = tokens[1]
            "spawn":
                define_spawn(tokens)
            "waypoint":
                define_waypoint(tokens, i + 1)
            "navlink":
                pending_navigation_links.append({
                    "from": string_after(tokens, "from", ""),
                    "to": string_after(tokens, "to", ""),
                    "jump": tokens.has("jump"),
                    "line_index": i,
                })
            "texture":
                define_texture(tokens, i + 1)
            "color":
                define_color(tokens, i + 1)
            "sky", "fog", "sun", "ambient", "music", "postprocess":
                define_environment(tokens)
            "meta":
                define_meta(tokens)
    resolve_navigation_links()
    # Segunda pasada: geometria.
    for i in range(lines.size()):
        set_source_context(i)
        var tokens: PackedStringArray = parsed_lines[i]
        if tokens.is_empty():
            continue
        match tokens[0]:
            "map", "spawn", "waypoint", "navlink", "texture", "color", "sky", "fog", "sun", "ambient", "music", "postprocess", "meta", "include":
                pass
            "box":
                build_box(tokens, i + 1)
            "wedge":
                build_wedge(tokens, i + 1)
            "stairs":
                build_stairs(tokens, i + 1)
            "cylinder":
                build_cylinder(tokens, i + 1)
            "sphere":
                build_sphere(tokens, i + 1)
            "cone":
                build_cone(tokens, i + 1)
            "clip":
                build_clip(tokens, i + 1, false)
            "bulletclip":
                build_clip(tokens, i + 1, true)
            "sign":
                build_sign(tokens, i + 1)
            "ladder":
                build_ladder(tokens, i + 1)
            "light":
                build_light(tokens, i + 1)
            "particle":
                build_particle(tokens, i + 1)
            "sound":
                build_sound(tokens, i + 1)
            "decal":
                build_decal(tokens, i + 1)
            "breakable":
                build_breakable(tokens, i + 1)
            "target":
                build_training_target(tokens)
            "pickup":
                build_pickup(tokens, i + 1)
            "objective":
                build_objective(tokens, i + 1)
            "door":
                build_door(tokens, i + 1)
            "model":
                build_model(tokens, i + 1)
            "repeat":
                build_repeat(tokens, i + 1)
            "prefab":
                push_warning("MapBuilder %s: prefab inline requiere include con transform" % source_location(i + 1))
            "zone", "water", "snow":
                build_zone(tokens, i + 1)
            "trigger":
                build_trigger(tokens, i + 1)
            _:
                report_map_issue(i + 1, "comando desconocido '%s'" % tokens[0])
    parsed_lines.clear()
    geometry_count = count_map_complexity()
    finalize_static_batches()
    if geometry_count > int(meta.get("max_objects", 1200)):
        report_map_issue(0, "el mapa genera %d objetos; supera el límite configurado (%d)" % [geometry_count, int(meta.get("max_objects", 1200))])
    if pickup_count > 100:
        report_map_issue(0, "%d pickups pueden afectar el rendimiento" % pickup_count)
    if is_inside_tree():
        call_deferred("start_navigation_bake")
    return result()

func build_scene_map(path: String) -> Dictionary:
    var packed_scene := ResourceLoader.load(path) as PackedScene
    if packed_scene == null:
        push_error("MapBuilder: no puedo cargar la escena de mapa " + path)
        return result()
    var instance: Node = packed_scene.instantiate()
    var scene_root := instance as Node3D
    if scene_root == null:
        instance.free()
        push_error("MapBuilder: la raíz de la escena de mapa debe ser Node3D: " + path)
        return result()
    add_child(scene_root)
    root_map_path = path
    map_name = str(scene_root.get_meta("map_name", scene_root.name)).strip_edges()
    if map_name.is_empty():
        map_name = path.get_file().get_basename()
    for meta_key in ["author", "description", "players", "modes"]:
        if scene_root.has_meta(meta_key):
            meta[meta_key] = scene_root.get_meta(meta_key)
    var extra_meta: Variant = scene_root.get_meta("map_meta", {})
    if extra_meta is Dictionary:
        meta.merge(extra_meta, true)
    var scene_environment: Variant = scene_root.get_meta("map_environment", {})
    if scene_environment is Dictionary:
        environment.merge(scene_environment, true)
    if not scene_root.find_children("*", "WorldEnvironment", true, false).is_empty():
        environment["scene_has_world_environment"] = true

    var scene_nodes: Array[Node] = [scene_root]
    scene_nodes.append_array(scene_root.find_children("*", "Node3D", true, false))
    var scene_navlinks: Array[Node3D] = []
    for node in scene_nodes:
        var node_3d := node as Node3D
        if node_3d == null:
            continue
        if node_3d.is_in_group("map_spawn_a"):
            _append_scene_spawn("A", node_3d)
        if node_3d.is_in_group("map_spawn_b"):
            _append_scene_spawn("B", node_3d)
        if node_3d.is_in_group("map_waypoint"):
            var waypoint_id := str(node_3d.get_meta("waypoint_id", node_3d.name))
            if waypoint_id.is_empty() or waypoint_ids.has(waypoint_id):
                report_map_issue(0, "id de waypoint de escena vacío o duplicado '%s'" % waypoint_id, "error")
            else:
                waypoint_ids[waypoint_id] = waypoints.size()
                waypoints.append(_scene_map_transform(node_3d).origin)
        if node_3d.is_in_group("map_navlink"):
            scene_navlinks.append(node_3d)
        if node_3d.is_in_group("map_objective") and node_3d.has_signal("score_awarded"):
            objectives.append(node_3d)
        if node_3d.is_in_group("map_zone"):
            var zone_transform := _scene_map_transform(node_3d)
            zones.append({
                "type": str(node_3d.get_meta("zone_type", "snow")),
                "pos": zone_transform.origin,
                "size": node_3d.get_meta("zone_size", Vector3(6.0, 2.0, 6.0)),
                "slow": float(node_3d.get_meta("zone_slow", 0.55)),
            })
        if node_3d.is_in_group("map_named_object") or node_3d.has_meta("map_object_name"):
            var object_name := str(node_3d.get_meta("map_object_name", node_3d.name))
            if not object_name.is_empty():
                if named_objects.has(object_name):
                    report_map_issue(0, "nombre de objeto de escena duplicado '%s'" % object_name)
                else:
                    named_objects[object_name] = node_3d

    for navlink in scene_navlinks:
        _append_scene_navlink(navlink)
    geometry_count = count_map_complexity()
    if geometry_count > int(meta.get("max_objects", 1200)):
        report_map_issue(0, "la escena genera %d objetos; supera el límite configurado (%d)" % [geometry_count, int(meta.get("max_objects", 1200))])
    if is_inside_tree():
        call_deferred("start_navigation_bake")
    return result()

func _append_scene_spawn(team: String, marker: Node3D) -> void:
    var spawn_list: Array = spawns[team]
    var marker_transform := _scene_map_transform(marker)
    var spawn := {"position": marker_transform.origin, "yaw_deg": rad_to_deg(marker_transform.basis.get_euler().y)}
    spawn_list.append(spawn)
    spawns[team] = spawn_list
    if spawns["A"].size() + spawns["B"].size() == 1:
        spawn_position = spawn["position"]
        spawn_yaw_deg = spawn["yaw_deg"]

func _scene_map_transform(node: Node3D) -> Transform3D:
    if node.is_inside_tree():
        return node.global_transform
    var result := node.transform
    var current := node.get_parent() as Node3D
    while current != null:
        result = current.transform * result
        if current == self:
            break
        current = current.get_parent() as Node3D
    return result

func _append_scene_navlink(marker: Node3D) -> void:
    var from_id := str(marker.get_meta("from_id", ""))
    var to_id := str(marker.get_meta("to_id", ""))
    if not waypoint_ids.has(from_id) or not waypoint_ids.has(to_id):
        report_map_issue(0, "navlink de escena refiere a un id de waypoint inexistente", "error")
        return
    var from_index := int(waypoint_ids[from_id])
    var to_index := int(waypoint_ids[to_id])
    if from_index == to_index:
        report_map_issue(0, "navlink de escena no puede conectar un waypoint consigo mismo", "error")
        return
    navigation_links.append({"from": from_index, "to": to_index, "jump": bool(marker.get_meta("jump", false))})

func start_navigation_bake() -> void:
    if not is_inside_tree() or navigation_bake_started:
        return
    navigation_bake_started = true
    navigation_status = "parseando"
    navigation_mesh = NavigationMesh.new()
    navigation_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    navigation_mesh.geometry_collision_mask = 1
    navigation_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
    navigation_mesh.sample_partition_type = NavigationMesh.SAMPLE_PARTITION_MONOTONE
    navigation_mesh.cell_size = 0.25
    navigation_mesh.cell_height = 0.25
    navigation_mesh.agent_radius = 0.5
    navigation_mesh.agent_height = 2.0
    navigation_mesh.agent_max_climb = 0.5
    navigation_mesh.agent_max_slope = 50.0
    navigation_region = NavigationRegion3D.new()
    navigation_region.name = "BakedNavigation"
    navigation_region.enabled = false
    navigation_region.navigation_mesh = navigation_mesh
    add_child(navigation_region)
    navigation_source = NavigationMeshSourceGeometryData3D.new()
    var generation: int = navigation_bake_generation
    NavigationServer3D.parse_source_geometry_data(
        navigation_mesh,
        navigation_source,
        self,
        Callable(self, "_on_navigation_source_parsed").bind(generation)
    )

func _on_navigation_source_parsed(generation: int) -> void:
    if generation != navigation_bake_generation or not is_inside_tree() or navigation_source == null or navigation_mesh == null:
        return
    navigation_status = "horneando"
    NavigationServer3D.bake_from_source_geometry_data_async(
        navigation_mesh,
        navigation_source,
        Callable(self, "_on_navigation_bake_completed").bind(generation)
    )

func _on_navigation_bake_completed(generation: int) -> void:
    if generation != navigation_bake_generation or not is_inside_tree() or navigation_mesh == null or navigation_region == null:
        return
    navigation_polygon_count = navigation_mesh.get_polygon_count()
    if navigation_polygon_count <= 0:
        navigation_status = "sin_superficie"
        push_warning("MapBuilder %s: el bake de navmesh no produjo polígonos navegables; los bots usarán waypoints" % root_map_path)
        emit_signal("navigation_bake_finished", false, 0)
        return
    navigation_region.navigation_mesh = navigation_mesh
    navigation_region.enabled = true
    navigation_status = "lista"
    emit_signal("navigation_bake_finished", true, navigation_polygon_count)

func result() -> Dictionary:
    return {
        "name": map_name,
        "spawns": spawns,
        "waypoints": waypoints,
        "navigation_links": navigation_links.duplicate(true),
        "navigation_status": navigation_status,
        "navigation_polygon_count": navigation_polygon_count,
        "zones": zones,
        "objectives": objectives,
        "environment": environment,
        "meta": meta,
        "diagnostics": diagnostics.duplicate(true),
        "geometry_count": geometry_count,
        "pickup_count": pickup_count,
        "static_batch_count": static_batches_created,
        "static_batch_sources": static_sources_batched,
        "static_instanced_sources": static_instanced_sources,
        "static_merged_batches": static_merged_batches,
        "spawn_position": spawn_position,
        "spawn_yaw_deg": spawn_yaw_deg,
    }

func define_waypoint(tokens: PackedStringArray, line_no: int) -> void:
    var waypoint_index: int = waypoints.size()
    var waypoint_id: String = string_after(tokens, "id", "")
    if waypoint_id.is_empty():
        waypoint_id = "__waypoint_%d" % waypoint_index
    elif waypoint_ids.has(waypoint_id):
        report_map_issue(line_no, "id de waypoint duplicado '%s'" % waypoint_id, "error")
    else:
        waypoint_ids[waypoint_id] = waypoint_index
    waypoints.append(vec3_after(tokens, "pos", Vector3.ZERO))

func resolve_navigation_links() -> void:
    navigation_links.clear()
    for pending in pending_navigation_links:
        var line_index: int = int(pending.get("line_index", 0))
        set_source_context(line_index)
        var from_id: String = str(pending.get("from", ""))
        var to_id: String = str(pending.get("to", ""))
        if not waypoint_ids.has(from_id) or not waypoint_ids.has(to_id):
            report_map_issue(line_index + 1, "navlink refiere a un id de waypoint inexistente", "error")
            continue
        var from_index: int = int(waypoint_ids[from_id])
        var to_index: int = int(waypoint_ids[to_id])
        if from_index == to_index:
            report_map_issue(line_index + 1, "navlink no puede conectar un waypoint consigo mismo", "error")
            continue
        navigation_links.append({"from": from_index, "to": to_index, "jump": bool(pending.get("jump", false))})
    pending_navigation_links.clear()

func define_spawn(tokens: PackedStringArray) -> void:
    # spawn team A pos x y z yaw grados   (tambien vale spawn A pos ...)
    # Sin equipo se asume A, como en los .map viejos de un solo spawn.
    var team := "A"
    var team_idx: int = tokens.find("team")
    if team_idx != -1 and team_idx + 1 < tokens.size():
        team = tokens[team_idx + 1].to_upper()
    elif tokens.size() > 1 and tokens[1].to_upper() in ["A", "B"]:
        team = tokens[1].to_upper()
    if team not in ["A", "B"]:
        team = "A"
    var entry := {
        "position": vec3_after(tokens, "pos", Vector3.ZERO),
        "yaw_deg": float_after(tokens, "yaw", 0.0),
    }
    var list: Array = spawns[team]
    list.append(entry)
    spawns[team] = list
    if spawns["A"].size() + spawns["B"].size() == 1:
        spawn_position = entry["position"]
        spawn_yaw_deg = entry["yaw_deg"]


# ---------- Include, ambiente y meta ----------

func expand_includes(path: String, stack: Array) -> PackedStringArray:
    # Las líneas expandidas conservan el archivo y la línea reales del include.
    if path in stack:
        push_warning("MapBuilder %s: include circular" % path)
        return PackedStringArray()
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        push_warning("MapBuilder %s: no puedo abrir el archivo" % path)
        return PackedStringArray()
    var result := PackedStringArray()
    var file_lines: PackedStringArray = file.get_as_text().split("\n")
    for source_index in range(file_lines.size()):
        var line: String = file_lines[source_index]
        var tokens: PackedStringArray = tokenize(line)
        if tokens.size() > 1 and tokens[0] in ["include", "prefab"]:
            var inc_path: String = resolve_include(tokens[1], path)
            if inc_path == "":
                push_warning("MapBuilder %s:%d: no encuentro el include/prefab %s" % [path, source_index + 1, tokens[1]])
                continue
            var included: PackedStringArray = expand_includes(inc_path, stack + [path])
            if tokens.has("pos") or tokens.has("rot"):
                var offset: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
                var rotation: Vector3 = vec3_after(tokens, "rot", Vector3.ZERO)
                included = transform_prefab_lines(included, offset, rotation)
            result.append_array(included)
        else:
            result.append(line)
            source_paths.append(path)
            source_line_numbers.append(source_index + 1)
    return result

func set_source_context(expanded_index: int) -> void:
    if expanded_index >= 0 and expanded_index < source_paths.size():
        active_source_path = source_paths[expanded_index]
        active_source_line = source_line_numbers[expanded_index]
    else:
        active_source_path = "<map>"
        active_source_line = expanded_index + 1

func source_location(_expanded_line: int = 0) -> String:
    return "%s:%d" % [active_source_path, active_source_line]

func resolve_include(inc: String, from_path: String) -> String:
    var candidates: Array[String] = []
    if inc.begins_with("res://"):
        candidates.append(inc)
    else:
        candidates.append("res://" + inc)
        candidates.append(from_path.get_base_dir() + "/" + inc)
    for candidate in candidates:
        if FileAccess.file_exists(candidate):
            return candidate
    return ""

func define_environment(tokens: PackedStringArray) -> void:
    match tokens[0]:
        "sky":
            # sky top r g b horizon r g b ground r g b
            environment["sky_top"] = vec3_after(tokens, "top", Vector3(0.10, 0.28, 0.55))
            environment["sky_horizon"] = vec3_after(tokens, "horizon", Vector3(0.62, 0.76, 0.88))
            if tokens.has("ground"):
                environment["sky_ground"] = vec3_after(tokens, "ground", Vector3(0.08, 0.10, 0.12))
        "fog":
            # fog color r g b density 0.012
            environment["fog_color"] = vec3_after(tokens, "color", Vector3(0.62, 0.72, 0.84))
            environment["fog_density"] = float_after(tokens, "density", 0.006)
        "sun":
            # sun rot x y z color r g b intensity 0.8 shadow 1
            environment["sun_rot"] = vec3_after(tokens, "rot", Vector3(-52.0, -32.0, 0.0))
            environment["sun_color"] = vec3_after(tokens, "color", Vector3.ONE)
            environment["sun_intensity"] = float_after(tokens, "intensity", 1.25)
            environment["sun_shadow"] = float_after(tokens, "shadow", 1.0)
        "ambient":
            # ambient color r g b energy 0.35
            environment["ambient_color"] = vec3_after(tokens, "color", Vector3(0.6, 0.7, 0.85))
            environment["ambient_energy"] = float_after(tokens, "energy", 0.6)
        "music":
            # music assets/sounds/noche.wav volume -18
            if tokens.size() > 1:
                environment["music"] = tokens[1]
                environment["music_volume"] = float_after(tokens, "volume", -16.0)
        "postprocess":
            # postprocess exposure 1.0 glow 1 glow_intensity 0.55 glow_strength 0.85 glow_bloom 0.08
            environment["tonemap_exposure"] = clampf(float_after(tokens, "exposure", 1.0), 0.1, 4.0)
            environment["glow_enabled"] = float_after(tokens, "glow", 1.0) > 0.5
            environment["glow_intensity"] = clampf(float_after(tokens, "glow_intensity", 0.55), 0.0, 2.0)
            environment["glow_strength"] = clampf(float_after(tokens, "glow_strength", 0.85), 0.0, 2.0)
            environment["glow_bloom"] = clampf(float_after(tokens, "glow_bloom", 0.08), 0.0, 1.0)

func define_meta(tokens: PackedStringArray) -> void:
    # meta author "Tu nombre" / meta description "..." / meta players 4-12
    if tokens.size() > 2:
        meta[tokens[1]] = tokens[2]

func _process(delta: float) -> void:
    if flicker_lights.is_empty():
        return
    flicker_time += delta
    for entry in flicker_lights:
        var light := entry["light"] as Light3D
        if light == null or not light.visible:
            continue
        var t: float = flicker_time * float(entry["speed"]) + float(entry["phase"])
        var wave: float = 0.5 + 0.5 * sin(t) * sin(t * 2.7 + 1.3)
        if randf() < 0.04:
            wave *= randf_range(0.15, 0.6)
        light.light_energy = float(entry["base"]) * (1.0 - float(entry["amount"]) * wave)

# ---------- Materiales ----------

func define_texture(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 3:
        push_warning("MapBuilder %s: texture necesita nombre y ruta" % source_location(line_no))
        return
    var path: String = tokens[2]
    if not path.begins_with("res://"):
        path = "res://" + path
    var mat := StandardMaterial3D.new()
    var tex: Texture2D = load(path) as Texture2D
    if tex == null:
        report_map_issue(line_no, "no existe la textura %s" % path)
        mat.albedo_color = Color(1.0, 0.0, 1.0)
    else:
        mat.albedo_texture = tex
    mat.texture_repeat = true
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    var uv: Vector2 = uv_after(tokens, Vector2.ONE)
    mat.uv1_scale = Vector3(uv.x, uv.y, 1.0)
    mat.roughness = float_after(tokens, "rough", 0.85)
    mat.metallic = float_after(tokens, "metal", 0.0)
    var surface: String = string_after(tokens, "surface", "default")
    mat.set_meta("surface", surface)
    mat.set_meta("penetration_resistance", maxf(0.0, float_after(tokens, "resistance", 1.0)))
    var tex_alpha: float = float_after(tokens, "alpha", 1.0)
    if tex_alpha < 1.0:
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.albedo_color = Color(1.0, 1.0, 1.0, tex_alpha)
    materials[tokens[1]] = {"material": mat, "uv": uv, "uvrot": float_after(tokens, "uvrot", 0.0)}

func define_color(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 5:
        push_warning("MapBuilder %s: color necesita nombre y r g b" % source_location(line_no))
        return
    var alpha: float = float_after(tokens, "alpha", 1.0)
    var color := Color(tokens[2].to_float(), tokens[3].to_float(), tokens[4].to_float(), alpha)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    if alpha < 1.0:
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.roughness = float_after(tokens, "rough", 0.8)
    mat.metallic = float_after(tokens, "metal", 0.0)
    mat.set_meta("surface", string_after(tokens, "surface", "default"))
    mat.set_meta("penetration_resistance", maxf(0.0, float_after(tokens, "resistance", 1.0)))
    var glow: float = float_after(tokens, "glow", 0.0)
    if glow > 0.0:
        mat.emission_enabled = true
        mat.emission = color
        mat.emission_energy_multiplier = glow
        mat.set_meta("glow_range", maxf(0.0, float_after(tokens, "glow_range", 4.0)))
    materials[tokens[1]] = {"material": mat, "uv": Vector2.ONE, "uvrot": 0.0}

func material_info(mat_name: String, line_no: int) -> Dictionary:
    if materials.has(mat_name):
        return materials[mat_name]
    report_map_issue(line_no, "material '%s' no definido, uso magenta" % mat_name)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(1.0, 0.0, 1.0)
    var info := {"material": mat, "uv": Vector2.ONE, "uvrot": 0.0}
    materials[mat_name] = info
    return info

func get_material(mat_name: String, line_no: int) -> Material:
    return material_info(mat_name, line_no)["material"] as Material

# Material para mallas con UV propio: la escala va en los UV de la malla,
# asi que el material va con uv1_scale a 1. Se cachea por material.
func material_for_uv(mat_name: String, line_no: int) -> Material:
    if material_cache.has(mat_name):
        return material_cache[mat_name] as Material
    var base: Material = get_material(mat_name, line_no)
    var mat: StandardMaterial3D = base.duplicate() as StandardMaterial3D
    if mat:
        mat.uv1_scale = Vector3.ONE
        material_cache[mat_name] = mat
        return mat
    return base

# Opciones UV de una linea: devuelve cara -> Vector3(escala_x, escala_y, rot).
#   uv 4 2            escala para todas las caras (uv 4 = 4 4)
#   uvrot 90          rotacion de textura para todas las caras
#   uvface top 1 10 0 solo esa cara; el ultimo numero es su rotacion
# Caras: top bottom front(+z) back(-z) left(-x) right(+x) slope(cuna)
# Alias: side = left+right, ends = front+back, all = todas.
func parse_uv_options(tokens: PackedStringArray, mat_name: String, line_no: int) -> Dictionary:
    var info: Dictionary = material_info(mat_name, line_no)
    var base_uv: Vector2 = info["uv"]
    var base_rot: float = float(info["uvrot"])
    var options: Dictionary = {}
    for face in ALL_FACES:
        options[face] = Vector3(base_uv.x, base_uv.y, base_rot)
    var uv_idx: int = tokens.find("uv")
    if uv_idx != -1 and uv_idx + 1 < tokens.size():
        var sx: float = tokens[uv_idx + 1].to_float()
        var sy: float = sx
        if uv_idx + 2 < tokens.size() and tokens[uv_idx + 2].is_valid_float():
            sy = tokens[uv_idx + 2].to_float()
        for face in ALL_FACES:
            options[face] = Vector3(sx, sy, base_rot)
    if tokens.has("uvrot"):
        var rot: float = float_after(tokens, "uvrot", base_rot)
        for face in ALL_FACES:
            var opt: Vector3 = options[face]
            options[face] = Vector3(opt.x, opt.y, rot)
    for i in range(tokens.size()):
        if tokens[i] != "uvface" or i + 3 >= tokens.size():
            continue
        var face_name: String = tokens[i + 1].to_lower()
        var sx2: float = tokens[i + 2].to_float()
        var sy2: float = tokens[i + 3].to_float()
        var rot2: float = base_rot
        if i + 4 < tokens.size() and tokens[i + 4].is_valid_float():
            rot2 = tokens[i + 4].to_float()
        var faces: Array = []
        match face_name:
            "side":
                faces = ["left", "right"]
            "ends":
                faces = ["front", "back"]
            "all":
                faces = ALL_FACES.duplicate()
            _:
                faces = [face_name]
        for face in faces:
            if options.has(face):
                options[face] = Vector3(sx2, sy2, rot2)
            else:
                report_map_issue(line_no, "cara UV desconocida '%s'" % face)
    return options

func transform_uv(uv: Vector2, opt: Vector3) -> Vector2:
    var scaled := Vector2(uv.x * opt.x, uv.y * opt.y)
    if absf(opt.z) < 0.001:
        return scaled
    var center := Vector2(opt.x, opt.y) * 0.5
    var ang: float = deg_to_rad(opt.z)
    var d: Vector2 = scaled - center
    return center + Vector2(d.x * cos(ang) - d.y * sin(ang), d.x * sin(ang) + d.y * cos(ang))

# ---------- Mallas con UV por cara ----------

func make_mesh(faces: Array, uv_options: Dictionary) -> ArrayMesh:
    var verts := PackedVector3Array()
    var normals := PackedVector3Array()
    var uvs := PackedVector2Array()
    var indices := PackedInt32Array()
    for face in faces:
        var face_name: String = face["name"]
        var normal: Vector3 = face["normal"]
        var face_verts: Array = face["verts"]
        var face_uvs: Array = face["uvs"]
        var opt: Vector3 = uv_options.get(face_name, Vector3(1.0, 1.0, 0.0))
        var base: int = verts.size()
        for j in range(face_verts.size()):
            verts.append(face_verts[j])
            normals.append(normal)
            uvs.append(transform_uv(face_uvs[j], opt))
        # Godot usa winding horario para las caras frontales y los vertices
        # de cada cara van en sentido antihorario vistos desde fuera, asi
        # que los triangulos se emiten al reves. Si no, se ve el interior.
        if face_verts.size() == 4:
            indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
        else:
            indices.append_array(PackedInt32Array([base, base + 2, base + 1]))
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_INDEX] = indices
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    return mesh

func make_box_mesh(size: Vector3, uv_options: Dictionary) -> ArrayMesh:
    var cache_key := geometry_mesh_cache_key("box", size, uv_options)
    if geometry_mesh_cache.has(cache_key):
        return geometry_mesh_cache[cache_key] as ArrayMesh
    var hx: float = size.x * 0.5
    var hy: float = size.y * 0.5
    var hz: float = size.z * 0.5
    var faces: Array = [
        {"name": "top", "normal": Vector3.UP,
            "verts": [Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz)],
            "uvs": [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]},
        {"name": "bottom", "normal": Vector3.DOWN,
            "verts": [Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz)],
            "uvs": [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]},
        {"name": "front", "normal": Vector3.BACK,
            "verts": [Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)],
            "uvs": [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]},
        {"name": "back", "normal": Vector3.FORWARD,
            "verts": [Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz)],
            "uvs": [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]},
        {"name": "right", "normal": Vector3.RIGHT,
            "verts": [Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz)],
            "uvs": [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]},
        {"name": "left", "normal": Vector3.LEFT,
            "verts": [Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz)],
            "uvs": [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]},
    ]
    var mesh := make_mesh(faces, uv_options)
    geometry_mesh_cache[cache_key] = mesh
    return mesh

func geometry_mesh_cache_key(kind: String, size: Vector3, uv_options: Dictionary) -> String:
    return "%s:%s:%s" % [kind, str(size), str(uv_options)]

# Cuna: arista alta atras (-z), pendiente bajando hacia +z, base plana.
# Con rot 0 180 0 la pendiente sube hacia +z; rot 0 90 0 sube hacia +x.
func wedge_points(size: Vector3) -> PackedVector3Array:
    var hx: float = size.x * 0.5
    var hy: float = size.y * 0.5
    var hz: float = size.z * 0.5
    return PackedVector3Array([
        Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz),
        Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz),
        Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz),
    ])

func make_wedge_mesh(size: Vector3, uv_options: Dictionary) -> ArrayMesh:
    var cache_key := geometry_mesh_cache_key("wedge", size, uv_options)
    if geometry_mesh_cache.has(cache_key):
        return geometry_mesh_cache[cache_key] as ArrayMesh
    var p: PackedVector3Array = wedge_points(size)
    var slope_normal := Vector3(0.0, size.z, size.y).normalized()
    var faces: Array = [
        {"name": "bottom", "normal": Vector3.DOWN,
            "verts": [p[3], p[0], p[1], p[2]],
            "uvs": [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]},
        {"name": "back", "normal": Vector3.FORWARD,
            "verts": [p[1], p[0], p[4], p[5]],
            "uvs": [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]},
        {"name": "slope", "normal": slope_normal,
            "verts": [p[3], p[2], p[5], p[4]],
            "uvs": [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]},
        {"name": "left", "normal": Vector3.LEFT,
            "verts": [p[0], p[3], p[4]],
            "uvs": [Vector2(0, 1), Vector2(1, 1), Vector2(0, 0)]},
        {"name": "right", "normal": Vector3.RIGHT,
            "verts": [p[2], p[1], p[5]],
            "uvs": [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]},
    ]
    var mesh := make_mesh(faces, uv_options)
    geometry_mesh_cache[cache_key] = mesh
    return mesh

# ---------- Geometria ----------

func build_box(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder %s: box necesita material" % source_location(line_no))
        return
    var pos: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var size: Vector3 = vec3_after(tokens, "size", Vector3.ONE)
    var rot_deg: Vector3 = vec3_after(tokens, "rot", Vector3.ZERO)
    var uv_options: Dictionary = parse_uv_options(tokens, tokens[1], line_no)
    var mesh: ArrayMesh = make_box_mesh(size, uv_options)
    var node := add_box_to(self, pos, size, material_for_uv(tokens[1], line_no), rot_deg, not tokens.has("nocollide"), mesh)
    register_name(tokens, node)
    register_static_batch_candidate(tokens, node)

func build_wedge(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder %s: wedge necesita material" % source_location(line_no))
        return
    var pos: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var size: Vector3 = vec3_after(tokens, "size", Vector3.ONE)
    var rot_deg: Vector3 = vec3_after(tokens, "rot", Vector3.ZERO)
    var uv_options: Dictionary = parse_uv_options(tokens, tokens[1], line_no)
    var root_node: Node3D
    if tokens.has("nocollide"):
        root_node = Node3D.new()
    else:
        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        var shape := CollisionShape3D.new()
        var convex := ConvexPolygonShape3D.new()
        convex.points = wedge_points(size)
        shape.shape = convex
        body.add_child(shape)
        root_node = body
    root_node.position = pos
    root_node.rotation_degrees = rot_deg
    add_child(root_node)
    var instance := MeshInstance3D.new()
    instance.mesh = make_wedge_mesh(size, uv_options)
    instance.material_override = material_for_uv(tokens[1], line_no)
    root_node.add_child(instance)
    add_local_glow(root_node, instance.material_override)
    register_name(tokens, root_node)
    register_static_batch_candidate(tokens, root_node)

# Escalera de peldaños macizos: sube hacia -z, como la cuna.
# pos es el centro de todo el bloque, size el total, steps los peldaños.
func build_stairs(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder %s: stairs necesita material" % source_location(line_no))
        return
    var pos: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var size: Vector3 = vec3_after(tokens, "size", Vector3(3, 3, 6))
    var rot_deg: Vector3 = vec3_after(tokens, "rot", Vector3.ZERO)
    var steps: int = maxi(1, int(float_after(tokens, "steps", 6.0)))
    var uv_options: Dictionary = parse_uv_options(tokens, tokens[1], line_no)
    var parent := Node3D.new()
    parent.position = pos
    parent.rotation_degrees = rot_deg
    add_child(parent)
    register_name(tokens, parent)
    var depth: float = size.z / float(steps)
    for i in range(steps):
        var height: float = size.y * float(i + 1) / float(steps)
        var step_size := Vector3(size.x, height, depth)
        var step_pos := Vector3(0.0, -size.y * 0.5 + height * 0.5, size.z * 0.5 - depth * (float(i) + 0.5))
        var mesh: ArrayMesh = make_box_mesh(step_size, uv_options)
        add_box_to(parent, step_pos, step_size, material_for_uv(tokens[1], line_no), Vector3.ZERO, not tokens.has("nocollide"), mesh)
    register_static_batch_candidate(tokens, parent)

func build_cylinder(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder %s: cylinder necesita material" % source_location(line_no))
        return
    var pos: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var radius: float = float_after(tokens, "radius", 0.5)
    var height: float = float_after(tokens, "height", 1.0)
    var rot_deg: Vector3 = vec3_after(tokens, "rot", Vector3.ZERO)
    var sides: int = int(float_after(tokens, "sides", 12.0))
    var root_node: Node3D
    if tokens.has("nocollide"):
        root_node = Node3D.new()
    else:
        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        var shape := CollisionShape3D.new()
        var cyl_shape := CylinderShape3D.new()
        cyl_shape.radius = radius
        cyl_shape.height = height
        shape.shape = cyl_shape
        body.add_child(shape)
        root_node = body
    root_node.position = pos
    root_node.rotation_degrees = rot_deg
    add_child(root_node)
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = maxi(sides, 3)
    var instance := MeshInstance3D.new()
    instance.mesh = mesh
    instance.material_override = get_material(tokens[1], line_no)
    root_node.add_child(instance)
    add_local_glow(root_node, instance.material_override)
    register_name(tokens, root_node)
    register_static_batch_candidate(tokens, root_node)


func build_sphere(tokens: PackedStringArray, line_no: int) -> void:
    # sphere material pos x y z radius 2 rot x y z sides 16
    if tokens.size() < 2:
        push_warning("MapBuilder %s: sphere necesita material" % source_location(line_no))
        return
    var radius: float = float_after(tokens, "radius", 1.0)
    var root_node: Node3D
    if tokens.has("nocollide"):
        root_node = Node3D.new()
    else:
        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        var shape := CollisionShape3D.new()
        var sphere_shape := SphereShape3D.new()
        sphere_shape.radius = radius
        shape.shape = sphere_shape
        body.add_child(shape)
        root_node = body
    root_node.position = vec3_after(tokens, "pos", Vector3.ZERO)
    root_node.rotation_degrees = vec3_after(tokens, "rot", Vector3.ZERO)
    add_child(root_node)
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    mesh.radial_segments = maxi(6, int(float_after(tokens, "sides", 20.0)))
    mesh.rings = maxi(4, int(float_after(tokens, "sides", 20.0)) / 2)
    var instance := MeshInstance3D.new()
    instance.mesh = mesh
    instance.material_override = get_material(tokens[1], line_no)
    root_node.add_child(instance)
    add_local_glow(root_node, instance.material_override)
    register_name(tokens, root_node)
    register_static_batch_candidate(tokens, root_node)

func build_cone(tokens: PackedStringArray, line_no: int) -> void:
    # cone material pos x y z radius 5 height 4 rot x y z sides 14
    if tokens.size() < 2:
        push_warning("MapBuilder %s: cone necesita material" % source_location(line_no))
        return
    var radius: float = float_after(tokens, "radius", 1.0)
    var height: float = float_after(tokens, "height", 2.0)
    var sides: int = maxi(5, int(float_after(tokens, "sides", 14.0)))
    var root_node: Node3D
    if tokens.has("nocollide"):
        root_node = Node3D.new()
    else:
        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        var shape := CollisionShape3D.new()
        var convex := ConvexPolygonShape3D.new()
        var points := PackedVector3Array()
        points.append(Vector3(0.0, height * 0.5, 0.0))
        for i in range(sides):
            var angle: float = TAU * float(i) / float(sides)
            points.append(Vector3(cos(angle) * radius, -height * 0.5, sin(angle) * radius))
        convex.points = points
        shape.shape = convex
        body.add_child(shape)
        root_node = body
    root_node.position = vec3_after(tokens, "pos", Vector3.ZERO)
    root_node.rotation_degrees = vec3_after(tokens, "rot", Vector3.ZERO)
    add_child(root_node)
    var mesh := CylinderMesh.new()
    mesh.top_radius = 0.0
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = sides
    var instance := MeshInstance3D.new()
    instance.mesh = mesh
    instance.material_override = get_material(tokens[1], line_no)
    root_node.add_child(instance)
    add_local_glow(root_node, instance.material_override)
    register_name(tokens, root_node)
    register_static_batch_candidate(tokens, root_node)

func build_model(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        report_map_issue(line_no, "model necesita una ruta local a una escena GLB/Gltf/TSCN")
        return
    var model_path: String = tokens[1]
    if not model_path.begins_with("res://"):
        model_path = "res://" + model_path.trim_prefix("/")
    var model_scale: Vector3 = vec3_after(tokens, "scale", Vector3.ONE)
    if model_scale.x <= 0.0 or model_scale.y <= 0.0 or model_scale.z <= 0.0:
        report_map_issue(line_no, "model requiere escala positiva en los tres ejes")
        return
    var extension: String = model_path.get_extension().to_lower()
    if extension not in ["glb", "gltf", "tscn"]:
        report_map_issue(line_no, "model solo admite recursos locales .glb, .gltf o .tscn")
        return
    if not ResourceLoader.exists(model_path):
        report_map_issue(line_no, "no existe el modelo %s" % model_path)
        return
    var packed_scene := ResourceLoader.load(model_path) as PackedScene
    if packed_scene == null:
        report_map_issue(line_no, "no se pudo cargar la escena del modelo %s" % model_path)
        return
    var instance: Node = packed_scene.instantiate()
    var model_root := instance as Node3D
    if model_root == null:
        instance.free()
        report_map_issue(line_no, "la raíz de %s debe ser Node3D" % model_path)
        return
    var bounds: AABB = model_scene_local_bounds(model_root)
    if bounds.size.length_squared() <= 0.000001:
        model_root.free()
        report_map_issue(line_no, "el modelo %s no contiene mallas con volumen" % model_path)
        return
    model_root.name = "Model_" + model_path.get_file().get_basename()
    model_root.position = vec3_after(tokens, "pos", Vector3.ZERO)
    model_root.rotation_degrees = vec3_after(tokens, "rot", Vector3.ZERO)
    model_root.scale = model_scale
    if not tokens.has("nocollide"):
        var body := StaticBody3D.new()
        body.name = "ModelCollision"
        body.collision_layer = 1
        body.collision_mask = 0
        var shape := CollisionShape3D.new()
        shape.name = "ModelBounds"
        var box := BoxShape3D.new()
        box.size = Vector3(maxf(bounds.size.x, 0.05), maxf(bounds.size.y, 0.05), maxf(bounds.size.z, 0.05))
        shape.shape = box
        shape.position = bounds.position + bounds.size * 0.5
        body.add_child(shape)
        model_root.add_child(body)
    add_child(model_root)
    register_name(tokens, model_root)

func model_scene_local_bounds(model_root: Node3D) -> AABB:
    var mesh_nodes: Array[Node] = []
    if model_root is MeshInstance3D:
        mesh_nodes.append(model_root)
    mesh_nodes.append_array(model_root.find_children("*", "MeshInstance3D", true, false))
    var combined := AABB()
    var has_bounds := false
    for candidate in mesh_nodes:
        var mesh_instance := candidate as MeshInstance3D
        if mesh_instance == null or mesh_instance.mesh == null:
            continue
        var relative := Transform3D.IDENTITY
        var cursor: Node = mesh_instance
        while cursor != null and cursor != model_root:
            var spatial := cursor as Node3D
            if spatial == null:
                break
            relative = spatial.transform * relative
            cursor = spatial.get_parent()
        if cursor != model_root:
            continue
        var transformed_bounds: AABB = transform_aabb(mesh_instance.get_aabb(), relative)
        if has_bounds:
            combined = combined.merge(transformed_bounds)
        else:
            combined = transformed_bounds
            has_bounds = true
    return combined

func transform_aabb(bounds: AABB, transform: Transform3D) -> AABB:
    var corners: Array[Vector3] = [
        Vector3(bounds.position.x, bounds.position.y, bounds.position.z),
        Vector3(bounds.position.x + bounds.size.x, bounds.position.y, bounds.position.z),
        Vector3(bounds.position.x, bounds.position.y + bounds.size.y, bounds.position.z),
        Vector3(bounds.position.x, bounds.position.y, bounds.position.z + bounds.size.z),
        Vector3(bounds.position.x + bounds.size.x, bounds.position.y + bounds.size.y, bounds.position.z),
        Vector3(bounds.position.x + bounds.size.x, bounds.position.y, bounds.position.z + bounds.size.z),
        Vector3(bounds.position.x, bounds.position.y + bounds.size.y, bounds.position.z + bounds.size.z),
        Vector3(bounds.position.x + bounds.size.x, bounds.position.y + bounds.size.y, bounds.position.z + bounds.size.z),
    ]
    var transformed := AABB(transform * corners[0], Vector3.ZERO)
    for index in range(1, corners.size()):
        transformed = transformed.expand(transform * corners[index])
    return transformed

func build_clip(tokens: PackedStringArray, _line_no: int, bullets_only: bool) -> void:
    # clip pos x y z size x y z rot x y z: muro invisible que bloquea todo.
    # bulletclip: solo bloquea disparos (capa 8), los jugadores pasan.
    var body := StaticBody3D.new()
    body.collision_layer = 8 if bullets_only else 1
    body.collision_mask = 0
    body.position = vec3_after(tokens, "pos", Vector3.ZERO)
    body.rotation_degrees = vec3_after(tokens, "rot", Vector3.ZERO)
    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = vec3_after(tokens, "size", Vector3.ONE)
    shape.shape = box_shape
    body.add_child(shape)
    add_child(body)
    register_name(tokens, body)

func build_sign(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder %s: sign necesita texto entre comillas" % source_location(line_no))
        return
    var pos: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var yaw_deg: float = float_after(tokens, "yaw", 0.0)
    var col: Vector3 = vec3_after(tokens, "color", Vector3(0.85, 0.96, 1.0))
    var label := Label3D.new()
    label.text = tokens[1]
    label.position = pos
    label.rotation_degrees.y = yaw_deg
    label.font_size = 72
    label.pixel_size = 0.0085
    label.modulate = Color(col.x, col.y, col.z)
    label.outline_size = 10
    label.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
    add_child(label)

func build_ladder(tokens: PackedStringArray, line_no: int) -> void:
    var center: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var top_y: float = float_after(tokens, "top", 3.0)
    var normal: Vector3 = vec3_after(tokens, "normal", Vector3(0, 0, 1)).normalized()
    var mat: Material = get_material(string_after(tokens, "mat", ""), line_no)
    var side: Vector3 = Vector3(-normal.z, 0.0, normal.x)
    for offset in [-0.36, 0.36]:
        var rail_pos: Vector3 = center + side * offset + normal * 0.10
        rail_pos.y = top_y * 0.5
        add_box_to(self, rail_pos, Vector3(0.09, top_y, 0.09), mat, Vector3.ZERO, true)
    var y: float = 0.35
    while y < top_y:
        var rung_pos: Vector3 = center + normal * 0.10
        rung_pos.y = y
        var rung_size := Vector3(0.78, 0.07, 0.07)
        if absf(normal.x) > 0.5:
            rung_size = Vector3(0.07, 0.07, 0.78)
        add_box_to(self, rung_pos, rung_size, mat, Vector3.ZERO, true)
        y += 0.38
    var area := Area3D.new()
    area.collision_layer = 8
    area.collision_mask = 0
    area.monitoring = false
    area.monitorable = true
    area.position = center + normal * 0.42
    area.position.y = top_y * 0.5 + 0.35
    area.set_meta("ladder_normal", normal)
    area.set_meta("ladder_top_y", top_y)
    add_child(area)
    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = Vector3(1.7, top_y + 1.1, 1.7)
    shape.shape = box_shape
    area.add_child(shape)

func add_box_to(parent: Node, pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3, collision: bool, mesh_override: Mesh = null) -> Node3D:
    var root_node: Node3D
    if collision:
        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        var shape := CollisionShape3D.new()
        var box_shape := BoxShape3D.new()
        box_shape.size = size
        shape.shape = box_shape
        body.add_child(shape)
        root_node = body
    else:
        root_node = Node3D.new()
    root_node.position = pos
    root_node.rotation_degrees = rot_deg
    parent.add_child(root_node)
    var instance := MeshInstance3D.new()
    if mesh_override:
        instance.mesh = mesh_override
    else:
        var mesh := BoxMesh.new()
        mesh.size = size
        instance.mesh = mesh
    instance.material_override = mat
    root_node.add_child(instance)
    add_local_glow(root_node, mat)
    return root_node


# ---------- Luces, particulas, sonido, decals, rompibles, zonas, triggers ----------

func report_map_issue(line_no: int, message: String, severity: String = "warning") -> void:
    var global_issue: bool = line_no <= 0
    var source_path: String = root_map_path if global_issue else active_source_path
    var source_line: int = 0 if global_issue else (active_source_line if active_source_line > 0 else line_no)
    var entry := {"path": source_path, "line": source_line, "message": message, "severity": severity}
    diagnostics.append(entry)
    var text: String = "%s%s: %s" % [entry["path"], " (global)" if global_issue else ":%d" % int(entry["line"]), message]
    if severity == "error":
        push_error(text)
    else:
        push_warning(text)

func count_map_complexity() -> int:
    var count: int = find_children("*", "MeshInstance3D", true, false).size()
    count += find_children("*", "OmniLight3D", true, false).size()
    count += find_children("*", "SpotLight3D", true, false).size()
    count += find_children("*", "GPUParticles3D", true, false).size()
    for body in find_children("*", "StaticBody3D", true, false):
        var mesh_children: Array[Node] = body.find_children("*", "MeshInstance3D", true, false)
        if mesh_children.is_empty():
            count += 1
    return count

func add_local_glow(parent: Node3D, mat: Material) -> void:
    var standard := mat as StandardMaterial3D
    if standard == null or not standard.emission_enabled or float(standard.get_meta("glow_range", 0.0)) <= 0.0:
        return
    var light := OmniLight3D.new()
    light.light_color = standard.emission
    light.light_energy = minf(1.5, standard.emission_energy_multiplier * 0.22)
    light.omni_range = float(standard.get_meta("glow_range", 4.0))
    light.shadow_enabled = false
    parent.add_child(light)

func register_static_batch_candidate(tokens: PackedStringArray, root_node: Node3D) -> void:
    if tokens.is_empty() or tokens[0] not in ["box", "wedge", "stairs", "cylinder", "sphere", "cone"] or string_after(tokens, "name", "") != "":
        return
    var visuals: Array[Node] = root_node.find_children("*", "MeshInstance3D", true, false)
    for visual_node in visuals:
        var visual := visual_node as MeshInstance3D
        var material := visual.material_override as StandardMaterial3D
        if visual.mesh == null or material == null or material.emission_enabled or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
            continue
        if visual.mesh.get_surface_count() == 0:
            continue
        var transform := static_batch_local_transform(visual)
        var arrays: Array = visual.mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
        var chunk := static_batch_chunk_key(transform.origin)
        var geometry_hash: int = hash(vertices) * 31 + hash(uvs)
        static_batch_candidates.append({
            "visual": visual,
            "mesh": visual.mesh,
            "material": material,
            "transform": transform,
            "vertices": vertices,
            "uvs": uvs,
            "geometry_hash": geometry_hash,
            "group": "%d:%s" % [material.get_instance_id(), chunk],
        })

func static_batch_local_transform(visual: Node3D) -> Transform3D:
    var result := visual.transform
    var current: Node = visual.get_parent()
    while current != null and current != self:
        var current_3d := current as Node3D
        if current_3d == null:
            break
        result = current_3d.transform * result
        current = current_3d.get_parent()
    return result

func static_batch_chunk_key(origin: Vector3) -> String:
    return "%d:%d:%d" % [floori(origin.x / 24.0), floori(origin.y / 12.0), floori(origin.z / 24.0)]

func finalize_static_batches() -> void:
    var groups: Dictionary = {}
    for candidate in static_batch_candidates:
        var group_key := str(candidate["group"])
        if not groups.has(group_key):
            groups[group_key] = []
        groups[group_key].append(candidate)
    for group_value in groups.values():
        var groups_by_hash: Dictionary = {}
        var geometry_groups: Array[Array] = []
        for candidate in group_value:
            var geometry_hash: int = int(candidate["geometry_hash"])
            var hash_bucket: Array = groups_by_hash.get(geometry_hash, [])
            var matched := false
            for group_index in range(hash_bucket.size()):
                var identical: Array = hash_bucket[group_index]
                var representative: Dictionary = identical[0]
                if representative["vertices"] == candidate["vertices"] and representative["uvs"] == candidate["uvs"]:
                    identical.append(candidate)
                    matched = true
                    break
            if not matched:
                var identical: Array = [candidate]
                hash_bucket.append(identical)
                geometry_groups.append(identical)
            groups_by_hash[geometry_hash] = hash_bucket
        var remaining: Array[Dictionary] = []
        for identical in geometry_groups:
            if identical.size() >= 2 and create_static_multimesh_batch(identical):
                continue
            remaining.append_array(identical)
        if remaining.size() >= 2:
            create_static_merged_batch(remaining)

func create_static_multimesh_batch(candidates: Array) -> bool:
    var source_mesh := candidates[0]["mesh"] as Mesh
    var batch := MultiMesh.new()
    batch.transform_format = MultiMesh.TRANSFORM_3D
    batch.mesh = source_mesh
    batch.instance_count = candidates.size()
    for index in range(candidates.size()):
        batch.set_instance_transform(index, candidates[index]["transform"])
    var instance := MultiMeshInstance3D.new()
    instance.name = "StaticInstances_%d" % static_batches_created
    instance.multimesh = batch
    instance.material_override = candidates[0]["material"]
    add_child(instance)
    for candidate in candidates:
        (candidate["visual"] as MeshInstance3D).visible = false
    static_batches_created += 1
    static_sources_batched += candidates.size()
    static_instanced_sources += candidates.size()
    return true

func create_static_merged_batch(candidates: Array[Dictionary]) -> bool:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for candidate in candidates:
        var source_mesh := candidate["mesh"] as Mesh
        for surface_index in range(source_mesh.get_surface_count()):
            surface.append_from(source_mesh, surface_index, candidate["transform"])
    surface.set_material(candidates[0]["material"])
    var combined := surface.commit()
    if combined == null or combined.get_surface_count() == 0:
        return false
    var instance := MeshInstance3D.new()
    instance.name = "StaticBatch_%d" % static_batches_created
    instance.mesh = combined
    instance.material_override = candidates[0]["material"]
    add_child(instance)
    for candidate in candidates:
        (candidate["visual"] as MeshInstance3D).visible = false
    static_batches_created += 1
    static_sources_batched += candidates.size()
    static_merged_batches += 1
    return true

func register_name(tokens: PackedStringArray, node: Node3D) -> void:
    var obj_name: String = string_after(tokens, "name", "")
    if obj_name != "":
        if named_objects.has(obj_name):
            report_map_issue(0, "nombre de objeto duplicado '%s'" % obj_name)
        node.name = obj_name
        named_objects[obj_name] = node

func build_light(tokens: PackedStringArray, line_no: int) -> void:
    # light pos ... type omni|spot; spot usa direction y angle.
    var light: Light3D
    var light_type: String = string_after(tokens, "type", "omni")
    if light_type == "spot":
        var spot := SpotLight3D.new()
        spot.spot_angle = clampf(float_after(tokens, "angle", 35.0), 1.0, 89.0)
        spot.spot_range = maxf(0.1, float_after(tokens, "range", 8.0))
        light = spot
    elif light_type == "omni":
        var omni := OmniLight3D.new()
        omni.omni_range = maxf(0.1, float_after(tokens, "range", float_after(tokens, "radius", 8.0)))
        light = omni
    else:
        report_map_issue(line_no, "tipo de luz desconocido '%s'" % light_type)
        return
    light.position = vec3_after(tokens, "pos", Vector3.ZERO)
    var col: Vector3 = vec3_after(tokens, "color", Vector3(1.0, 0.9, 0.75))
    light.light_color = Color(col.x, col.y, col.z)
    light.light_energy = float_after(tokens, "intensity", 1.2)
    light.shadow_enabled = float_after(tokens, "shadow", 0.0) > 0.5
    if light is SpotLight3D:
        var direction: Vector3 = vec3_after(tokens, "direction", Vector3(0.0, -1.0, 0.0)).normalized()
        if direction.length() > 0.001:
            (light as SpotLight3D).look_at((light as SpotLight3D).position + direction, Vector3.UP)
    add_child(light)
    register_name(tokens, light)
    var flicker: float = float_after(tokens, "flicker", 0.0)
    if flicker > 0.0:
        flicker_lights.append({"light": light, "base": light.light_energy, "amount": clampf(flicker, 0.0, 1.0), "speed": float_after(tokens, "flicker_speed", 9.0), "phase": randf() * 100.0})

func build_particle(tokens: PackedStringArray, _line_no: int) -> void:
    # particle pos x y z type snow|smoke|spark|confetti count 200 rate 40
    #          size 0.08 area 20 1 20 color r g b speed 1.2 lifetime 4
    var ptype: String = string_after(tokens, "type", "snow")
    var particles := GPUParticles3D.new()
    particles.position = vec3_after(tokens, "pos", Vector3.ZERO)
    particles.amount = maxi(1, int(float_after(tokens, "count", 160.0)))
    particles.lifetime = float_after(tokens, "lifetime", 4.0)
    particles.local_coords = false
    var process := ParticleProcessMaterial.new()
    var col: Vector3 = vec3_after(tokens, "color", Vector3(1, 1, 1))
    var alpha := 0.9
    var quad_size: float = float_after(tokens, "size", 0.08)
    match ptype:
        "smoke":
            process.direction = Vector3(0.15, 1.0, 0.0)
            process.spread = 14.0
            process.initial_velocity_min = 0.7
            process.initial_velocity_max = 1.3
            process.gravity = Vector3(0.25, 0.55, 0.0)
            process.scale_min = 1.4
            process.scale_max = 2.6
            alpha = 0.32
            if not tokens.has("color"):
                col = Vector3(0.62, 0.64, 0.68)
        "spark":
            process.direction = Vector3(0.0, 1.0, 0.0)
            process.spread = 70.0
            process.initial_velocity_min = 1.6
            process.initial_velocity_max = 3.6
            process.gravity = Vector3(0.0, -6.0, 0.0)
            process.scale_min = 0.5
            process.scale_max = 1.0
            if not tokens.has("color"):
                col = Vector3(1.0, 0.62, 0.18)
        "confetti":
            process.direction = Vector3(0.0, -1.0, 0.0)
            process.spread = 45.0
            process.initial_velocity_min = 0.5
            process.initial_velocity_max = 1.4
            process.gravity = Vector3(0.0, -1.6, 0.0)
            process.scale_min = 0.8
            process.scale_max = 1.4
            if not tokens.has("color"):
                col = Vector3(1.0, 0.45, 0.65)
        _: # snow
            process.direction = Vector3(0.12, -1.0, 0.05)
            process.spread = 12.0
            process.initial_velocity_min = 0.9
            process.initial_velocity_max = 1.7
            process.gravity = Vector3(0.0, -0.7, 0.0)
            process.scale_min = 0.6
            process.scale_max = 1.2
    var speed_mult: float = float_after(tokens, "speed", 1.0)
    process.initial_velocity_min *= speed_mult
    process.initial_velocity_max *= speed_mult
    var area: Vector3 = vec3_after(tokens, "area", Vector3.ZERO)
    if area != Vector3.ZERO:
        process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
        process.emission_box_extents = area * 0.5
    process.color = Color(col.x, col.y, col.z, alpha)
    particles.process_material = process
    var quad := QuadMesh.new()
    quad.size = Vector2(quad_size, quad_size)
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.albedo_color = Color(col.x, col.y, col.z, alpha)
    quad.material = mat
    particles.draw_pass_1 = quad
    particles.visibility_aabb = AABB(Vector3(-40, -25, -40), Vector3(80, 50, 80))
    add_child(particles)
    register_name(tokens, particles)

func build_sound(tokens: PackedStringArray, line_no: int) -> void:
    # sound pos x y z file assets/sounds/jingle.wav loop 1 volume -12 range 25
    var path: String = string_after(tokens, "file", "")
    if path == "":
        push_warning("MapBuilder %s: sound necesita file ruta" % source_location(line_no))
        return
    var stream: AudioStream = Sounds.stream_for(path)
    if stream == null:
        return
    if float_after(tokens, "loop", 0.0) > 0.5 and stream is AudioStreamWAV:
        var wav: AudioStreamWAV = (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
        wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
        wav.loop_begin = 0
        wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
        stream = wav
    var player := AudioStreamPlayer3D.new()
    player.stream = stream
    player.position = vec3_after(tokens, "pos", Vector3.ZERO)
    player.volume_db = float_after(tokens, "volume", -10.0)
    player.max_distance = float_after(tokens, "range", 30.0)
    player.unit_size = float_after(tokens, "unit", 5.0)
    player.autoplay = true
    add_child(player)
    register_name(tokens, player)

func build_decal(tokens: PackedStringArray, line_no: int) -> void:
    # decal material pos x y z size x y z rot x y z
    # La pegatina se proyecta a lo largo de su eje -Y local: para una
    # pared que mira a +z usa rot 90 0 0, para el suelo rot 0 0 0.
    if tokens.size() < 2:
        push_warning("MapBuilder %s: decal necesita material" % source_location(line_no))
        return
    var info: Dictionary = material_info(tokens[1], line_no)
    var decal := Decal.new()
    decal.position = vec3_after(tokens, "pos", Vector3.ZERO)
    decal.size = vec3_after(tokens, "size", Vector3(2.0, 1.0, 2.0))
    decal.rotation_degrees = vec3_after(tokens, "rot", Vector3.ZERO)
    var source_mat := info["material"] as StandardMaterial3D
    if source_mat and source_mat.albedo_texture:
        decal.texture_albedo = source_mat.albedo_texture
    else:
        var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
        img.fill(Color(1, 1, 1, 1))
        decal.texture_albedo = ImageTexture.create_from_image(img)
        decal.modulate = source_mat.albedo_color if source_mat else Color(1, 0, 1)
    add_child(decal)
    register_name(tokens, decal)

func build_breakable(tokens: PackedStringArray, line_no: int) -> void:
    # breakable material pos x y z size x y z rot x y z health 40 color r g b
    if tokens.size() < 2:
        push_warning("MapBuilder %s: breakable necesita material" % source_location(line_no))
        return
    var pos: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var size: Vector3 = vec3_after(tokens, "size", Vector3.ONE)
    var rot_deg: Vector3 = vec3_after(tokens, "rot", Vector3.ZERO)
    var uv_options: Dictionary = parse_uv_options(tokens, tokens[1], line_no)
    var body := StaticBody3D.new()
    body.set_script(BreakableScript)
    body.collision_layer = 1
    body.collision_mask = 0
    body.position = pos
    body.rotation_degrees = rot_deg
    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = size
    shape.shape = box_shape
    body.add_child(shape)
    var instance := MeshInstance3D.new()
    instance.mesh = make_box_mesh(size, uv_options)
    instance.material_override = material_for_uv(tokens[1], line_no)
    body.add_child(instance)
    add_local_glow(body, instance.material_override)
    add_child(body)
    body.set("health", float_after(tokens, "health", 40.0))
    var col: Vector3 = vec3_after(tokens, "color", Vector3(1.0, 0.45, 0.15))
    body.set("confetti_color", Color(col.x, col.y, col.z))
    register_name(tokens, body)

func build_training_target(tokens: PackedStringArray) -> void:
    var target := StaticBody3D.new()
    target.set_script(TrainingTargetScript)
    target.position = vec3_after(tokens, "pos", Vector3.ZERO)
    target.rotation_degrees = vec3_after(tokens, "rot", Vector3.ZERO)
    target.call(
        "configure",
        float_after(tokens, "health", 500.0),
        float_after(tokens, "reset", 2.0),
        string_after(tokens, "label", "DIANA"),
        vec3_after(tokens, "size", Vector3(1.2, 1.8, 0.2))
    )
    add_child(target)
    register_name(tokens, target)

func build_pickup(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2 or tokens[1] not in ["health", "ammo"]:
        push_warning("MapBuilder %s: pickup debe ser health o ammo" % source_location(line_no))
        return
    var pickup_type: String = tokens[1]
    var area := Area3D.new()
    area.name = "Pickup_%s_%d" % [pickup_type, pickup_count]
    area.collision_layer = 0
    area.collision_mask = 2 | 4
    area.position = vec3_after(tokens, "pos", Vector3.ZERO)
    var shape := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.72
    shape.shape = sphere
    area.add_child(shape)
    var visual := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 0.34
    mesh.height = 0.68
    visual.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.22, 0.95, 0.62) if pickup_type == "health" else Color(1.0, 0.72, 0.22)
    mat.emission_enabled = true
    mat.emission = mat.albedo_color
    mat.emission_energy_multiplier = 1.2
    visual.material_override = mat
    visual.position.y = 0.35
    area.add_child(visual)
    add_child(area)
    pickup_count += 1
    area.body_entered.connect(_on_pickup_body_entered.bind(area, visual, pickup_type, maxf(0.0, float_after(tokens, "respawn", 15.0))))
    register_name(tokens, area)

func _on_pickup_body_entered(body: Node3D, area: Area3D, visual: MeshInstance3D, pickup_type: String, respawn_time: float) -> void:
    if pickup_type == "health" and body.has_method("heal"):
        body.call("heal", 40.0)
    elif pickup_type == "ammo" and body.has_method("refill_ammo"):
        body.call("refill_ammo")
    else:
        return
    area.set_deferred("monitoring", false)
    visual.visible = false
    if respawn_time <= 0.0:
        return
    var timer := Timer.new()
    timer.one_shot = true
    timer.wait_time = respawn_time
    area.add_child(timer)
    timer.timeout.connect(func() -> void:
        if is_instance_valid(area) and is_instance_valid(visual):
            visual.visible = true
            area.set_deferred("monitoring", true)
        timer.queue_free()
    )
    timer.start()

func build_objective(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2 or tokens[1] not in ["hill", "dom"]:
        push_warning("MapBuilder %s: objective debe ser hill o dom" % source_location(line_no))
        return
    var objective := Area3D.new()
    objective.set_script(ObjectiveScript)
    objective.objective_type = tokens[1]
    objective.objective_name = string_after(tokens, "name", tokens[1].to_upper())
    objective.position = vec3_after(tokens, "pos", Vector3.ZERO)
    objective.owner_team = string_after(tokens, "team", "")
    objective.score_period = maxf(1.0, float_after(tokens, "score_time", 5.0))
    var radius: float = maxf(1.0, float_after(tokens, "radius", 5.0))
    var shape := CollisionShape3D.new()
    var cylinder := CylinderShape3D.new()
    cylinder.radius = radius
    cylinder.height = maxf(2.0, float_after(tokens, "height", 2.8))
    shape.shape = cylinder
    objective.add_child(shape)
    add_child(objective)
    objectives.append(objective)
    register_name(tokens, objective)

func build_door(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder %s: door necesita material" % source_location(line_no))
        return
    var mat: Material = get_material(tokens[1], line_no)
    var door := add_box_to(self, vec3_after(tokens, "pos", Vector3.ZERO), vec3_after(tokens, "size", Vector3(1.0, 2.2, 0.2)), mat, vec3_after(tokens, "rot", Vector3.ZERO), true)
    door.set_script(DoorScript)
    door.door_label = string_after(tokens, "label", "Puerta")
    register_name(tokens, door)

func build_repeat(tokens: PackedStringArray, line_no: int) -> void:
    # repeat N step dx dy dz <comando de geometría y sus argumentos>
    if tokens.size() < 9 or not tokens[1].is_valid_int():
        push_warning("MapBuilder %s: sintaxis repeat N step dx dy dz comando ..." % source_location(line_no))
        return
    var count: int = clampi(tokens[1].to_int(), 1, 256)
    var command_index: int = -1
    for candidate in ["box", "wedge", "stairs", "cylinder", "sphere", "cone", "breakable"]:
        var found: int = tokens.find(candidate, 2)
        if found != -1 and (command_index == -1 or found < command_index):
            command_index = found
    if command_index == -1:
        push_warning("MapBuilder %s: repeat requiere un comando geométrico" % source_location(line_no))
        return
    var step_index: int = tokens.find("step")
    if step_index == -1 or step_index + 3 >= command_index:
        push_warning("MapBuilder %s: repeat requiere step dx dy dz" % source_location(line_no))
        return
    var step := Vector3(tokens[step_index + 1].to_float(), tokens[step_index + 2].to_float(), tokens[step_index + 3].to_float())
    var shape_tokens := tokens.slice(command_index)
    for i in range(count):
        var copy_tokens: PackedStringArray = shape_tokens.duplicate()
        var pos_index: int = copy_tokens.find("pos")
        if pos_index == -1 or pos_index + 3 >= copy_tokens.size():
            push_warning("MapBuilder %s: repeat command debe declarar pos" % source_location(line_no))
            return
        var pos := Vector3(copy_tokens[pos_index + 1].to_float(), copy_tokens[pos_index + 2].to_float(), copy_tokens[pos_index + 3].to_float()) + step * float(i)
        copy_tokens[pos_index + 1] = str(pos.x)
        copy_tokens[pos_index + 2] = str(pos.y)
        copy_tokens[pos_index + 3] = str(pos.z)
        build_geometry_command(copy_tokens, line_no)

func build_geometry_command(tokens: PackedStringArray, line_no: int) -> void:
    match tokens[0]:
        "box": build_box(tokens, line_no)
        "wedge": build_wedge(tokens, line_no)
        "stairs": build_stairs(tokens, line_no)
        "cylinder": build_cylinder(tokens, line_no)
        "sphere": build_sphere(tokens, line_no)
        "cone": build_cone(tokens, line_no)
        "breakable": build_breakable(tokens, line_no)

func transform_prefab_lines(lines: PackedStringArray, offset: Vector3, rotation: Vector3) -> PackedStringArray:
    var output := PackedStringArray()
    for line in lines:
        var tokens: PackedStringArray = tokenize(line)
        if tokens.size() > 0 and tokens[0] in ["box", "wedge", "stairs", "cylinder", "sphere", "cone", "clip", "bulletclip", "sign", "ladder", "light", "particle", "sound", "decal", "breakable", "zone", "water", "snow", "pickup", "objective", "door", "spawn", "waypoint"]:
            var pos_index: int = tokens.find("pos")
            if pos_index != -1 and pos_index + 3 < tokens.size():
                var pos := Vector3(tokens[pos_index + 1].to_float(), tokens[pos_index + 2].to_float(), tokens[pos_index + 3].to_float())
                pos = Basis.from_euler(Vector3(deg_to_rad(rotation.x), deg_to_rad(rotation.y), deg_to_rad(rotation.z))) * pos + offset
                tokens[pos_index + 1] = str(pos.x)
                tokens[pos_index + 2] = str(pos.y)
                tokens[pos_index + 3] = str(pos.z)
                var rot_index: int = tokens.find("rot")
                if rot_index != -1 and rot_index + 3 < tokens.size():
                    tokens[rot_index + 1] = str(tokens[rot_index + 1].to_float() + rotation.x)
                    tokens[rot_index + 2] = str(tokens[rot_index + 2].to_float() + rotation.y)
                    tokens[rot_index + 3] = str(tokens[rot_index + 3].to_float() + rotation.z)
        var serialized := PackedStringArray()
        for token in tokens:
            serialized.append("\"" + token + "\"" if token.contains(" ") else token)
        output.append(" ".join(serialized))
    return output

func build_zone(tokens: PackedStringArray, _line_no: int) -> void:
    # zone snow|water pos x y z size x y z slow 0.55
    # Tambien vale: snow pos ... size ... / water pos ... size ...
    var ztype: String = tokens[0]
    if ztype == "zone" and tokens.size() > 1:
        ztype = tokens[1]
    var pos: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var size: Vector3 = vec3_after(tokens, "size", Vector3(6, 2, 6))
    var slow: float = float_after(tokens, "slow", 0.55 if ztype == "snow" else 0.62)
    zones.append({"type": ztype, "pos": pos, "size": size, "slow": slow})
    if not tokens.has("novisual"):
        var mat := StandardMaterial3D.new()
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.albedo_color = Color(0.75, 0.88, 1.0, 0.35) if ztype == "snow" else Color(0.10, 0.42, 0.85, 0.42)
        mat.roughness = 0.25
        add_box_to(self, pos, size, mat, Vector3.ZERO, false)

func build_trigger(tokens: PackedStringArray, line_no: int) -> void:
    # trigger pos x y z size x y z on_enter "message:Hola" once 1 team A
    # Eventos: message:texto | toggle:nombre | show:nombre | hide:nombre
    #          light:nombre:on|off|toggle | heal:50 | ammo | sound:ruta
    var event: String = string_after(tokens, "on_enter", "")
    if event == "":
        push_warning("MapBuilder %s: trigger necesita on_enter \"evento\"" % source_location(line_no))
        return
    var area := Area3D.new()
    area.collision_layer = 0
    area.collision_mask = 2 | 4
    area.position = vec3_after(tokens, "pos", Vector3.ZERO)
    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = vec3_after(tokens, "size", Vector3(4, 3, 4))
    shape.shape = box_shape
    area.add_child(shape)
    add_child(area)
    var once: bool = float_after(tokens, "once", 0.0) > 0.5
    var team_filter: String = string_after(tokens, "team", "")
    area.body_entered.connect(_on_trigger_body.bind(area, event, once, team_filter))

func _on_trigger_body(body: Node3D, area: Area3D, event: String, once: bool, team_filter: String) -> void:
    if team_filter != "" and str(body.get("team")) != team_filter:
        return
    run_event(event, body)
    if once:
        area.set_deferred("monitoring", false)

func run_event(event: String, body: Node3D) -> void:
    var parts: PackedStringArray = event.split(":", false, 2)
    if parts.is_empty():
        return
    match parts[0]:
        "message":
            if parts.size() > 1 and body.has_method("show_message"):
                body.call("show_message", parts[1])
        "toggle", "show", "hide":
            if parts.size() > 1 and named_objects.has(parts[1]):
                var node: Node3D = named_objects[parts[1]]
                var show_it: bool = parts[0] == "show" or (parts[0] == "toggle" and not node.visible)
                node.visible = show_it
                for child in node.find_children("*", "CollisionShape3D", true, false):
                    (child as CollisionShape3D).set_deferred("disabled", not show_it)
                Sounds.play_3d(self, "assets/sounds/ui_click.wav", node.global_position, -8.0, 0.8)
        "light":
            if parts.size() > 2 and named_objects.has(parts[1]):
                var light := named_objects[parts[1]] as Light3D
                if light:
                    match parts[2]:
                        "on":
                            light.visible = true
                        "off":
                            light.visible = false
                        _:
                            light.visible = not light.visible
        "heal":
            if body.has_method("heal"):
                body.call("heal", parts[1].to_float() if parts.size() > 1 else 50.0)
        "ammo":
            if body.has_method("refill_ammo"):
                body.call("refill_ammo")
        "sound":
            if parts.size() > 1:
                Sounds.play_3d(self, parts[1], body.global_position, -6.0)
        "kill", "damage":
            if body.has_method("die"):
                body.call("die", "", "Entorno")

# ---------- Parseo ----------

func tokenize(line: String) -> PackedStringArray:
    var tokens := PackedStringArray()
    var current := ""
    var in_quotes := false
    var has_token := false
    for i in range(line.length()):
        var ch: String = line.substr(i, 1)
        if ch == "\"":
            in_quotes = not in_quotes
            has_token = true
            continue
        if ch == "#" and not in_quotes:
            break
        if (ch == " " or ch == "\t" or ch == "\r") and not in_quotes:
            if has_token:
                tokens.append(current)
                current = ""
                has_token = false
        else:
            current += ch
            has_token = true
    if has_token:
        tokens.append(current)
    return tokens

func vec3_after(tokens: PackedStringArray, keyword: String, fallback: Vector3) -> Vector3:
    var idx: int = tokens.find(keyword)
    if idx == -1 or idx + 3 >= tokens.size():
        return fallback
    return Vector3(tokens[idx + 1].to_float(), tokens[idx + 2].to_float(), tokens[idx + 3].to_float())

func float_after(tokens: PackedStringArray, keyword: String, fallback: float) -> float:
    var idx: int = tokens.find(keyword)
    if idx == -1 or idx + 1 >= tokens.size():
        return fallback
    return tokens[idx + 1].to_float()

func uv_after(tokens: PackedStringArray, fallback: Vector2) -> Vector2:
    var idx: int = tokens.find("uv")
    if idx == -1 or idx + 1 >= tokens.size():
        return fallback
    var sx: float = tokens[idx + 1].to_float()
    var sy: float = sx
    if idx + 2 < tokens.size() and tokens[idx + 2].is_valid_float():
        sy = tokens[idx + 2].to_float()
    return Vector2(sx, sy)

func string_after(tokens: PackedStringArray, keyword: String, fallback: String) -> String:
    var idx: int = tokens.find(keyword)
    if idx == -1 or idx + 1 >= tokens.size():
        return fallback
    return tokens[idx + 1]
