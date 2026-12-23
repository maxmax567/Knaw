extends CharacterBody3D
## Jugador: solo movimiento e input. Sprint, stance, slide, dive, super
## jump, vault, air slide, bhop/leapslide, zingus y escaleras.
## El arma vive en weapon.gd y se carga de un .gmdl; el HUD en hud.gd.

signal died(victim_team: String, killer_team: String, killer_name: String, victim_name: String)

const WeaponScript := preload("res://scripts/weapon.gd")
const Gmdl := preload("res://scripts/gmdl.gd")
const HudScript := preload("res://scripts/hud.gd")
const Sounds := preload("res://scripts/sounds.gd")
const LoadoutCatalog := preload("res://scripts/loadout_catalog.gd")

enum Stance { STAND, CROUCH, PRONE }

const WALK_SPEED := 4.9
const SPRINT_SPEED := 6.65
const ADS_SPEED := 3.55
const CROUCH_SPEED := 2.65
const PRONE_SPEED := 1.25
const GRAVITY := 17.0
const JUMP_VELOCITY := 7.15
const SLIDE_TIME := 0.78
const SLIDE_BOOST := 7.45
const DIVE_UP := 5.9
const SUPER_JUMP_BOOST := 3.15
const DOUBLE_JUMP_BOOST := 2.35
const NETWORK_STATE_KEYS := [KEY_A, KEY_D, KEY_W, KEY_S, KEY_SHIFT]
const NETWORK_ACTION_KEYS := [KEY_W, KEY_SHIFT, KEY_C, KEY_CTRL, KEY_X, KEY_Z, KEY_SPACE, KEY_R, KEY_E, KEY_1, KEY_2, KEY_V, KEY_G, KEY_B, KEY_Q]

var stance: Stance = Stance.STAND
var head: Node3D
var camera: Camera3D
var weapon
var hud
var collision_shape: CollisionShape3D
var capsule: CapsuleShape3D
var ladder_detector: Area3D
var pitch := 0.0
var started := false
var spawn_position := Vector3(0.0, 0.1, 30.0)
var spawn_yaw := 0.0
var spawn_points: Array = []
var team := "A"
var weapon_path := "res://weapons/ak12.gmdl"
var weapon_attachments: Array = []
var primary_weapon_path := ""
var primary_weapon_attachments: Array = []
var secondary_weapon_path := "res://weapons/mp5.gmdl"
var secondary_weapon_attachments: Array = []
var loadout_data: Dictionary = {}
var gun_game_mode := false
var active_weapon_slot := 1
var weapon_states: Dictionary = {}
var zones: Array = []
var step_distance := 0.0
var current_zone_type := ""
var health := 100.0
var max_health := 100.0
var dead := false
var respawn_timer := 0.0
var spawn_protection_timer := 0.0
var score_a := 0
var score_b := 0
var sprint_latched := false
var current_sprinting := false
var current_aiming := false
var prev_shift := false
var last_w_press := -10.0
var last_c_press := -10.0
var last_sprint_time := -10.0
var coyote_timer := 0.0
var jump_buffer := 0.0
var air_time := 0.0
var fall_speed := 0.0
var was_grounded := true
var sliding := false
var slide_timer := 0.0
var slide_cooldown := 0.0
var slide_controlled := false
var slide_prone := false
var slide_dir := Vector3.FORWARD
var air_slide_queued := false
var diving := false
var dive_land_stance: Stance = Stance.PRONE
var vaulting := false
var vault_timer := 0.0
var vault_duration := 0.4
var vault_start := Vector3.ZERO
var vault_end := Vector3.ZERO
var vault_peak_y := 0.0
var vault_dir := Vector3.FORWARD
var vault_exit_speed := 0.0
var vault_end_stance: Stance = Stance.STAND
var on_ladder := false
var ladder_normal := Vector3.BACK
var ladder_top_y := 0.0
var ladder_cooldown := 0.0
var land_boost_window := 0.0
var pending_stance := -1
var in_physics := false
var land_dip := 0.0
var bob_time := 0.0
var sway := Vector2.ZERO
var aim_toggled := false
var networked := false
var network_peer_id := 0
var display_name := "Jugador"
var is_local_player := true
var network_authority := false
var network_input_authority := false
var network_replica := false
var network_input_sequence := 0
var last_authoritative_input_sequence := -1
var network_keys: Dictionary = {}
var network_buttons: Dictionary = {}
var pending_network_events: Array[Dictionary] = []
var network_avatar: Node3D
var network_label: Label3D
var network_target_position := Vector3.ZERO
var network_target_velocity := Vector3.ZERO
var network_target_yaw := 0.0
var network_target_pitch := 0.0
var network_target_stance: Stance = Stance.STAND
var network_target_sprinting := false
var network_target_aiming := false
var network_target_sliding := false
var network_target_diving := false
var network_snapshot_has_target := false

func now() -> float:
    return float(Time.get_ticks_msec()) / 1000.0

func _ready() -> void:
    collision_layer = 2
    collision_mask = 1
    spawn_protection_timer = 1.5
    floor_snap_length = 0.42
    floor_max_angle = deg_to_rad(52.0)
    build_body()
    primary_weapon_path = str(loadout_data.get("primary_path", weapon_path))
    primary_weapon_attachments = weapon_attachments.duplicate()
    secondary_weapon_path = str(loadout_data.get("secondary_path", secondary_weapon_path))
    secondary_weapon_attachments = loadout_data.get("secondary_accessories", []).duplicate()
    weapon_path = primary_weapon_path
    weapon = WeaponScript.new()
    weapon.name = "Weapon"
    head.add_child(weapon)
    weapon.setup(camera, self, weapon_path, team, weapon_attachments)
    weapon.owner_name = display_name
    configure_special_attacks(weapon)
    apply_weapon_skin(weapon)
    hud = HudScript.new()
    hud.name = "HUD"
    add_child(hud)
    if networked and not is_local_player:
        camera.current = false
        weapon.visible = false
        hud.visible = false
        build_network_avatar()

func build_network_avatar() -> void:
    network_avatar = Node3D.new()
    network_avatar.name = "NetworkAvatar"
    add_child(network_avatar)
    var body_mesh := MeshInstance3D.new()
    var body_shape := CapsuleMesh.new()
    body_shape.radius = 0.31
    body_shape.height = 1.28
    body_mesh.mesh = body_shape
    body_mesh.position.y = 0.93
    var body_material := StandardMaterial3D.new()
    body_material.albedo_color = Color(0.15, 0.68, 0.72) if team == "A" else Color(0.82, 0.33, 0.20)
    body_mesh.material_override = body_material
    network_avatar.add_child(body_mesh)
    var head_mesh := MeshInstance3D.new()
    var head_shape := SphereMesh.new()
    head_shape.radius = 0.19
    head_shape.height = 0.38
    head_mesh.mesh = head_shape
    head_mesh.position.y = 1.68
    head_mesh.material_override = body_material
    network_avatar.add_child(head_mesh)
    var weapon_mesh := MeshInstance3D.new()
    var weapon_shape := BoxMesh.new()
    weapon_shape.size = Vector3(0.11, 0.12, 0.62)
    weapon_mesh.mesh = weapon_shape
    weapon_mesh.position = Vector3(0.27, 1.12, -0.35)
    var weapon_material := StandardMaterial3D.new()
    weapon_material.albedo_color = Color(0.10, 0.12, 0.14)
    weapon_mesh.material_override = weapon_material
    network_avatar.add_child(weapon_mesh)
    network_label = Label3D.new()
    network_label.text = display_name
    network_label.position.y = 2.08
    network_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    network_label.font_size = 28
    network_label.pixel_size = 0.006
    network_label.outline_size = 4
    network_label.modulate = Color(0.60, 0.95, 1.0) if team == "A" else Color(1.0, 0.72, 0.55)
    network_avatar.add_child(network_label)

