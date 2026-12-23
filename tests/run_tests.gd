extends SceneTree

const Gmdl := preload("res://scripts/gmdl.gd")
const MapBuilderScript := preload("res://scripts/map_builder.gd")
const WeaponScript := preload("res://scripts/weapon.gd")
const MainScript := preload("res://scripts/main.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")
const MenuScript := preload("res://scripts/menu.gd")
const Sounds := preload("res://scripts/sounds.gd")
const ProfileStoreScript := preload("res://scripts/profile_store.gd")
const BotScript := preload("res://scripts/bot.gd")
const ObjectiveScript := preload("res://scripts/objective.gd")
const BreakableScript := preload("res://scripts/breakable.gd")
const ComparisonChartScript := preload("res://scripts/weapon_comparison_chart.gd")
const LoadoutCatalog := preload("res://scripts/loadout_catalog.gd")

class DamageTarget:
    extends StaticBody3D
    var team := "B"
    var damage_received := 0.0
    func take_damage(amount: float, _attacker_team: String, _attacker_name: String, _hit_pos: Vector3, _attacker_pos: Vector3) -> bool:
        damage_received += amount
        return true
class FiringWeaponOwner:
    extends CharacterBody3D
    var fire_held := true
    func network_fire_held() -> bool:
        return fire_held

var failures: Array[String] = []
var assertions := 0

func _initialize() -> void:
    call_deferred("_run")

func check(condition: bool, message: String) -> void:
    assertions += 1
    if not condition:
        failures.append(message)
        push_error("TEST FAILED: " + message)

func _run() -> void:
    test_legacy_parser()
    test_invalid_parser()
    test_all_content()
    await test_scene_map_support()
    await test_model_map_assets()
    test_training_range()
    test_postprocess_clamps()
    test_gmdl_complexity_warning()
    test_breakable_damage_arguments()
    test_damage_comparison_curve()
    test_bot_objective_targeting()
    test_navigation_graph()
    await test_runtime_navmesh()
    test_menu_discovers_weapons()
    await test_menu_layout_and_start()
    test_loadout_menu()
    test_map_diagnostics_and_includes()
    test_static_batching()
    test_attachment_setup()
    test_special_attacks()
    await test_grenade_damage()
    await test_melee_attack()
    await test_weapon_fire_rate()
    test_profile_progression()
    await test_loadout_gameplay()
    await test_f6_reload()
    if failures.is_empty():
        print("TESTS OK: %d assertions" % assertions)
        quit(0)
    else:
        printerr("TESTS FAILED: %d/%d assertions" % [failures.size(), assertions])
        for failure in failures:
            printerr(" - " + failure)
        quit(1)

func test_legacy_parser() -> void:
    var holder := Node3D.new()
    var data: Dictionary = Gmdl.load_weapon("res://tests/fixtures/legacy.gmdl", holder)
    check(int(data["auto"]) == 0, "stat auto 0 sigue habilitando solo semi")
    check(data["modes"] == PackedStringArray(["semi"]), "modo antiguo auto=0 compatible")
    check(is_equal_approx(float(data["sound_pitch"]), 1.15), "sound ruta pitch conserva el pitch")
    check(data["sound"] == "assets/sounds/shoot_rifle.wav", "sound ruta antigua conserva la ruta")
    holder.free()

func test_invalid_parser() -> void:
    var holder := Node3D.new()
    var data: Dictionary = Gmdl.load_weapon("res://tests/fixtures/invalid.gmdl", holder)
    var diagnostics: Array = data.get("diagnostics", [])
    check(diagnostics.size() >= 5, "el parser informa stats inválidos, slot duplicado y sight requerido")
    check(str(diagnostics[0].get("path", "")).ends_with("invalid.gmdl"), "diagnóstico incluye archivo de origen")
    check(int(diagnostics[0].get("line", 0)) == 2, "diagnóstico incluye línea de origen")
    holder.free()

func test_all_content() -> void:
    var weapon_dir := DirAccess.open("res://weapons")
    check(weapon_dir != null, "carpeta de armas accesible")
    if weapon_dir:
        weapon_dir.list_dir_begin()
        var filename := weapon_dir.get_next()
        while filename != "":
            var path := "res://weapons/" + filename
            if not weapon_dir.current_is_dir() and filename.to_lower().ends_with(".gmdl"):
                check_weapon(path)
            elif not weapon_dir.current_is_dir() and filename.to_lower().ends_with(".gmcl"):
                var names: Array = Gmdl.list_collection(path)
                check(not names.is_empty(), "%s contiene armas" % filename)
                for weapon_name in names:
                    check_weapon(path + "#" + str(weapon_name))
            filename = weapon_dir.get_next()
        weapon_dir.list_dir_end()
    var att_dir := DirAccess.open("res://weapons/attachments")
    if att_dir:
        att_dir.list_dir_begin()
        var att_file := att_dir.get_next()
        while att_file != "":
            if not att_dir.current_is_dir() and att_file.to_lower().ends_with(".gmat"):
                check_weapon("res://weapons/attachments/" + att_file)
            att_file = att_dir.get_next()
        att_dir.list_dir_end()
    for map_path in ["res://maps/arena.map", "res://maps/ciudad.map", "res://maps/range.map", "res://maps/distrito_rojo.map", "res://maps/christmas_2026.map"]:
        var builder := MapBuilderScript.new()
        var info: Dictionary = builder.build(map_path)
        check(str(info.get("name", "")) != "Sin nombre", "%s carga y da nombre" % map_path)
        check(int(info.get("geometry_count", 0)) > 0, "%s calcula complejidad" % map_path)
        builder.free()

func test_scene_map_support() -> void:
    var scene_path := "res://tests/fixtures/scene_map.tscn"
    var builder := MapBuilderScript.new()
    var info: Dictionary = builder.build(scene_path)
    check(str(info.get("name", "")) == "Scene Arena", "la escena de mapa usa metadata como nombre visible")
    check(str(info.get("meta", {}).get("author", "")) == "Knaw tests" and str(info.get("meta", {}).get("modes", "")) == "TDM", "la escena de mapa conserva metadata de catálogo")
    var spawns: Dictionary = info.get("spawns", {})
    var team_a: Array = spawns.get("A", [])
    var team_b: Array = spawns.get("B", [])
    check(team_a.size() == 1 and team_b.size() == 1, "la escena recopila spawns A/B desde grupos")
    if team_a.size() == 1:
        check((team_a[0]["position"] as Vector3).is_equal_approx(Vector3(2, 0.1, 3)) and absf(float(team_a[0]["yaw_deg"]) - 90.0) < 0.1, "el spawn de escena conserva posición global y yaw")
    check(info.get("waypoints", []).size() == 2 and info.get("navigation_links", []).size() == 1 and bool(info["navigation_links"][0].get("jump", false)), "la escena resuelve waypoints y navlink aunque el nodo de enlace aparezca primero")
    check(info.get("zones", []).size() == 1 and is_equal_approx(float(info["zones"][0].get("slow", 0.0)), 0.6), "la escena importa metadatos de zona")
    check(builder.named_objects.has("test_lamp") and int(info.get("geometry_count", 0)) > 0, "la escena registra objetos nombrados y complejidad")
    builder.free()

    var menu: CanvasLayer = MenuScript.new()
    menu.set("map_catalog_folder", "res://tests/fixtures")
    root.add_child(menu)
    var scene_index := -1
    for index in range(menu.map_list.item_count):
        if str(menu.map_list.get_item_metadata(index)) == scene_path:
            scene_index = index
            break
    check(scene_index >= 0, "el menú descubre escenas .tscn en el catálogo de mapas")
    if scene_index >= 0:
        check(menu.map_list.get_item_text(scene_index).contains("Scene Arena"), "el menú muestra map_name de la escena")
        menu.map_list.select(scene_index)
        menu.call("update_meta_label")
        check(menu.meta_label.text.contains("Knaw tests") and menu.meta_label.text.contains("2-8"), "el menú presenta autor y jugadores de la metadata de escena")
    menu.queue_free()
    await process_frame

