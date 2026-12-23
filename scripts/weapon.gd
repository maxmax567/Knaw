extends Node3D
## Arma: carga un .gmdl o un arma de un .gmcl, accesorios .gmat en
## sus slots, y
## lleva disparo, recarga, balistica y efectos. Este nodo es el holder
## del viewmodel; el jugador mueve su posicion segun sprint, slide, ADS.
## update_weapon() solo se llama desde el tick de fisica del jugador.

const Gmdl := preload("res://scripts/gmdl.gd")
const Sounds := preload("res://scripts/sounds.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")

var camera: Camera3D
var owner_body: CharacterBody3D
var owner_team := "A"
var owner_name := "Jugador"
var effects_parent: Node
var model_root: Node3D

# Stats que vienen del .gmdl y los accesorios
var weapon_name := "Arma"
var damage := 25.0
var damage_min := 9.0
var falloff_start := 25.0
var falloff_end := 90.0
var bullet_velocity := 0.0
var bullet_gravity := 0.0
var headshot_mult := 1.6
var fire_interval := 0.086
var mag_size := 30
var chamber_size := 0
var reserve_max := 120
var reload_time := 2.0
var auto_capable := true
var pellets := 1
var spread_hip := 0.025
var spread_ads := 0.004
var recoil_pitch := 0.009
var kick_amount := 0.028
var ads_fov := 54.0
var ads_speed_mult := 1.0
var sound_path := "assets/sounds/shoot_rifle.wav"
var sound_pitch := 1.0
var hip_pos := Vector3(0.27, -0.245, -0.62)
var hip_rot := Vector3.ZERO
var sprint_pos := Vector3(0.34, -0.34, -0.55)
var sprint_rot := Vector3(0.28, -0.38, 0.10)
var inspect_pos := Vector3(0.25, -0.12, -0.52)
var inspect_rot := Vector3(-0.25, 0.55, 0.18)
var sway_mult := 1.0
var bob_mult := 1.0
var piece_tags: Dictionary = {}
var piece_animations: Array = []
var active_piece_animations: Array[Dictionary] = []
var ads_pos := Vector3(0.0, -0.137, -0.62)
var ads_rot := Vector3.ZERO
var eject_pos := Vector3(0.04, 0.05, 0.02)
var eject_rot := Vector3(0.0, 0.0, -55.0)
var anim_reload_dip := 0.095
var anim_reload_tilt := 0.62
var anim_draw_dip := 0.22
var anim_draw_time := 0.4
var anim_shoot_roll := 0.0
var ads_time := 0.28
var equip_time := 0.45
var sprint_time := 0.22
var walk_mult := 0.94
var bloom_per_shot := 0.004
var bloom_max := 0.03
var bloom_recover := 0.025
var spread_move_mult := 1.6
var burst_count := 3
var burst_delay := 0.18
var cycle_type := "none"
var cycle_time := 0.0
var reload_empty_time := -1.0
var reload_type := "mag"
var reload_shell_time := 0.55
var penetration := 0.0
var torso_mult := 1.0
var limb_mult := 1.0
var ammo_type := "default"
var flash_scale := 1.0
var tracer_color := Color(1.0, 0.72, 0.30)
var modes: PackedStringArray = ["auto", "semi"]
var sound_paths: Dictionary = {}
var bloom_now := 0.0
var burst_remaining := 0
var burst_timer := 0.0
var cycle_timer := 0.0
var shell_reloading := false
var ads_alpha := 0.0
var last_damage := 0.0
var previous_reload := false
var previous_ads := false
var previous_sprinting := false
var inspect_timer := 0.0

var ammo := 30
var reserve_ammo := 120
var fire_mode_auto := true
var fire_mode_name := "auto"
var reloading := false
var reload_timer := 0.0
var fire_timer := 0.0
var fire_block_timer := 0.0
var sprint_after_shot_timer := 0.0
var prev_fire_held := false
var recoil_kick := 0.0
var pitch_kick := 0.0
var yaw_kick := 0.0
var fired := false
var draw_timer := 0.0
var muzzle: Node3D
var muzzle_flash: MeshInstance3D
var muzzle_light: OmniLight3D
var flash_timer := 0.0
var tracer_material: StandardMaterial3D
var impact_material: StandardMaterial3D
var hit_material: StandardMaterial3D
var brass_material: StandardMaterial3D
var projectiles: Array[Dictionary] = []
var applied_slots: Array[String] = []
var attachment_lasers: Array[Dictionary] = []
var grenade_damage := 80.0
var grenade_radius := 5.0
var grenade_fuse := 2.4
var grenade_speed := 11.0
var grenade_count := 1
var grenade_capacity := 1
var melee_damage := 36.0
var melee_range := 1.8
var melee_cooldown := 0.55
var melee_timer := 0.0

