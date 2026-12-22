extends Node3D
## MapBuilder: lee un archivo .map de texto (formato inventado, ver
## docs/MAP_FORMAT.md) y genera el nivel: ambiente (cielo, niebla, sol,
## musica), geometria, luces, particulas, sonido, rompibles, zonas,
## triggers, spawns por equipo y waypoints para los bots.
## Uso: var info: Dictionary = builder.build("res://maps/arena.map")
## info: name, meta, environment, spawns, waypoints, zones.

var materials: Dictionary = {}
var material_cache: Dictionary = {}
var map_name := "Sin nombre"
var spawn_position := Vector3(0.0, 0.1, 30.0)
var spawn_yaw_deg := 0.0
var spawns: Dictionary = {"A": [], "B": []}
var waypoints: Array = []
var zones: Array = []
var named_objects: Dictionary = {}
var environment: Dictionary = {}
var meta: Dictionary = {}
var flicker_lights: Array = []
var flicker_time := 0.0

const Sounds := preload("res://scripts/sounds.gd")
const BreakableScript := preload("res://scripts/breakable.gd")

const ALL_FACES := ["top", "bottom", "front", "back", "left", "right", "slope"]

func build(path: String) -> Dictionary:
    var lines: PackedStringArray = expand_includes(path, [])
    if lines.is_empty():
        push_error("MapBuilder: no puedo abrir " + path)
        return result()
    # Primera pasada: nombre, spawns, waypoints y materiales.
    for i in range(lines.size()):
        var tokens: PackedStringArray = tokenize(lines[i])
        if tokens.is_empty():
            continue
        match tokens[0]:
            "map":
                if tokens.size() > 1:
                    map_name = tokens[1]
            "spawn":
                define_spawn(tokens)
            "waypoint":
                waypoints.append(vec3_after(tokens, "pos", Vector3.ZERO))
            "texture":
                define_texture(tokens, i + 1)
            "color":
                define_color(tokens, i + 1)
            "sky", "fog", "sun", "ambient", "music":
                define_environment(tokens)
            "meta":
                define_meta(tokens)
    # Segunda pasada: geometria.
    for i in range(lines.size()):
        var tokens: PackedStringArray = tokenize(lines[i])
        if tokens.is_empty():
            continue
        match tokens[0]:
            "map", "spawn", "waypoint", "texture", "color", "sky", "fog", "sun", "ambient", "music", "meta", "include":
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
            "zone", "water", "snow":
                build_zone(tokens, i + 1)
            "trigger":
                build_trigger(tokens, i + 1)
            _:
                push_warning("MapBuilder linea %d: comando desconocido '%s'" % [i + 1, tokens[0]])
    return result()

func result() -> Dictionary:
    return {
        "name": map_name,
        "spawns": spawns,
        "waypoints": waypoints,
        "zones": zones,
        "environment": environment,
        "meta": meta,
        "spawn_position": spawn_position,
        "spawn_yaw_deg": spawn_yaw_deg,
    }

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
    # include "materials/comunes.txt" pega las lineas de otro archivo
    # en ese punto. La ruta se busca desde res:// y, si no, relativa
    # a la carpeta del archivo que incluye. Los prefabs con pos/rot
    # llegan en la 1.4: de momento avisan y se saltan.
    if path in stack:
        push_warning("MapBuilder: include circular en " + path)
        return PackedStringArray()
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return PackedStringArray()
    var result := PackedStringArray()
    for line in file.get_as_text().split("\n"):
        var tokens: PackedStringArray = tokenize(line)
        if tokens.size() > 1 and tokens[0] == "include":
            if tokens.has("pos"):
                push_warning("MapBuilder: include con pos (prefab) aun no soportado: " + line.strip_edges())
                continue
            var inc_path: String = resolve_include(tokens[1], path)
            if inc_path == "":
                push_warning("MapBuilder: no encuentro el include " + tokens[1])
                continue
            result.append_array(expand_includes(inc_path, stack + [path]))
        else:
            result.append(line)
    return result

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

func define_meta(tokens: PackedStringArray) -> void:
    # meta author "Tu nombre" / meta description "..." / meta players 4-12
    if tokens.size() > 2:
        meta[tokens[1]] = tokens[2]

func _process(delta: float) -> void:
    if flicker_lights.is_empty():
        return
    flicker_time += delta
    for entry in flicker_lights:
        var light := entry["light"] as OmniLight3D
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
        push_warning("MapBuilder linea %d: texture necesita nombre y ruta" % line_no)
        return
    var path: String = tokens[2]
    if not path.begins_with("res://"):
        path = "res://" + path
    var mat := StandardMaterial3D.new()
    var tex: Texture2D = load(path) as Texture2D
    if tex == null:
        push_warning("MapBuilder linea %d: no existe la textura %s" % [line_no, path])
        mat.albedo_color = Color(1.0, 0.0, 1.0)
    else:
        mat.albedo_texture = tex
    mat.texture_repeat = true
    mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    var uv: Vector2 = uv_after(tokens, Vector2.ONE)
    mat.uv1_scale = Vector3(uv.x, uv.y, 1.0)
    mat.roughness = float_after(tokens, "rough", 0.85)
    mat.metallic = float_after(tokens, "metal", 0.0)
    var tex_alpha: float = float_after(tokens, "alpha", 1.0)
    if tex_alpha < 1.0:
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.albedo_color = Color(1.0, 1.0, 1.0, tex_alpha)
    materials[tokens[1]] = {"material": mat, "uv": uv, "uvrot": float_after(tokens, "uvrot", 0.0)}

