extends Node3D
## Arma: carga un .gmdl o un arma de un .gmcl, accesorios .gmat en
## sus slots, y
## lleva disparo, recarga, balistica y efectos. Este nodo es el holder
## del viewmodel; el jugador mueve su posicion segun sprint, slide, ADS.
## update_weapon() solo se llama desde el tick de fisica del jugador.

const Gmdl := preload("res://scripts/gmdl.gd")
const Sounds := preload("res://scripts/sounds.gd")

var camera: Camera3D
var owner_body: CharacterBody3D
var owner_team := "A"
var owner_name := "Jugador"
var effects_parent: Node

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
var ads_pos := Vector3(0.0, -0.137, -0.62)
var ads_rot := Vector3.ZERO
var eject_pos := Vector3(0.04, 0.05, 0.02)
var eject_rot := Vector3(0.0, 0.0, -55.0)
var anim_reload_dip := 0.095
var anim_reload_tilt := 0.62
var anim_draw_dip := 0.22
var anim_draw_time := 0.4
var anim_shoot_roll := 0.0

var ammo := 30
var reserve_ammo := 120
var fire_mode_auto := true
var reloading := false
var reload_timer := 0.0
var fire_timer := 0.0
var fire_block_timer := 0.0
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
var effects: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []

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
    eject_pos = data["eject_pos"]
    eject_rot = data["eject_rot"]
    anim_reload_dip = float(data["anim_reload_dip"])
    anim_reload_tilt = float(data["anim_reload_tilt"])
    anim_draw_dip = float(data["anim_draw_dip"])
    anim_draw_time = float(data["anim_draw_time"])
    anim_shoot_roll = float(data["anim_shoot_roll"])
    # Accesorios: cada .gmat declara su slot con attachment "Nombre" optic y
    # modificadores stat damage_mult, recoil_mult, mag_add...
    var slots: Dictionary = data["slots"]
    var model_root: Node3D = data["root"]
    for attachment_path in attachments:
        if str(attachment_path) == "":
            continue
        var slot_name: String = read_attachment_slot(str(attachment_path))
        if slot_name == "" or not slots.has(slot_name):
            continue
        var slot_data: Dictionary = slots[slot_name]
        var slot_node := Node3D.new()
        slot_node.name = "Slot_" + slot_name
        slot_node.position = slot_data["pos"]
        slot_node.rotation_degrees = slot_data["rot"]
        model_root.add_child(slot_node)
        var att: Dictionary = Gmdl.load_weapon(str(attachment_path), slot_node)
        apply_attachment(att, slot_data["pos"])
    ammo = mag_size
    reserve_ammo = reserve_max
    fire_mode_auto = auto_capable
    draw_timer = anim_draw_time
    position = hip_pos
    tracer_material = make_glow_material(Color(1.0, 0.82, 0.45), Color(1.0, 0.72, 0.30), 3.0)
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

func refill() -> void:
    ammo = mag_size
    reserve_ammo = reserve_max
    reloading = false
    draw_timer = anim_draw_time

func reload_progress() -> float:
    if not reloading or reload_time <= 0.0:
        return 0.0
    return clampf(1.0 - reload_timer / reload_time, 0.0, 1.0)

func draw_progress() -> float:
    if anim_draw_time <= 0.0:
        return 1.0
    return clampf(1.0 - draw_timer / anim_draw_time, 0.0, 1.0)

func toggle_fire_mode() -> void:
    if auto_capable:
        fire_mode_auto = not fire_mode_auto
        Sounds.play_2d(self, "assets/sounds/ui_click.wav", -10.0, 1.3)

func start_reload(blocked: bool) -> void:
    if blocked or reloading or ammo >= mag_size or reserve_ammo <= 0:
        return
    reloading = true
    reload_timer = reload_time
    Sounds.play_2d(self, "assets/sounds/reload.wav", -7.0, clampf(0.9 / maxf(0.4, reload_time) + 0.55, 0.7, 1.6))

func finish_reload() -> void:
    var needed: int = mag_size - ammo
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

func update_weapon(delta: float, started: bool, aiming: bool, unstable: bool, grounded: bool, speed: float, blocked: bool) -> void:
    fire_timer = maxf(0.0, fire_timer - delta)
    fire_block_timer = maxf(0.0, fire_block_timer - delta)
    flash_timer = maxf(0.0, flash_timer - delta)
    draw_timer = maxf(0.0, draw_timer - delta)
    if muzzle_flash:
        muzzle_flash.visible = flash_timer > 0.0
    if muzzle_light:
        muzzle_light.visible = flash_timer > 0.0
    update_effects(delta)
    update_projectiles(delta)
    if reloading:
        reload_timer -= delta
        if reload_timer <= 0.0:
            finish_reload()
    var fire_held: bool = started and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
    var want_fire: bool = fire_held and (fire_mode_auto or not prev_fire_held)
    prev_fire_held = fire_held
    if want_fire and fire_timer <= 0.0 and not reloading and not blocked:
        if ammo > 0:
            shoot(aiming, unstable, grounded, speed)
            fire_timer = fire_interval
        else:
            Sounds.play_2d(self, "assets/sounds/dry_fire.wav", -6.0)
            start_reload(blocked)
            fire_timer = 0.25

