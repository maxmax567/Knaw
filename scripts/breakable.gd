extends StaticBody3D
## Objeto rompible del .map: recibe dano de armas y bots, al romperse
## suelta confeti, suena y desaparece.

const Sounds := preload("res://scripts/sounds.gd")

var health := 40.0
var confetti_color := Color(1.0, 0.45, 0.15)

func take_damage(amount: float, _attacker_team: String, _attacker_name: String, _hit_pos: Vector3, _attacker_pos: Vector3 = Vector3.ZERO) -> bool:
    health -= amount
    if health <= 0.0:
        break_apart()
    return true

func break_apart() -> void:
    Sounds.play_3d(self, "assets/sounds/break.wav", global_position, -4.0, randf_range(0.9, 1.1))
    var parent: Node = get_parent()
    if parent:
        var pool := get_node_or_null("/root/EffectPool")
        if pool:
            pool.call("spawn_confetti", global_position, confetti_color)
    queue_free()