func test_model_map_assets() -> void:
    var builder := MapBuilderScript.new()
    root.add_child(builder)
    var info: Dictionary = builder.build("res://maps/distrito_rojo.map")
    check(str(info.get("name", "")) == "Distrito Rojo", "el mapa urbano declara su nombre")
    var model_names := ["bloque_noroeste", "bloque_noreste", "bloque_suroeste", "bloque_sureste"]
    var named_models := 0
    for model_name in model_names:
        if builder.named_objects.has(model_name):
            named_models += 1
    check(named_models == 4, "Distrito Rojo instancia cuatro edificios del pack GLB")
    var model_colliders := builder.find_children("ModelBounds", "CollisionShape3D", true, false)
    check(model_colliders.size() == 4, "cada edificio importado recibe un collider de límites")
    for node in model_colliders:
        var collider := node as CollisionShape3D
        var box := collider.shape as BoxShape3D
        var body := collider.get_parent() as StaticBody3D
        check(box != null and box.size.x > 0.0 and box.size.y > 0.0 and box.size.z > 0.0, "el collider GLB tiene una caja tridimensional válida")
        check(body != null and body.collision_layer == 1, "el collider GLB usa la capa estática de navegación")
    check(builder.find_children("*", "MeshInstance3D", true, false).size() > 40, "los modelos importados conservan sus mallas y materiales")
    var spawns: Dictionary = info.get("spawns", {})
    var team_a: Array = spawns.get("A", [])
    var team_b: Array = spawns.get("B", [])
    check(team_a.size() == 4 and team_b.size() == 4, "el mapa tiene cuatro puntos de aparición por equipo")
    check(info.get("waypoints", []).size() >= 10 and info.get("objectives", []).size() == 1, "el mapa incluye rutas de bot y un objetivo central")
    check(info.get("diagnostics", []).is_empty(), "el mapa urbano no produce diagnósticos de recursos o sintaxis")
    var invalid_scale_path := "user://knaw_model_scale_test_%d.map" % OS.get_process_id()
    var invalid_scale_file := FileAccess.open(invalid_scale_path, FileAccess.WRITE)
    check(invalid_scale_file != null, "se puede crear un fixture para probar escalas GLB inválidas")
    if invalid_scale_file != null:
        invalid_scale_file.store_string("map InvalidModelScale\nmodel assets/third_party/shooter-asset-library/q-downtown-building-small-1.glb pos 0 0 0 scale 0 1 1\n")
        invalid_scale_file.close()
        var invalid_scale_builder := MapBuilderScript.new()
        var invalid_scale_info: Dictionary = invalid_scale_builder.build(invalid_scale_path)
        check(invalid_scale_info.get("diagnostics", []).size() == 1 and invalid_scale_builder.find_children("ModelBounds", "CollisionShape3D", true, false).is_empty(), "el parser rechaza una escala no positiva antes de crear colisión")
        invalid_scale_builder.free()
        DirAccess.remove_absolute(invalid_scale_path)

    await physics_frame
    var ray := PhysicsRayQueryParameters3D.create(Vector3(-32.0, 10.0, -45.0), Vector3(-32.0, 10.0, -15.0), 1)
    var ray_hit: Dictionary = builder.get_world_3d().direct_space_state.intersect_ray(ray)
    check(not ray_hit.is_empty() and ray_hit.get("collider") is StaticBody3D, "el volumen del edificio bloquea físicamente el paso")

    var frames := 0
    while builder.navigation_status in ["pendiente", "parseando", "horneando"] and frames < 600:
        await process_frame
        frames += 1
    check(builder.navigation_status == "lista", "el navmesh urbano se hornea con los colliders de los modelos")
    if builder.navigation_region != null and builder.navigation_region.enabled:
        var nav_map: RID = builder.navigation_region.get_navigation_map()
        var route := PackedVector3Array()
        for _attempt in range(30):
            await physics_frame
            route = NavigationServer3D.map_get_path(nav_map, Vector3(-48.0, 0.05, -30.0), Vector3(-16.0, 0.05, -30.0), false, 1)
            if route.size() > 2:
                break
        check(route.size() > 2, "la navegación rodea el volumen del edificio noroeste")
    builder.queue_free()
    await process_frame

func test_training_range() -> void:
    var builder := MapBuilderScript.new()
    root.add_child(builder)
    var info: Dictionary = builder.build("res://maps/range.map")
    check(str(info.get("name", "")) == "Campo de tiro", "el mapa de práctica declara su nombre")
    check(str(info.get("meta", {}).get("modes", "")).to_upper() == "PRACTICE", "el mapa de práctica declara su modo")
    var targets: Array[Node] = []
    for node in builder.find_children("*", "StaticBody3D", true, false):
        if node.has_method("take_damage") and node.has_method("configure"):
            targets.append(node)
    check(targets.size() == 5, "el campo de tiro construye cinco dianas reactivas")
    if not targets.is_empty():
        var target: Node = targets[0]
        check(bool(target.call("take_damage", 125.0, "A", "Tester", Vector3.ZERO, Vector3.ZERO)), "la diana acepta daño del arma")
        check(is_equal_approx(float(target.get("health")), 375.0), "la diana actualiza su salud")
        target.call("take_damage", 1000.0, "A", "Tester", Vector3.ZERO, Vector3.ZERO)
        check(not target.visible, "la diana se oculta al agotarse su salud")
        target.call("_reset_target")
        check(target.visible and is_equal_approx(float(target.get("health")), 500.0), "la diana restaura salud al reponerse")
    builder.free()

func test_postprocess_clamps() -> void:
    var path := "user://knaw_postprocess_test_%d.map" % OS.get_process_id()
    var file := FileAccess.open(path, FileAccess.WRITE)
    check(file != null, "se puede crear fixture temporal de postprocesado")
    if file == null:
        return
    file.store_string("map PostprocessTest\npostprocess exposure 99 glow 0 glow_intensity -3 glow_strength 3 glow_bloom 5\n")
    file.close()
    var builder := MapBuilderScript.new()
    var info: Dictionary = builder.build(path)
    var environment: Dictionary = info.get("environment", {})
    check(is_equal_approx(float(environment.get("tonemap_exposure", 0.0)), 4.0), "exposición se limita al máximo definido")
    check(not bool(environment.get("glow_enabled", true)), "postprocess permite desactivar glow")
    check(is_equal_approx(float(environment.get("glow_intensity", -1.0)), 0.0), "intensidad glow se limita al mínimo")
    check(is_equal_approx(float(environment.get("glow_strength", -1.0)), 2.0), "fuerza glow se limita al máximo")
    check(is_equal_approx(float(environment.get("glow_bloom", -1.0)), 1.0), "bloom se limita a uno")
    var main := MainScript.new()
    var environment_parent := Node3D.new()
    main.build_environment(environment_parent, environment)
    var world_environments := environment_parent.find_children("*", "WorldEnvironment", true, false)
    check(world_environments.size() == 1, "el mapa crea su WorldEnvironment")
    if not world_environments.is_empty():
        var applied: Environment = (world_environments[0] as WorldEnvironment).environment
        check(is_equal_approx(applied.tonemap_exposure, 4.0) and not applied.glow_enabled and is_equal_approx(applied.glow_bloom, 1.0), "exposición y glow del mapa se aplican al Environment")
    environment_parent.free()
    main.free()
    builder.free()
    DirAccess.remove_absolute(path)