func setup(camera_ref: Camera3D, body: CharacterBody3D, weapon_path: String, team: String, attachments: Array = []) -> void:
    camera = camera_ref
    owner_body = body
    owner_team = team
    effects_parent = body.get_parent()
    var data: Dictionary = Gmdl.load_weapon(weapon_path, self)
    weapon_name = str(data["name"])
    damage = float(data["damage"])
    damage_min = float(data["damage_min"])
    falloff_start = float(data["falloff_start"])
    falloff_end = float(data["falloff_end"])
    bullet_velocity = float(data["bullet_velocity"])
    bullet_gravity = float(data["bullet_gravity"])
    headshot_mult = float(data["headshot_mult"])
    fire_interval = 60.0 / maxf(1.0, float(data["rpm"]))
    mag_size = int(data["mag"])
    chamber_size = maxi(0, int(data["chamber"]))
    reserve_max = int(data["reserve"])
    reload_time = float(data["reload"])
    auto_capable = int(data["auto"]) != 0
    pellets = maxi(1, int(data["pellets"]))
    spread_hip = float(data["spread_hip"])
    spread_ads = float(data["spread_ads"])
    recoil_pitch = float(data["recoil"])
    kick_amount = float(data["kick"])
    ads_fov = float(data["ads_fov"])
    ads_speed_mult = float(data["ads_speed"])
    sound_path = str(data["sound"])
    sound_pitch = float(data["sound_pitch"])
    hip_pos = data["hip_pos"]
    hip_rot = data["hip_rot"]
    ads_pos = data["ads_pos"]
    ads_rot = data["ads_rot"]
    sprint_pos = data["sprint_pos"]
    sprint_rot = data["sprint_rot"]
    inspect_pos = data["inspect_pos"]
    inspect_rot = data["inspect_rot"]
    sway_mult = float(data["sway_mult"])
    bob_mult = float(data["bob_mult"])
    piece_tags = data["piece_tags"]
    piece_animations = data["animations"]
    eject_pos = data["eject_pos"]
    eject_rot = data["eject_rot"]
    anim_reload_dip = float(data["anim_reload_dip"])
    anim_reload_tilt = float(data["anim_reload_tilt"])
    anim_draw_dip = float(data["anim_draw_dip"])
    anim_draw_time = float(data["anim_draw_time"])
    anim_shoot_roll = float(data["anim_shoot_roll"])
    ads_time = maxf(0.01, float(data["ads_time"]))
    equip_time = maxf(0.0, float(data["equip_time"]))
    sprint_time = maxf(0.0, float(data["sprint_time"]))
    walk_mult = float(data["walk_mult"])
    bloom_per_shot = maxf(0.0, float(data["bloom"]))
    bloom_max = maxf(0.0, float(data["bloom_max"]))
    bloom_recover = maxf(0.0, float(data["bloom_recover"]))
    spread_move_mult = maxf(1.0, float(data["spread_move_mult"]))
    burst_count = maxi(1, int(data["burst_count"]))
    burst_delay = maxf(0.01, float(data["burst_delay"]))
    cycle_type = str(data["cycle"])
    cycle_time = maxf(0.0, float(data["cycle_time"]))
    reload_empty_time = float(data["reload_empty"])
    reload_type = str(data["reload_type"])
    reload_shell_time = maxf(0.05, float(data["reload_shell"]))
    penetration = maxf(0.0, float(data["penetration"]))
    torso_mult = float(data["torso_mult"])
    limb_mult = float(data["limb_mult"])
    ammo_type = str(data["ammo_type"])
    flash_scale = maxf(0.1, float(data["flash_scale"]))
    grenade_damage = float(data["grenade_damage"])
    grenade_radius = float(data["grenade_radius"])
    grenade_fuse = float(data["grenade_fuse"])
    grenade_speed = float(data["grenade_speed"])
    grenade_capacity = maxi(0, int(data["grenade_count"]))
    grenade_count = grenade_capacity
    melee_damage = float(data["melee_damage"])
    melee_range = float(data["melee_range"])
    melee_cooldown = float(data["melee_cooldown"])
    var trace: Vector3 = data["tracer_color"]
    tracer_color = Color(trace.x, trace.y, trace.z)
    modes = data["modes"]
    sound_paths = data["sounds"]
    # Accesorios: cada .gmat declara su slot con attachment "Nombre" optic y
    # modificadores stat damage_mult, recoil_mult, mag_add...
    var slots: Dictionary = data["slots"]
    model_root = data["root"] as Node3D
    var selected_slots: Array[String] = []
    for attachment_path in attachments:
        var canonical: String = canonical_slot(read_attachment_slot(str(attachment_path)))
        if canonical != "":
            selected_slots.append(canonical)
    for attachment_path in attachments:
        if str(attachment_path) == "":
            continue
        var declared_slot: String = read_attachment_slot(str(attachment_path))
        var slot_name: String = find_compatible_slot(slots, declared_slot)
        if slot_name == "":
            report_content_issue("%s no tiene el slot %s" % [weapon_name, declared_slot])
            continue
        var canonical: String = canonical_slot(declared_slot)
        if canonical in applied_slots:
            report_content_issue("slot de accesorio duplicado: %s" % canonical)
            continue
        var slot_data: Dictionary = slots[slot_name]
        var slot_node := Node3D.new()
        slot_node.name = "Slot_" + slot_name
        slot_node.position = slot_data["pos"]
        slot_node.rotation_degrees = slot_data["rot"]
        model_root.add_child(slot_node)
        var att: Dictionary = Gmdl.load_weapon(str(attachment_path), slot_node)
        var invalid := false
        for requirement in att.get("requires", []):
            if requirement == "sight" and att["sight_pos"] == Vector3.INF:
                report_content_issue("%s requiere sight pos" % att["name"])
                invalid = true
            elif requirement != "sight" and canonical_slot(str(requirement)) not in selected_slots:
                report_content_issue("%s requiere el slot %s" % [att["name"], requirement])
                invalid = true
        for conflict in att.get("conflicts", []):
            if canonical_slot(str(conflict)) in selected_slots:
                report_content_issue("%s entra en conflicto con %s" % [att["name"], conflict])
                invalid = true
        if invalid:
            slot_node.queue_free()
            continue
        for tag in att.get("hidden_tags", []):
            var tagged: Node3D = att.get("piece_tags", {}).get(str(tag)) as Node3D
            if tagged:
                tagged.visible = false
        apply_attachment(att, slot_data["pos"])
        install_attachment_effects(att, slot_node)
        applied_slots.append(canonical)
    ammo = total_capacity()
    reserve_ammo = reserve_max
    fire_mode_auto = auto_capable
    fire_mode_name = "auto" if modes.has("auto") else ("semi" if modes.has("semi") else "burst")
    fire_mode_auto = fire_mode_name == "auto"
    draw_timer = anim_draw_time
    fire_block_timer = equip_time
    position = hip_pos
    tracer_material = make_glow_material(tracer_color.lightened(0.1), tracer_color, 3.0)
    impact_material = make_glow_material(Color(1.0, 0.62, 0.25), Color(1.0, 0.55, 0.18), 2.4)
    hit_material = make_glow_material(Color(1.0, 0.25, 0.20), Color(1.0, 0.15, 0.10), 2.4)
    brass_material = StandardMaterial3D.new()
    brass_material.albedo_color = Color(0.85, 0.62, 0.20)
    brass_material.metallic = 0.8
    brass_material.roughness = 0.35
    muzzle = Node3D.new()
    muzzle.position = data["muzzle_pos"]
    add_child(muzzle)
    var flash_mesh := BoxMesh.new()
    flash_mesh.size = Vector3(0.16, 0.16, 0.22)
    muzzle_flash = MeshInstance3D.new()
    muzzle_flash.mesh = flash_mesh
    muzzle_flash.material_override = impact_material
    muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    muzzle_flash.visible = false
    muzzle.add_child(muzzle_flash)
    muzzle_light = OmniLight3D.new()
    muzzle_light.light_color = Color(1.0, 0.72, 0.38)
    muzzle_light.light_energy = 2.2
    muzzle_light.omni_range = 5.0
    muzzle_light.visible = false
    muzzle.add_child(muzzle_light)

