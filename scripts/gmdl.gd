extends RefCounted
## Lector de los formatos .gmdl (un arma), .gmcl (varias armas en un
## archivo, ver docs/GMCL_FORMAT.md) y .gmat (accesorios, ver
## docs/GMAT_FORMAT.md). load_weapon(path, parent) cuelga el modelo de
## parent y devuelve un Dictionary con nombre, stats, muzzle, poses y
## slots. Para elegir un arma de un .gmcl: "res://weapons/pack.gmcl#M4A1".

static func load_weapon(path: String, parent: Node3D) -> Dictionary:
    var data := {
        "name": "Arma",
        "attachment": "",
        "damage": 25.0,
        "damage_min": -1.0,
        "falloff_start": 25.0,
        "falloff_end": 90.0,
        "bullet_velocity": 0.0,
        "bullet_gravity": 0.0,
        "headshot_mult": 1.6,
        "rpm": 700.0,
        "mag": 30,
        "reserve": 120,
        "reload": 2.0,
        "auto": 1,
        "pellets": 1,
        "spread_hip": 0.025,
        "spread_ads": 0.004,
        "recoil": 0.009,
        "kick": 0.028,
        "ads_fov": 54.0,
        "ads_speed": 1.0,
        "ads_time": 0.28,
        "equip_time": 0.45,
        "sprint_time": 0.22,
        "walk_mult": 0.94,
        "sway_mult": 1.0,
        "bob_mult": 1.0,
        "bloom": 0.004,
        "bloom_max": 0.03,
        "bloom_recover": 0.025,
        "spread_move_mult": 1.6,
        "modes": PackedStringArray(["auto", "semi"]),
        "burst_count": 3,
        "burst_delay": 0.18,
        "cycle": "none",
        "cycle_time": 0.0,
        "chamber": 0,
        "reload_empty": -1.0,
        "reload_type": "mag",
        "reload_shell": 0.55,
        "penetration": 0.0,
        "torso_mult": 1.0,
        "limb_mult": 1.0,
        "ammo_type": "default",
        "flash_scale": 1.0,
        "tracer_color": Vector3(1.0, 0.72, 0.30),
        "sound": "assets/sounds/shoot_rifle.wav",
        "sound_pitch": 1.0,
        "muzzle_pos": Vector3(0.0, 0.035, -0.56),
        "eject_pos": Vector3(0.04, 0.05, 0.02),
        "eject_rot": Vector3(0.0, 0.0, -55.0),
        "sight_pos": Vector3.INF,
        "hip_pos": Vector3(0.27, -0.245, -0.62),
        "hip_rot": Vector3.ZERO,
        "ads_pos": Vector3(0.0, -0.137, -0.62),
        "ads_rot": Vector3.ZERO,
        "sprint_pos": Vector3(0.34, -0.34, -0.55),
        "sprint_rot": Vector3(0.28, -0.38, 0.10),
        "inspect_pos": Vector3(0.25, -0.12, -0.52),
        "inspect_rot": Vector3(-0.25, 0.55, 0.18),
        "anim_reload_dip": 0.095,
        "anim_reload_tilt": 0.62,
        "anim_draw_dip": 0.22,
        "anim_draw_time": 0.4,
        "anim_shoot_roll": 0.0,
        "slots": {},
        "conflicts": [],
        "requires": [],
        "hidden_tags": [],
        "sounds": {"shoot": "assets/sounds/shoot_rifle.wav"},
        "diagnostics": [],
        "animations": [],
        "piece_tags": {},
        "effects": [],
        "explicit_stats": [],
        "grenade_damage": 80.0,
        "grenade_radius": 5.0,
        "grenade_fuse": 2.4,
        "grenade_speed": 11.0,
        "grenade_count": 1,
        "melee_damage": 36.0,
        "melee_range": 1.8,
        "melee_cooldown": 0.55,
    }
    var lines: PackedStringArray = read_lines(path)
    if lines.is_empty():
        push_error("GMDL: no puedo abrir " + path)
        return data
    var materials: Dictionary = {}
    data["source_path"] = path.get_slice("#", 0)
    # Primera pasada: nombre, stats, poses, slots, animaciones y materiales.
    for i in range(lines.size()):
        var tokens: PackedStringArray = tokenize(lines[i])
        if tokens.is_empty():
            continue
        match tokens[0]:
            "weapon", "attachment_name":
                if tokens.size() > 1:
                    data["name"] = tokens[1]
            "attachment":
                if tokens.size() > 2:
                    data["name"] = tokens[1]
                    data["attachment"] = tokens[2]
                elif tokens.size() > 1:
                    data["attachment"] = tokens[1]
            "stat":
                if tokens.size() > 2:
                    parse_stat(tokens, data, path, i + 1)
                else:
                    add_diagnostic(data, path, i + 1, "stat requiere nombre y valor", "error")
            "effect":
                parse_effect(tokens, data, path, i + 1)
            "grenade", "melee":
                parse_special_attack(tokens, data, path, i + 1)
            "modes":
                var modes := PackedStringArray()
                for mode in tokens.slice(1):
                    if mode not in ["auto", "semi", "burst"]:
                        add_diagnostic(data, path, i + 1, "modo de fuego desconocido '%s'" % mode, "error")
                    elif not modes.has(mode):
                        modes.append(mode)
                if modes.is_empty():
                    add_diagnostic(data, path, i + 1, "modes debe declarar al menos un modo válido", "error")
                else:
                    data["modes"] = modes
            "reload_type":
                if tokens.size() > 1 and tokens[1] in ["mag", "shells"]:
                    data["reload_type"] = tokens[1]
                else:
                    add_diagnostic(data, path, i + 1, "reload_type debe ser mag o shells", "error")
            "cycle":
                if tokens.size() > 1 and tokens[1] in ["bolt", "pump", "lever", "none"]:
                    data["cycle"] = tokens[1]
                else:
                    add_diagnostic(data, path, i + 1, "cycle debe ser bolt, pump, lever o none", "error")
            "sound":
                parse_sound(tokens, data, path, i + 1)
            "muzzle":
                data["muzzle_pos"] = vec3_after(tokens, "pos", data["muzzle_pos"])
            "eject":
                data["eject_pos"] = vec3_after(tokens, "pos", data["eject_pos"])
                data["eject_rot"] = vec3_after(tokens, "rot", data["eject_rot"])
            "sight":
                data["sight_pos"] = vec3_after(tokens, "pos", Vector3.INF)
            "pose":
                if tokens.size() > 1 and tokens[1] in ["hip", "ads", "sprint", "inspect"]:
                    data[tokens[1] + "_pos"] = vec3_after(tokens, "pos", data[tokens[1] + "_pos"])
                    data[tokens[1] + "_rot"] = vec3_after(tokens, "rot", data[tokens[1] + "_rot"])
            "slot":
                if tokens.size() > 1:
                    var slots: Dictionary = data["slots"]
                    if slots.has(tokens[1]):
                        add_diagnostic(data, path, i + 1, "slot duplicado '%s'" % tokens[1], "error")
                    slots[tokens[1]] = {
                        "pos": vec3_after(tokens, "pos", Vector3.ZERO),
                        "rot": vec3_after(tokens, "rot", Vector3.ZERO),
                    }
            "anim":
                if tokens.size() > 1:
                    match tokens[1]:
                        "reload":
                            data["anim_reload_dip"] = float_after(tokens, "dip", data["anim_reload_dip"])
                            data["anim_reload_tilt"] = float_after(tokens, "tilt", data["anim_reload_tilt"])
                        "draw":
                            data["anim_draw_dip"] = float_after(tokens, "dip", data["anim_draw_dip"])
                            data["anim_draw_time"] = float_after(tokens, "time", data["anim_draw_time"])
                        "shoot":
                            data["anim_shoot_roll"] = float_after(tokens, "roll", 0.0)
                    if tokens.size() > 2 and tokens[2] in ["move", "hide"]:
                        var default_tag: String = tokens[3] if tokens.size() > 3 and tokens[3] not in ["tag", "offset", "time", "return", "from", "to"] else ""
                        var anim: Dictionary = {"event": tokens[1], "type": tokens[2], "tag": string_after(tokens, "tag", default_tag)}
                        if tokens[2] == "move":
                            anim["offset"] = vec3_after(tokens, "offset", Vector3.ZERO)
                            anim["time"] = float_after(tokens, "time", 0.12)
                            anim["return"] = float_after(tokens, "return", 0.12)
                        else:
                            anim["from"] = float_after(tokens, "from", 0.0)
                            anim["to"] = float_after(tokens, "to", 1.0)
                        data["animations"].append(anim)
            "hide":
                if tokens.size() > 2 and tokens[1] == "tag":
                    data["hidden_tags"] = data.get("hidden_tags", [])
                    data["hidden_tags"].append(tokens[2])
            "conflicts", "requires":
                if tokens.size() > 1:
                    data[tokens[0]] = data.get(tokens[0], [])
                    data[tokens[0]].append(tokens[1])
            "material":
                define_material(tokens, materials, i + 1)
    # Alineacion automatica de miras: el punto sight queda en el centro.
    var sight: Vector3 = data["sight_pos"]
    if sight != Vector3.INF:
        var ads: Vector3 = data["ads_pos"]
        data["ads_pos"] = Vector3(-sight.x, -sight.y, ads.z)
    if float(data["damage_min"]) < 0.0:
        data["damage_min"] = float(data["damage"]) * 0.35
    if data["requires"].has("sight") and data["sight_pos"] == Vector3.INF:
        add_diagnostic(data, path, 1, "falta el punto sight requerido", "error")
    # Segunda pasada: grupos y piezas del modelo.
    var root_node := Node3D.new()
    root_node.name = str(data["name"]).replace(" ", "_").replace("-", "_")
    parent.add_child(root_node)
    data["root"] = root_node
    var groups: Dictionary = {"": root_node}
    var part_count := 0
    for i in range(lines.size()):
        var tokens: PackedStringArray = tokenize(lines[i])
        if tokens.is_empty():
            continue
        match tokens[0]:
            "weapon", "attachment", "attachment_name", "collection", "end", "stat", "modes", "cycle", "reload_type", "sound", "muzzle", "eject", "sight", "pose", "slot", "anim", "effect", "grenade", "melee", "material", "hide", "conflicts", "requires", "recoil_pattern", "recoil_step":
                pass
            "group":
                if tokens.size() > 1:
                    var node := Node3D.new()
                    node.name = tokens[1]
                    node.position = vec3_after(tokens, "pos", Vector3.ZERO)
                    node.rotation_degrees = vec3_after(tokens, "rot", Vector3.ZERO)
                    var parent_name: String = string_after(tokens, "parent", "")
                    var holder: Node3D = groups.get(parent_name, root_node)
                    holder.add_child(node)
                    groups[tokens[1]] = node
                    var tag: String = string_after(tokens, "tag", "")
                    if tag != "":
                        data["piece_tags"][tag] = node
            "part":
                part_count += 1
                var parent_name: String = string_after(tokens, "parent", "")
                var holder: Node3D = groups.get(parent_name, root_node)
                build_part(tokens, materials, holder, i + 1)
            _:
                add_diagnostic(data, path, i + 1, "comando desconocido '%s'" % tokens[0], "warning")
    data["part_count"] = part_count
    if part_count > 500:
        add_diagnostic(data, path, 0, "el arma contiene %d piezas; supera el umbral recomendado de 500" % part_count, "warning")
    return data

