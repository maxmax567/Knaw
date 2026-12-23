extends CharacterBody3D
## Bot de equipo: patrulla waypoints del .map, busca enemigos con linea
## de vision, se coloca a distancia, dispara en rafagas, muere y
## respawnea en un spawn de su equipo.
## Capas: 1 mundo, 2 jugador, 4 bots. El bot solo colisiona con el mundo.

signal died(bot_team: String, killer_team: String, killer_name: String, bot_name: String)

const GRAVITY := 17.0
const AUTO_LINK_DISTANCE := 14.0
const AUTO_LINK_VERTICAL_DELTA := 2.0
const SAFE_SPAWN_RADIUS := 12.0
const Sounds := preload("res://scripts/sounds.gd")
const TEAM_COLORS := {"A": Color(0.10, 0.55, 0.95), "B": Color(0.95, 0.42, 0.08)}

static func select_safe_spawn(spawn_points: Array, threat_positions: Array, fallback_index: int = 0) -> Dictionary:
    if spawn_points.is_empty():
        return {}
    var start_index: int = ((fallback_index % spawn_points.size()) + spawn_points.size()) % spawn_points.size()
    var best_safe: Dictionary = {}
    var best_safe_distance := -1.0
    var least_risky: Dictionary = {}
    var least_risky_distance := -1.0
    for offset in range(spawn_points.size()):
        var candidate: Variant = spawn_points[(start_index + offset) % spawn_points.size()]
        if not (candidate is Dictionary):
            continue
        var position_value: Variant = candidate.get("position", null)
        if not (position_value is Vector3):
            continue
        var candidate_position: Vector3 = position_value
        var nearest_enemy_distance := INF
        for threat_value in threat_positions:
            if not (threat_value is Vector3):
                continue
            var threat_position: Vector3 = threat_value
            var distance := Vector2(candidate_position.x, candidate_position.z).distance_to(Vector2(threat_position.x, threat_position.z))
            nearest_enemy_distance = minf(nearest_enemy_distance, distance)
        if nearest_enemy_distance > least_risky_distance:
            least_risky = candidate
            least_risky_distance = nearest_enemy_distance
        if nearest_enemy_distance >= SAFE_SPAWN_RADIUS and nearest_enemy_distance > best_safe_distance:
            best_safe = candidate
            best_safe_distance = nearest_enemy_distance
    return best_safe if not best_safe.is_empty() else least_risky

var team := "B"
var bot_name := "Bot"
var health := 100.0
var max_health := 100.0
var dead := false
var respawn_timer := 0.0
var respawn_spawn_index := 0
var spawn_points: Array = []
var waypoints: Array = []
var navigation_links: Array = []
var waypoint_edge_cache: Dictionary = {}
var objectives: Array = []
var combatants: Array = []
var zones: Array = []
var effects_parent: Node
# Dificultad: 0 facil, 1 normal, 2 dificil
var difficulty := 1
var reaction_time := 0.45
var aim_spread := 0.035
var shot_damage := 9.0
var move_speed := 5.0

var collision_shape: CollisionShape3D
var navigation_agent: NavigationAgent3D
var body_root: Node3D
var leg_l: MeshInstance3D
var leg_r: MeshInstance3D
var gun_root: Node3D
var muzzle: Node3D
var name_label: Label3D
var torso_material: StandardMaterial3D
var flash_timer := 0.0

var target_enemy: Node3D = null
var last_seen_pos := Vector3.ZERO
var last_seen_time := -10.0
var seen_since := -1.0
var perception_timer := 0.0
var waypoint_target := Vector3.ZERO
var has_waypoint := false
var route_points: Array[Dictionary] = []
var route_index := 0
var route_goal := Vector3(INF, INF, INF)
var route_refresh_timer := 0.0
var navmesh_target := Vector3(INF, INF, INF)
var navmesh_retry_timer := 0.0
var strafe_dir := 1.0
var strafe_timer := 0.0
var burst_left := 0
var fire_timer := 0.0
var burst_pause := 0.0
var jump_cooldown := 0.0
var stuck_timer := 0.0
var walk_time := 0.0
var tracer_material: StandardMaterial3D

