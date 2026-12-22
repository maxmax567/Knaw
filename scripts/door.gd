extends StaticBody3D
## Puerta sencilla que se abre/cierra al interactuar.

var is_open := false
var door_label := "Puerta"
var visual: Node3D
var collision_shape: CollisionShape3D

func _ready() -> void:
    visual = get_child(1) as Node3D if get_child_count() > 1 else null
    collision_shape = get_child(0) as CollisionShape3D if get_child_count() > 0 else null
    add_to_group("interactable")

func interact(actor: Node = null) -> void:
    is_open = not is_open
    if collision_shape:
        collision_shape.set_deferred("disabled", is_open)
    if visual:
        visual.visible = not is_open
    if actor and actor.has_method("show_message"):
        actor.call("show_message", "%s %s" % [door_label, "abierta" if is_open else "cerrada"])