static func parse_stat(tokens: PackedStringArray, data: Dictionary, path: String, line_no: int) -> void:
    var key: String = tokens[1]
    var raw: String = tokens[2]
    var string_stats := ["ammo_type"]
    var vector_stats := ["tracer_color"]
    var numeric_stats := ["damage", "damage_min", "falloff_start", "falloff_end", "bullet_velocity", "bullet_gravity", "headshot_mult", "rpm", "mag", "reserve", "reload", "reload_empty", "auto", "pellets", "spread_hip", "spread_ads", "recoil", "kick", "ads_fov", "ads_speed", "ads_time", "equip_time", "sprint_time", "walk_mult", "sway_mult", "bob_mult", "bloom", "bloom_max", "bloom_recover", "spread_move_mult", "burst_count", "burst_delay", "cycle_time", "chamber", "reload_shell", "penetration", "torso_mult", "limb_mult", "flash_scale", "damage_mult", "rpm_mult", "mag_add", "reserve_add", "reload_mult", "spread_hip_mult", "spread_ads_mult", "recoil_mult", "kick_mult", "ads_fov_add", "ads_speed_mult", "velocity_mult", "sound_pitch_mult"]
    if key == "auto":
        if not raw.is_valid_float():
            add_diagnostic(data, path, line_no, "stat auto requiere un número", "error")
            return
        var is_auto: bool = raw.to_float() != 0.0
        data["auto"] = 1 if is_auto else 0
        data["modes"] = PackedStringArray(["auto", "semi"] if is_auto else ["semi"])
        data["explicit_stats"].append(key)
        return
    if key in string_stats:
        if key == "ammo_type" and raw not in ["default", "ap", "hollow_point", "tracer"]:
            add_diagnostic(data, path, line_no, "ammo_type debe ser default, ap, hollow_point o tracer", "error")
            return
        data[key] = raw
        data["explicit_stats"].append(key)
    elif key in vector_stats:
        if tokens.size() < 5 or not tokens[2].is_valid_float() or not tokens[3].is_valid_float() or not tokens[4].is_valid_float():
            add_diagnostic(data, path, line_no, "stat %s requiere tres componentes numéricos" % key, "error")
            return
        data[key] = Vector3(tokens[2].to_float(), tokens[3].to_float(), tokens[4].to_float())
        data["explicit_stats"].append(key)
    elif key in numeric_stats:
        if not raw.is_valid_float():
            add_diagnostic(data, path, line_no, "valor no numérico para stat %s: '%s'" % [key, raw], "error")
            return
        data[key] = raw.to_float()
        data["explicit_stats"].append(key)
    else:
        add_diagnostic(data, path, line_no, "stat desconocido '%s'" % key, "error")