func setup(p_team: String, p_name: String, p_spawns: Array, p_waypoints: Array, p_difficulty: int, p_navigation_links: Array = [], p_waypoint_edge_cache: Variant = null) -> void:
    team = p_team
    bot_name = p_name
    spawn_points = p_spawns
    waypoints = p_waypoints
    navigation_links = p_navigation_links
    waypoint_edge_cache = p_waypoint_edge_cache if p_waypoint_edge_cache is Dictionary else {}
    difficulty = p_difficulty
    match difficulty:
        0:
            reaction_time = 0.75
            aim_spread = 0.055
            shot_damage = 7.0
            move_speed = 4.6
        2:
            reaction_time = 0.25
            aim_spread = 0.020
            shot_damage = 12.0
            move_speed = 5.6
        _:
            reaction_time = 0.45
            aim_spread = 0.035
            shot_damage = 9.0
            move_speed = 5.1
    move_speed *= randf_range(0.92, 1.08)

func _ready() -> void:
    collision_layer = 4
    collision_mask = 1
    floor_snap_length = 0.42
    floor_max_angle = deg_to_rad(52.0)
    effects_parent = get_parent()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.36
    capsule.height = 1.78
    collision_shape = CollisionShape3D.new()
    collision_shape.shape = capsule
    collision_shape.position.y = 0.89
    add_child(collision_shape)
    navigation_agent = NavigationAgent3D.new()
    navigation_agent.name = "NavigationAgent"
    navigation_agent.radius = 0.36
    navigation_agent.height = 1.78
    navigation_agent.navigation_layers = 1
    navigation_agent.path_desired_distance = 1.25
    navigation_agent.target_desired_distance = 1.15
    navigation_agent.path_max_distance = 3.5
    add_child(navigation_agent)
    build_body()
    tracer_material = StandardMaterial3D.new()
    tracer_material.albedo_color = Color(1.0, 0.75, 0.40)
    tracer_material.emission_enabled = true
    tracer_material.emission = Color(1.0, 0.62, 0.25)
    tracer_material.emission_energy_multiplier = 3.0
    tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    pick_waypoint()

func mat(color: Color, roughness: float = 0.85) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    return m