func apply_skin_tint(tint: Color) -> void:
    if model_root == null or tint.is_equal_approx(Color.WHITE):
        return
    var meshes: Array[Node] = [model_root]
    meshes.append_array(model_root.find_children("*", "MeshInstance3D", true, false))
    for child in meshes:
        var mesh_instance := child as MeshInstance3D
        if mesh_instance == null:
            continue
        var original := mesh_instance.material_override as StandardMaterial3D
        if original == null:
            continue
        var tinted := original.duplicate() as StandardMaterial3D
        tinted.albedo_color = original.albedo_color * tint
        if original.emission_enabled:
            tinted.emission = original.emission * tint
        mesh_instance.material_override = tinted

func canonical_slot(slot: String) -> String:
    return "underbarrel" if slot == "grip" else slot

func find_compatible_slot(slots: Dictionary, requested: String) -> String:
    var canonical: String = canonical_slot(requested)
    for slot in slots.keys():
        if canonical_slot(str(slot)) == canonical:
            return str(slot)
    return ""

func report_content_issue(message: String) -> void:
    push_warning("Contenido: " + message)
    if owner_body and owner_body.has_method("show_message"):
        owner_body.call("show_message", "Contenido: " + message)

func play_piece_animation(event_name: String) -> void:
    for anim in piece_animations:
        if str(anim.get("event", "")) != event_name or str(anim.get("type", "")) != "move":
            continue
        var node: Node3D = piece_tags.get(str(anim.get("tag", ""))) as Node3D
        if node == null:
            continue
        active_piece_animations.append({"node": node, "home": node.position, "offset": anim.get("offset", Vector3.ZERO), "time": maxf(0.01, float(anim.get("time", 0.12))), "return": maxf(0.01, float(anim.get("return", 0.12))), "elapsed": 0.0})