func test_gmdl_complexity_warning() -> void:
    var path := "user://knaw_complexity_test_%d.gmdl" % OS.get_process_id()
    var file := FileAccess.open(path, FileAccess.WRITE)
    check(file != null, "se puede crear fixture temporal GMDL")
    if file == null:
        return
    file.store_string("weapon ComplexityTest\nmaterial body color 0.2 0.2 0.2\n")
    for _index in range(501):
        file.store_string("part box body pos 0 0 0 size 0.01 0.01 0.01\n")
    file.close()
    var holder := Node3D.new()
    var data: Dictionary = Gmdl.load_weapon(path, holder)
    var warning_found := false
    for issue in data.get("diagnostics", []):
        if str(issue.get("severity", "")) == "warning" and str(issue.get("message", "")).contains("umbral recomendado de 500"):
            warning_found = int(issue.get("line", -1)) == 0
    check(int(data.get("part_count", 0)) == 501, "el parser cuenta las piezas GMDL")
    check(warning_found, "el parser diagnostica armas con más de 500 piezas")
    holder.free()
    DirAccess.remove_absolute(path)

func test_breakable_damage_arguments() -> void:
    var target := StaticBody3D.new()
    target.set_script(BreakableScript)
    check(bool(target.call("take_damage", 15.0, "A", "Tester", Vector3.ZERO, Vector3.FORWARD)), "rompible acepta los cinco argumentos de daño del arma")
    check(is_equal_approx(float(target.get("health")), 25.0), "rompible resta el daño recibido")
    target.free()

func test_damage_comparison_curve() -> void:
    var chart = ComparisonChartScript.new()
    var data := {"damage": 40.0, "damage_min": 10.0, "falloff_start": 20.0, "falloff_end": 80.0}
    check(is_equal_approx(chart.damage_at(data, 10.0), 40.0), "gráfica conserva daño antes del inicio de falloff")
    check(is_equal_approx(chart.damage_at(data, 50.0), 25.0), "gráfica interpola daño entre distancias")
    check(is_equal_approx(chart.damage_at(data, 90.0), 10.0), "gráfica conserva daño mínimo tras falloff")
    chart.free()

func test_bot_objective_targeting() -> void:
    var bot := CharacterBody3D.new()
    bot.set_script(BotScript)
    bot.set("team", "A")
    bot.position = Vector3.ZERO
    var friendly := Area3D.new()
    friendly.set_script(ObjectiveScript)
    friendly.set("owner_team", "A")
    friendly.position = Vector3(2.0, 0.0, 0.0)
    var neutral := Area3D.new()
    neutral.set_script(ObjectiveScript)
    neutral.set("owner_team", "")
    neutral.position = Vector3(5.0, 0.0, 0.0)
    var enemy := Area3D.new()
    enemy.set_script(ObjectiveScript)
    enemy.set("owner_team", "B")
    enemy.position = Vector3(8.0, 0.0, 0.0)
    root.add_child(friendly)
    root.add_child(neutral)
    root.add_child(enemy)
    bot.set("objectives", [friendly, neutral, enemy])
    check(bot.call("choose_objective") == neutral, "el bot elige el objetivo neutral más cercano y omite el propio")
    neutral.set("owner_team", "A")
    check(bot.call("choose_objective") == enemy, "el bot prioriza objetivos controlados por el equipo contrario")
    enemy.set("owner_team", "A")
    check(bot.call("choose_objective") == null, "el bot no busca capturar un objetivo propio")
    bot.free()
    friendly.free()
    neutral.free()
    enemy.free()

func test_navigation_graph() -> void:
    var builder := MapBuilderScript.new()
    var info: Dictionary = builder.build("res://tests/fixtures/navigation_graph.map")
    var waypoints: Array = info.get("waypoints", [])
    var links: Array = info.get("navigation_links", [])
    check(waypoints.size() == 4, "el mapa de prueba carga todos los waypoints con ID")
    check(links.size() == 1 and int(links[0].get("from", -1)) == 2 and int(links[0].get("to", -1)) == 3 and bool(links[0].get("jump", false)), "navlink resuelve IDs y conserva el salto explícito")
    var bot := CharacterBody3D.new()
    bot.set_script(BotScript)
    bot.set("waypoints", waypoints)
    bot.set("navigation_links", links)
    var shared_edge_cache: Dictionary = {}
    bot.set("waypoint_edge_cache", shared_edge_cache)
    var route: Array = bot.call("find_waypoint_route", Vector3.ZERO, Vector3(40.0, 4.0, 0.0))
    check(route.size() == 3, "Dijkstra encuentra la ruta de varios tramos por waypoints")
    if route.size() == 3:
        check((route[0]["position"] as Vector3).is_equal_approx(Vector3(10.0, 0.0, 0.0)) and (route[1]["position"] as Vector3).is_equal_approx(Vector3(20.0, 0.0, 0.0)), "la ruta sigue las conexiones visibles de menor coste")
        check(bool(route[2].get("jump", false)) and (route[2]["position"] as Vector3).is_equal_approx(Vector3(40.0, 4.0, 0.0)), "el salto explícito queda asociado al tramo correcto")
    var reverse_route: Array = bot.call("find_waypoint_route", Vector3(40.0, 4.0, 0.0), Vector3.ZERO)
    check(reverse_route.size() == 3 and (reverse_route[2]["position"] as Vector3).is_equal_approx(Vector3.ZERO), "navlink permite recorrer el enlace también en sentido inverso")
    var cached_node_count := shared_edge_cache.size()
    var second_bot := CharacterBody3D.new()
    second_bot.set_script(BotScript)
    second_bot.set("waypoints", waypoints)
    second_bot.set("navigation_links", links)
    second_bot.set("waypoint_edge_cache", shared_edge_cache)
    var shared_route: Array = second_bot.call("find_waypoint_route", Vector3.ZERO, Vector3(40.0, 4.0, 0.0))
    check(shared_route.size() == 3 and shared_edge_cache.size() == cached_node_count, "bots de la misma partida reutilizan las aristas cacheadas")
    second_bot.free()
    bot.free()
    builder.free()

