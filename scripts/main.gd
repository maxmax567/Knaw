extends Node3D
## Arranque: menu principal (mapas, armas, equipo, bots) y partida.
## La partida vive en world_root para poder tirarla entera al volver
## al menu con la tecla M.

const PlayerScript := preload("res://scripts/player.gd")
const BotScript := preload("res://scripts/bot.gd")
const MapBuilderScript := preload("res://scripts/map_builder.gd")
const MenuScript := preload("res://scripts/menu.gd")
const Sounds := preload("res://scripts/sounds.gd")
const ProfileStoreScript := preload("res://scripts/profile_store.gd")
const LoadoutCatalog := preload("res://scripts/loadout_catalog.gd")

const BOT_NAMES := ["Vex", "Rook", "Juno", "Kade", "Mira", "Onyx", "Sable", "Talon", "Iris", "Drex", "Nova", "Havoc", "Lyra", "Cinder"]

var menu: CanvasLayer
var world_root: Node3D
var player: CharacterBody3D
var score_a := 0
var score_b := 0
var map_builder: Node3D
var environment_root: Node3D
var active_map_path := ""
var active_weapon_path := ""
var active_team := "A"
var active_bot_count := 0
var active_difficulty := 1
var active_attachments: Array = []
var active_loadout: Dictionary = {}
var active_game_mode := "classic"
var gun_game_order: Array[String] = []
var gun_game_index := 0
var gun_game_finished := false
var profile_store

func _ready() -> void:
    randomize()
    profile_store = ProfileStoreScript.new()
    profile_store.load_profile()
    show_menu()

func show_menu() -> void:
    clear_world()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    menu = MenuScript.new()
    menu.name = "Menu"
    add_child(menu)
    menu.connect("start_game", Callable(self, "_on_start_game"))

func clear_world() -> void:
    if world_root:
        world_root.queue_free()
        world_root = null
    player = null

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey:
        var key_event := event as InputEventKey
        if key_event.pressed and not key_event.echo and world_root != null:
            if key_event.keycode == KEY_M:
                show_menu()
            elif key_event.keycode == KEY_F6:
                reload_current_content()

func _on_start_game(map_path: String, weapon_path: String, team: String, bot_count: int, difficulty: int, attachments: Array = [], loadout: Dictionary = {}, game_mode: String = "classic") -> void:
    active_map_path = map_path
    active_weapon_path = weapon_path
    active_team = team
    active_bot_count = bot_count
    active_difficulty = difficulty
    active_attachments = attachments.duplicate()
    active_loadout = loadout.duplicate(true)
    active_loadout["primary_path"] = str(active_loadout.get("primary_path", weapon_path))
    active_loadout["secondary_path"] = str(active_loadout.get("secondary_path", "res://weapons/mp5.gmdl"))
    active_game_mode = "gun_game" if game_mode == "gun_game" else "classic"
    gun_game_order.clear()
    for entry in LoadoutCatalog.WEAPONS:
        gun_game_order.append(str(entry["path"]))
    gun_game_index = maxi(0, gun_game_order.find(weapon_path))
    gun_game_finished = false
    if menu:
        menu.queue_free()
        menu = null
    score_a = 0
    score_b = 0
    world_root = Node3D.new()
    world_root.name = "World"
    add_child(world_root)
    map_builder = MapBuilderScript.new()
    map_builder.name = "Map"
    world_root.add_child(map_builder)
    var info: Dictionary = map_builder.build(map_path)
    environment_root = Node3D.new()
    environment_root.name = "Environment"
    world_root.add_child(environment_root)
    build_environment(environment_root, info.get("environment", {}))
    var objectives: Array = info.get("objectives", [])
    connect_objectives(objectives)
    var spawns: Dictionary = info["spawns"]
    var waypoints: Array = info["waypoints"]
    var navigation_links: Array = info.get("navigation_links", [])
    var zones: Array = info.get("zones", [])
    var my_spawns: Array = spawns.get(team, [])
    if my_spawns.is_empty():
        my_spawns = spawns.get("B" if team == "A" else "A", [])
    if my_spawns.is_empty():
        my_spawns = [{"position": info["spawn_position"], "yaw_deg": info["spawn_yaw_deg"]}]
    if waypoints.is_empty():
        waypoints = fallback_waypoints(spawns)
    # Jugador
    player = CharacterBody3D.new()
    player.set_script(PlayerScript)
    player.name = "Player"
    var start: Dictionary = my_spawns[0]
    player.position = start["position"]
    player.rotation_degrees.y = float(start["yaw_deg"])
    player.set("team", team)
    player.set("weapon_path", weapon_path)
    player.set("weapon_attachments", attachments)
    player.set("loadout_data", active_loadout)
    player.set("gun_game_mode", active_game_mode == "gun_game")
    player.set("zones", zones)
    player.set("spawn_points", my_spawns)
    player.set("spawn_position", start["position"])
    player.set("spawn_yaw", deg_to_rad(float(start["yaw_deg"])))
    world_root.add_child(player)
    player.connect("died", Callable(self, "_on_combatant_died"))
    # Bots: mitad aliados, mitad enemigos redondeando a enemigos
    var enemy_team: String = "B" if team == "A" else "A"
    var ally_count: int = bot_count >> 1
    var enemy_count: int = bot_count - ally_count
    var combatants: Array = [player]
    var name_idx := 0
    for i in range(ally_count):
        var bot = make_bot(team, BOT_NAMES[name_idx % BOT_NAMES.size()], spawns, waypoints, difficulty, i + 1, zones, navigation_links)
        name_idx += 1
        combatants.append(bot)
    for i in range(enemy_count):
        var bot = make_bot(enemy_team, BOT_NAMES[name_idx % BOT_NAMES.size()], spawns, waypoints, difficulty, i, zones, navigation_links)
        name_idx += 1
        combatants.append(bot)
    for bot in combatants:
        if bot != player:
            bot.set("combatants", combatants)
            bot.set("objectives", objectives)
    update_score_hud()
    player.call("begin")
    var mode_label := "Gun Game local" if active_game_mode == "gun_game" else "Clásico"
    player.call("show_message", "%s · %s · Equipo %s · %d bots" % [info["name"], mode_label, team, bot_count])