func begin() -> void:
    started = true
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    if hud:
        hud.set_help_visible(false)

func show_message(text: String) -> void:
    if hud:
        hud.show_message(text)

func show_hitmarker(headshot: bool = false, eliminated: bool = false, damage: float = 0.0, hit_pos: Vector3 = Vector3.ZERO) -> void:
    var sound_action := "kill" if eliminated else ("headshot" if headshot else "hit")
    var path: String = str(weapon.sound_paths.get(sound_action, ""))
    if path == "":
        path = "assets/sounds/hitmarker.wav"
    Sounds.play_2d(self, path, -14.0 if not eliminated else -9.0, 1.0)
    if hud:
        hud.show_hitmarker(headshot, eliminated, damage, hit_pos)

func show_killfeed(killer_name: String, victim_name: String, headshot: bool = false) -> void:
    if hud:
        hud.add_killfeed(killer_name, victim_name, headshot)

func heal(amount: float) -> void:
    if dead:
        return
    health = minf(max_health, health + amount)
    Sounds.play_2d(self, "assets/sounds/heal.wav", -10.0)
    show_message("+%d de vida" % int(amount))

func refill_ammo() -> void:
    if weapon:
        weapon.refill()
    Sounds.play_2d(self, "assets/sounds/reload.wav", -8.0, 1.2)
    show_message("Municion repuesta")

func zone_at(pos: Vector3) -> Dictionary:
    for zone in zones:
        var center: Vector3 = zone["pos"]
        var size: Vector3 = zone["size"]
        if absf(pos.x - center.x) <= size.x * 0.5 and absf(pos.z - center.z) <= size.z * 0.5 and pos.y >= center.y - size.y * 0.5 - 0.4 and pos.y <= center.y + size.y * 0.5:
            return zone
    return {}

func is_alive() -> bool:
    return not dead and health > 0.0

func take_damage(amount: float, attacker_team: String, attacker_name: String, _hit_pos: Vector3, attacker_pos: Vector3 = Vector3.ZERO) -> bool:
    if networked and not network_authority:
        return false
    if dead or attacker_team == team or spawn_protection_timer > 0.0:
        return false
    health -= amount
    Sounds.play_2d(self, "assets/sounds/hurt.wav", -9.0, randf_range(0.92, 1.08))
    if hud:
        var attacker_local: Vector3 = to_local(attacker_pos) if attacker_pos != Vector3.ZERO else Vector3.ZERO
        hud.flash_damage(atan2(attacker_local.x, -attacker_local.z))
    if health <= 0.0:
        die(attacker_team, attacker_name)
    return true

func die(killer_team: String, killer_name: String) -> void:
    if dead:
        return
    dead = true
    Sounds.play_2d(self, "assets/sounds/death.wav", -6.0)
    respawn_timer = 3.0
    velocity = Vector3.ZERO
    sliding = false
    diving = false
    vaulting = false
    on_ladder = false
    if weapon:
        weapon.visible = false
    if network_avatar:
        network_avatar.visible = false
    collision_layer = 0
    emit_signal("died", team, killer_team, killer_name, display_name)

func respawn() -> void:
    if networked and not network_authority:
        return
    dead = false
    health = max_health
    collision_layer = 2
    if weapon:
        weapon.visible = not networked or is_local_player
        weapon.refill()
    if network_avatar:
        network_avatar.visible = true
    reset_to_spawn()

func build_body() -> void:
    capsule = CapsuleShape3D.new()
    capsule.radius = 0.36
    capsule.height = 1.78
    collision_shape = CollisionShape3D.new()
    collision_shape.shape = capsule
    collision_shape.position.y = 0.89
    add_child(collision_shape)
    head = Node3D.new()
    head.name = "Head"
    head.position.y = 1.62
    add_child(head)
    camera = Camera3D.new()
    camera.fov = 75.0
    camera.near = 0.035
    camera.far = 240.0
    camera.current = true
    head.add_child(camera)
    ladder_detector = Area3D.new()
    ladder_detector.collision_layer = 0
    ladder_detector.collision_mask = 8
    ladder_detector.monitoring = true
    var detector_shape := CollisionShape3D.new()
    var detector_capsule := CapsuleShape3D.new()
    detector_capsule.radius = 0.55
    detector_capsule.height = 1.7
    detector_shape.shape = detector_capsule
    detector_shape.position.y = 0.9
    ladder_detector.add_child(detector_shape)
    add_child(ladder_detector)

func stance_height(value: Stance) -> float:
    if value == Stance.CROUCH:
        return 1.18
    if value == Stance.PRONE:
        return 0.75
    return 1.78

func stance_eye(value: Stance) -> float:
    if value == Stance.CROUCH:
        return 1.04
    if value == Stance.PRONE:
        return 0.56
    return 1.62

func stance_name() -> String:
    if stance == Stance.CROUCH:
        return "CROUCH"
    if stance == Stance.PRONE:
        return "PRONE"
    return "STAND"

func has_clearance(pos: Vector3, height: float) -> bool:
    if not in_physics:
        return true
    var shape := CapsuleShape3D.new()
    shape.radius = 0.34
    shape.height = height
    var params := PhysicsShapeQueryParameters3D.new()
    params.shape = shape
    params.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, height * 0.5 + 0.05, 0.0))
    params.collision_mask = 1
    var exclude: Array[RID] = [get_rid()]
    params.exclude = exclude
    var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    if space_state == null:
        return true
    var hits: Array[Dictionary] = space_state.intersect_shape(params, 1)
    return hits.is_empty()

func set_stance(value: Stance, force: bool = false) -> bool:
    var height: float = stance_height(value)
    if not force and height > stance_height(stance) and not in_physics:
        pending_stance = int(value)
        return true
    pending_stance = -1
    if value == stance:
        return true
    if not force and height > stance_height(stance) and not has_clearance(global_position, height):
        return false
    stance = value
    capsule.height = height
    collision_shape.position.y = height * 0.5
    return true

func horizontal_speed() -> float:
    return Vector2(velocity.x, velocity.z).length()

func horizontal_velocity() -> Vector3:
    return Vector3(velocity.x, 0.0, velocity.z)

func set_horizontal(value: Vector3) -> void:
    velocity.x = value.x
    velocity.z = value.z

func facing_dir() -> Vector3:
    var dir: Vector3 = -global_transform.basis.z
    dir.y = 0.0
    return dir.normalized()

func wish_dir(input_dir: Vector2) -> Vector3:
    var dir: Vector3 = transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)
    dir.y = 0.0
    if dir.length() > 0.001:
        dir = dir.normalized()
    return dir

func uses_network_input() -> bool:
    return networked and network_authority and network_input_authority and not is_local_player

func input_key_pressed(keycode: int) -> bool:
    if uses_network_input():
        return bool(network_keys.get(keycode, false))
    return Input.is_physical_key_pressed(keycode)

func input_button_pressed(button_name: String) -> bool:
    if uses_network_input():
        return bool(network_buttons.get(button_name, false))
    if button_name == "fire":
        return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
    if button_name == "aim":
        return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
    return false

