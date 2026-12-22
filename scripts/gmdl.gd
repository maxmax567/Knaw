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
        "anim_reload_dip": 0.095,
        "anim_reload_tilt": 0.62,
        "anim_draw_dip": 0.22,
        "anim_draw_time": 0.4,
        "anim_shoot_roll": 0.0,
        "slots": {},
    }
    var lines: PackedStringArray = read_lines(path)
    if lines.is_empty():
        push_error("GMDL: no puedo abrir " + path)
        return data
    var materials: Dictionary = {}
    # Primera pasada: nombre, stats, poses, slots y materiales.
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
                    data[tokens[1]] = tokens[2].to_float()
            "sound":
                if tokens.size() > 1:
                    data["sound"] = tokens[1]
                data["sound_pitch"] = float_after(tokens, "pitch", 1.0)
            "muzzle":
                data["muzzle_pos"] = vec3_after(tokens, "pos", data["muzzle_pos"])
            "eject":
                data["eject_pos"] = vec3_after(tokens, "pos", data["eject_pos"])
                data["eject_rot"] = vec3_after(tokens, "rot", data["eject_rot"])
            "sight":
                data["sight_pos"] = vec3_after(tokens, "pos", Vector3.INF)
            "pose":
                if tokens.size() > 1 and tokens[1] in ["hip", "ads"]:
                    data[tokens[1] + "_pos"] = vec3_after(tokens, "pos", data[tokens[1] + "_pos"])
                    data[tokens[1] + "_rot"] = vec3_after(tokens, "rot", Vector3.ZERO)
            "slot":
                if tokens.size() > 1:
                    var slots: Dictionary = data["slots"]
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
            "material":
                define_material(tokens, materials, i + 1)
    # Alineacion automatica de miras: el punto sight queda en el centro.
    var sight: Vector3 = data["sight_pos"]
    if sight != Vector3.INF:
        var ads: Vector3 = data["ads_pos"]
        data["ads_pos"] = Vector3(-sight.x, -sight.y, ads.z)
    if float(data["damage_min"]) < 0.0:
        data["damage_min"] = float(data["damage"]) * 0.35
    # Segunda pasada: grupos y piezas del modelo.
    var root_node := Node3D.new()
    root_node.name = str(data["name"]).replace(" ", "_").replace("-", "_")
    parent.add_child(root_node)
    data["root"] = root_node
    var groups: Dictionary = {"": root_node}
    for i in range(lines.size()):
        var tokens: PackedStringArray = tokenize(lines[i])
        if tokens.is_empty():
            continue
        match tokens[0]:
            "weapon", "attachment", "attachment_name", "collection", "end", "stat", "sound", "muzzle", "eject", "sight", "pose", "slot", "anim", "material", "recoil_pattern", "recoil_step":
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
            "part":
                var parent_name: String = string_after(tokens, "parent", "")
                var holder: Node3D = groups.get(parent_name, root_node)
                build_part(tokens, materials, holder, i + 1)
            _:
                push_warning("GMDL linea %d: comando desconocido '%s'" % [i + 1, tokens[0]])
    return data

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