func update_piece_animations(delta: float) -> void:
    for i in range(active_piece_animations.size() - 1, -1, -1):
        var entry: Dictionary = active_piece_animations[i]
        var node: Node3D = entry["node"] as Node3D
        if node == null:
            active_piece_animations.remove_at(i)
            continue
        var elapsed: float = float(entry["elapsed"]) + delta
        var duration: float = float(entry["time"])
        var return_time: float = float(entry["return"])
        var offset: Vector3 = entry["offset"]
        var weight: float = 1.0 - clampf((elapsed - duration) / return_time, 0.0, 1.0) if elapsed >= duration else clampf(elapsed / duration, 0.0, 1.0)
        node.position = entry["home"] + offset * weight
        if elapsed >= duration + return_time:
            node.position = entry["home"]
            active_piece_animations.remove_at(i)
        else:
            entry["elapsed"] = elapsed
            active_piece_animations[i] = entry
    var progress: float = reload_progress()
    for anim in piece_animations:
        if str(anim.get("type", "")) != "hide" or str(anim.get("event", "")) != "reload":
            continue
        var tagged: Node3D = piece_tags.get(str(anim.get("tag", ""))) as Node3D
        if tagged:
            tagged.visible = not (reloading and progress >= float(anim.get("from", 0.25)) and progress <= float(anim.get("to", 0.7)))

func read_attachment_slot(path: String) -> String:
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return ""
    for line in file.get_as_text().split("\n"):
        var trimmed: String = line.strip_edges()
        if trimmed.begins_with("attachment "):
            var rest: String = trimmed.substr("attachment ".length()).strip_edges()
            if rest.begins_with("\""):
                var closing: int = rest.find("\"", 1)
                if closing != -1:
                    return rest.substr(closing + 1).strip_edges().split(" ")[0]
            return rest.split(" ")[0]
    return ""

func install_attachment_effects(att: Dictionary, slot_node: Node3D) -> void:
    for effect in att.get("effects", []):
        var color_vector: Vector3 = effect.get("color", Vector3(0.25, 0.8, 1.0))
        var color := Color(color_vector.x, color_vector.y, color_vector.z)
        if effect.get("type") == "flashlight":
            var light := SpotLight3D.new()
            light.name = "AttachmentFlashlight"
            light.light_color = color
            light.light_energy = float(effect.get("energy", 1.0))
            light.spot_range = float(effect.get("range", 24.0))
            light.spot_angle = 18.0
            light.shadow_enabled = false
            slot_node.add_child(light)
        elif effect.get("type") == "laser":
            var ray := RayCast3D.new()
            ray.name = "AttachmentLaserRay"
            ray.target_position = Vector3(0.0, 0.0, -float(effect.get("range", 24.0)))
            ray.collision_mask = 1
            ray.collide_with_areas = false
            ray.enabled = true
            slot_node.add_child(ray)
            var beam := MeshInstance3D.new()
            beam.name = "AttachmentLaserBeam"
            var mesh := CylinderMesh.new()
            mesh.top_radius = 0.002
            mesh.bottom_radius = 0.002
            mesh.height = 1.0
            beam.mesh = mesh
            beam.material_override = make_glow_material(color, color, float(effect.get("energy", 1.0)))
            beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            slot_node.add_child(beam)
            attachment_lasers.append({"ray": ray, "beam": beam})