func network_fire_held() -> bool:
    return started and input_button_pressed("fire")

func read_input() -> Vector2:
    var input_dir := Vector2.ZERO
    if input_key_pressed(KEY_A): input_dir.x -= 1.0
    if input_key_pressed(KEY_D): input_dir.x += 1.0
    if input_key_pressed(KEY_W): input_dir.y -= 1.0
    if input_key_pressed(KEY_S): input_dir.y += 1.0
    return input_dir.normalized()

func shift_held() -> bool:
    return input_key_pressed(KEY_SHIFT)

func sprint_input() -> bool:
    return shift_held() or sprint_latched

func capture_network_input() -> Dictionary:
    network_input_sequence += 1
    var keys: Dictionary = {}
    for keycode in NETWORK_STATE_KEYS:
        keys[int(keycode)] = Input.is_physical_key_pressed(int(keycode))
    var buttons := {
        "fire": Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),
        "aim": Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT),
    }
    var events := pending_network_events.duplicate(true)
    pending_network_events.clear()
    return {
        "seq": network_input_sequence,
        "keys": keys,
        "buttons": buttons,
        "events": events,
        "yaw": rotation.y,
        "pitch": pitch,
    }

func apply_authoritative_input(payload: Dictionary) -> void:
    if not uses_network_input() or payload.size() > 8:
        return
    var sequence_value: Variant = payload.get("seq", -1)
    if typeof(sequence_value) != TYPE_INT or int(sequence_value) <= last_authoritative_input_sequence:
        return
    var keys_value: Variant = payload.get("keys", {})
    var buttons_value: Variant = payload.get("buttons", {})
    var events_value: Variant = payload.get("events", [])
    if not (keys_value is Dictionary) or not (buttons_value is Dictionary) or not (events_value is Array):
        return
    if keys_value.size() > NETWORK_STATE_KEYS.size() or buttons_value.size() > 2 or events_value.size() > 16:
        return
    var clean_keys: Dictionary = {}
    for keycode_value in NETWORK_STATE_KEYS:
        var value: Variant = keys_value.get(int(keycode_value), false)
        if typeof(value) != TYPE_BOOL:
            return
        clean_keys[int(keycode_value)] = value
    var clean_buttons: Dictionary = {}
    for button_name in ["fire", "aim"]:
        var value: Variant = buttons_value.get(button_name, false)
        if typeof(value) != TYPE_BOOL:
            return
        clean_buttons[button_name] = value
    var yaw_value: Variant = payload.get("yaw", rotation.y)
    var pitch_value: Variant = payload.get("pitch", pitch)
    if typeof(yaw_value) not in [TYPE_FLOAT, TYPE_INT] or typeof(pitch_value) not in [TYPE_FLOAT, TYPE_INT]:
        return
    var input_yaw := float(yaw_value)
    var input_pitch := float(pitch_value)
    if not is_finite(input_yaw) or not is_finite(input_pitch):
        return
    last_authoritative_input_sequence = int(sequence_value)
    network_keys = clean_keys
    network_buttons = clean_buttons
    rotation.y = wrapf(input_yaw, -PI, PI)
    pitch = clampf(input_pitch, -1.45, 1.45)
    started = true
    for event_value in events_value:
        if not (event_value is Dictionary):
            continue
        var keycode := int(event_value.get("key", -1))
        var pressed_value: Variant = event_value.get("pressed", false)
        if NETWORK_ACTION_KEYS.has(keycode) and typeof(pressed_value) == TYPE_BOOL:
            _handle_gameplay_key(keycode, bool(pressed_value))
        elif int(event_value.get("button", -1)) == MOUSE_BUTTON_RIGHT and typeof(pressed_value) == TYPE_BOOL and bool(pressed_value) and diving:
            dive_land_stance = Stance.STAND

func _unhandled_input(event: InputEvent) -> void:
    if dead or (networked and not is_local_player):
        return
    if event is InputEventMouseButton:
        var mouse_event := event as InputEventMouseButton
        if networked and is_local_player and not network_authority and pending_network_events.size() < 16:
            pending_network_events.append({"button": mouse_event.button_index, "pressed": mouse_event.pressed})
        if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
            started = true
            hud.set_help_visible(false)
            return
        if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_RIGHT and diving:
            dive_land_stance = Stance.STAND
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        var motion := event as InputEventMouseMotion
        rotate_y(-motion.relative.x * 0.0022)
        pitch = clampf(pitch - motion.relative.y * 0.0022, -1.45, 1.45)
        sway += motion.relative * 0.00032
        sway = sway.limit_length(0.035)
    if event is InputEventKey:
        var key_event := event as InputEventKey
        if networked and is_local_player and not network_authority and started and NETWORK_ACTION_KEYS.has(key_event.keycode) and pending_network_events.size() < 16:
            pending_network_events.append({"key": key_event.keycode, "pressed": key_event.pressed})
        if key_event.pressed:
            if not key_event.echo:
                _handle_gameplay_key(key_event.keycode, true)
        else:
            _handle_gameplay_key(key_event.keycode, false)

func _handle_gameplay_key(keycode: int, pressed: bool) -> void:
    if dead:
        return
    if not pressed:
        if keycode == KEY_W:
            sprint_latched = false
        return
    if not started:
        return
    match keycode:
        KEY_W:
            if now() - last_w_press < 0.32:
                sprint_latched = true
            last_w_press = now()
        KEY_SHIFT:
            if diving:
                dive_land_stance = Stance.STAND
            elif is_on_floor() and not sliding and stance != Stance.STAND:
                set_stance(Stance.STAND)
        KEY_C:
            handle_c()
        KEY_CTRL:
            handle_ctrl()
        KEY_X:
            handle_x()
        KEY_Z:
            handle_z()
        KEY_SPACE:
            jump_buffer = 0.12
        KEY_R:
            weapon.start_reload(vaulting or on_ladder)
        KEY_E:
            interact_with_world()
        KEY_F3:
            if hud:
                hud.damage_number_enabled = not hud.damage_number_enabled
            show_message("Números de daño: %s" % ("sí" if hud and hud.damage_number_enabled else "no"))
        KEY_T:
            if networked:
                show_message("Reaparición controlada por el anfitrión.")
            else:
                reset_to_spawn()
        KEY_1:
            switch_weapon_slot(1)
        KEY_2:
            switch_weapon_slot(2)
        KEY_V:
            weapon.toggle_fire_mode()
        KEY_I:
            if not weapon.reloading and not sliding and not diving:
                weapon.inspect_timer = 1.35
                weapon.play_piece_animation("inspect")
        KEY_G:
            weapon.throw_grenade()
        KEY_B:
            weapon.melee_attack()
        KEY_Q:
            aim_toggled = not aim_toggled
        KEY_H:
            if hud:
                hud.toggle_help()
        KEY_F, KEY_F11:
            toggle_fullscreen()
        KEY_ESCAPE:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
            started = false
            if hud:
                hud.set_help_visible(true)

func interact_with_world() -> void:
    var origin: Vector3 = camera.global_position
    var hit: Dictionary = raycast(origin, origin + -camera.global_transform.basis.z * 3.0)
    if hit.is_empty():
        return
    var collider: Object = hit.get("collider")
    if collider and collider.has_method("interact"):
        collider.call("interact", self)