func test_runtime_navmesh() -> void:
    var path := "user://knaw_navmesh_test_%d.map" % OS.get_process_id()
    var file := FileAccess.open(path, FileAccess.WRITE)
    check(file != null, "se puede crear un mapa temporal para el bake de navmesh")
    if file == null:
        return
    file.store_string("map NavmeshTest\ncolor floor 0.35 0.38 0.42\nbox floor pos 0 -0.1 0 size 16 0.2 16\ncolor wall 0.18 0.20 0.24\nbox wall pos 0 1.4 0 size 1 2.8 8\n")
    file.close()
    var builder := MapBuilderScript.new()
    root.add_child(builder)
    builder.build(path)
    var frames := 0
    while str(builder.get("navigation_status")) in ["pendiente", "parseando", "horneando"] and frames < 600:
        await process_frame
        frames += 1
    check(str(builder.get("navigation_status")) == "lista", "el bake runtime produce un navmesh con polígonos navegables")
    var region: NavigationRegion3D = builder.get("navigation_region")
    check(region != null and region.enabled and int(builder.get("navigation_polygon_count")) > 0, "el navmesh horneado se asigna a una NavigationRegion3D activa")
    if region != null and region.enabled:
        var nav_map: RID = region.get_navigation_map()
        var region_rid: RID = region.get_rid()
        var map_synced := await _wait_for_navigation_sync(nav_map, region_rid)
        check(map_synced, "el mapa de navegación incorpora la región horneada antes de consultarlo")
        var route := PackedVector3Array()
        if map_synced:
            for _attempt in range(30):
                await physics_frame
                route = NavigationServer3D.map_get_path(nav_map, Vector3(-5.0, 0.05, 0.0), Vector3(5.0, 0.05, 0.0), false, 1)
                if route.size() > 2:
                    break
        check(route.size() > 2, "el servidor devuelve una ruta que rodea la pared del mapa")
        var bot := CharacterBody3D.new()
        bot.set_script(BotScript)
        bot.position = Vector3(-5.0, 0.3, 0.0)
        root.add_child(bot)
        await physics_frame
        var agent_map: RID = bot.navigation_agent.get_navigation_map()
        var agent_synced := agent_map.is_valid() and agent_map == nav_map and NavigationServer3D.map_get_regions(agent_map).has(region_rid)
        check(agent_synced, "NavigationAgent3D queda sincronizado con el mapa antes de pedir su ruta")
        var bot_target := Vector3(5.0, 0.3, 0.0)
        var agent_path := PackedVector3Array()
        if agent_synced:
            for _attempt in range(30):
                await physics_frame
                bot_target = bot.call("route_move_target", Vector3(5.0, 0.3, 0.0), 1.0 / 60.0)
                agent_path = bot.navigation_agent.get_current_navigation_path()
                if agent_path.size() > 2:
                    break
        check(agent_path.size() > 2, "el bot obtiene la ruta de superficie con NavigationAgent3D")
        check(bot_target.distance_to(Vector3(5.0, 0.3, 0.0)) > 1.0, "el bot recibe el siguiente punto de la ruta y no cruza la pared en línea recta")
        bot.queue_free()
    builder.queue_free()
    await process_frame
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(path)

func _wait_for_navigation_sync(nav_map: RID, expected_region: RID) -> bool:
    if not nav_map.is_valid():
        return false
    var first_region_iteration := -1
    for _frame in range(600):
        await physics_frame
        var iteration_id := NavigationServer3D.map_get_iteration_id(nav_map)
        if iteration_id <= 0:
            continue
        var regions := NavigationServer3D.map_get_regions(nav_map)
        if not regions.has(expected_region):
            continue
        if first_region_iteration < 0:
            first_region_iteration = iteration_id
            continue
        if iteration_id > first_region_iteration:
            await physics_frame
            return NavigationServer3D.map_get_regions(nav_map).has(expected_region)
    return false

func check_weapon(path: String) -> void:
    var holder := Node3D.new()
    var data: Dictionary = Gmdl.load_weapon(path, holder)
    check(not data.get("diagnostics", []).any(func(issue: Dictionary) -> bool: return issue.get("severity") == "error"), "%s no tiene errores del parser" % path)
    holder.free()

func test_menu_discovers_weapons() -> void:
    var menu: CanvasLayer = MenuScript.new()
    root.add_child(menu)
    var ak12_found := false
    var m14_found := false
    for index in range(menu.weapon_list.item_count):
        var path := str(menu.weapon_list.get_item_metadata(index))
        if path.ends_with("/ak12.gmdl"):
            ak12_found = true
        if path.ends_with("/m14_ebr.gmdl"):
            m14_found = true
    check(ak12_found, "el menú descubre AK-12 en weapons/")
    check(m14_found, "el menú descubre M14 EBR en weapons/")
    check(menu.compare_button != null and menu.compare_button.text.contains("FALLOFF"), "el menú ofrece la comparativa gráfica de armas")
    var preview: SubViewportContainer = menu.weapon_preview
    check(preview != null and str(preview.get("current_model_filename")) == "Rifle_Assault_East.glb", "el arma seleccionada muestra el proxy GLB de su familia en el preview")
    check(preview != null and str(menu.weapon_list.get_item_metadata(menu.weapon_list.get_selected_items()[0])).ends_with("/ak12.gmdl"), "el preview no sustituye ni convierte el recurso GMDL de estadísticas")
    var mp5_index := -1
    var awp_index := -1
    for index in range(menu.weapon_list.item_count):
        var weapon_path := str(menu.weapon_list.get_item_metadata(index))
        if weapon_path.ends_with("/mp5.gmdl"):
            mp5_index = index
        elif weapon_path.ends_with("#AWP"):
            awp_index = index
    if mp5_index >= 0:
        menu.weapon_list.select(mp5_index)
        menu.call("update_weapon_preview")
    check(mp5_index >= 0 and str(preview.get("current_model_filename")) == "SMG_Full_East.glb", "cambiar a MP5 actualiza el preview al proxy de subfusil")
    var collection_path := str(menu.weapon_list.get_item_metadata(awp_index)) if awp_index >= 0 else ""
    var collection_preview := bool(preview.call("set_weapon_path", collection_path))
    check(awp_index >= 0 and collection_preview and str(preview.get("current_weapon_key")) == "awp.gmdl" and str(preview.get("current_model_filename")) == "Sniper_Rifle_East.glb", "el preview resuelve armas bloqueadas de una colección GMC sin alterar el bloqueo")
    check(not bool(preview.call("set_weapon_path", "res://weapons/unmapped_preview.gmdl")) and preview.get("active_station") == null, "un arma sin mapping oculta el proxy anterior de forma segura")
    menu.select_item_by_path(menu.weapon_list, "res://weapons/ak12.gmdl")
    menu.call("update_weapon_preview")
    var urban_map_found := false
    for index in range(menu.map_list.item_count):
        if str(menu.map_list.get_item_metadata(index)).ends_with("/distrito_rojo.map"):
            urban_map_found = true
    check(urban_map_found, "el menú descubre el mapa Distrito Rojo")
    var duplicate_counts: Dictionary = menu.call("count_duplicate_names", ["Arena", "arena", "Rifle"])
    check(int(duplicate_counts.get("arena", 0)) == 2 and int(duplicate_counts.get("rifle", 0)) == 1, "registro global cuenta nombres sin distinguir mayúsculas")
    var map_duplicate: int = menu.map_list.add_item("Probe")
    var weapon_duplicate: int = menu.weapon_list.add_item("probe")
    menu.map_list.set_item_metadata(map_duplicate, "res://tests/probe.map")
    menu.weapon_list.set_item_metadata(weapon_duplicate, "res://tests/probe.gmdl")
    var optic_option: OptionButton = menu.attachment_options["optic"]
    optic_option.add_item("PROBE")
    var attachment_duplicate: int = optic_option.item_count - 1
    optic_option.set_item_metadata(attachment_duplicate, "res://tests/probe.gmat")
    menu.call("mark_global_duplicate_names")
    check(menu.map_list.get_item_text(map_duplicate).contains("NOMBRE DUPLICADO") and menu.weapon_list.get_item_text(weapon_duplicate).contains("NOMBRE DUPLICADO") and optic_option.get_item_text(attachment_duplicate).contains("NOMBRE DUPLICADO"), "registro unificado marca duplicados entre mapas, armas y accesorios")
    menu.call("_show_weapon_comparison")
    var comparison_window: Window
    for child in menu.get_children():
        if child is Window:
            var candidate := child as Window
            if candidate.title.begins_with("Comparativa de armas"):
                comparison_window = candidate
                break
    check(comparison_window != null, "el comparador construye y abre su ventana")
    var chart_found := false
    if comparison_window != null:
        for node in comparison_window.find_children("*", "Control", true, false):
            if node.get_script() == ComparisonChartScript:
                var chart_series: Array = node.get("series")
                chart_found = chart_series.size() == 2
                break
    check(chart_found, "la gráfica del modal recibe las dos series de armas")
    var range_index := -1
    var arena_index := -1
    for index in range(menu.map_list.item_count):
        var path := str(menu.map_list.get_item_metadata(index))
        if path.ends_with("/range.map"):
            range_index = index
        elif path.ends_with("/arena.map"):
            arena_index = index
    if range_index >= 0:
        menu.map_list.select(range_index)
        menu.update_meta_label()
        check(int(menu.bots_slider.value) == 0 and not menu.bots_slider.editable, "el mapa de práctica desactiva los bots")
    if arena_index >= 0:
        menu.map_list.select(arena_index)
        menu.update_meta_label()
        check(menu.bots_slider.editable, "los mapas normales permiten elegir bots")
    menu.free()

