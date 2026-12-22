extends StaticBody3D
## Objeto rompible del .map: recibe dano de armas y bots, al romperse
## suelta confeti, suena y desaparece.

const Sounds := preload("res://scripts/sounds.gd")

var health := 40.0
var confetti_color := Color(1.0, 0.45, 0.15)

func take_damage(amount: float, _attacker_team: String, _attacker_name: String, _hit_pos: Vector3) -> bool:
    health -= amount
    if health <= 0.0:
        break_apart()
    return true

func break_apart() -> void:
    Sounds.play_3d(self, "assets/sounds/break.wav", global_position, -4.0, randf_range(0.9, 1.1))
    var parent: Node = get_parent()
    if parent:
        var particles := GPUParticles3D.new()
        particles.amount = 42
        particles.lifetime = 0.9
        particles.one_shot = true
        particles.explosiveness = 0.92
        var process := ParticleProcessMaterial.new()
        process.direction = Vector3(0.0, 1.0, 0.0)
        process.spread = 65.0
        process.initial_velocity_min = 2.2
        process.initial_velocity_max = 4.6
        process.gravity = Vector3(0.0, -7.0, 0.0)
        process.scale_min = 0.7
        process.scale_max = 1.5
        process.color = confetti_color
        particles.process_material = process
        var quad := QuadMesh.new()
        quad.size = Vector2(0.09, 0.09)
        var mat := StandardMaterial3D.new()
        mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
        mat.albedo_color = confetti_color
        quad.material = mat
        particles.draw_pass_1 = quad
        parent.add_child(particles)
        particles.global_position = global_position
        particles.emitting = true
        var timer: SceneTreeTimer = get_tree().create_timer(1.4)
        timer.timeout.connect(particles.queue_free)
    queue_free()