func reload_weapon_content() -> bool:
    var base_path: String = weapon_path.get_slice("#", 0)
    if not FileAccess.file_exists(base_path):
        show_message("Recarga cancelada: no existe %s" % base_path.get_file())
        return false
    if base_path.to_lower().ends_with(".gmcl"):
        var selector: String = weapon_path.get_slice("#", 1)
        if selector != "" and selector not in Gmdl.list_collection(base_path):
            show_message("El arma equipada ya no existe en su colección")
            return false
    var old_ammo: int = weapon.ammo
    var old_reserve: int = weapon.reserve_ammo
    var old_mode: String = weapon.fire_mode_name
    var fresh = WeaponScript.new()
    fresh.name = "Weapon"
    head.add_child(fresh)
    fresh.setup(camera, self, weapon_path, team, weapon_attachments)
    configure_special_attacks(fresh)
    apply_weapon_skin(fresh)
    fresh.ammo = mini(old_ammo, fresh.total_capacity())
    fresh.reserve_ammo = mini(old_reserve, fresh.reserve_max)
    if fresh.modes.has(old_mode):
        fresh.fire_mode_name = old_mode
        fresh.fire_mode_auto = old_mode == "auto"
    weapon.queue_free()
    weapon = fresh
    return true

func configure_special_attacks(target_weapon) -> void:
    var melee: Dictionary = LoadoutCatalog.melee_definition(str(loadout_data.get("melee", "knife")))
    if not melee.is_empty():
        target_weapon.melee_damage = float(melee.get("damage", target_weapon.melee_damage))
        target_weapon.melee_range = float(melee.get("range", target_weapon.melee_range))
        target_weapon.melee_cooldown = float(melee.get("cooldown", target_weapon.melee_cooldown))
    var grenade: Dictionary = LoadoutCatalog.grenade_definition(str(loadout_data.get("grenades", "frag")))
    if not grenade.is_empty():
        target_weapon.grenade_damage = float(grenade.get("damage", target_weapon.grenade_damage))
        target_weapon.grenade_radius = float(grenade.get("radius", target_weapon.grenade_radius))
        target_weapon.grenade_fuse = float(grenade.get("fuse", target_weapon.grenade_fuse))
        target_weapon.grenade_speed = float(grenade.get("speed", target_weapon.grenade_speed))
        target_weapon.grenade_capacity = maxi(0, int(grenade.get("count", target_weapon.grenade_capacity)))
        target_weapon.grenade_count = target_weapon.grenade_capacity

func apply_weapon_skin(target_weapon) -> void:
    var skin: Dictionary = LoadoutCatalog.skin_definition(str(loadout_data.get("skin", "default")))
    if not skin.is_empty() and target_weapon.has_method("apply_skin_tint"):
        target_weapon.call("apply_skin_tint", skin.get("tint", Color.WHITE))

func weapon_state_key(slot: int, path: String) -> String:
    return "%d:%s" % [slot, path]

func switch_weapon_slot(slot: int, notify: bool = true) -> bool:
    if slot not in [1, 2] or (slot == 2 and gun_game_mode):
        return false
    var target_path := primary_weapon_path if slot == 1 else secondary_weapon_path
    var target_attachments: Array = primary_weapon_attachments if slot == 1 else secondary_weapon_attachments
    if target_path.is_empty():
        return false
    var result := equip_weapon(target_path, target_attachments, slot, notify)
    return result

func equip_weapon(target_path: String, target_attachments: Array, slot: int, notify: bool = true) -> bool:
    var base_path := target_path.get_slice("#", 0)
    if not FileAccess.file_exists(base_path):
        return false
    if weapon_path == target_path and weapon_attachments == target_attachments:
        active_weapon_slot = slot
        return true
    var remaining_grenades := int(weapon.grenade_count) if weapon != null else -1
    if weapon != null:
        weapon_states[weapon_state_key(active_weapon_slot, weapon_path)] = {
            "ammo": int(weapon.ammo),
            "reserve": int(weapon.reserve_ammo),
            "fire_mode": str(weapon.fire_mode_name),
        }
    var fresh = WeaponScript.new()
    fresh.name = "Weapon"
    head.add_child(fresh)
    fresh.setup(camera, self, target_path, team, target_attachments)
    configure_special_attacks(fresh)
    apply_weapon_skin(fresh)
    if remaining_grenades >= 0:
        fresh.grenade_count = mini(remaining_grenades, fresh.grenade_capacity)
    var state_key := weapon_state_key(slot, target_path)
    if weapon_states.has(state_key):
        var state: Dictionary = weapon_states[state_key]
        fresh.ammo = clampi(int(state.get("ammo", fresh.ammo)), 0, fresh.total_capacity())
        fresh.reserve_ammo = clampi(int(state.get("reserve", fresh.reserve_ammo)), 0, fresh.reserve_max)
        var saved_mode := str(state.get("fire_mode", ""))
        if fresh.modes.has(saved_mode):
            fresh.fire_mode_name = saved_mode
            fresh.fire_mode_auto = saved_mode == "auto"
    var old_weapon = weapon
    weapon = fresh
    weapon_path = target_path
    weapon_attachments = target_attachments.duplicate()
    active_weapon_slot = slot
    if old_weapon != null:
        old_weapon.queue_free()
    if notify:
        show_message("Arma %d · %s" % [slot, str(fresh.weapon_name)])
    return true

func set_gun_game_weapon(target_path: String) -> bool:
    primary_weapon_path = target_path
    primary_weapon_attachments = []
    return equip_weapon(target_path, [], 1, true)

func toggle_fullscreen() -> void:
    var mode: int = DisplayServer.window_get_mode()
    if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
    else:
        DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
        if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
            # Ventana incrustada en el editor: solo admite modo ventana.
            hud.show_message("Desactiva Embed Game en la pestana Game para pantalla completa")

func can_slide() -> bool:
    if sliding or vaulting or on_ladder or slide_cooldown > 0.0:
        return false
    if not is_on_floor():
        return false
    if horizontal_speed() < 5.45:
        return false
    return sprint_input() or now() - last_sprint_time < 0.22

func start_slide(force: bool = false) -> void:
    var input_dir: Vector2 = read_input()
    var wish: Vector3 = wish_dir(input_dir)
    slide_controlled = sprint_input()
    if slide_controlled:
        slide_dir = wish if wish.length() > 0.1 else horizontal_velocity().normalized()
    else:
        slide_dir = wish if wish.length() > 0.1 else horizontal_velocity().normalized()
    if slide_dir.length() < 0.1:
        slide_dir = facing_dir()
    var speed: float = clampf(maxf(horizontal_speed() * 1.16, SLIDE_BOOST), SLIDE_BOOST, 9.25)
    set_horizontal(slide_dir * speed)
    sliding = true
    Sounds.play_2d(self, "assets/sounds/slide.wav", -13.0, randf_range(0.92, 1.08))
    slide_prone = false
    slide_timer = SLIDE_TIME
    air_slide_queued = false
    set_stance(Stance.CROUCH, true)
    if force:
        slide_controlled = sprint_input()

func end_slide() -> void:
    if not sliding:
        return
    sliding = false
    slide_cooldown = 0.16
    if slide_prone:
        set_stance(Stance.PRONE, true)
    elif shift_held() and input_key_pressed(KEY_W):
        set_stance(Stance.STAND)
    else:
        set_stance(Stance.CROUCH, true)

func prone_slide_boost() -> void:
    slide_prone = true
    set_stance(Stance.PRONE, true)
    var boosted: Vector3 = horizontal_velocity() * 1.07
    if boosted.length() > 9.6:
        boosted = boosted.normalized() * 9.6
    set_horizontal(boosted)
    slide_timer = maxf(slide_timer, 0.42)