func update_attachment_effects() -> void:
    for entry in attachment_lasers:
        var ray: RayCast3D = entry.get("ray") as RayCast3D
        var beam: MeshInstance3D = entry.get("beam") as MeshInstance3D
        if not is_instance_valid(ray) or not is_instance_valid(beam):
            continue
        var origin: Vector3 = ray.global_position
        var endpoint: Vector3 = ray.get_collision_point() if ray.is_colliding() else ray.to_global(ray.target_position)
        var distance: float = origin.distance_to(endpoint)
        if distance < 0.02:
            beam.visible = false
            continue
        beam.visible = true
        beam.global_position = (origin + endpoint) * 0.5
        var direction: Vector3 = (endpoint - origin).normalized()
        var up: Vector3 = Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
        beam.global_transform.basis = Basis.looking_at(direction, up) * Basis(Vector3.RIGHT, PI * 0.5)
        beam.scale = Vector3.ONE
        var beam_mesh := beam.mesh as CylinderMesh
        if beam_mesh:
            beam_mesh.height = distance

func apply_attachment(att: Dictionary, slot_pos: Vector3) -> void:
    damage *= float(att.get("damage_mult", 1.0))
    damage_min *= float(att.get("damage_mult", 1.0))
    fire_interval /= maxf(0.1, float(att.get("rpm_mult", 1.0)))
    mag_size += int(att.get("mag_add", 0.0))
    reserve_max += int(att.get("reserve_add", 0.0))
    reload_time *= float(att.get("reload_mult", 1.0))
    spread_hip *= float(att.get("spread_hip_mult", 1.0))
    spread_ads *= float(att.get("spread_ads_mult", 1.0))
    recoil_pitch *= float(att.get("recoil_mult", 1.0))
    kick_amount *= float(att.get("kick_mult", 1.0))
    ads_fov += float(att.get("ads_fov_add", 0.0))
    ads_speed_mult *= float(att.get("ads_speed_mult", 1.0))
    bullet_velocity *= float(att.get("velocity_mult", 1.0))
    sound_pitch *= float(att.get("sound_pitch_mult", 1.0))
    walk_mult *= float(att.get("walk_mult", 1.0))
    ads_time *= float(att.get("ads_time_mult", 1.0))
    equip_time *= float(att.get("equip_time_mult", 1.0))
    bloom_per_shot *= float(att.get("bloom_mult", 1.0))
    bloom_max *= float(att.get("bloom_max_mult", 1.0))
    penetration += float(att.get("penetration_add", 0.0))
    torso_mult *= float(att.get("torso_mult", 1.0))
    limb_mult *= float(att.get("limb_mult", 1.0))
    flash_scale *= float(att.get("flash_scale", 1.0))
    if att.get("explicit_stats", []).has("ammo_type"):
        ammo_type = str(att["ammo_type"])
    if att.get("explicit_stats", []).has("tracer_color"):
        var tracer: Vector3 = att["tracer_color"]
        tracer_color = Color(tracer.x, tracer.y, tracer.z)
    var sight: Vector3 = att["sight_pos"]
    if sight != Vector3.INF:
        var total: Vector3 = slot_pos + sight
        ads_pos = Vector3(-total.x, -total.y, ads_pos.z)

func make_glow_material(albedo: Color, emission: Color, energy: float) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = albedo
    mat.emission_enabled = true
    mat.emission = emission
    mat.emission_energy_multiplier = energy
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    return mat

func total_capacity() -> int:
    return maxi(0, mag_size + chamber_size)

func refill() -> void:
    ammo = total_capacity()
    reserve_ammo = reserve_max
    grenade_count = grenade_capacity
    reloading = false
    shell_reloading = false
    burst_remaining = 0
    draw_timer = anim_draw_time

func reload_progress() -> float:
    var active_reload: float = reload_shell_time if shell_reloading else (reload_empty_time if ammo <= 0 and reload_empty_time > 0.0 else reload_time)
    if not reloading or active_reload <= 0.0:
        return 0.0
    return clampf(1.0 - reload_timer / active_reload, 0.0, 1.0)

func draw_progress() -> float:
    if anim_draw_time <= 0.0:
        return 1.0
    return clampf(1.0 - draw_timer / anim_draw_time, 0.0, 1.0)

func toggle_fire_mode() -> void:
    if modes.size() > 1:
        var idx: int = modes.find(fire_mode_name)
        idx = (idx + 1) % modes.size()
        fire_mode_name = modes[idx]
        fire_mode_auto = fire_mode_name == "auto"
        Sounds.play_2d(self, "assets/sounds/ui_click.wav", -10.0, 1.3)