func test_menu_layout_and_start() -> void:
    var original_size: Vector2i = root.size
    root.size = Vector2i(1920, 943)
    var main: Node3D = MainScript.new()
    root.add_child(main)
    await process_frame
    await process_frame
    var menu: CanvasLayer = main.get("menu") as CanvasLayer
    check(menu != null, "la pantalla principal construye el menú a 1920×943")
    if menu == null:
        main.queue_free()
        root.size = original_size
        await process_frame
        return
    var scroll := menu.find_child("OptionsScroll", true, false) as ScrollContainer
    check(scroll != null, "las opciones quedan dentro de un contenedor desplazable")
    if scroll != null:
        check(scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "el menú evita desplazamiento horizontal")
    var play_button: Button = menu.get("play_button") as Button
    var visible_rect: Rect2 = menu.get_viewport().get_visible_rect()
    var button_rect: Rect2 = play_button.get_global_rect()
    check(button_rect.position.y >= visible_rect.position.y and button_rect.position.y + button_rect.size.y <= visible_rect.position.y + visible_rect.size.y, "el botón Iniciar partida permanece visible en 1920×943")
    var input_scale := Vector2(float(root.size.x) / visible_rect.size.x, float(root.size.y) / visible_rect.size.y)
    var input_position := button_rect.get_center() * input_scale

    var profile_path := "user://knaw_ui_viewport_test_%d.json" % OS.get_process_id()
    if FileAccess.file_exists(profile_path):
        DirAccess.remove_absolute(profile_path)
    main.profile_store = ProfileStoreScript.new(profile_path)
    main.profile_store.load_profile()
    menu.set("profile_store", main.profile_store)
    menu.get("bots_slider").value = 0
    var range_index := -1
    for index in range(menu.get("map_list").item_count):
        if str(menu.get("map_list").get_item_metadata(index)).ends_with("/range.map"):
            range_index = index
            break
    check(range_index >= 0, "el menú ofrece el mapa Campo de tiro para una comprobación rápida")
    if range_index >= 0:
        menu.get("map_list").select(range_index)
        menu.call("update_meta_label")
    var emitted: Array = []
    menu.start_game.connect(func(map_path: String, weapon_path: String, team: String, bot_count: int, difficulty: int, attachments: Array, loadout: Dictionary, game_mode: String) -> void:
        emitted.append(map_path)
    )
    var mouse_down := InputEventMouseButton.new()
    mouse_down.button_index = MOUSE_BUTTON_LEFT
    mouse_down.pressed = true
    mouse_down.position = input_position
    mouse_down.global_position = input_position
    root.push_input(mouse_down)
    var mouse_up := mouse_down.duplicate() as InputEventMouseButton
    mouse_up.pressed = false
    root.push_input(mouse_up)
    await process_frame
    check(not emitted.is_empty(), "hacer clic en el botón visible emite la orden de inicio")
    check(main.world_root != null and main.player != null and main.active_map_path == "res://maps/range.map", "la interfaz inicia la partida seleccionada")
    main.queue_free()
    await process_frame
    root.size = original_size
    if FileAccess.file_exists(profile_path):
        DirAccess.remove_absolute(profile_path)

func option_index_for_metadata(option: OptionButton, expected: String) -> int:
    for index in range(option.item_count):
        if str(option.get_item_metadata(index)) == expected:
            return index
    return -1

func test_loadout_menu() -> void:
    var path := "user://knaw_loadout_menu_test_%d.json" % OS.get_process_id()
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(path)
    var menu := MenuScript.new()
    menu.profile_store = ProfileStoreScript.new(path)
    root.add_child(menu)
    var m14_index := -1
    for index in range(menu.weapon_list.item_count):
        if str(menu.weapon_list.get_item_metadata(index)).ends_with("/m14_ebr.gmdl"):
            m14_index = index
            break
    var secondary := menu.loadout_selectors["secondary"] as OptionButton
    var skin := menu.loadout_selectors["skin"] as OptionButton
    var m14_secondary_index := option_index_for_metadata(secondary, "m14_ebr")
    var olive_index := option_index_for_metadata(skin, "olive")
    check(m14_index >= 0 and menu.weapon_list.is_item_disabled(m14_index), "el menú bloquea M14 EBR antes del nivel requerido")
    check(m14_secondary_index >= 0 and secondary.is_item_disabled(m14_secondary_index), "la secundaria respeta el desbloqueo por nivel")
    check(olive_index >= 0 and skin.is_item_disabled(olive_index), "el menú bloquea skins no desbloqueadas")
    menu.profile_store.add_xp(100)
    menu.profile_store.save_profile()
    menu.free()

    var unlocked_menu := MenuScript.new()
    unlocked_menu.profile_store = ProfileStoreScript.new(path)
    root.add_child(unlocked_menu)
    var unlocked_m14 := -1
    for index in range(unlocked_menu.weapon_list.item_count):
        if str(unlocked_menu.weapon_list.get_item_metadata(index)).ends_with("/m14_ebr.gmdl"):
            unlocked_m14 = index
            break
    var unlocked_secondary := unlocked_menu.loadout_selectors["secondary"] as OptionButton
    var unlocked_skin := unlocked_menu.loadout_selectors["skin"] as OptionButton
    var unlocked_m14_secondary := option_index_for_metadata(unlocked_secondary, "m14_ebr")
    var unlocked_olive := option_index_for_metadata(unlocked_skin, "olive")
    check(unlocked_m14 >= 0 and not unlocked_menu.weapon_list.is_item_disabled(unlocked_m14), "el nivel 2 habilita M14 EBR en el selector principal")
    check(unlocked_m14_secondary >= 0 and not unlocked_secondary.is_item_disabled(unlocked_m14_secondary), "el nivel habilita la M14 como secundaria")
    check(unlocked_olive >= 0 and not unlocked_skin.is_item_disabled(unlocked_olive), "el nivel 2 habilita la skin Oliva")

    var primary_selected := unlocked_menu.select_item_by_path(unlocked_menu.weapon_list, "res://weapons/ak12.gmdl")
    if unlocked_menu.map_list.item_count > 0:
        unlocked_menu.map_list.select(0)
    var secondary_index := option_index_for_metadata(unlocked_secondary, "mp5")
    var melee_index := option_index_for_metadata(unlocked_menu.loadout_selectors["melee"], "heavy_knife")
    var grenade_index := option_index_for_metadata(unlocked_menu.loadout_selectors["grenades"], "heavy_frag")
    unlocked_secondary.select(secondary_index)
    (unlocked_menu.loadout_selectors["melee"] as OptionButton).select(melee_index)
    (unlocked_menu.loadout_selectors["grenades"] as OptionButton).select(grenade_index)
    unlocked_skin.select(unlocked_olive)
    unlocked_menu.game_mode_option.select(1)
    var emitted: Array = []
    unlocked_menu.start_game.connect(func(map_path: String, weapon_path: String, team: String, bot_count: int, difficulty: int, attachments: Array, loadout: Dictionary, game_mode: String) -> void:
        emitted.append_array([map_path, weapon_path, team, bot_count, difficulty, attachments, loadout, game_mode])
    )
    unlocked_menu._on_play()
    check(primary_selected and not emitted.is_empty() and emitted.size() == 8, "el menú emite el payload de loadout al iniciar partida")
    var payload: Dictionary = emitted[6] if emitted.size() == 8 else {}
    check(str(payload.get("secondary", "")) == "mp5" and str(payload.get("secondary_path", "")) == "res://weapons/mp5.gmdl", "el payload contiene la secundaria seleccionada y su ruta")
    check(str(payload.get("melee", "")) == "heavy_knife" and str(payload.get("grenades", "")) == "heavy_frag" and str(payload.get("skin", "")) == "olive", "el payload contiene melee, granada y skin seleccionados")
    check(str(emitted[7]) == "gun_game" and unlocked_menu.profile_store.get_selected_loadout()["skin"] == "olive", "el modo Gun Game y la clase quedan seleccionados y persistidos")
    unlocked_menu.free()
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(path)