static func parse_special_attack(tokens: PackedStringArray, data: Dictionary, path: String, line_no: int) -> void:
    var values: Dictionary
    var allowed: Array[String]
    if tokens[0] == "grenade":
        values = {"damage": "grenade_damage", "radius": "grenade_radius", "fuse": "grenade_fuse", "speed": "grenade_speed", "count": "grenade_count"}
        allowed = ["damage", "radius", "fuse", "speed", "count"]
    else:
        values = {"damage": "melee_damage", "range": "melee_range", "cooldown": "melee_cooldown"}
        allowed = ["damage", "range", "cooldown"]
    for token in allowed:
        var index: int = tokens.find(token)
        if index == -1:
            continue
        if index + 1 >= tokens.size() or not tokens[index + 1].is_valid_float():
            add_diagnostic(data, path, line_no, "%s %s requiere un número" % [tokens[0], token], "error")
            continue
        var value: float = tokens[index + 1].to_float()
        if value < 0.0:
            add_diagnostic(data, path, line_no, "%s %s no puede ser negativo" % [tokens[0], token], "error")
            continue
        if token == "count" and not is_equal_approx(value, roundf(value)):
            add_diagnostic(data, path, line_no, "grenade count debe ser un entero", "error")
            continue
        data[values[token]] = int(value) if token == "count" else value