func handle_c() -> void:
    if vaulting:
        if vault_timer < vault_duration * 0.55:
            vault_end_stance = Stance.CROUCH if vault_end_stance == Stance.STAND else Stance.PRONE
        return
    if sliding:
        if not slide_prone:
            prone_slide_boost()
        return
    if not is_on_floor():
        if sprint_input() or horizontal_speed() > 5.2:
            air_slide_queued = true
            velocity.y = minf(velocity.y, -1.6)
        return
    if can_slide():
        start_slide()
        return
    if stance == Stance.STAND:
        set_stance(Stance.CROUCH)
    elif stance == Stance.CROUCH:
        if now() - last_c_press < 0.38:
            set_stance(Stance.PRONE)
        else:
            set_stance(Stance.STAND)
    else:
        set_stance(Stance.CROUCH)
    last_c_press = now()

func handle_ctrl() -> void:
    if sliding:
        if not slide_prone:
            prone_slide_boost()
        return
    if can_slide():
        start_slide()
        return
    if is_on_floor() and stance != Stance.PRONE:
        set_stance(Stance.PRONE)

func dive_or_super(super_key: bool = false) -> void:
    if vaulting or on_ladder:
        return
    if diving:
        dive_land_stance = Stance.STAND
        return
    var input_dir: Vector2 = read_input()
    var wish: Vector3 = wish_dir(input_dir)
    var dir: Vector3 = wish if wish.length() > 0.1 else facing_dir()
    if is_on_floor():
        if horizontal_speed() < 5.2 and not sprint_input():
            return
        end_slide()
        diving = true
        dive_land_stance = Stance.PRONE
        var speed: float = clampf(maxf(horizontal_speed() * 1.08, 7.0), 7.0, 8.8)
        set_horizontal(dir * speed)
        velocity.y = DIVE_UP
        set_stance(Stance.PRONE, true)
        air_time = 0.0
    else:
        if not sprint_input() and air_time > 0.55:
            return
        diving = true
        dive_land_stance = Stance.PRONE
        if air_time < 0.68:
            var boost: float = SUPER_JUMP_BOOST if super_key else DOUBLE_JUMP_BOOST
            velocity.y += boost * clampf(1.0 - air_time * 0.55, 0.45, 1.0)
        var boosted: Vector3 = horizontal_velocity() * 1.08
        if boosted.length() < 6.8:
            boosted = dir * 6.8
        if boosted.length() > 8.9:
            boosted = boosted.normalized() * 8.9
        set_horizontal(boosted)
        set_stance(Stance.PRONE, true)

func handle_x() -> void:
    if sprint_input() or (not is_on_floor() and horizontal_speed() > 4.5):
        dive_or_super(false)
        return
    if stance == Stance.STAND:
        set_stance(Stance.CROUCH)
    elif stance == Stance.CROUCH:
        set_stance(Stance.STAND)
    else:
        set_stance(Stance.CROUCH)

func handle_z() -> void:
    if vaulting:
        vault_end_stance = Stance.STAND
        return
    if sprint_input() or (not is_on_floor() and horizontal_speed() > 4.5):
        dive_or_super(true)
        return
    if stance != Stance.STAND:
        set_stance(Stance.STAND)

func raycast(from: Vector3, to: Vector3) -> Dictionary:
    if not in_physics:
        return {}
    var exclude: Array[RID] = [get_rid()]
    var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    if space_state == null:
        return {}
    var query := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
    return space_state.intersect_ray(query)

func try_vault() -> bool:
    if vaulting or on_ladder:
        return false
    if horizontal_speed() < 2.0 and not input_key_pressed(KEY_W):
        return false
    var forward: Vector3 = facing_dir()
    var reach: float = 2.1 if sprint_input() or sliding else 1.3
    var hit: Dictionary = {}
    var best_dist: float = 999.0
    for ray_height in [0.35, 0.65, 0.95, 1.25]:
        var origin: Vector3 = global_position + Vector3(0.0, ray_height, 0.0)
        var candidate: Dictionary = raycast(origin, origin + forward * reach)
        if candidate.is_empty():
            continue
        var candidate_pos: Vector3 = candidate["position"]
        var candidate_normal: Vector3 = candidate["normal"]
        if candidate_normal.dot(forward) > -0.42:
            continue
        var candidate_dist: float = (candidate_pos - global_position).dot(forward)
        if candidate_dist < best_dist:
            best_dist = candidate_dist
            hit = candidate
    if hit.is_empty():
        return false
    var hit_pos: Vector3 = hit["position"]
    var top_hit: Dictionary = raycast(hit_pos + forward * 0.08 + Vector3.UP * 2.4, hit_pos + forward * 0.08 + Vector3.DOWN * 2.4)
    if top_hit.is_empty():
        return false
    var top_pos: Vector3 = top_hit["position"]
    var rel_height: float = top_pos.y - global_position.y
    if rel_height < 0.36 or rel_height > 1.52:
        return false
    var end := Vector3.ZERO
    var found := false
    var hit_dist: float = (hit_pos - global_position).dot(forward)
    for dist in [hit_dist + 0.55, hit_dist + 0.85, hit_dist + 1.15, hit_dist + 1.45]:
        var probe: Vector3 = global_position + forward * dist
        var ground_hit: Dictionary = raycast(probe + Vector3.UP * 2.7, probe + Vector3.DOWN * 2.7)
        if ground_hit.is_empty():
            continue
        var ground_pos: Vector3 = ground_hit["position"]
        if ground_pos.y <= top_pos.y + 0.06:
            var candidate := Vector3(probe.x, ground_pos.y + 0.04, probe.z)
            if has_clearance(candidate, stance_height(Stance.CROUCH)):
                end = candidate
                found = true
                break
    if not found:
        end = hit_pos + forward * 0.52
        end.y = top_pos.y + 0.04
        if not has_clearance(end, stance_height(Stance.CROUCH)):
            return false
    vaulting = true
    vault_timer = 0.0
    vault_start = global_position
    vault_end = end
    vault_dir = forward
    vault_peak_y = maxf(top_pos.y + 0.22, maxf(vault_start.y, vault_end.y) + 0.22)
    var distance: float = vault_start.distance_to(vault_end)
    vault_duration = clampf(distance / 7.2, 0.32, 0.52)
    vault_exit_speed = maxf(horizontal_speed(), SPRINT_SPEED if sprint_input() else WALK_SPEED)
    if sliding:
        vault_exit_speed = maxf(vault_exit_speed * 1.10, 7.6)
    vault_end_stance = Stance.STAND
    sliding = false
    diving = false
    set_stance(Stance.CROUCH, true)
    velocity = Vector3.ZERO
    return true

func update_vault(delta: float) -> void:
    vault_timer += delta
    var t: float = clampf(vault_timer / vault_duration, 0.0, 1.0)
    var pos: Vector3 = vault_start.lerp(vault_end, t)
    var arc: float = sin(t * PI)
    pos.y = lerpf(vault_start.y, vault_end.y, t) + arc * maxf(0.0, vault_peak_y - maxf(vault_start.y, vault_end.y))
    global_position = pos
    velocity = Vector3.ZERO
    if t >= 1.0:
        vaulting = false
        global_position = vault_end
        set_stance(vault_end_stance, true)
        if vault_end_stance == Stance.STAND:
            set_horizontal(vault_dir * vault_exit_speed)
        else:
            set_horizontal(vault_dir * vault_exit_speed * 0.55)
        velocity.y = -0.6

