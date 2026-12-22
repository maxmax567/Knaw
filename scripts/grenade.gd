extends RigidBody3D

var owner_body: Node3D
var owner_team := "A"
var owner_name := "Jugador"
var blast_radius := 5.0
var blast_damage := 80.0
var fuse_seconds := 2.4
var fuse_timer: Timer

func setup(owner: Node3D, team: String, label: String, radius: float, damage: float, fuse: float, launch_velocity: Vector3) -> void:
    owner_body = owner
    owner_team = team
    owner_name = label
    blast_radius = maxf(0.5, radius)
    blast_damage = maxf(0.0, damage)
    fuse_seconds = maxf(0.1, fuse)
    linear_velocity = launch_velocity

func _ready() -> void:
    collision_layer = 0
    collision_mask = 1
    mass = 0.45
    var shape := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.12
    shape.shape = sphere
    add_child(shape)
    var visual := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 0.12
    mesh.height = 0.24
    visual.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.22, 0.72, 0.42)
    mat.metallic = 0.35
    visual.material_override = mat
    add_child(visual)
    fuse_timer = Timer.new()
    fuse_timer.one_shot = true
    fuse_timer.wait_time = fuse_seconds
    fuse_timer.timeout.connect(explode)
    add_child(fuse_timer)
    fuse_timer.start()

func explode() -> void:
    var sphere := SphereShape3D.new()
    sphere.radius = blast_radius
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = sphere
    query.transform = Transform3D(Basis.IDENTITY, global_position)
    query.collision_mask = 2 | 4
    if owner_body and is_instance_valid(owner_body):
        query.exclude = [owner_body.get_rid()]
    var state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    for collision in state.intersect_shape(query, 64):
        var target: Object = collision.get("collider")
        if target == null or not target.has_method("take_damage") or str(target.get("team")) == owner_team:
            continue
        var target_node := target as Node3D
        if target_node == null:
            continue
        var distance: float = global_position.distance_to(target_node.global_position)
        var amount: float = blast_damage * clampf(1.0 - distance / blast_radius, 0.0, 1.0)
        if amount > 0.0:
            target.call("take_damage", amount, owner_team, owner_name, global_position, global_position)
    queue_free()