func find_first_override_material(root_node: Node) -> StandardMaterial3D:
    var candidates: Array[Node] = [root_node]
    candidates.append_array(root_node.find_children("*", "MeshInstance3D", true, false))
    for candidate in candidates:
        var mesh_instance := candidate as MeshInstance3D
        if mesh_instance == null:
            continue
        var material := mesh_instance.material_override as StandardMaterial3D
        if material != null:
            return material
    return null

func test_map_diagnostics_and_includes() -> void:
    var builder := MapBuilderScript.new()
    var info: Dictionary = builder.build("res://tests/fixtures/parent.map")
    var diagnostics: Array = info.get("diagnostics", [])
    var unknown_found := false
    var material_found := false
    var include_path_ok := false
    var global_map_path_ok := false
    for issue in diagnostics:
        if str(issue.get("message", "")).contains("unknown_command"):
            unknown_found = true
            include_path_ok = str(issue.get("path", "")).ends_with("included.map") and int(issue.get("line", 0)) == 4
        if str(issue.get("message", "")).contains("missing"):
            material_found = true
        if str(issue.get("message", "")).contains("supera el límite configurado"):
            global_map_path_ok = str(issue.get("path", "")).ends_with("parent.map") and int(issue.get("line", -1)) == 0
    check(unknown_found, "mapa inválido conserva diagnóstico")
    check(material_found, "material inexistente genera diagnóstico")
    check(include_path_ok, "diagnóstico de include apunta al archivo y línea originales")
    check(global_map_path_ok, "aviso de complejidad global apunta al mapa raíz")
    check(int(info.get("geometry_count", 0)) >= 2, "complexity cuenta instancias generadas")
    builder.free()

func test_static_batching() -> void:
    var path := "user://knaw_static_batch_test_%d.map" % OS.get_process_id()
    var file := FileAccess.open(path, FileAccess.WRITE)
    check(file != null, "se puede crear un fixture temporal de batching estático")
    if file == null:
        return
    file.store_string("map StaticBatchTest\ncolor solid 0.25 0.35 0.45\nbox solid pos 0 0 0 size 2 1 2\nbox solid pos 4 0 0 size 2 1 2\nbox solid pos 8 0 0 size 3 1 2 uv 2\nbox solid pos 12 0 0 size 3 1 2 uv 3\nbox solid pos 16 0 0 size 2 1 2 name protected\ncolor glow 1 0.6 0.1 glow 1 glow_range 3\nbox glow pos 20 0 0 size 2 1 2\ncolor glass 0.2 0.6 0.8 alpha 0.5\nbox glass pos 22 0 0 size 2 1 2\ncylinder solid pos 25 0 0 radius 1 height 2\ncylinder solid pos 29 0 0 radius 1 height 2\nsphere solid pos 33 0 0 radius 1\nsphere solid pos 37 0 0 radius 1\ncone solid pos 41 0 0 radius 1 height 2\ncone solid pos 45 0 0 radius 1 height 2\nstairs solid pos 32 5 10 size 3 3 6 steps 3 rot 0 45 0\n")
    file.close()
    var builder := MapBuilderScript.new()
    root.add_child(builder)
    var info: Dictionary = builder.build(path)
    var box_mesh_at_zero: Mesh
    var box_mesh_at_four: Mesh
    var box_mesh_uv_two: Mesh
    var box_mesh_uv_three: Mesh
    for candidate in builder.static_batch_candidates:
        var candidate_transform: Transform3D = candidate["transform"]
        var candidate_mesh: Mesh = candidate["mesh"]
        var candidate_origin: Vector3 = candidate_transform.origin
        if candidate_origin.distance_to(Vector3(0.0, 0.0, 0.0)) < 0.01:
            box_mesh_at_zero = candidate_mesh
        elif candidate_origin.distance_to(Vector3(4.0, 0.0, 0.0)) < 0.01:
            box_mesh_at_four = candidate_mesh
        elif candidate_origin.distance_to(Vector3(8.0, 0.0, 0.0)) < 0.01:
            box_mesh_uv_two = candidate_mesh
        elif candidate_origin.distance_to(Vector3(12.0, 0.0, 0.0)) < 0.01:
            box_mesh_uv_three = candidate_mesh
    check(box_mesh_at_zero != null and box_mesh_at_zero == box_mesh_at_four, "cajas de igual tamaño y UV comparten una malla generada")
    check(box_mesh_uv_two != null and box_mesh_uv_three != null and box_mesh_uv_two != box_mesh_uv_three, "cajas con UV distintos mantienen mallas separadas")
    check(int(info.get("static_instanced_sources", 0)) == 8, "cajas, cilindros, esferas y conos idénticos se instancian en MultiMesh")
    check(int(info.get("static_merged_batches", 0)) == 2 and int(info.get("static_batch_sources", 0)) == 13, "cajas y peldaños se fusionan conservando dos zonas")
    check(int(info.get("static_batch_count", 0)) == 6, "se crean cuatro MultiMesh y dos fusiones")
    var multimeshes := builder.find_children("*", "MultiMeshInstance3D", true, false)
    check(multimeshes.size() == 4, "cada tipo de primitiva repetida usa su propia instancia MultiMesh")
    var instance_origins: Array[Vector3] = []
    for node in multimeshes:
        var multimesh_instance := node as MultiMeshInstance3D
        check(multimesh_instance.multimesh.instance_count == 2, "cada MultiMesh conserva la cantidad de instancias")
        if DisplayServer.get_name() != "headless":
            for index in range(multimesh_instance.multimesh.instance_count):
                instance_origins.append(multimesh_instance.multimesh.get_instance_transform(index).origin)
    if DisplayServer.get_name() != "headless":
        for expected_x in [0.0, 4.0, 25.0, 29.0, 33.0, 37.0, 41.0, 45.0]:
            var found := false
            for origin in instance_origins:
                if origin.distance_to(Vector3(expected_x, 0.0, 0.0)) < 0.01:
                    found = true
            check(found, "MultiMesh conserva la posición de la fuente en x=%s" % str(expected_x))
    var merged_uv_count := 0
    for visual in builder.find_children("*", "MeshInstance3D", true, false):
        var mesh_instance := visual as MeshInstance3D
        if mesh_instance.name.begins_with("StaticBatch_") and mesh_instance.mesh != null:
            var arrays: Array = mesh_instance.mesh.surface_get_arrays(0)
            merged_uv_count = maxi(merged_uv_count, (arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array).size())
    check(merged_uv_count >= 48, "las mallas fusionadas conservan UV por cara de las piezas")
    check(builder.find_children("*", "CollisionShape3D", true, false).size() == 16, "el batching visual conserva las colisiones de primitivas y peldaños")
    var sqrt_two := sqrt(2.0)
    var expected_stair_origins := [
        Vector3(32.0 + sqrt_two, 4.0, 10.0 + sqrt_two),
        Vector3(32.0, 4.5, 10.0),
        Vector3(32.0 - sqrt_two, 5.0, 10.0 - sqrt_two),
    ]
    for expected_origin in expected_stair_origins:
        var found := false
        for candidate in builder.static_batch_candidates:
            var candidate_transform: Transform3D = candidate["transform"]
            if candidate_transform.origin.distance_to(expected_origin) < 0.02:
                found = true
        check(found, "batching de escaleras conserva posición y rotación heredadas")
    var protected: Node3D = builder.named_objects.get("protected") as Node3D
    var protected_meshes := protected.find_children("*", "MeshInstance3D", true, false) if protected != null else []
    check(not protected_meshes.is_empty() and (protected_meshes[0] as MeshInstance3D).visible, "los objetos con nombre quedan fuera del batching")
    var glowing_visible := false
    var transparent_visible := false
    for visual in builder.find_children("*", "MeshInstance3D", true, false):
        var mesh_instance := visual as MeshInstance3D
        var material := mesh_instance.material_override as StandardMaterial3D
        if material != null and material.emission_enabled and mesh_instance.visible:
            glowing_visible = true
        if material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and mesh_instance.visible:
            transparent_visible = true
    check(glowing_visible, "la geometría con glow queda fuera del batching")
    check(transparent_visible, "la geometría transparente queda fuera del batching")
    builder.free()
    DirAccess.remove_absolute(path)