func try_jump() -> void:
    if vaulting or on_ladder:
        jump_buffer = 0.0
        return
    if sliding:
        if try_vault():
            jump_buffer = 0.0
            return
        var late_slide: bool = slide_timer < 0.45
        sliding = false
        slide_cooldown = 0.10
        set_stance(Stance.STAND, true)
        velocity.y = JUMP_VELOCITY
        Sounds.play_2d(self, "assets/sounds/jump.wav", -16.0, randf_range(0.95, 1.1))
        if late_slide:
            var boosted: Vector3 = horizontal_velocity() * 1.07
            if boosted.length() > 9.7:
                boosted = boosted.normalized() * 9.7
            set_horizontal(boosted)
        jump_buffer = 0.0
        coyote_timer = 0.0
        air_time = 0.0
        return
    if is_on_floor() and stance != Stance.STAND:
        set_stance(Stance.STAND)
        jump_buffer = 0.0
        return
    if not is_on_floor() and coyote_timer <= 0.0 and velocity.y < 3.0:
        if try_vault():
            jump_buffer = 0.0
            return
    if is_on_floor() or coyote_timer > 0.0:
        if try_vault():
            jump_buffer = 0.0
            return
        velocity.y = JUMP_VELOCITY
        Sounds.play_2d(self, "assets/sounds/jump.wav", -16.0, randf_range(0.95, 1.1))
        set_stance(Stance.STAND, true)
        diving = false
        jump_buffer = 0.0
        coyote_timer = 0.0
        air_time = 0.0

func on_land(impact_speed: float) -> void:
    if impact_speed < -2.5:
        Sounds.play_2d(self, "assets/sounds/land.wav", clampf(-16.0 - impact_speed, -16.0, -5.0))
    land_dip = clampf(absf(impact_speed) * 0.012, 0.0, 0.14)
    if impact_speed < -5.0:
        land_boost_window = 0.20
        if shift_held() and horizontal_speed() > 4.5:
            var boosted: Vector3 = horizontal_velocity() * 1.12
            if boosted.length() > 9.6:
                boosted = boosted.normalized() * 9.6
            set_horizontal(boosted)
    if air_slide_queued:
        air_slide_queued = false
        if horizontal_speed() > 4.6:
            start_slide(true)
            return
    if diving:
        diving = false
        set_stance(dive_land_stance, true)
        if dive_land_stance != Stance.STAND:
            set_horizontal(horizontal_velocity() * 0.72)

func update_ladder(delta: float, input_dir: Vector2) -> bool:
    if ladder_cooldown > 0.0:
        ladder_cooldown -= delta
    var areas: Array[Area3D] = ladder_detector.get_overlapping_areas()
    if not on_ladder:
        if areas.is_empty() or ladder_cooldown > 0.0 or vaulting or sliding or diving:
            return false
        if input_dir.y > -0.1 and is_on_floor():
            return false
        var area: Area3D = areas[0]
        var normal_value: Variant = area.get_meta("ladder_normal", Vector3.BACK)
        ladder_normal = normal_value
        var top_value: Variant = area.get_meta("ladder_top_y", global_position.y + 3.0)
        ladder_top_y = float(top_value)
        on_ladder = true
        set_stance(Stance.STAND, true)
        sprint_latched = false
    if areas.is_empty():
        on_ladder = false
        return false
    if jump_buffer > 0.0:
        on_ladder = false
        ladder_cooldown = 0.38
        jump_buffer = 0.0
        velocity = ladder_normal * 4.3 + Vector3.UP * 5.7
        return true
    var climb: float = 0.0
    if input_key_pressed(KEY_W):
        climb = 1.0
    if input_key_pressed(KEY_S):
        climb = -1.0
    var climb_speed: float = 4.25 if shift_held() else 3.35
    var right: Vector3 = global_transform.basis.x
    right.y = 0.0
    right = right.normalized()
    velocity = Vector3.UP * climb * climb_speed - ladder_normal * 0.65 + right * input_dir.x * 1.25
    if climb > 0.0 and global_position.y > ladder_top_y - 0.55:
        velocity += -ladder_normal * 2.7
    if climb < 0.0 and is_on_floor():
        on_ladder = false
        velocity = Vector3.ZERO
        return true
    move_and_slide()
    return true

func reset_to_spawn() -> void:
    spawn_protection_timer = 1.5
    if not spawn_points.is_empty():
        var entry: Dictionary = spawn_points[randi() % spawn_points.size()]
        spawn_position = entry["position"]
        spawn_yaw = deg_to_rad(float(entry["yaw_deg"]))
    global_position = spawn_position
    rotation.y = spawn_yaw
    pitch = 0.0
    velocity = Vector3.ZERO
    sliding = false
    diving = false
    vaulting = false
    on_ladder = false
    sprint_latched = false
    set_stance(Stance.STAND, true)

func _physics_process(delta: float) -> void:
    if networked and network_replica:
        _update_network_replica(delta)
        return
    in_physics = true
    physics_step(delta)
    in_physics = false