func start_reload(blocked: bool) -> void:
    if blocked or reloading or ammo >= total_capacity() or reserve_ammo <= 0:
        return
    reloading = true
    shell_reloading = reload_type == "shells"
    reload_timer = reload_shell_time if shell_reloading else (reload_empty_time if ammo <= 0 and reload_empty_time > 0.0 else reload_time)
    play_action_sound("reload", -7.0, clampf(0.9 / maxf(0.4, reload_time) + 0.55, 0.7, 1.6))

func finish_reload() -> void:
    if shell_reloading:
        if ammo < total_capacity() and reserve_ammo > 0:
            ammo += 1
            reserve_ammo -= 1
        if ammo < total_capacity() and reserve_ammo > 0:
            reload_timer = reload_shell_time
            return
        shell_reloading = false
        reloading = false
        return
    var needed: int = total_capacity() - ammo
    var taken: int = mini(needed, reserve_ammo)
    ammo += taken
    reserve_ammo -= taken
    reloading = false

func consume_fired() -> bool:
    var value: bool = fired
    fired = false
    return value

func consume_pitch_kick() -> float:
    var value: float = pitch_kick
    pitch_kick = 0.0
    return value

func consume_yaw_kick() -> float:
    var value: float = yaw_kick
    yaw_kick = 0.0
    return value

