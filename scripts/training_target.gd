extends StaticBody3D
## Diana estática de entrenamiento. Se repone tras agotarse y no cuenta como combatiente.

var max_health := 500.0
var health := 500.0
var reset_delay := 2.0
var target_label := "DIANA"
var collision_shape: CollisionShape3D
var health_label: Label3D
var reset_timer: Timer

func configure(p_health: float, p_reset_delay: float, p_label: String, p_size: Vector3) -> void:
    max_health = maxf(1.0, p_health)
    health = max_health
    reset_delay = maxf(0.1, p_reset_delay)
    target_label = p_label
    collision_layer = 1
    collision_mask = 0

    collision_shape = CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = p_size
    collision_shape.shape = box
    add_child(collision_shape)

    var plate := MeshInstance3D.new()
    var plate_mesh := BoxMesh.new()
    plate_mesh.size = p_size
    plate.mesh = plate_mesh
    var plate_material := StandardMaterial3D.new()
    plate_material.albedo_color = Color(0.13, 0.17, 0.23)
    plate_material.roughness = 0.75
    plate.material_override = plate_material
    add_child(plate)

    var bullseye := MeshInstance3D.new()
    var bullseye_mesh := CylinderMesh.new()
    bullseye_mesh.top_radius = minf(p_size.x, p_size.y) * 0.24
    bullseye_mesh.bottom_radius = bullseye_mesh.top_radius
    bullseye_mesh.height = 0.035
    bullseye_mesh.radial_segments = 24
    bullseye.mesh = bullseye_mesh
    bullseye.rotation_degrees.x = 90.0
    bullseye.position.z = -p_size.z * 0.5 - 0.025
    var bullseye_material := StandardMaterial3D.new()
    bullseye_material.albedo_color = Color(0.95, 0.23, 0.15)
    bullseye_material.emission_enabled = true
    bullseye_material.emission = Color(0.75, 0.08, 0.04)
    bullseye_material.emission_energy_multiplier = 0.6
    bullseye.material_override = bullseye_material
    add_child(bullseye)

    health_label = Label3D.new()
    health_label.position = Vector3(0.0, p_size.y * 0.5 + 0.36, 0.0)
    health_label.text = "%s  %d/%d" % [target_label, roundi(health), roundi(max_health)]
    health_label.font_size = 36
    health_label.pixel_size = 0.006
    health_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    health_label.outline_size = 8
    health_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
    add_child(health_label)

    reset_timer = Timer.new()
    reset_timer.one_shot = true
    reset_timer.wait_time = reset_delay
    reset_timer.timeout.connect(_reset_target)
    add_child(reset_timer)

func take_damage(amount: float, _attacker_team: String, _attacker_name: String, _hit_pos: Vector3, _attacker_pos: Vector3 = Vector3.ZERO) -> bool:
    if not visible or amount <= 0.0:
        return false
    health = maxf(0.0, health - amount)
    if health_label:
        health_label.text = "%s  %d/%d" % [target_label, roundi(health), roundi(max_health)]
    if health <= 0.0:
        visible = false
        collision_shape.set_deferred("disabled", true)
        if is_inside_tree():
            reset_timer.start(reset_delay)
    return true

func _reset_target() -> void:
    health = max_health
    visible = true
    if collision_shape:
        collision_shape.set_deferred("disabled", false)
    if health_label:
        health_label.text = "%s  %d/%d" % [target_label, roundi(health), roundi(max_health)]