func connect_objectives(objectives: Array) -> void:
    for objective in objectives:
        if is_instance_valid(objective) and objective.has_signal("score_awarded"):
            objective.score_awarded.connect(_on_objective_score)

func _on_objective_score(team: String, points: int) -> void:
    if team == "A":
        score_a += points
    elif team == "B":
        score_b += points
    update_score_hud()

func reload_current_content() -> void:
    if not is_instance_valid(world_root) or active_map_path == "":
        return
    if not FileAccess.file_exists(active_map_path):
        if player:
            player.call("show_message", "No existe el mapa %s" % active_map_path.get_file())
        return
    var old_map := map_builder
    var old_environment := environment_root
    map_builder = MapBuilderScript.new()
    map_builder.name = "Map"
    world_root.add_child(map_builder)
    var info: Dictionary = map_builder.build(active_map_path)
    environment_root = Node3D.new()
    environment_root.name = "Environment"
    world_root.add_child(environment_root)
    build_environment(environment_root, info.get("environment", {}))
    var objectives: Array = info.get("objectives", [])
    connect_objectives(objectives)
    if is_instance_valid(old_map):
        old_map.queue_free()
    if is_instance_valid(old_environment):
        old_environment.queue_free()
    var waypoints: Array = info.get("waypoints", [])
    var navigation_links: Array = info.get("navigation_links", [])
    var spawns: Dictionary = info.get("spawns", {"A": [], "B": []})
    if waypoints.is_empty():
        waypoints = fallback_waypoints(spawns)
    if is_instance_valid(player):
        player.set("zones", info.get("zones", []))
        var player_spawns: Array = spawns.get(active_team, [])
        if player_spawns.is_empty():
            player_spawns = spawns.get("B" if active_team == "A" else "A", [])
        if not player_spawns.is_empty():
            player.set("spawn_points", player_spawns)
        player.call("reload_weapon_content")
        player.call("show_message", "Mapa y contenido recargados  ·  F6")
    for child in world_root.get_children():
        if child == player or child == map_builder or child == environment_root or child == old_map or child == old_environment:
            continue
        if child.has_method("is_alive"):
            child.set("zones", info.get("zones", []))
            child.set("waypoints", waypoints)
            child.set("navigation_links", navigation_links)
            child.set("objectives", objectives)
            child.call("clear_route")
            var bot_spawns: Array = spawns.get(str(child.get("team")), [])
            if not bot_spawns.is_empty():
                child.set("spawn_points", bot_spawns)

func make_bot(bot_team: String, bot_name: String, spawns: Dictionary, waypoints: Array, difficulty: int, spawn_offset: int, zones: Array = [], navigation_links: Array = []):
    var bot = CharacterBody3D.new()
    bot.set_script(BotScript)
    bot.name = "Bot_" + bot_name
    var bot_spawns: Array = spawns.get(bot_team, [])
    if bot_spawns.is_empty():
        bot_spawns = spawns.get("A", [])
    if not bot_spawns.is_empty():
        var entry: Dictionary = bot_spawns[spawn_offset % bot_spawns.size()]
        bot.position = entry["position"]
        bot.rotation_degrees.y = float(entry["yaw_deg"])
    bot.set("zones", zones)
    bot.call("setup", bot_team, bot_name, bot_spawns, waypoints, difficulty, navigation_links)
    world_root.add_child(bot)
    bot.connect("died", Callable(self, "_on_combatant_died"))
    return bot