func update_weapon(delta: float, started: bool, aiming: bool, unstable: bool, grounded: bool, speed: float, blocked: bool, sprinting: bool = false) -> void:
    fire_timer = maxf(0.0, fire_timer - delta)
    sprint_after_shot_timer = maxf(0.0, sprint_after_shot_timer - delta)
    melee_timer = maxf(0.0, melee_timer - delta)
    fire_block_timer = maxf(0.0, fire_block_timer - delta)
    cycle_timer = maxf(0.0, cycle_timer - delta)
    burst_timer = maxf(0.0, burst_timer - delta)
    bloom_now = move_toward(bloom_now, 0.0, bloom_recover * delta)
    ads_alpha = move_toward(ads_alpha, 1.0 if aiming else 0.0, delta / ads_time)
    if previous_sprinting and not sprinting:
        fire_block_timer = maxf(fire_block_timer, sprint_time)
    previous_sprinting = sprinting
    inspect_timer = maxf(0.0, inspect_timer - delta)
    update_piece_animations(delta)
    if aiming != previous_ads:
        play_action_sound("ads", -13.0)
    previous_ads = aiming
    flash_timer = maxf(0.0, flash_timer - delta)
    draw_timer = maxf(0.0, draw_timer - delta)
    if muzzle_flash:
        muzzle_flash.visible = flash_timer > 0.0
    if muzzle_light:
        muzzle_light.visible = flash_timer > 0.0
    update_attachment_effects()
    update_projectiles(delta)
    if reloading:
        reload_timer -= delta
        if reload_timer <= 0.0:
            finish_reload()
    var fire_held: bool = bool(owner_body.call("network_fire_held")) if owner_body and owner_body.has_method("network_fire_held") else (started and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
    var current_mode: String = fire_mode_name
    var want_fire: bool = fire_held and (current_mode == "auto" or (current_mode == "semi" and not prev_fire_held))
    if current_mode == "burst" and fire_held and not prev_fire_held and burst_remaining <= 0:
        burst_remaining = burst_count
        burst_timer = 0.0
    prev_fire_held = fire_held
    var burst_fire: bool = burst_remaining > 0 and burst_timer <= 0.0
    if (want_fire or burst_fire) and fire_timer <= 0.0 and cycle_timer <= 0.0 and fire_block_timer <= 0.0 and not reloading and not blocked:
        if ammo > 0:
            shoot(aiming, unstable, grounded, speed)
            fire_timer = fire_interval
            if burst_fire:
                burst_remaining -= 1
                burst_timer = burst_delay
            if cycle_type != "none":
                play_piece_animation("cycle")
                cycle_timer = maxf(cycle_time, fire_interval)
                play_action_sound("cycle", -8.0)
        else:
            play_action_sound("empty", -6.0)
            start_reload(blocked)
            fire_timer = 0.25

func throw_grenade() -> bool:
    if not can_apply_network_damage():
        return false
    if grenade_count <= 0 or effects_parent == null or camera == null:
        return false
    grenade_count -= 1
    var grenade = GrenadeScript.new()
    grenade.setup(owner_body, owner_team, owner_name, grenade_radius, grenade_damage, grenade_fuse, -camera.global_transform.basis.z * grenade_speed + Vector3.UP * 2.2)
    effects_parent.add_child(grenade)
    grenade.global_position = camera.global_position + -camera.global_transform.basis.z * 0.5
    if owner_body and owner_body.has_method("show_message"):
        owner_body.call("show_message", "Granadas: %d" % grenade_count)
    return true

func melee_attack() -> bool:
    if not can_apply_network_damage():
        return false
    if melee_timer > 0.0 or camera == null:
        return false
    melee_timer = maxf(0.08, melee_cooldown)
    var origin: Vector3 = camera.global_position
    var hit: Dictionary = raycast(origin, origin + -camera.global_transform.basis.z * melee_range)
    if hit.is_empty():
        return false
    var collider: Object = hit.get("collider")
    if collider and collider.has_method("take_damage") and str(collider.get("team")) != owner_team:
        var dealt: bool = bool(collider.call("take_damage", melee_damage, owner_team, owner_name, hit["position"], origin))
        if dealt and owner_body and owner_body.has_method("show_hitmarker"):
            var killed: bool = collider.has_method("is_alive") and not bool(collider.call("is_alive"))
            owner_body.call("show_hitmarker", false, killed, melee_damage, hit["position"])
        return dealt
    return false

func play_action_sound(action: String, volume: float = -8.0, pitch: float = 1.0) -> void:
    var path: String = str(sound_paths.get(action, ""))
    if path == "":
        if action == "reload": path = "assets/sounds/reload.wav"
        elif action == "empty": path = "assets/sounds/dry_fire.wav"
        elif action == "cycle": path = "assets/sounds/bolt.wav"
        elif action == "ads": path = "assets/sounds/ui_click.wav"
    if path != "":
        Sounds.play_2d(self, path, volume, pitch)

func damage_at(dist: float) -> float:
    if dist <= falloff_start:
        return damage
    if dist >= falloff_end:
        return damage_min
    var frac: float = (dist - falloff_start) / maxf(0.01, falloff_end - falloff_start)
    return lerpf(damage, damage_min, frac)

func can_apply_network_damage() -> bool:
    if owner_body and owner_body.get("networked") == true and owner_body.get("network_authority") != true:
        return false
    return true

func shoot(aiming: bool, unstable: bool, grounded: bool, speed: float) -> void:
    play_piece_animation("shoot")
    ammo -= 1
    fired = true
    sprint_after_shot_timer = 0.28
    recoil_kick = minf(0.09, recoil_kick + kick_amount)
    pitch_kick += recoil_pitch
    yaw_kick += randf_range(-0.0024, 0.0024) * (recoil_pitch / 0.0105)
    flash_timer = 0.035
    play_action_sound("shoot", -3.0, sound_pitch * randf_range(0.97, 1.03))
    eject_shell()
    if muzzle_flash:
        muzzle_flash.rotation.z = randf_range(0.0, TAU)
        var flash_size: float = randf_range(0.8, 1.25) * flash_scale
        muzzle_flash.scale = Vector3(flash_size, flash_size, 1.0)
    var spread: float = spread_ads if aiming else spread_hip
    spread += bloom_now
    if speed > 1.0:
        spread *= spread_move_mult
    if unstable or not grounded:
        spread += 0.018
    elif speed > 1.0:
        spread += 0.008
    bloom_now = minf(bloom_max, bloom_now + bloom_per_shot)
    var cam_basis: Basis = camera.global_transform.basis
    for pellet in range(pellets):
        var dir: Vector3 = (-cam_basis.z + cam_basis.x * randf_range(-spread, spread) + cam_basis.y * randf_range(-spread, spread)).normalized()
        var from_pos: Vector3 = camera.global_position
        if bullet_velocity > 0.0:
            projectiles.append({
                "pos": from_pos, "vel": dir * bullet_velocity,
                "dist": 0.0, "life": 3.0,
            })
        else:
            var end_pos: Vector3 = from_pos + dir * 200.0
            var hit: Dictionary = raycast(from_pos, end_pos)
            if not hit.is_empty():
                end_pos = hit["position"]
                var first_distance: float = from_pos.distance_to(end_pos)
                apply_hit(hit, first_distance, from_pos)
                var hit_collider: Object = hit.get("collider")
                if ammo_type == "ap" and penetration > 0.0 and hit_collider != null and not hit_collider.has_method("take_damage"):
                    var resistance: float = surface_resistance(hit_collider)
                    var remaining_pen: float = penetration * 1.6 - resistance
                    if remaining_pen > 0.05:
                        var further: Dictionary = raycast(end_pos + dir * 0.04, end_pos + dir * (remaining_pen + 0.04), [hit_collider.get_rid()])
                        if not further.is_empty():
                            end_pos = further["position"]
                            apply_hit(further, first_distance + from_pos.distance_to(end_pos), from_pos)
            spawn_tracer(muzzle.global_position, end_pos)

func apply_hit(hit: Dictionary, dist: float, source_position: Vector3 = Vector3.ZERO) -> void:
    var end_pos: Vector3 = hit["position"]
    var hit_normal: Vector3 = hit["normal"]
    var collider: Object = hit["collider"]
    var hit_combatant := false
    if can_apply_network_damage() and collider != null and collider.has_method("take_damage"):
        var dmg: float = damage_at(dist)
        var collider_node := collider as Node3D
        var is_headshot: bool = collider_node != null and end_pos.y > collider_node.global_position.y + 1.42
        if is_headshot:
            dmg *= headshot_mult
        elif collider_node and end_pos.y > collider_node.global_position.y + 0.72:
            dmg *= torso_mult
        else:
            dmg *= limb_mult
        if ammo_type == "hollow_point" and not is_headshot:
            dmg *= 1.15
        elif ammo_type == "ap":
            dmg *= 0.95
        last_damage = dmg
        hit_combatant = bool(collider.call("take_damage", dmg, owner_team, owner_name, end_pos, source_position))
        if hit_combatant and owner_body.has_method("show_hitmarker"):
            var eliminated: bool = collider.has_method("is_alive") and not bool(collider.call("is_alive"))
            owner_body.call("show_hitmarker", is_headshot, eliminated, dmg, end_pos)
    spawn_impact(end_pos + hit_normal * 0.02, hit_combatant)

func update_projectiles(delta: float) -> void:
    for i in range(projectiles.size() - 1, -1, -1):
        var proj: Dictionary = projectiles[i]
        var pos: Vector3 = proj["pos"]
        var vel: Vector3 = proj["vel"]
        vel.y -= bullet_gravity * delta
        var next_pos: Vector3 = pos + vel * delta
        var hit: Dictionary = raycast(pos, next_pos)
        if not hit.is_empty():
            var hit_pos: Vector3 = hit["position"]
            spawn_tracer(pos, hit_pos)
            apply_hit(hit, float(proj["dist"]) + pos.distance_to(hit_pos), pos)
            projectiles.remove_at(i)
            continue
        spawn_tracer(pos, next_pos)
        proj["pos"] = next_pos
        proj["vel"] = vel
        proj["dist"] = float(proj["dist"]) + pos.distance_to(next_pos)
        proj["life"] = float(proj["life"]) - delta
        if float(proj["life"]) <= 0.0:
            projectiles.remove_at(i)
        else:
            projectiles[i] = proj

func eject_shell() -> void:
    if effects_parent == null:
        return
    var origin: Vector3 = global_transform * eject_pos
    var eject_basis: Basis = global_transform.basis * Basis.from_euler(Vector3(
        deg_to_rad(eject_rot.x), deg_to_rad(eject_rot.y), deg_to_rad(eject_rot.z)))
    var vel: Vector3 = eject_basis.x * randf_range(0.9, 1.3) + Vector3.UP * randf_range(0.8, 1.2)
    var spin := Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0))
    var pool := get_node_or_null("/root/EffectPool")
    if pool:
        pool.call("spawn_shell", origin, brass_material, vel, spin, 0.85)