func damage_at(dist: float) -> float:
    if dist <= falloff_start:
        return damage
    if dist >= falloff_end:
        return damage_min
    var frac: float = (dist - falloff_start) / maxf(0.01, falloff_end - falloff_start)
    return lerpf(damage, damage_min, frac)

func shoot(aiming: bool, unstable: bool, grounded: bool, speed: float) -> void:
    ammo -= 1
    fired = true
    fire_block_timer = 0.28
    recoil_kick = minf(0.09, recoil_kick + kick_amount)
    pitch_kick += recoil_pitch
    yaw_kick += randf_range(-0.0024, 0.0024) * (recoil_pitch / 0.0105)
    flash_timer = 0.035
    Sounds.play_2d(self, sound_path, -3.0, sound_pitch * randf_range(0.97, 1.03))
    eject_shell()
    if muzzle_flash:
        muzzle_flash.rotation.z = randf_range(0.0, TAU)
        var flash_scale: float = randf_range(0.8, 1.25)
        muzzle_flash.scale = Vector3(flash_scale, flash_scale, 1.0)
    var spread: float = spread_ads if aiming else spread_hip
    if unstable or not grounded:
        spread += 0.018
    elif speed > 1.0:
        spread += 0.008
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
                apply_hit(hit, from_pos.distance_to(end_pos))
            spawn_tracer(muzzle.global_position, end_pos)

func apply_hit(hit: Dictionary, dist: float) -> void:
    var end_pos: Vector3 = hit["position"]
    var hit_normal: Vector3 = hit["normal"]
    var collider: Object = hit["collider"]
    var hit_combatant := false
    if collider != null and collider.has_method("take_damage"):
        var dmg: float = damage_at(dist)
        var collider_node := collider as Node3D
        if collider_node and end_pos.y > collider_node.global_position.y + 1.42:
            dmg *= headshot_mult
        hit_combatant = bool(collider.call("take_damage", dmg, owner_team, owner_name, end_pos))
        if hit_combatant and owner_body.has_method("show_hitmarker"):
            owner_body.call("show_hitmarker")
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
            apply_hit(hit, float(proj["dist"]) + pos.distance_to(hit_pos))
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
    var mesh := BoxMesh.new()
    mesh.size = Vector3(0.012, 0.012, 0.035)
    var inst := MeshInstance3D.new()
    inst.mesh = mesh
    inst.material_override = brass_material
    inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    effects_parent.add_child(inst)
    var origin: Vector3 = global_transform * eject_pos
    inst.global_position = origin
    var eject_basis: Basis = global_transform.basis * Basis.from_euler(Vector3(
        deg_to_rad(eject_rot.x), deg_to_rad(eject_rot.y), deg_to_rad(eject_rot.z)))
    var vel: Vector3 = eject_basis.x * randf_range(0.9, 1.3) + Vector3.UP * randf_range(0.8, 1.2)
    effects.append({
        "node": inst, "timer": 0.85, "life": 0.85,
        "vel": vel, "spin": Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0)),
    })

func raycast(from: Vector3, to: Vector3) -> Dictionary:
    var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    if space_state == null:
        return {}
    var exclude: Array[RID] = []
    if owner_body:
        exclude.append(owner_body.get_rid())
    # 1 = mundo, 2 = jugador, 4 = bots, 8 = bulletclip
    var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4 | 8, exclude)
    return space_state.intersect_ray(query)

func spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
    var length: float = from_pos.distance_to(to_pos)
    if length < 0.15 or effects_parent == null:
        return
    var mesh := BoxMesh.new()
    mesh.size = Vector3(0.006, 0.006, length)
    var inst := MeshInstance3D.new()
    inst.mesh = mesh
    inst.material_override = tracer_material
    inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    effects_parent.add_child(inst)
    var dir: Vector3 = (to_pos - from_pos).normalized()
    var up_hint: Vector3 = Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
    inst.global_transform = Transform3D(Basis.looking_at(dir, up_hint), (from_pos + to_pos) * 0.5)
    effects.append({"node": inst, "timer": 0.055, "life": 0.055})

func spawn_impact(pos: Vector3, hostile: bool = false) -> void:
    if effects_parent == null:
        return
    var mesh := SphereMesh.new()
    mesh.radius = 0.035
    mesh.height = 0.07
    var inst := MeshInstance3D.new()
    inst.mesh = mesh
    inst.material_override = hit_material if hostile else impact_material
    inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    effects_parent.add_child(inst)
    inst.global_position = pos
    effects.append({"node": inst, "timer": 0.18, "life": 0.18})

func update_effects(delta: float) -> void:
    for i in range(effects.size() - 1, -1, -1):
        var entry: Dictionary = effects[i]
        var timer: float = float(entry["timer"]) - delta
        var node: Node3D = entry["node"] as Node3D
        if timer <= 0.0 or node == null:
            if node:
                node.queue_free()
            effects.remove_at(i)
        else:
            entry["timer"] = timer
            if entry.has("vel"):
                var vel: Vector3 = entry["vel"]
                vel.y -= 9.8 * delta
                entry["vel"] = vel
                node.global_position += vel * delta
                node.rotation += (entry["spin"] as Vector3) * delta
            effects[i] = entry
            var life: float = float(entry["life"])
            var fade: float = clampf(timer / life, 0.05, 1.0)
            node.scale = Vector3.ONE * fade
