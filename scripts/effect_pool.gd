extends Node
## Pool compartido de VFX transitorios. Los nodos activos y en caché viven bajo
## este autoload para sobrevivir a la sustitución del nodo de mundo.

const MAX_CACHED_PER_TYPE := 48

var _cached: Dictionary = {}
var _active: Array[Dictionary] = []
var _created: Dictionary = {}
var _reused: Dictionary = {}

func _process(delta: float) -> void:
    for i in range(_active.size() - 1, -1, -1):
        var entry: Dictionary = _active[i]
        var node: Node3D = entry.get("node") as Node3D
        if not is_instance_valid(node):
            _active.remove_at(i)
            continue
        var remaining: float = float(entry.get("remaining", 0.0)) - delta
        if remaining <= 0.0:
            _release(node, str(entry.get("kind", "")))
            _active.remove_at(i)
            continue
        entry["remaining"] = remaining
        var kind := str(entry.get("kind", ""))
        if kind == "shell":
            var velocity: Vector3 = entry.get("velocity", Vector3.ZERO)
            velocity.y -= 9.8 * delta
            entry["velocity"] = velocity
            node.global_position += velocity * delta
            node.rotation += entry.get("spin", Vector3.ZERO) * delta
        if bool(entry.get("fade", false)):
            var life: float = maxf(0.001, float(entry.get("life", 0.001)))
            node.scale = Vector3.ONE * clampf(remaining / life, 0.05, 1.0)
        _active[i] = entry

func spawn_tracer(from_pos: Vector3, to_pos: Vector3, material: Material, lifetime: float = 0.055) -> MeshInstance3D:
    var length: float = from_pos.distance_to(to_pos)
    if length < 0.15:
        return null
    var inst := _acquire_mesh("tracer")
    var mesh := inst.mesh as BoxMesh
    mesh.size = Vector3(0.006, 0.006, length)
    inst.material_override = material
    inst.scale = Vector3.ONE
    var direction: Vector3 = (to_pos - from_pos).normalized()
    var up_hint: Vector3 = Vector3.UP if absf(direction.y) < 0.98 else Vector3.RIGHT
    inst.global_transform = Transform3D(Basis.looking_at(direction, up_hint), (from_pos + to_pos) * 0.5)
    _activate(inst, "tracer", lifetime, true)
    return inst

func spawn_shell(position: Vector3, material: Material, velocity: Vector3, spin: Vector3, lifetime: float = 0.85) -> MeshInstance3D:
    var inst := _acquire_mesh("shell")
    inst.material_override = material
    inst.global_position = position
    inst.rotation = Vector3.ZERO
    inst.scale = Vector3.ONE
    _active.append({
        "node": inst,
        "kind": "shell",
        "remaining": maxf(0.01, lifetime),
        "life": maxf(0.01, lifetime),
        "velocity": velocity,
        "spin": spin,
        "fade": true,
    })
    return inst

func spawn_impact(position: Vector3, material: Material, lifetime: float = 0.18) -> MeshInstance3D:
    var inst := _acquire_mesh("impact")
    inst.material_override = material
    inst.global_position = position
    inst.rotation = Vector3.ZERO
    inst.scale = Vector3.ONE
    _activate(inst, "impact", lifetime, true)
    return inst

func spawn_confetti(position: Vector3, color: Color) -> GPUParticles3D:
    var particles := _acquire_particles()
    var process := particles.process_material as ParticleProcessMaterial
    if process:
        process.color = color
    var quad := particles.draw_pass_1 as QuadMesh
    if quad and quad.material is StandardMaterial3D:
        (quad.material as StandardMaterial3D).albedo_color = color
    particles.global_position = position
    particles.visible = true
    particles.emitting = false
    particles.restart()
    particles.emitting = true
    _active.append({
        "node": particles,
        "kind": "confetti",
        "remaining": 1.4,
        "life": 1.4,
        "fade": false,
    })
    return particles