func surface_resistance(collider: Object) -> float:
    if collider == null or not collider is Node:
        return 1.0
    var node := collider as Node
    var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
    for item in meshes:
        var mesh_node := item as MeshInstance3D
        var material: Material = mesh_node.material_override
        if material is StandardMaterial3D and material.has_meta("penetration_resistance"):
            return maxf(0.0, float(material.get_meta("penetration_resistance")))
    return 1.0

func raycast(from: Vector3, to: Vector3, extra_exclude: Array[RID] = []) -> Dictionary:
    var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    if space_state == null:
        return {}
    var exclude: Array[RID] = []
    if owner_body:
        exclude.append(owner_body.get_rid())
    exclude.append_array(extra_exclude)
    # 1 = mundo, 2 = jugador, 4 = bots, 8 = bulletclip
    var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4 | 8, exclude)
    return space_state.intersect_ray(query)

func spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
    var length: float = from_pos.distance_to(to_pos)
    if length < 0.15 or effects_parent == null:
        return
    var trail_time: float = 0.11 if ammo_type == "tracer" else 0.055
    var pool := get_node_or_null("/root/EffectPool")
    if pool:
        pool.call("spawn_tracer", from_pos, to_pos, tracer_material, trail_time)

func spawn_impact(pos: Vector3, hostile: bool = false) -> void:
    if effects_parent == null:
        return
    var pool := get_node_or_null("/root/EffectPool")
    if pool:
        pool.call("spawn_impact", pos, hit_material if hostile else impact_material, 0.18)