func fallback_waypoints(spawns: Dictionary) -> Array:
    var points: Array = []
    for team_key in spawns.keys():
        for entry in spawns[team_key]:
            points.append(entry["position"])
    if points.size() >= 2:
        var center := Vector3.ZERO
        for point in points:
            center += point
        points.append(center / float(points.size()))
    return points

func _on_combatant_died(_victim_team: String, killer_team: String, killer_name: String, victim_name: String) -> void:
    var player_kill: bool = killer_name == "Jugador" and victim_name != "Jugador"
    var earned_level := 0
    if player_kill and profile_store != null:
        profile_store.add_kill()
        earned_level = profile_store.add_xp(100)
        profile_store.save_profile()
    if player_kill and active_game_mode == "gun_game":
        advance_gun_game()
    if killer_team == "A":
        score_a += 1
    elif killer_team == "B":
        score_b += 1
    update_score_hud()
    if player and is_instance_valid(player):
        var message: String = "%s  ▸  %s" % [killer_name, victim_name]
        if player_kill:
            message += "  ·  +100 XP  ·  NIVEL %d" % earned_level
        player.call("show_message", message)
        player.call("show_killfeed", killer_name, victim_name, false)

func advance_gun_game() -> void:
    if gun_game_finished or not is_instance_valid(player):
        return
    if gun_game_index >= gun_game_order.size() - 1:
        gun_game_finished = true
        player.call("show_message", "GUN GAME COMPLETADO · %d armas" % gun_game_order.size())
        return
    gun_game_index += 1
    var next_path := gun_game_order[gun_game_index]
    if player.has_method("set_gun_game_weapon"):
        player.call("set_gun_game_weapon", next_path)
    player.call("show_message", "GUN GAME · ARMA %d/%d · %s" % [gun_game_index + 1, gun_game_order.size(), next_path.get_file()])

func update_score_hud() -> void:
    if player and is_instance_valid(player):
        player.set("score_a", score_a)
        player.set("score_b", score_b)

func build_environment(parent: Node, data: Dictionary = {}) -> void:
    # Ambiente del mapa (sky/fog/sun/ambient/music del .map); lo que el
    # mapa no declare usa los valores de siempre.
    var world_env := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = vec3_color(data.get("sky_top", Vector3(0.10, 0.28, 0.55)))
    sky_material.sky_horizon_color = vec3_color(data.get("sky_horizon", Vector3(0.62, 0.76, 0.88)))
    sky_material.ground_bottom_color = vec3_color(data.get("sky_ground", Vector3(0.08, 0.10, 0.12)))
    sky_material.ground_horizon_color = sky_material.sky_horizon_color.darkened(0.25)
    sky_material.sun_angle_max = 18.0
    sky.sky_material = sky_material
    env.sky = sky
    if data.has("ambient_color"):
        env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        env.ambient_light_color = vec3_color(data["ambient_color"])
        env.ambient_light_energy = float(data.get("ambient_energy", 0.6))
    else:
        env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
    env.tonemap_mode = Environment.TONE_MAPPER_ACES
    env.tonemap_exposure = float(data.get("tonemap_exposure", 1.0))
    env.glow_enabled = bool(data.get("glow_enabled", true))
    env.glow_intensity = float(data.get("glow_intensity", 0.55))
    env.glow_strength = float(data.get("glow_strength", 0.85))
    env.glow_bloom = float(data.get("glow_bloom", 0.08))
    env.fog_enabled = true
    env.fog_light_color = vec3_color(data.get("fog_color", Vector3(0.62, 0.72, 0.84)))
    env.fog_density = float(data.get("fog_density", 0.006))
    world_env.environment = env
    parent.add_child(world_env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = data.get("sun_rot", Vector3(-52.0, -32.0, 0.0))
    sun.light_color = vec3_color(data.get("sun_color", Vector3.ONE))
    sun.light_energy = float(data.get("sun_intensity", 1.25))
    sun.shadow_enabled = float(data.get("sun_shadow", 1.0)) > 0.5
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 140.0
    parent.add_child(sun)
    if data.has("music"):
        var stream: AudioStream = Sounds.stream_for(str(data["music"]))
        if stream:
            if stream is AudioStreamWAV:
                var wav: AudioStreamWAV = (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
                wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
                wav.loop_begin = 0
                wav.loop_end = int(wav.get_length() * float(wav.mix_rate))
                stream = wav
            elif stream is AudioStreamOggVorbis:
                var ogg: AudioStreamOggVorbis = (stream as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
                ogg.loop = true
                stream = ogg
            var music_player := AudioStreamPlayer.new()
            music_player.stream = stream
            music_player.volume_db = float(data.get("music_volume", -16.0))
            music_player.autoplay = true
            parent.add_child(music_player)

func vec3_color(value: Vector3) -> Color:
    return Color(value.x, value.y, value.z)