static func parse_effect(tokens: PackedStringArray, data: Dictionary, path: String, line_no: int) -> void:
    if tokens.size() < 2 or tokens[1] not in ["laser", "flashlight"]:
        add_diagnostic(data, path, line_no, "effect debe ser laser o flashlight", "error")
        return
    var color := vec3_after(tokens, "color", Vector3(0.25, 0.8, 1.0) if tokens[1] == "laser" else Vector3(1.0, 0.82, 0.58))
    var effect := {"type": tokens[1], "color": color, "range": maxf(1.0, float_after(tokens, "range", 24.0)), "energy": maxf(0.0, float_after(tokens, "energy", 1.0))}
    data["effects"].append(effect)

static func parse_sound(tokens: PackedStringArray, data: Dictionary, path: String, line_no: int) -> void:
    if tokens.size() < 2:
        add_diagnostic(data, path, line_no, "sound requiere una ruta", "error")
        return
    var sound_actions := ["shoot", "reload", "empty", "cycle", "draw", "ads", "hit", "headshot", "kill"]
    var action := "shoot"
    var sound_path := tokens[1]
    var arg_start := 2
    if tokens[1] in sound_actions:
        if tokens.size() < 3:
            add_diagnostic(data, path, line_no, "sound %s requiere una ruta" % tokens[1], "error")
            return
        action = tokens[1]
        sound_path = tokens[2]
        arg_start = 3
    var pitch := 1.0
    var pitch_idx := tokens.find("pitch")
    if pitch_idx >= arg_start:
        if pitch_idx + 1 >= tokens.size() or not tokens[pitch_idx + 1].is_valid_float():
            add_diagnostic(data, path, line_no, "pitch de sound debe ser numérico", "error")
            return
        pitch = tokens[pitch_idx + 1].to_float()
    data["sounds"][action] = sound_path
    if action == "shoot":
        data["sound"] = sound_path
        data["sound_pitch"] = pitch
    data["sound_pitch_%s" % action] = pitch