func physics_step(delta: float) -> void:
    if dead:
        if networked and not network_authority:
            velocity = Vector3.ZERO
            update_camera(delta, Vector2.ZERO)
            update_hud()
            return
        respawn_timer -= delta
        velocity = Vector3.ZERO
        update_camera(delta, Vector2.ZERO)
        update_hud()
        if respawn_timer <= 0.0:
            respawn()
        return
    if pending_stance != -1:
        var target_stance: Stance = Stance.STAND
        if pending_stance == 1:
            target_stance = Stance.CROUCH
        elif pending_stance == 2:
            target_stance = Stance.PRONE
        pending_stance = -1
        set_stance(target_stance)
    spawn_protection_timer = maxf(0.0, spawn_protection_timer - delta)
    jump_buffer = maxf(0.0, jump_buffer - delta)
    slide_cooldown = maxf(0.0, slide_cooldown - delta)
    land_boost_window = maxf(0.0, land_boost_window - delta)
    land_dip = move_toward(land_dip, 0.0, delta * 0.55)
    var input_dir: Vector2 = read_input() if started else Vector2.ZERO
    var wish: Vector3 = wish_dir(input_dir)
    if not started:
        velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
        if not is_on_floor():
            velocity.y -= GRAVITY * delta
        move_and_slide()
        update_camera(delta, input_dir)
        update_hud()
        return
    var grounded_now: bool = is_on_floor()
    if grounded_now and not was_grounded:
        on_land(fall_speed)
    if grounded_now:
        coyote_timer = 0.10
        air_time = 0.0
    else:
        coyote_timer = maxf(0.0, coyote_timer - delta)
        air_time += delta
    if shift_held() and input_dir.length() > 0.1:
        last_sprint_time = now()
    if sprint_latched and input_dir.y > -0.1:
        sprint_latched = false
    if vaulting:
        update_vault(delta)
        was_grounded = is_on_floor()
        update_camera(delta, input_dir)
        update_hud()
        return
    if update_ladder(delta, input_dir):
        was_grounded = is_on_floor()
        fall_speed = velocity.y
        update_camera(delta, input_dir)
        update_hud()
        return
    if jump_buffer > 0.0:
        try_jump()
        if vaulting:
            was_grounded = is_on_floor()
            update_camera(delta, input_dir)
            update_hud()
            return
    current_aiming = (input_button_pressed("aim") or aim_toggled) and not sliding and not diving
    if current_aiming:
        sprint_latched = false
    var sprinting_for_weapon: bool = sprint_input() and input_dir.length() > 0.1 and not current_aiming and stance == Stance.STAND and not sliding
    weapon.update_weapon(delta, started, current_aiming, sliding or diving, grounded_now, horizontal_speed(), vaulting or on_ladder, sprinting_for_weapon)
    if weapon.consume_fired():
        sprint_latched = false
    pitch = clampf(pitch + weapon.consume_pitch_kick(), -1.45, 1.45)
    rotate_y(weapon.consume_yaw_kick())
    current_sprinting = sprint_input() and input_dir.length() > 0.1 and not current_aiming and stance == Stance.STAND and not sliding and weapon.fire_block_timer <= 0.0 and weapon.sprint_after_shot_timer <= 0.0
    if grounded_now and sprint_input() and not sliding and stance != Stance.STAND and input_dir.length() > 0.1:
        if set_stance(Stance.STAND):
            current_sprinting = true
    if sliding:
        slide_timer -= delta
        if slide_controlled and wish.length() > 0.1:
            slide_dir = slide_dir.lerp(wish, minf(1.0, delta * 3.1)).normalized()
        var speed_now: float = horizontal_speed()
        var floor_normal: Vector3 = get_floor_normal() if grounded_now else Vector3.UP
        var downhill: Vector3 = Vector3(floor_normal.x, 0.0, floor_normal.z)
        if downhill.length() > 0.03:
            set_horizontal(horizontal_velocity() + downhill.normalized() * 7.5 * delta)
            speed_now = horizontal_speed()
        var target_slide_speed: float = PRONE_SPEED if slide_prone else CROUCH_SPEED
        var new_speed: float = move_toward(speed_now, target_slide_speed, 5.4 * delta)
        set_horizontal(slide_dir * new_speed)
        velocity.y = -1.25
        if slide_timer <= 0.0 or new_speed < 2.35:
            end_slide()
    elif grounded_now:
        var target_speed: float = WALK_SPEED * weapon.walk_mult
        if stance == Stance.CROUCH:
            target_speed = CROUCH_SPEED
        elif stance == Stance.PRONE:
            target_speed = PRONE_SPEED
        elif current_aiming:
            target_speed = ADS_SPEED * weapon.ads_speed_mult
        elif current_sprinting and input_dir.y < 0.25:
            target_speed = SPRINT_SPEED
        var zone: Dictionary = zone_at(global_position)
        var zone_type: String = str(zone.get("type", ""))
        if zone_type != current_zone_type:
            if zone_type == "water":
                Sounds.play_2d(self, "assets/sounds/splash.wav", -9.0)
            current_zone_type = zone_type
        if not zone.is_empty():
            target_speed *= float(zone["slow"])
        if input_dir.y > 0.25:
            target_speed *= 0.82
        elif absf(input_dir.x) > 0.25 and absf(input_dir.y) < 0.25:
            target_speed *= 0.95
        var wish_velocity: Vector3 = wish * target_speed
        var accel: float = 58.0 if input_dir.length() > 0.1 else 44.0
        if land_boost_window > 0.0 and horizontal_speed() > target_speed and wish.dot(horizontal_velocity().normalized()) > 0.65:
            accel = 3.0
        step_distance += horizontal_speed() * delta
        var stride: float = 3.4 if current_sprinting else 2.6
        if step_distance >= stride and horizontal_speed() > 1.2 and stance == Stance.STAND:
            step_distance = 0.0
            var step_sound: String = "assets/sounds/step_snow.wav" if current_zone_type == "snow" else "assets/sounds/step.wav"
            if current_zone_type == "water":
                step_sound = "assets/sounds/splash.wav"
            Sounds.play_2d(self, step_sound, -19.0 if current_zone_type == "" else -14.0, randf_range(0.9, 1.12))
        var horizontal: Vector3 = horizontal_velocity()
        horizontal.x = move_toward(horizontal.x, wish_velocity.x, accel * delta)
        horizontal.z = move_toward(horizontal.z, wish_velocity.z, accel * delta)
        set_horizontal(horizontal)
        if velocity.y <= 0.0:
            velocity.y = -1.25
    else:
        velocity.y -= GRAVITY * delta
        if wish.length() > 0.1:
            var cap: float = SPRINT_SPEED if sprint_input() else WALK_SPEED
            var horizontal: Vector3 = horizontal_velocity()
            var projected: float = horizontal.dot(wish)
            if projected < cap:
                var add: float = minf(15.0 * delta, cap - projected)
                horizontal += wish * add
                set_horizontal(horizontal)
    fall_speed = velocity.y
    move_and_slide()
    was_grounded = is_on_floor()
    prev_shift = shift_held()
    update_camera(delta, input_dir)
    update_hud()

func make_network_snapshot() -> Dictionary:
    var current_weapon_path := weapon_path
    if active_weapon_slot == 2:
        current_weapon_path = secondary_weapon_path
    return {
        "peer_id": network_peer_id,
        "position": global_position,
        "velocity": velocity,
        "yaw": rotation.y,
        "pitch": pitch,
        "stance": int(stance),
        "health": health,
        "dead": dead,
        "respawn": maxf(0.0, respawn_timer),
        "protection": spawn_protection_timer,
        "ammo": weapon.ammo if weapon else 0,
        "reserve": weapon.reserve_ammo if weapon else 0,
        "grenades": weapon.grenade_count if weapon else 0,
        "slot": active_weapon_slot,
        "weapon_path": current_weapon_path,
        "fire_mode": weapon.fire_mode_name if weapon else "auto",
        "reloading": weapon.reloading if weapon else false,
        "reload_timer": weapon.reload_timer if weapon else 0.0,
        "sprinting": current_sprinting,
        "aiming": current_aiming,
        "sliding": sliding,
        "diving": diving,
    }