func part(parent: Node3D, pos: Vector3, size: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    var inst := MeshInstance3D.new()
    inst.mesh = mesh
    inst.material_override = material
    inst.position = pos
    inst.rotation_degrees = rot_deg
    parent.add_child(inst)
    return inst

func build_body() -> void:
    var team_color: Color = TEAM_COLORS.get(team, Color.WHITE)
    torso_material = mat(team_color, 0.7)
    var dark := mat(Color(0.13, 0.14, 0.16), 0.8)
    var pants := mat(Color(0.16, 0.17, 0.19), 0.9)
    var skin := mat(Color(0.85, 0.64, 0.47), 0.8)
    body_root = Node3D.new()
    add_child(body_root)
    # Piernas con pivote en la cadera para balancearlas al andar
    leg_l = part(body_root, Vector3(-0.13, 0.45, 0.0), Vector3(0.17, 0.9, 0.20), pants)
    leg_r = part(body_root, Vector3(0.13, 0.45, 0.0), Vector3(0.17, 0.9, 0.20), pants)
    part(body_root, Vector3(0.0, 1.18, 0.0), Vector3(0.52, 0.58, 0.30), torso_material)
    part(body_root, Vector3(0.0, 1.18, -0.17), Vector3(0.40, 0.44, 0.06), dark)
    part(body_root, Vector3(-0.34, 1.22, -0.10), Vector3(0.14, 0.50, 0.16), torso_material, Vector3(-38.0, 0.0, 8.0))
    part(body_root, Vector3(0.34, 1.22, -0.08), Vector3(0.14, 0.50, 0.16), torso_material, Vector3(-30.0, 0.0, -8.0))
    part(body_root, Vector3(0.0, 1.62, 0.0), Vector3(0.30, 0.32, 0.30), skin)
    part(body_root, Vector3(0.0, 1.80, 0.0), Vector3(0.36, 0.14, 0.36), mat(team_color.darkened(0.25), 0.7))
    part(body_root, Vector3(0.0, 1.60, -0.16), Vector3(0.26, 0.10, 0.03), dark)
    gun_root = Node3D.new()
    gun_root.position = Vector3(0.16, 1.32, -0.18)
    body_root.add_child(gun_root)
    part(gun_root, Vector3(0.0, 0.0, -0.14), Vector3(0.055, 0.09, 0.52), dark)
    part(gun_root, Vector3(0.0, -0.10, -0.10), Vector3(0.04, 0.14, 0.06), dark, Vector3(16.0, 0.0, 0.0))
    part(gun_root, Vector3(0.0, 0.065, -0.20), Vector3(0.02, 0.04, 0.10), dark)
    muzzle = Node3D.new()
    muzzle.position = Vector3(0.0, 0.01, -0.42)
    gun_root.add_child(muzzle)
    name_label = Label3D.new()
    name_label.text = bot_name
    name_label.position = Vector3(0.0, 2.08, 0.0)
    name_label.font_size = 48
    name_label.pixel_size = 0.006
    name_label.modulate = team_color.lightened(0.35)
    name_label.outline_size = 8
    name_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
    name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(name_label)

func is_alive() -> bool:
    return not dead and health > 0.0

func eye_pos() -> Vector3:
    return global_position + Vector3(0.0, 1.58, 0.0)

func take_damage(amount: float, attacker_team: String, attacker_name: String, _hit_pos: Vector3, _attacker_pos: Vector3 = Vector3.ZERO) -> bool:
    if dead or attacker_team == team:
        return false
    health -= amount
    flash_timer = 0.08
    if health <= 0.0:
        die(attacker_team, attacker_name)
    return true

func heal(amount: float) -> void:
    if not dead:
        health = minf(max_health, health + amount)

func die(killer_team: String, killer_name: String) -> void:
    dead = true
    Sounds.play_3d(self, "assets/sounds/death.wav", global_position, -10.0, randf_range(0.9, 1.1))
    respawn_timer = 3.0
    visible = false
    collision_shape.disabled = true
    velocity = Vector3.ZERO
    emit_signal("died", team, killer_team, killer_name, bot_name)

func respawn() -> void:
    dead = false
    health = max_health
    visible = true
    collision_shape.disabled = false
    target_enemy = null
    seen_since = -1.0
    var enemy_positions: Array = []
    for combatant in combatants:
        if not is_instance_valid(combatant) or combatant == self or str(combatant.get("team")) == team or bool(combatant.get("dead")):
            continue
        if combatant is Node3D:
            enemy_positions.append((combatant as Node3D).global_position)
    var entry := select_safe_spawn(spawn_points, enemy_positions, respawn_spawn_index)
    if not entry.is_empty():
        global_position = entry["position"]
        rotation.y = deg_to_rad(float(entry.get("yaw_deg", 0.0)))
    respawn_spawn_index += 1
    velocity = Vector3.ZERO
    clear_route()
    pick_waypoint()

func pick_waypoint() -> void:
    if waypoints.is_empty():
        has_waypoint = false
        return
    var best: Vector3 = waypoints[randi() % waypoints.size()]
    # Sesgo hacia el lado enemigo: de los candidatos, el mas lejano del spawn propio
    if not spawn_points.is_empty():
        var home: Vector3 = spawn_points[0]["position"]
        for i in range(3):
            var cand: Vector3 = waypoints[randi() % waypoints.size()]
            if cand.distance_to(home) > best.distance_to(home):
                best = cand
    waypoint_target = best
    has_waypoint = true

func clear_route() -> void:
    route_points.clear()
    route_index = 0
    route_goal = Vector3(INF, INF, INF)
    route_refresh_timer = 0.0
    navmesh_target = Vector3(INF, INF, INF)
    navmesh_retry_timer = 0.0

func waypoint_connection_clear(from_pos: Vector3, to_pos: Vector3) -> bool:
    if not is_inside_tree() or get_world_3d() == null:
        return true
    var query := PhysicsRayQueryParameters3D.create(from_pos + Vector3.UP * 0.7, to_pos + Vector3.UP * 0.7, 1)
    return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func waypoint_edges(index: int) -> Array[Dictionary]:
    var edges: Array[Dictionary] = []
    if index < 0 or index >= waypoints.size():
        return edges
    if waypoint_edge_cache.has(index):
        var cached_edges: Array[Dictionary] = waypoint_edge_cache[index]
        return cached_edges
    var from_pos: Vector3 = waypoints[index]
    for other in range(waypoints.size()):
        if other == index:
            continue
        var to_pos: Vector3 = waypoints[other]
        if from_pos.distance_to(to_pos) <= AUTO_LINK_DISTANCE and absf(from_pos.y - to_pos.y) <= AUTO_LINK_VERTICAL_DELTA and waypoint_connection_clear(from_pos, to_pos):
            edges.append({"to": other, "jump": false})
    for link in navigation_links:
        var from_index: int = int(link.get("from", -1))
        var to_index: int = int(link.get("to", -1))
        var neighbor := -1
        if from_index == index:
            neighbor = to_index
        elif to_index == index:
            neighbor = from_index
        if neighbor < 0 or neighbor >= waypoints.size() or neighbor == index:
            continue
        var already_connected := false
        for edge_index in range(edges.size()):
            if int(edges[edge_index].get("to", -1)) == neighbor:
                edges[edge_index]["jump"] = bool(link.get("jump", false))
                already_connected = true
                break
        if not already_connected:
            edges.append({"to": neighbor, "jump": bool(link.get("jump", false))})
    waypoint_edge_cache[index] = edges
    return edges

func find_waypoint_route(start_pos: Vector3, goal_pos: Vector3) -> Array[Dictionary]:
    var route: Array[Dictionary] = []
    if waypoints.size() < 2:
        return route
    var start_index := 0
    var goal_index := 0
    var start_distance := INF
    var goal_distance := INF
    for index in range(waypoints.size()):
        var point: Vector3 = waypoints[index]
        var start_candidate: float = start_pos.distance_squared_to(point)
        var goal_candidate: float = goal_pos.distance_squared_to(point)
        if start_candidate < start_distance:
            start_distance = start_candidate
            start_index = index
        if goal_candidate < goal_distance:
            goal_distance = goal_candidate
            goal_index = index
    if start_index == goal_index:
        return route
    var distances: Array[float] = []
    var previous: Array[int] = []
    var visited: Array[bool] = []
    for _index in range(waypoints.size()):
        distances.append(INF)
        previous.append(-1)
        visited.append(false)
    distances[start_index] = 0.0
    for _step in range(waypoints.size()):
        var current := -1
        var best_distance := INF
        for index in range(waypoints.size()):
            if not visited[index] and distances[index] < best_distance:
                best_distance = distances[index]
                current = index
        if current < 0:
            break
        if current == goal_index:
            break
        visited[current] = true
        var current_pos: Vector3 = waypoints[current]
        for edge in waypoint_edges(current):
            var neighbor: int = int(edge["to"])
            if visited[neighbor]:
                continue
            var neighbor_pos: Vector3 = waypoints[neighbor]
            var candidate: float = distances[current] + current_pos.distance_to(neighbor_pos)
            if candidate < distances[neighbor]:
                distances[neighbor] = candidate
                previous[neighbor] = current
    if previous[goal_index] < 0:
        return route
    var reverse_path: Array[int] = []
    var cursor: int = goal_index
    while cursor != start_index and cursor >= 0:
        reverse_path.append(cursor)
        cursor = previous[cursor]
    if cursor != start_index:
        return route
    reverse_path.reverse()
    var previous_index: int = start_index
    for index in reverse_path:
        var jump := false
        for edge in waypoint_edges(previous_index):
            if int(edge["to"]) == index:
                jump = bool(edge.get("jump", false))
                break
        route.append({"position": waypoints[index], "from_position": waypoints[previous_index], "jump": jump})
        previous_index = index
    return route

func route_move_target(goal_pos: Vector3, delta: float) -> Vector3:
    route_refresh_timer = maxf(0.0, route_refresh_timer - delta)
    var refresh_route: bool = (route_points.is_empty() and route_refresh_timer <= 0.0) or route_goal.distance_to(goal_pos) > 3.0
    if refresh_route:
        route_points = find_waypoint_route(global_position, goal_pos)
        route_index = 0
        route_goal = goal_pos
        route_refresh_timer = 0.65
    navmesh_retry_timer = maxf(0.0, navmesh_retry_timer - delta)
    var graph_requires_jump := false
    for graph_step in route_points:
        if bool(graph_step.get("jump", false)):
            graph_requires_jump = true
            break
    if not graph_requires_jump and navigation_agent != null and is_inside_tree():
        var nav_map: RID = navigation_agent.get_navigation_map()
        if nav_map.is_valid() and not NavigationServer3D.map_get_regions(nav_map).is_empty():
            if navmesh_target.distance_to(goal_pos) > 2.0 or (navmesh_retry_timer <= 0.0 and navigation_agent.get_current_navigation_path().size() < 2):
                navigation_agent.target_position = goal_pos
                navmesh_target = goal_pos
                navmesh_retry_timer = 0.65
            var nav_target: Vector3 = navigation_agent.get_next_path_position()
            var nav_path: PackedVector3Array = navigation_agent.get_current_navigation_path()
            if nav_path.size() > 1 and not navigation_agent.is_navigation_finished():
                if nav_target.distance_to(global_position) > 0.2:
                    return nav_target
    while route_index < route_points.size():
        var step: Dictionary = route_points[route_index]
        var point: Vector3 = step["position"]
        var flat_distance := Vector2(global_position.x - point.x, global_position.z - point.z).length()
        if flat_distance < 1.4 and absf(global_position.y - point.y) < 1.6:
            route_index += 1
            continue
        var launch_pos: Vector3 = step.get("from_position", point)
        var launch_dist := Vector2(global_position.x - launch_pos.x, global_position.z - launch_pos.z).length()
        if bool(step.get("jump", false)) and is_on_floor() and launch_dist < 2.8 and flat_distance > 1.6 and jump_cooldown <= 0.0:
            velocity.y = 6.4
            jump_cooldown = 0.8
        return point
    return goal_pos

func choose_objective() -> Node3D:
    var best: Node3D = null
    var best_distance := INF
    for objective_value in objectives:
        if not is_instance_valid(objective_value) or not objective_value is Node3D:
            continue
        var objective := objective_value as Node3D
        if str(objective.get("owner_team")) == team:
            continue
        var bot_position: Vector3 = global_position if is_inside_tree() else position
        var objective_position: Vector3 = objective.global_position if objective.is_inside_tree() else objective.position
        var distance: float = bot_position.distance_to(objective_position)
        if distance < best_distance:
            best = objective
            best_distance = distance
    return best

func has_line_of_sight(to_pos: Vector3) -> bool:
    var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    if space_state == null:
        return false
    var query := PhysicsRayQueryParameters3D.create(eye_pos(), to_pos, 1)
    return space_state.intersect_ray(query).is_empty()

func perceive() -> void:
    var best: Node3D = null
    var best_dist := 60.0
    for other in combatants:
        if other == self or not is_instance_valid(other):
            continue
        if str(other.get("team")) == team:
            continue
        if other.has_method("is_alive") and not bool(other.call("is_alive")):
            continue
        var other_node := other as Node3D
        var dist: float = global_position.distance_to(other_node.global_position)
        if dist > best_dist:
            continue
        if has_line_of_sight(other_node.global_position + Vector3(0.0, 1.25, 0.0)):
            best = other_node
            best_dist = dist
    if best != null:
        if target_enemy != best:
            seen_since = now()
        target_enemy = best
        last_seen_pos = best.global_position
        last_seen_time = now()
    elif target_enemy != null and now() - last_seen_time > 2.5:
        target_enemy = null
        seen_since = -1.0

func now() -> float:
    return float(Time.get_ticks_msec()) / 1000.0

func _physics_process(delta: float) -> void:
    if flash_timer > 0.0:
        flash_timer -= delta
        torso_material.emission_enabled = true
        torso_material.emission = Color(1.0, 0.2, 0.15)
        torso_material.emission_energy_multiplier = 1.2
    elif torso_material.emission_enabled:
        torso_material.emission_enabled = false
    if dead:
        respawn_timer -= delta
        if respawn_timer <= 0.0:
            respawn()
        return
    perception_timer -= delta
    if perception_timer <= 0.0:
        perception_timer = 0.15
        perceive()
    jump_cooldown = maxf(0.0, jump_cooldown - delta)
    strafe_timer -= delta
    if strafe_timer <= 0.0:
        strafe_timer = randf_range(0.7, 1.6)
        if randf() < 0.6:
            strafe_dir = -strafe_dir
    var enemy_visible: bool = target_enemy != null and is_instance_valid(target_enemy) and bool(target_enemy.call("is_alive")) and now() - last_seen_time < 0.4
    var move_target := Vector3.ZERO
    var want_move := false
    var speed: float = move_speed
    for zone in zones:
        var center: Vector3 = zone["pos"]
        var size: Vector3 = zone["size"]
        if absf(global_position.x - center.x) <= size.x * 0.5 and absf(global_position.z - center.z) <= size.z * 0.5:
            speed *= float(zone["slow"])
            break
    if enemy_visible:
        var to_me: Vector3 = global_position - target_enemy.global_position
        to_me.y = 0.0
        var dist: float = to_me.length()
        var away: Vector3 = to_me.normalized() if dist > 0.01 else Vector3.BACK
        var side := Vector3(-away.z, 0.0, away.x) * strafe_dir
        var preferred := 11.0
        move_target = target_enemy.global_position + away * preferred + side * 3.0
        want_move = dist > preferred + 2.5 or dist < preferred - 3.5
        if not want_move:
            move_target = global_position + side * 4.0
            want_move = true
            speed *= 0.55
        face_towards(target_enemy.global_position + Vector3(0.0, 1.25, 0.0), delta, 9.0)
        update_shooting(delta)
    else:
        if target_enemy != null:
            move_target = last_seen_pos
            want_move = global_position.distance_to(last_seen_pos) > 1.6
            if not want_move:
                target_enemy = null
                pick_waypoint()
        else:
            var objective := choose_objective()
            if objective:
                move_target = objective.global_position
                var objective_dist: float = Vector2(global_position.x - move_target.x, global_position.z - move_target.z).length()
                want_move = objective_dist > 0.85 or absf(global_position.y - move_target.y) > 1.3
            elif has_waypoint:
                move_target = waypoint_target
                var flat_dist: float = Vector2(global_position.x - move_target.x, global_position.z - move_target.z).length()
                if flat_dist < 1.4 and absf(global_position.y - move_target.y) < 1.6:
                    pick_waypoint()
                    move_target = waypoint_target
                want_move = true
                speed *= 1.12
        if want_move:
            if not enemy_visible:
                move_target = route_move_target(move_target, delta)
            face_towards(move_target, delta, 6.0)
    var wish := Vector3.ZERO
    if want_move:
        wish = move_target - global_position
        wish.y = 0.0
        if wish.length() > 0.05:
            wish = wish.normalized()
        wish = avoid_obstacles(wish)
        wish += separation()
        if wish.length() > 0.05:
            wish = wish.normalized()
    var horizontal := Vector3(velocity.x, 0.0, velocity.z)
    var accel: float = 30.0 if is_on_floor() else 8.0
    horizontal.x = move_toward(horizontal.x, wish.x * speed, accel * delta)
    horizontal.z = move_toward(horizontal.z, wish.z * speed, accel * delta)
    velocity.x = horizontal.x
    velocity.z = horizontal.z
    if is_on_floor():
        if velocity.y <= 0.0:
            velocity.y = -1.25
        # Salto si el objetivo esta mas alto y cerca, o si estamos atascados
        if want_move and move_target.y > global_position.y + 0.7 and global_position.distance_to(move_target) < 3.0 and jump_cooldown <= 0.0:
            velocity.y = 6.4
            jump_cooldown = 0.8
        if want_move and horizontal.length() < 0.7:
            stuck_timer += delta
            if stuck_timer > 0.55 and jump_cooldown <= 0.0:
                velocity.y = 6.4
                jump_cooldown = 0.8
                stuck_timer = 0.0
                strafe_dir = -strafe_dir
                if target_enemy == null:
                    pick_waypoint()
        else:
            stuck_timer = 0.0
    else:
        velocity.y -= GRAVITY * delta
    move_and_slide()
    # Animacion de piernas y arma
    var h_speed: float = Vector2(velocity.x, velocity.z).length()
    walk_time += delta * h_speed * 1.9
    var swing: float = sin(walk_time) * clampf(h_speed / 5.0, 0.0, 1.0) * 0.55
    leg_l.rotation.x = swing
    leg_r.rotation.x = -swing
    if enemy_visible:
        var to_enemy: Vector3 = (target_enemy.global_position + Vector3(0.0, 1.25, 0.0)) - eye_pos()
        gun_root.rotation.x = clampf(atan2(to_enemy.y, Vector2(to_enemy.x, to_enemy.z).length()), -0.7, 0.7)
    else:
        gun_root.rotation.x = lerpf(gun_root.rotation.x, 0.0, delta * 6.0)
    name_label.text = "%s  %d" % [bot_name, int(ceil(health))]

func face_towards(target: Vector3, delta: float, rate: float) -> void:
    var dir: Vector3 = target - global_position
    dir.y = 0.0
    if dir.length() < 0.05:
        return
    var target_yaw: float = atan2(-dir.x, -dir.z)
    rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * rate))