static func add_diagnostic(data: Dictionary, path: String, line_no: int, message: String, severity: String = "warning") -> void:
    var issue := {"path": path.get_slice("#", 0), "line": line_no, "message": message, "severity": severity}
    data["diagnostics"].append(issue)
    var text: String = "%s:%d: %s" % [issue["path"], line_no, message]
    if severity == "error":
        push_error(text)
    else:
        push_warning(text)

static func read_lines(path: String) -> PackedStringArray:
    # Sin selector: el archivo tal cual (.gmdl/.gmat) o la primera arma
    # del .gmcl. Con selector "archivo.gmcl#Nombre" o "#0": esa arma.
    var selector := ""
    var file_path: String = path
    var hash_idx: int = path.rfind("#")
    if hash_idx != -1:
        file_path = path.substr(0, hash_idx)
        selector = path.substr(hash_idx + 1)
    var file := FileAccess.open(file_path, FileAccess.READ)
    if file == null:
        return PackedStringArray()
    var all_lines: PackedStringArray = file.get_as_text().split("\n")
    if not file_path.to_lower().ends_with(".gmcl"):
        return all_lines
    return extract_weapon(all_lines, selector)

static func collection_blocks(all_lines: PackedStringArray) -> Array:
    # Devuelve [{name, lines}] y las lineas compartidas van en el bloque
    # especial "" (materiales definidos antes de la primera arma).
    var blocks: Array = []
    var shared := PackedStringArray()
    var current: Dictionary = {}
    for line in all_lines:
        var tokens: PackedStringArray = tokenize(line)
        if not tokens.is_empty() and tokens[0] == "weapon":
            if not current.is_empty():
                blocks.append(current)
            current = {"name": tokens[1] if tokens.size() > 1 else "Arma", "lines": PackedStringArray()}
        if current.is_empty():
            shared.append(line)
        else:
            var block_lines: PackedStringArray = current["lines"]
            block_lines.append(line)
            current["lines"] = block_lines
            if not tokens.is_empty() and tokens[0] == "end":
                blocks.append(current)
                current = {}
    if not current.is_empty():
        blocks.append(current)
    blocks.push_front({"name": "", "lines": shared})
    return blocks

static func extract_weapon(all_lines: PackedStringArray, selector: String) -> PackedStringArray:
    var blocks: Array = collection_blocks(all_lines)
    var shared: PackedStringArray = blocks[0]["lines"]
    var weapons: Array = blocks.slice(1)
    if weapons.is_empty():
        return all_lines
    var chosen: Dictionary = weapons[0]
    if selector != "":
        for i in range(weapons.size()):
            if str(weapons[i]["name"]) == selector or str(i) == selector:
                chosen = weapons[i]
                break
    var result := PackedStringArray()
    result.append_array(shared)
    result.append_array(chosen["lines"])
    return result

static func list_collection(path: String) -> Array:
    # Nombres de las armas de un .gmcl, en orden, para el menu.
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return []
    var blocks: Array = collection_blocks(file.get_as_text().split("\n"))
    var names: Array = []
    for i in range(1, blocks.size()):
        names.append(str(blocks[i]["name"]))
    return names

static func define_material(tokens: PackedStringArray, materials: Dictionary, line_no: int) -> void:
    # material nombre color r g b rough 0.8 metal 0.2 glow 0
    if tokens.size() < 6:
        push_warning("GMDL linea %d: material necesita nombre y color r g b" % line_no)
        return
    var color := Color(tokens[3].to_float(), tokens[4].to_float(), tokens[5].to_float())
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = float_after(tokens, "rough", 0.85)
    mat.metallic = float_after(tokens, "metal", 0.0)
    var glow: float = float_after(tokens, "glow", 0.0)
    if glow > 0.0:
        mat.emission_enabled = true
        mat.emission = color
        mat.emission_energy_multiplier = glow
    materials[tokens[1]] = mat

static func get_material(mat_name: String, materials: Dictionary, line_no: int) -> Material:
    if materials.has(mat_name):
        return materials[mat_name] as Material
    push_warning("GMDL linea %d: material '%s' no definido, uso magenta" % [line_no, mat_name])
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(1.0, 0.0, 1.0)
    materials[mat_name] = mat
    return mat