func test_attachment_setup() -> void:
    var body := CharacterBody3D.new()
    root.add_child(body)
    var head := Node3D.new()
    body.add_child(head)
    var camera := Camera3D.new()
    head.add_child(camera)
    var weapon: Node3D = WeaponScript.new()
    head.add_child(weapon)
    weapon.setup(camera, body, "res://weapons/coleccion_pf.gmcl#M4A1", "A", ["res://weapons/attachments/extended_mag.gmat", "res://weapons/attachments/grip.gmat", "res://weapons/attachments/red_dot.gmat"])
    check(weapon.mag_size == 42, "accesorio de cargador aplica capacidad")
    check(weapon.applied_slots.has("underbarrel"), "alias grip/underbarrel acepta el accesorio")
    check(weapon.ads_fov < 55.0, "óptica aplica modificación de ADS")
    body.free()

func test_special_attacks() -> void:
    var holder := Node3D.new()
    var data: Dictionary = Gmdl.load_weapon("res://tests/fixtures/special_attacks.gmdl", holder)
    check(int(data["grenade_count"]) == 2, "el parser lee el número de granadas")
    check(is_equal_approx(float(data["grenade_damage"]), 76.0), "el parser lee daño de granada")
    check(is_equal_approx(float(data["melee_range"]), 2.1), "el parser lee alcance melee")
    check(is_equal_approx(float(data["melee_cooldown"]), 0.65), "el parser lee cooldown melee")
    check(int(data["chamber"]) == 1, "el parser lee cartucho en recámara")
    var body := CharacterBody3D.new()
    var head := Node3D.new()
    body.add_child(head)
    var camera := Camera3D.new()
    head.add_child(camera)
    var weapon: Node3D = WeaponScript.new()
    head.add_child(weapon)
    weapon.setup(camera, body, "res://tests/fixtures/special_attacks.gmdl", "A", [])
    check(weapon.ammo == 8 and weapon.total_capacity() == 8, "chamber aumenta una unidad la capacidad efectiva")
    check(weapon.fire_mode_name == "semi", "el modo inicial respeta los modos disponibles")
    weapon.toggle_fire_mode()
    check(weapon.fire_mode_name == "burst", "V puede seleccionar ráfaga")
    weapon.grenade_count = 0
    weapon.refill()
    check(weapon.grenade_count == 2, "respawn repone las granadas configuradas")
    body.free()
    holder.free()

func test_grenade_damage() -> void:
    var owner := CharacterBody3D.new()
    owner.collision_layer = 2
    root.add_child(owner)
    var target := DamageTarget.new()
    target.collision_layer = 4
    var shape := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.35
    shape.shape = sphere
    target.add_child(shape)
    target.position = Vector3(1.0, 0.0, 0.0)
    root.add_child(target)
    var grenade = GrenadeScript.new()
    grenade.setup(owner, "A", "Tester", 4.0, 80.0, 2.0, Vector3.ZERO)
    root.add_child(grenade)
    await physics_frame
    grenade.explode()
    check(target.damage_received > 0.0 and target.damage_received < 80.0, "granada aplica daño radial atenuado al equipo contrario")
    await process_frame
    target.free()
    owner.free()

func test_melee_attack() -> void:
    var body := CharacterBody3D.new()
    body.collision_layer = 2
    root.add_child(body)
    var head := Node3D.new()
    head.position.y = 1.6
    body.add_child(head)
    var camera := Camera3D.new()
    head.add_child(camera)
    var weapon: Node3D = WeaponScript.new()
    head.add_child(weapon)
    weapon.setup(camera, body, "res://tests/fixtures/special_attacks.gmdl", "A", [])
    var target := DamageTarget.new()
    target.collision_layer = 4
    target.position = Vector3(0.0, 1.6, -1.2)
    var shape := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.35
    shape.shape = sphere
    target.add_child(shape)
    root.add_child(target)
    await physics_frame
    check(weapon.melee_attack(), "melee alcanza y daña al objetivo frente al jugador")
    check(is_equal_approx(target.damage_received, 40.0), "melee usa el daño configurado")
    check(not weapon.melee_attack(), "melee respeta su cooldown")
    body.free()
    target.free()
    await process_frame

func test_weapon_fire_rate() -> void:
    var body := FiringWeaponOwner.new()
    root.add_child(body)
    var camera := Camera3D.new()
    body.add_child(camera)
    var weapon: Node3D = WeaponScript.new()
    body.add_child(weapon)
    weapon.setup(camera, body, "res://weapons/mp5.gmdl", "A", [])
    weapon.fire_block_timer = 0.0
    var initial_ammo := int(weapon.ammo)
    for _frame in range(30):
        weapon.update_weapon(1.0 / 60.0, true, false, false, true, 0.0, false, false)
    var shots_fired: int = initial_ammo - int(weapon.ammo)
    check(shots_fired >= 5, "el arma del jugador respeta la cadencia del MP5 automático en medio segundo")
    body.free()
    await process_frame

func test_profile_progression() -> void:
    var path := "user://knaw_progression_test_%d.json" % OS.get_process_id()
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(path)
    var main := MainScript.new()
    main.profile_store = ProfileStoreScript.new(path)
    main.profile_store.load_profile()
    main._on_combatant_died("B", "A", "Jugador", "Vex")
    var profile: Dictionary = main.profile_store.get_profile()
    check(int(profile["kills"]) == 1 and int(profile["xp"]) == 100, "baja del jugador persiste kill y XP")
    check(int(profile["level"]) == 2, "100 XP actualizan el nivel local")
    main._on_combatant_died("A", "B", "Vex", "Jugador")
    check(int(main.profile_store.get_profile()["kills"]) == 1, "muerte del jugador no suma una baja propia")
    main.free()
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(path)