func avoid_obstacles(wish: Vector3) -> Vector3:
    var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    if space_state == null or wish.length() < 0.05:
        return wish
    var from_pos: Vector3 = global_position + Vector3(0.0, 0.9, 0.0)
    var query := PhysicsRayQueryParameters3D.create(from_pos, from_pos + wish * 1.5, 1)
    var hit: Dictionary = space_state.intersect_ray(query)
    if hit.is_empty():
        return wish
    var side := Vector3(-wish.z, 0.0, wish.x) * strafe_dir
    if is_on_floor() and jump_cooldown <= 0.0 and randf() < 0.5:
        velocity.y = 6.4
        jump_cooldown = 0.8
    return (wish * 0.35 + side).normalized()

func separation() -> Vector3:
    var push := Vector3.ZERO
    for other in combatants:
        if other == self or not is_instance_valid(other):
            continue
        var other_node := other as Node3D
        var diff: Vector3 = global_position - other_node.global_position
        diff.y = 0.0
        var distance_squared: float = diff.length_squared()
        if distance_squared > 0.0001 and distance_squared < 1.69:
            var distance: float = sqrt(distance_squared)
            push += diff / distance * (1.3 - distance)
    return push * 0.8

func update_shooting(delta: float) -> void:
    fire_timer = maxf(0.0, fire_timer - delta)
    burst_pause = maxf(0.0, burst_pause - delta)
    if seen_since < 0.0 or now() - seen_since < reaction_time:
        return
    if burst_pause > 0.0 or fire_timer > 0.0:
        return
    if burst_left <= 0:
        burst_left = randi_range(3, 6)
    shoot_once()
    burst_left -= 1
    fire_timer = 0.13
    if burst_left <= 0:
        burst_pause = randf_range(0.45, 1.0)