func define_color(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 5:
        push_warning("MapBuilder linea %d: color necesita nombre y r g b" % line_no)
        return
    var alpha: float = float_after(tokens, "alpha", 1.0)
    var color := Color(tokens[2].to_float(), tokens[3].to_float(), tokens[4].to_float(), alpha)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    if alpha < 1.0:
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.roughness = float_after(tokens, "rough", 0.8)
    mat.metallic = float_after(tokens, "metal", 0.0)
    var glow: float = float_after(tokens, "glow", 0.0)
    if glow > 0.0:
        mat.emission_enabled = true
        mat.emission = color
        mat.emission_energy_multiplier = glow
    materials[tokens[1]] = {"material": mat, "uv": Vector2.ONE, "uvrot": 0.0}

func material_info(mat_name: String, line_no: int) -> Dictionary:
    if materials.has(mat_name):
        return materials[mat_name]
    push_warning("MapBuilder linea %d: material '%s' no definido, uso magenta" % [line_no, mat_name])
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
                push_warning("MapBuilder linea %d: cara UV desconocida '%s'" % [line_no, face])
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
    return make_mesh(faces, uv_options)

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
    return make_mesh(faces, uv_options)

# ---------- Geometria ----------

func build_box(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder linea %d: box necesita material" % line_no)
        return
    var pos: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var size: Vector3 = vec3_after(tokens, "size", Vector3.ONE)
    var rot_deg: Vector3 = vec3_after(tokens, "rot", Vector3.ZERO)
    var uv_options: Dictionary = parse_uv_options(tokens, tokens[1], line_no)
    var mesh: ArrayMesh = make_box_mesh(size, uv_options)
    register_name(tokens, add_box_to(self, pos, size, material_for_uv(tokens[1], line_no), rot_deg, not tokens.has("nocollide"), mesh))

func build_wedge(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder linea %d: wedge necesita material" % line_no)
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
    register_name(tokens, root_node)

# Escalera de peldaños macizos: sube hacia -z, como la cuna.
# pos es el centro de todo el bloque, size el total, steps los peldaños.
func build_stairs(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder linea %d: stairs necesita material" % line_no)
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

func build_cylinder(tokens: PackedStringArray, line_no: int) -> void:
    if tokens.size() < 2:
        push_warning("MapBuilder linea %d: cylinder necesita material" % line_no)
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
    register_name(tokens, root_node)


func build_sphere(tokens: PackedStringArray, line_no: int) -> void:
    # sphere material pos x y z radius 2 rot x y z sides 16
    if tokens.size() < 2:
        push_warning("MapBuilder linea %d: sphere necesita material" % line_no)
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
    register_name(tokens, root_node)

func build_cone(tokens: PackedStringArray, line_no: int) -> void:
    # cone material pos x y z radius 5 height 4 rot x y z sides 14
    if tokens.size() < 2:
        push_warning("MapBuilder linea %d: cone necesita material" % line_no)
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
    register_name(tokens, root_node)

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
        push_warning("MapBuilder linea %d: sign necesita texto entre comillas" % line_no)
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
    return root_node


# ---------- Luces, particulas, sonido, decals, rompibles, zonas, triggers ----------

func register_name(tokens: PackedStringArray, node: Node3D) -> void:
    var obj_name: String = string_after(tokens, "name", "")
    if obj_name != "":
        node.name = obj_name
        named_objects[obj_name] = node

func build_light(tokens: PackedStringArray, _line_no: int) -> void:
    # light pos x y z color r g b intensity 1.5 range 8 shadow 1 name farola
    var light := OmniLight3D.new()
    light.position = vec3_after(tokens, "pos", Vector3.ZERO)
    var col: Vector3 = vec3_after(tokens, "color", Vector3(1.0, 0.9, 0.75))
    light.light_color = Color(col.x, col.y, col.z)
    light.light_energy = float_after(tokens, "intensity", 1.2)
    light.omni_range = float_after(tokens, "range", float_after(tokens, "radius", 8.0))
    light.shadow_enabled = float_after(tokens, "shadow", 0.0) > 0.5
    add_child(light)
    register_name(tokens, light)
    var flicker: float = float_after(tokens, "flicker", 0.0)
    if flicker > 0.0:
        flicker_lights.append({
            "light": light, "base": light.light_energy,
            "amount": clampf(flicker, 0.0, 1.0),
            "speed": float_after(tokens, "flicker_speed", 9.0),
            "phase": randf() * 100.0,
        })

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
        push_warning("MapBuilder linea %d: sound necesita file ruta" % line_no)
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
        push_warning("MapBuilder linea %d: decal necesita material" % line_no)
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
        push_warning("MapBuilder linea %d: breakable necesita material" % line_no)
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
    add_child(body)
    body.set("health", float_after(tokens, "health", 40.0))
    var col: Vector3 = vec3_after(tokens, "color", Vector3(1.0, 0.45, 0.15))
    body.set("confetti_color", Color(col.x, col.y, col.z))
    register_name(tokens, body)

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
        push_warning("MapBuilder linea %d: trigger necesita on_enter \"evento\"" % line_no)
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
                var light := named_objects[parts[1]] as OmniLight3D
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