func test_loadout_gameplay() -> void:
    var path := "user://knaw_loadout_gameplay_test_%d.json" % OS.get_process_id()
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(path)
    var profile = ProfileStoreScript.new(path)
    profile.load_profile()
    profile.add_xp(100)
    profile.save_profile()
    var loadout := {
        "primary_path": "res://weapons/ak12.gmdl",
        "secondary_path": "res://weapons/mp5.gmdl",
        "secondary_accessories": [],
        "melee": "heavy_knife",
        "grenades": "heavy_frag",
        "skin": "olive",
    }
    var main := MainScript.new()
    root.add_child(main)
    main.profile_store = profile
    main._on_start_game("res://tests/fixtures/f6_reload.map", "res://weapons/ak12.gmdl", "A", 0, 1, [], loadout, "classic")
    var player = main.player
    check(player.secondary_weapon_path == "res://weapons/mp5.gmdl", "el jugador recibe la secundaria del loadout")
    check(is_equal_approx(player.weapon.melee_damage, 48.0) and is_equal_approx(player.weapon.melee_range, 1.65), "la partida aplica los parámetros de melee elegidos")
    check(is_equal_approx(player.weapon.grenade_damage, 105.0) and is_equal_approx(player.weapon.grenade_radius, 4.2), "la partida aplica los parámetros de granada elegidos")
    var key := InputEventKey.new()
    key.pressed = true
    key.keycode = KEY_2
    player.weapon.ammo = 5
    player._unhandled_input(key)
    check(player.weapon_path == "res://weapons/mp5.gmdl" and player.active_weapon_slot == 2, "la tecla 2 equipa la secundaria")
    player.weapon.ammo = 7
    key.keycode = KEY_1
    player._unhandled_input(key)
    check(player.weapon_path == "res://weapons/ak12.gmdl" and player.weapon.ammo == 5, "la tecla 1 vuelve a la primaria y conserva su munición")
    key.keycode = KEY_2
    player._unhandled_input(key)
    check(player.weapon_path == "res://weapons/mp5.gmdl" and player.weapon.ammo == 7, "la secundaria conserva su munición al alternar")

    var source_holder := Node3D.new()
    var source_data: Dictionary = Gmdl.load_weapon("res://weapons/ak12.gmdl", source_holder)
    var source_root := source_data.get("root") as Node3D
    var original_material := find_first_override_material(source_root)
    var original_color := original_material.albedo_color if original_material != null else Color.TRANSPARENT
    var tint: Color = LoadoutCatalog.skin_definition("olive").get("tint", Color.WHITE)
    var skin_probe := WeaponScript.new()
    skin_probe.model_root = source_root
    skin_probe.apply_skin_tint(tint)
    var cloned_material := find_first_override_material(source_root)
    check(original_material != null and cloned_material != null and cloned_material != original_material and original_material.albedo_color.is_equal_approx(original_color) and cloned_material.albedo_color.is_equal_approx(original_color * tint), "la skin duplica el material local y no altera el material fuente")
    source_holder.free()
    skin_probe.free()
    main.free()
    await process_frame

    var game_main := MainScript.new()
    root.add_child(game_main)
    game_main.profile_store = ProfileStoreScript.new(path)
    game_main.profile_store.load_profile()
    game_main._on_start_game("res://tests/fixtures/f6_reload.map", "res://weapons/ak12.gmdl", "A", 0, 1, [], loadout, "gun_game")
    check(game_main.player.gun_game_mode and game_main.active_game_mode == "gun_game", "el modo Gun Game se activa en jugador y partida")
    game_main._on_combatant_died("B", "A", "Jugador", "Vex")
    check(game_main.gun_game_index == 1 and game_main.player.weapon_path == str(LoadoutCatalog.WEAPONS[1]["path"]), "una baja avanza al arma siguiente de Gun Game")
    for expected_index in range(2, game_main.gun_game_order.size()):
        game_main._on_combatant_died("B", "A", "Jugador", "Vex")
        check(game_main.gun_game_index == expected_index and game_main.player.weapon_path == str(LoadoutCatalog.WEAPONS[expected_index]["path"]), "Gun Game equipa secuencialmente el arma %d" % (expected_index + 1))
    var final_weapon_path: String = game_main.player.weapon_path
    game_main._on_combatant_died("B", "A", "Jugador", "Vex")
    check(game_main.gun_game_finished and game_main.player.weapon_path == final_weapon_path, "la última baja completa Gun Game sin salir de la última arma")
    game_main._on_combatant_died("B", "A", "Jugador", "Vex")
    check(game_main.player.weapon_path == final_weapon_path, "las bajas posteriores no desbordan la secuencia Gun Game")
    key.keycode = KEY_2
    game_main.player._unhandled_input(key)
    check(game_main.player.weapon_path == final_weapon_path, "Gun Game impide cambiar a la secundaria")
    game_main.free()
    await process_frame
    if FileAccess.file_exists(path):
        DirAccess.remove_absolute(path)

func test_f6_reload() -> void:
    var main := MainScript.new()
    root.add_child(main)
    main._on_start_game("res://tests/fixtures/f6_reload.map", "res://weapons/ak12.gmdl", "A", 1, 1, [])
    var test_bot: Node = null
    for child in main.world_root.get_children():
        if child.has_method("choose_objective"):
            test_bot = child
            break
    check(test_bot != null, "F6 fixture crea un bot para probar sus objetivos")
    var old_objectives: Array = test_bot.get("objectives") if test_bot != null else []
    check(old_objectives.size() == 1 and old_objectives[0] == main.map_builder.objectives[0], "el bot recibe el objetivo al iniciar partida")
    var old_links: Array = test_bot.get("navigation_links") if test_bot != null else []
    check(old_links.size() == 1 and int(old_links[0].get("from", -1)) == 0 and int(old_links[0].get("to", -1)) == 1 and bool(old_links[0].get("jump", false)), "el bot recibe navlinks al crear la partida")
    if test_bot != null:
        test_bot.set("navigation_links", [])
    main.player.weapon.ammo = 9
    main.player.weapon.reserve_ammo = 27
    main.player.weapon.fire_mode_name = "semi"
    var event := InputEventKey.new()
    event.pressed = true
    event.keycode = KEY_F6
    main._unhandled_input(event)
    await process_frame
    var new_objectives: Array = test_bot.get("objectives") if test_bot != null else []
    var new_links: Array = test_bot.get("navigation_links") if test_bot != null else []
    check(new_objectives.size() == 1 and new_objectives[0] == main.map_builder.objectives[0] and new_objectives[0] != old_objectives[0], "F6 actualiza la referencia del bot al nuevo objetivo")
    check(new_links.size() == 1 and int(new_links[0].get("from", -1)) == 0 and int(new_links[0].get("to", -1)) == 1 and bool(new_links[0].get("jump", false)), "F6 vuelve a propagar el navlink explícito")
    check(main.player.weapon.ammo == 9, "F6 conserva munición cargada")
    check(main.player.weapon.reserve_ammo == 27, "F6 conserva reserva")
    check(main.player.weapon.fire_mode_name == "semi", "F6 conserva modo de disparo")
    for audio_player in root.find_children("*", "AudioStreamPlayer", true, false):
        audio_player.stop()
        audio_player.stream = null
        audio_player.free()
    for audio_player in root.find_children("*", "AudioStreamPlayer3D", true, false):
        audio_player.stop()
        audio_player.stream = null
        audio_player.free()
    Sounds.cache.clear()
    main.queue_free()
    await process_frame
    await process_frame