func shoot_once() -> void:
    if target_enemy == null or not is_instance_valid(target_enemy):
        return
    var aim_point: Vector3 = target_enemy.global_position + Vector3(0.0, randf_range(1.05, 1.5), 0.0)
    var from_pos: Vector3 = eye_pos()
    var dist: float = from_pos.distance_to(aim_point)
    var spread: float = aim_spread * (1.0 + dist / 45.0)
    var dir: Vector3 = (aim_point - from_pos).normalized()
    dir = (dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))).normalized()
    var end_pos: Vector3 = from_pos + dir * 120.0
    var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
    if space_state:
        var exclude: Array[RID] = [get_rid()]
        var query := PhysicsRayQueryParameters3D.create(from_pos, end_pos, 1 | 2 | 4 | 8, exclude)
        var hit: Dictionary = space_state.intersect_ray(query)
        if not hit.is_empty():
            end_pos = hit["position"]
            var collider: Object = hit["collider"]
            if collider != null and collider.has_method("take_damage"):
                var dmg: float = shot_damage * randf_range(0.85, 1.15)
                var collider_node := collider as Node3D
                if collider_node and end_pos.y > collider_node.global_position.y + 1.42:
                    dmg *= 1.5
                collider.call("take_damage", dmg, team, bot_name, end_pos, from_pos)
    Sounds.play_3d(self, "assets/sounds/shoot_rifle.wav", muzzle.global_position, -7.0, randf_range(0.94, 1.04), 70.0)
    spawn_tracer(muzzle.global_position, end_pos)

func spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
    var length: float = from_pos.distance_to(to_pos)
    if length < 0.15:
        return
    var effect_pool := get_node_or_null("/root/EffectPool")
    if effect_pool == null or not effect_pool.has_method("spawn_tracer"):
        return
    effect_pool.call("spawn_tracer", from_pos, to_pos, tracer_material, 0.055)