func apply_network_snapshot(state: Dictionary) -> void:
    if not networked or network_authority or state.size() > 24 or int(state.get("peer_id", -1)) != network_peer_id:
        return
    var position_value: Variant = state.get("position", null)
    var velocity_value: Variant = state.get("velocity", Vector3.ZERO)
    if not (position_value is Vector3) or not (velocity_value is Vector3):
        return
    var target_position: Vector3 = position_value
    var target_velocity: Vector3 = velocity_value
    var target_yaw := float(state.get("yaw", rotation.y))
    var target_pitch := clampf(float(state.get("pitch", pitch)), -1.45, 1.45)
    if not is_finite(target_yaw) or not is_finite(target_pitch):
        return
    network_target_position = target_position
    network_target_velocity = target_velocity
    network_target_yaw = wrapf(target_yaw, -PI, PI)
    network_target_pitch = target_pitch
    network_target_stance = clampi(int(state.get("stance", Stance.STAND)), int(Stance.STAND), int(Stance.PRONE)) as Stance
    network_target_sprinting = bool(state.get("sprinting", false))
    network_target_aiming = bool(state.get("aiming", false))
    network_target_sliding = bool(state.get("sliding", false))
    network_target_diving = bool(state.get("diving", false))
    network_snapshot_has_target = true
    if not is_local_player:
        if network_snapshot_has_target and global_position == Vector3.ZERO:
            global_position = target_position
        if stance != network_target_stance:
            set_stance(network_target_stance, true)
    else:
        var correction_distance := global_position.distance_to(target_position)
        if correction_distance > 2.5:
            global_position = target_position
        else:
            global_position = global_position.lerp(target_position, 0.22)
        rotation.y = lerp_angle(rotation.y, network_target_yaw, 0.25)
        pitch = lerp_angle(pitch, network_target_pitch, 0.2)
        velocity = target_velocity
    health = clampf(float(state.get("health", health)), 0.0, max_health)
    respawn_timer = maxf(0.0, float(state.get("respawn", respawn_timer)))
    spawn_protection_timer = maxf(0.0, float(state.get("protection", spawn_protection_timer)))
    var incoming_dead := bool(state.get("dead", false))
    set_network_alive_state(not incoming_dead)
    var incoming_slot := int(state.get("slot", active_weapon_slot))
    if incoming_slot in [1, 2] and incoming_slot != active_weapon_slot:
        switch_weapon_slot(incoming_slot, false)
    if weapon:
        weapon.ammo = maxi(0, int(state.get("ammo", weapon.ammo)))
        weapon.reserve_ammo = maxi(0, int(state.get("reserve", weapon.reserve_ammo)))
        weapon.grenade_count = maxi(0, int(state.get("grenades", weapon.grenade_count)))
        weapon.reloading = bool(state.get("reloading", weapon.reloading))
        weapon.reload_timer = maxf(0.0, float(state.get("reload_timer", weapon.reload_timer)))
        var incoming_fire_mode := str(state.get("fire_mode", weapon.fire_mode_name))
        if weapon.modes.has(incoming_fire_mode):
            weapon.fire_mode_name = incoming_fire_mode
            weapon.fire_mode_auto = incoming_fire_mode == "auto"
    current_sprinting = network_target_sprinting
    current_aiming = network_target_aiming
    sliding = network_target_sliding
    diving = network_target_diving
    score_a = int(state.get("score_a", score_a))
    score_b = int(state.get("score_b", score_b))

func set_network_alive_state(alive: bool) -> void:
    dead = not alive
    collision_layer = 2 if alive else 0
    if not alive:
        velocity = Vector3.ZERO
    if weapon:
        weapon.visible = alive and (not networked or is_local_player)
    if network_avatar:
        network_avatar.visible = alive

func _update_network_replica(delta: float) -> void:
    if not network_snapshot_has_target:
        return
    var blend := 1.0 - exp(-delta * 13.0)
    global_position = global_position.lerp(network_target_position, blend)
    rotation.y = lerp_angle(rotation.y, network_target_yaw, blend)
    velocity = network_target_velocity
    pitch = lerp_angle(pitch, network_target_pitch, blend)
    current_sprinting = network_target_sprinting
    current_aiming = network_target_aiming
    sliding = network_target_sliding
    diving = network_target_diving
    if stance != network_target_stance:
        set_stance(network_target_stance, true)

func update_camera(delta: float, input_dir: Vector2) -> void:
    var target_eye: float = stance_eye(stance)
    if sliding:
        target_eye = 0.62 if slide_prone else 0.92
    elif diving:
        target_eye = 0.72
    elif on_ladder:
        target_eye = 1.58
    head.position.y = lerpf(head.position.y, target_eye, minf(1.0, delta * 13.0))
    var roll: float = -input_dir.x * 0.016
    if sliding:
        roll += 0.10
    if diving:
        roll += 0.055
    if vaulting:
        roll += 0.035
    head.rotation.x = pitch - land_dip
    head.rotation.z = lerpf(head.rotation.z, roll, minf(1.0, delta * 10.0))
    var target_fov: float = 75.0
    if current_aiming:
        target_fov = weapon.ads_fov
    elif sliding:
        target_fov = 86.0
    elif diving or vaulting:
        target_fov = 83.0
    elif current_sprinting:
        target_fov = 81.0
    camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 9.0))
    var speed_now: float = horizontal_speed()
    if is_on_floor() and speed_now > 0.6 and not sliding:
        bob_time += delta * speed_now * 1.55
    var bob_amount: float = (0.25 if current_aiming else 1.0) * weapon.bob_mult
    if stance != Stance.STAND:
        bob_amount *= 0.55
    var bob := Vector3(cos(bob_time) * 0.012, sin(bob_time * 2.0) * 0.010, 0.0) * bob_amount
    sway = sway.lerp(Vector2.ZERO, minf(1.0, delta * 9.0))
    var target_pos: Vector3 = weapon.hip_pos
    var target_rot: Vector3 = weapon.hip_rot
    if current_aiming:
        target_pos = weapon.hip_pos.lerp(weapon.ads_pos, weapon.ads_alpha)
        target_rot = weapon.hip_rot.lerp(weapon.ads_rot, weapon.ads_alpha)
    elif weapon.inspect_timer > 0.0:
        target_pos = weapon.inspect_pos
        target_rot = weapon.inspect_rot
    elif current_sprinting:
        target_pos = weapon.sprint_pos
        target_rot = weapon.sprint_rot
    elif sliding:
        target_pos = weapon.hip_pos + Vector3(0.04, -0.065, 0.02)
        target_rot = Vector3(0.16, -0.22, 0.16)
    elif diving:
        target_pos = weapon.hip_pos + Vector3(0.02, -0.045, 0.02)
        target_rot = Vector3(0.22, -0.16, 0.08)
    elif on_ladder:
        target_pos = weapon.hip_pos + Vector3(0.03, -0.175, 0.07)
        target_rot = Vector3(0.72, -0.25, 0.0)
    elif stance == Stance.PRONE:
        target_pos = weapon.hip_pos + Vector3(-0.03, 0.045, -0.02)
    if weapon.reloading:
        var reload_curve: float = sin(weapon.reload_progress() * PI)
        target_pos = weapon.hip_pos + Vector3(-0.03, -weapon.anim_reload_dip * reload_curve, 0.04)
        target_rot = Vector3(weapon.anim_reload_tilt * reload_curve, -0.18, 0.12)
    var draw_curve: float = 1.0 - weapon.draw_progress()
    if draw_curve > 0.0:
        target_pos.y -= weapon.anim_draw_dip * draw_curve
        target_rot.x += 0.55 * draw_curve
    weapon.recoil_kick = move_toward(weapon.recoil_kick, 0.0, delta * 0.35)
    target_pos.z += weapon.recoil_kick
    target_rot.x -= weapon.recoil_kick * 0.9
    target_rot.z += weapon.recoil_kick * weapon.anim_shoot_roll * 10.0
    weapon.position = weapon.position.lerp(target_pos + bob + Vector3(sway.x, -sway.y, 0.0) * weapon.sway_mult, minf(1.0, delta * 13.0))
    weapon.rotation = weapon.rotation.lerp(target_rot + Vector3(0.0, sway.x * 1.3, sway.x * 0.7) * weapon.sway_mult, minf(1.0, delta * 11.0))

func state_name() -> String:
    if vaulting:
        return "VAULT"
    if on_ladder:
        return "LADDER"
    if sliding:
        return "PRONE SLIDE" if slide_prone else "SLIDE"
    if diving:
        return "DIVE / SUPER JUMP"
    if not is_on_floor():
        return "AIR"
    if current_sprinting:
        return "SPRINT"
    return stance_name()

func update_hud() -> void:
    hud.update_info(state_name(), stance_name(), horizontal_speed(), velocity.y, is_on_floor(), sliding or diving or vaulting or on_ladder, weapon.weapon_name, weapon.ammo, weapon.reserve_ammo, weapon.fire_mode_name, weapon.reloading, health, max_health, team, score_a, score_b, dead, respawn_timer)