static func build_part(tokens: PackedStringArray, materials: Dictionary, parent: Node3D, line_no: int) -> void:
    # part box|wedge material pos ... size ... rot ... parent grupo
    # part cyl material pos ... radius r height h rot ... sides n top r
    # part sphere material pos ... radius r sides n
    if tokens.size() < 3:
        push_warning("GMDL linea %d: part necesita tipo y material" % line_no)
        return
    var pos: Vector3 = vec3_after(tokens, "pos", Vector3.ZERO)
    var rot_deg: Vector3 = vec3_after(tokens, "rot", Vector3.ZERO)
    var instance := MeshInstance3D.new()
    match tokens[1]:
        "box":
            var mesh := BoxMesh.new()
            mesh.size = vec3_after(tokens, "size", Vector3(0.05, 0.05, 0.05))
            instance.mesh = mesh
        "wedge":
            instance.mesh = make_wedge_mesh(vec3_after(tokens, "size", Vector3(0.05, 0.05, 0.05)))
        "sphere":
            var mesh := SphereMesh.new()
            var radius: float = float_after(tokens, "radius", 0.02)
            mesh.radius = radius
            mesh.height = radius * 2.0
            mesh.radial_segments = maxi(4, int(float_after(tokens, "sides", 10.0)))
            mesh.rings = maxi(2, int(float_after(tokens, "rings", 6.0)))
            instance.mesh = mesh
        "cyl":
            var mesh := CylinderMesh.new()
            var radius: float = float_after(tokens, "radius", 0.02)
            mesh.bottom_radius = radius
            mesh.top_radius = float_after(tokens, "top", radius)
            mesh.height = float_after(tokens, "height", 0.1)
            mesh.radial_segments = maxi(3, int(float_after(tokens, "sides", 8.0)))
            mesh.rings = 1
            instance.mesh = mesh
        _:
            push_warning("GMDL linea %d: tipo de pieza desconocido '%s'" % [line_no, tokens[1]])
            return
    instance.material_override = get_material(tokens[2], materials, line_no)
    instance.position = pos
    instance.rotation_degrees = rot_deg
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(instance)

static func make_wedge_mesh(size: Vector3) -> ArrayMesh:
    # Cuna: arista alta atras (-z), pendiente bajando hacia +z.
    var hx: float = size.x * 0.5
    var hy: float = size.y * 0.5
    var hz: float = size.z * 0.5
    var p: Array[Vector3] = [
        Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz),
        Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz),
        Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz),
    ]
    var slope_normal := Vector3(0.0, size.z, size.y).normalized()
    var faces: Array = [
        [Vector3(0, -1, 0), [p[3], p[0], p[1], p[2]]],
        [Vector3(0, 0, -1), [p[1], p[0], p[4], p[5]]],
        [slope_normal, [p[3], p[2], p[5], p[4]]],
        [Vector3(-1, 0, 0), [p[0], p[3], p[4]]],
        [Vector3(1, 0, 0), [p[2], p[1], p[5]]],
    ]
    var verts := PackedVector3Array()
    var normals := PackedVector3Array()
    var uvs := PackedVector2Array()
    var indices := PackedInt32Array()
    for face in faces:
        var normal: Vector3 = face[0]
        var face_verts: Array = face[1]
        var base: int = verts.size()
        for v in face_verts:
            verts.append(v)
            normals.append(normal)
            uvs.append(Vector2(0.0, 0.0))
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

static func tokenize(line: String) -> PackedStringArray:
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

static func vec3_after(tokens: PackedStringArray, keyword: String, fallback: Vector3) -> Vector3:
    var idx: int = tokens.find(keyword)
    if idx == -1 or idx + 3 >= tokens.size():
        return fallback
    return Vector3(tokens[idx + 1].to_float(), tokens[idx + 2].to_float(), tokens[idx + 3].to_float())

static func float_after(tokens: PackedStringArray, keyword: String, fallback: float) -> float:
    var idx: int = tokens.find(keyword)
    if idx == -1 or idx + 1 >= tokens.size():
        return fallback
    return tokens[idx + 1].to_float()

static func string_after(tokens: PackedStringArray, keyword: String, fallback: String) -> String:
    var idx: int = tokens.find(keyword)
    if idx == -1 or idx + 1 >= tokens.size():
        return fallback
    return tokens[idx + 1]