func _acquire_mesh(kind: String) -> MeshInstance3D:
    var cached: Array = _cached.get(kind, [])
    while not cached.is_empty():
        var candidate = cached.pop_back() as MeshInstance3D
        _cached[kind] = cached
        if is_instance_valid(candidate):
            _reused[kind] = int(_reused.get(kind, 0)) + 1
            candidate.visible = true
            candidate.scale = Vector3.ONE
            return candidate
    _cached[kind] = cached
    var inst := MeshInstance3D.new()
    inst.name = "Pooled_%s" % kind
    inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    match kind:
        "tracer":
            var tracer_mesh := BoxMesh.new()
            tracer_mesh.size = Vector3(0.006, 0.006, 1.0)
            inst.mesh = tracer_mesh
        "shell":
            var shell_mesh := BoxMesh.new()
            shell_mesh.size = Vector3(0.012, 0.012, 0.035)
            inst.mesh = shell_mesh
        "impact":
            var impact_mesh := SphereMesh.new()
            impact_mesh.radius = 0.035
            impact_mesh.height = 0.07
            inst.mesh = impact_mesh
    add_child(inst)
    _created[kind] = int(_created.get(kind, 0)) + 1
    return inst

func _acquire_particles() -> GPUParticles3D:
    var cached: Array = _cached.get("confetti", [])
    while not cached.is_empty():
        var candidate = cached.pop_back() as GPUParticles3D
        _cached["confetti"] = cached
        if is_instance_valid(candidate):
            _reused["confetti"] = int(_reused.get("confetti", 0)) + 1
            return candidate
    _cached["confetti"] = cached
    var particles := GPUParticles3D.new()
    particles.name = "Pooled_Confetti"
    particles.amount = 42
    particles.lifetime = 0.9
    particles.one_shot = true
    particles.explosiveness = 0.92
    particles.local_coords = false
    var process := ParticleProcessMaterial.new()
    process.direction = Vector3(0.0, 1.0, 0.0)
    process.spread = 65.0
    process.initial_velocity_min = 2.2
    process.initial_velocity_max = 4.6
    process.gravity = Vector3(0.0, -7.0, 0.0)
    process.scale_min = 0.7
    process.scale_max = 1.5
    particles.process_material = process
    var quad := QuadMesh.new()
    quad.size = Vector2(0.09, 0.09)
    var material := StandardMaterial3D.new()
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
    quad.material = material
    particles.draw_pass_1 = quad
    add_child(particles)
    _created["confetti"] = int(_created.get("confetti", 0)) + 1
    return particles

func _activate(node: Node3D, kind: String, lifetime: float, fade: bool) -> void:
    var safe_lifetime: float = maxf(0.01, lifetime)
    _active.append({
        "node": node,
        "kind": kind,
        "remaining": safe_lifetime,
        "life": safe_lifetime,
        "fade": fade,
    })

func _release(node: Node3D, kind: String) -> void:
    if kind == "confetti" and node is GPUParticles3D:
        var particles := node as GPUParticles3D
        particles.emitting = false
        particles.visible = false
        particles.global_position = Vector3.ZERO
    elif node is MeshInstance3D:
        var mesh_node := node as MeshInstance3D
        mesh_node.visible = false
        mesh_node.material_override = null
        mesh_node.global_transform = Transform3D.IDENTITY
        mesh_node.scale = Vector3.ONE
    if not is_instance_valid(node):
        return
    var cached: Array = _cached.get(kind, [])
    if cached.size() < MAX_CACHED_PER_TYPE:
        cached.append(node)
        _cached[kind] = cached
    else:
        node.queue_free()

func get_debug_stats() -> Dictionary:
    var active_counts: Dictionary = {}
    for entry in _active:
        var kind := str(entry.get("kind", ""))
        active_counts[kind] = int(active_counts.get(kind, 0)) + 1
    var cached_counts: Dictionary = {}
    for kind in _cached:
        cached_counts[kind] = (_cached[kind] as Array).size()
    return {
        "created": _created.duplicate(),
        "reused": _reused.duplicate(),
        "active": active_counts,
        "cached": cached_counts,
    }
