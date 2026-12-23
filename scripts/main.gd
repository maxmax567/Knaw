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
var network_mode := false
var network_match_started := false
var network_config: Dictionary = {}
var pending_join_config: Dictionary = {}
var pending_join_payloads: Dictionary = {}
var network_roster: Dictionary = {}
var network_players: Dictionary = {}
var network_sync_timer := 0.0
var network_input_timer := 0.0
var network_input_sequences: Dictionary = {}
var network_session
var bot_waypoint_edge_cache: Dictionary = {}
var network_server_tick := 0
var last_received_server_tick := -1

const NETWORK_SYNC_INTERVAL := 0.05
const NETWORK_INPUT_INTERVAL := 1.0 / 30.0

func _ready() -> void:
    randomize()
    profile_store = ProfileStoreScript.new()
    profile_store.load_profile()
    network_session = get_node_or_null("/root/NetworkSession")
    _connect_network_signals()
    show_menu()

func _physics_process(delta: float) -> void:
    if not network_mode or not network_match_started or network_session == null:
        return
    if network_session.is_server():
        network_sync_timer += delta
        if network_sync_timer >= NETWORK_SYNC_INTERVAL:
            network_sync_timer = fmod(network_sync_timer, NETWORK_SYNC_INTERVAL)
            _broadcast_network_snapshot()
    elif network_session.role == "client":
        network_input_timer += delta
        if network_input_timer >= NETWORK_INPUT_INTERVAL:
            network_input_timer = fmod(network_input_timer, NETWORK_INPUT_INTERVAL)
            if is_instance_valid(player) and player.has_method("capture_network_input"):
                var input_payload: Dictionary = player.call("capture_network_input")
                network_session.send_input(input_payload)

func show_menu() -> void:
    clear_world()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    menu = MenuScript.new()
    menu.name = "Menu"
    add_child(menu)
    menu.connect("start_game", Callable(self, "_on_start_game"))
    menu.host_requested.connect(_on_network_host_requested)
    menu.join_requested.connect(_on_network_join_requested)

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
                if network_mode:
                    if player:
                        player.call("show_message", "El menú está bloqueado durante una partida de red.")
                else:
                    show_menu()
            elif key_event.keycode == KEY_F6:
                if network_mode:
                    if player:
                        player.call("show_message", "F6 está desactivado en multiplayer.")
                else:
                    reload_current_content()

func _connect_network_signals() -> void:
    if network_session == null:
        return
    if not network_session.client_connected.is_connected(_on_network_client_connected):
        network_session.client_connected.connect(_on_network_client_connected)
    if not network_session.client_connection_failed.is_connected(_on_network_connection_failed):
        network_session.client_connection_failed.connect(_on_network_connection_failed)
    if not network_session.server_disconnected.is_connected(_on_network_server_disconnected):
        network_session.server_disconnected.connect(_on_network_server_disconnected)
    if not network_session.remote_peer_connected.is_connected(_on_network_peer_connected):
        network_session.remote_peer_connected.connect(_on_network_peer_connected)
    if not network_session.remote_peer_disconnected.is_connected(_on_network_peer_disconnected):
        network_session.remote_peer_disconnected.connect(_on_network_peer_disconnected)
    if not network_session.join_requested.is_connected(_on_network_join_requested_server):
        network_session.join_requested.connect(_on_network_join_requested_server)
    if not network_session.input_received.is_connected(_on_network_input_received):
        network_session.input_received.connect(_on_network_input_received)
    if not network_session.snapshot_received.is_connected(_on_network_snapshot_received):
        network_session.snapshot_received.connect(_on_network_snapshot_received)
    if not network_session.protocol_rejected.is_connected(_on_network_protocol_rejected):
        network_session.protocol_rejected.connect(_on_network_protocol_rejected)

func _on_network_host_requested(config: Dictionary, port: int) -> void:
    if network_session == null:
        if is_instance_valid(menu):
            menu.set_network_status("Red no disponible en este contexto.")
        return
    var error: int = int(network_session.host(port))
    if error != OK:
        if is_instance_valid(menu):
            menu.set_network_status(network_session.last_error)
        return
    network_mode = true
    network_config = config.duplicate(true)
    network_config["bot_count"] = 0
    network_config["game_mode"] = "classic"
    pending_join_payloads.clear()
    network_roster.clear()
    network_players.clear()
    network_input_sequences.clear()
    _start_network_world()

func _on_network_join_requested(address: String, port: int, config: Dictionary) -> void:
    if network_session == null:
        if is_instance_valid(menu):
            menu.set_network_status("Red no disponible en este contexto.")
        return
    pending_join_config = config.duplicate(true)
    var error: int = int(network_session.join(address, port))
    if error != OK:
        if is_instance_valid(menu):
            menu.set_network_status(network_session.last_error)
        return
    if is_instance_valid(menu):
        menu.set_network_status("Conectando con %s:%d…" % [address, port])

func _on_network_client_connected() -> void:
    if pending_join_config.is_empty():
        return
    var payload := {
        "name": "Jugador",
        "config": pending_join_config,
    }
    network_session.request_join(payload)
    if is_instance_valid(menu):
        menu.set_network_status("Conectado; esperando al anfitrión…")

func _on_network_connection_failed() -> void:
    network_mode = false
    pending_join_config.clear()
    if is_instance_valid(menu):
        menu.set_network_status(network_session.last_error if network_session != null else "Conexión fallida.")

func _on_network_protocol_rejected(reason: String) -> void:
    network_mode = false
    network_match_started = false
    pending_join_config.clear()
    pending_join_payloads.clear()
    network_roster.clear()
    network_players.clear()
    clear_world()
    if not is_instance_valid(menu):
        show_menu()
    if is_instance_valid(menu):
        menu.set_network_status(reason)

func _on_network_server_disconnected() -> void:
    network_mode = false
    network_match_started = false
    network_players.clear()
    network_roster.clear()
    pending_join_payloads.clear()
    pending_join_config.clear()
    clear_world()
    show_menu()

func _on_network_peer_connected(peer_id: int) -> void:
    if network_session != null and network_session.is_server() and peer_id > 1:
        pending_join_payloads[peer_id] = {}

func _on_network_peer_disconnected(peer_id: int) -> void:
    if network_session == null or not network_session.is_server():
        return
    pending_join_payloads.erase(peer_id)
    network_input_sequences.erase(peer_id)
    network_roster.erase(peer_id)
    if network_players.has(peer_id):
        var disconnected_player = network_players[peer_id]
        if is_instance_valid(disconnected_player):
            disconnected_player.queue_free()
        network_players.erase(peer_id)
    if network_match_started:
        for connected_peer in multiplayer.get_peers():
            rpc_id(connected_peer, "_rpc_despawn_network_player", peer_id)

func _on_network_join_requested_server(peer_id: int, payload: Dictionary) -> void:
    if network_session == null or not network_session.is_server() or peer_id <= 1:
        return
    pending_join_payloads[peer_id] = payload.duplicate(true)
    if network_match_started:
        _accept_network_player(peer_id, payload)

func _on_network_input_received(peer_id: int, payload: Dictionary) -> void:
    if network_session == null or not network_session.is_server() or not network_players.has(peer_id):
        return
    if payload.size() > 8 or typeof(payload.get("seq", null)) != TYPE_INT:
        return
    var sequence := int(payload.get("seq", -1))
    if sequence < 0 or sequence <= int(network_input_sequences.get(peer_id, -1)):
        return
    var player_node = network_players[peer_id]
    if not is_instance_valid(player_node) or not player_node.has_method("apply_authoritative_input"):
        return
    network_input_sequences[peer_id] = sequence
    player_node.call("apply_authoritative_input", payload)

func _broadcast_network_snapshot() -> void:
    if network_session == null or not network_session.is_server():
        return
    var states: Array = []
    for peer_value in network_players.keys():
        var peer_id := int(peer_value)
        var player_node = network_players[peer_id]
        if is_instance_valid(player_node) and player_node.has_method("make_network_snapshot"):
            states.append(player_node.call("make_network_snapshot"))
    network_server_tick += 1
    network_session.send_snapshot({
        "tick": network_server_tick,
        "score_a": score_a,
        "score_b": score_b,
        "players": states,
    })

func _on_network_snapshot_received(snapshot: Dictionary) -> void:
    if network_session == null or not network_session.is_client() or not network_mode or snapshot.size() > 8:
        return
    var tick_value: Variant = snapshot.get("tick", null)
    var score_a_value: Variant = snapshot.get("score_a", null)
    var score_b_value: Variant = snapshot.get("score_b", null)
    var states_value: Variant = snapshot.get("players", null)
    if typeof(tick_value) != TYPE_INT or typeof(score_a_value) != TYPE_INT or typeof(score_b_value) != TYPE_INT:
        return
    if int(tick_value) <= last_received_server_tick or int(score_a_value) < 0 or int(score_b_value) < 0:
        return
    if not (states_value is Array) or states_value.size() > 4:
        return
    last_received_server_tick = int(tick_value)
    score_a = int(score_a_value)
    score_b = int(score_b_value)
    update_score_hud()
    var seen_peers: Dictionary = {}
    for state_value in states_value:
        if not (state_value is Dictionary) or state_value.size() > 24:
            continue
        var peer_value: Variant = state_value.get("peer_id", null)
        if typeof(peer_value) != TYPE_INT:
            continue
        var peer_id := int(peer_value)
        if peer_id <= 0 or seen_peers.has(peer_id) or not network_players.has(peer_id):
            continue
        seen_peers[peer_id] = true
        var player_node = network_players[peer_id]
        if is_instance_valid(player_node) and player_node.has_method("apply_network_snapshot"):
            player_node.call("apply_network_snapshot", state_value)

func _start_network_world() -> void:
    if network_config.is_empty():
        return
    network_sync_timer = 0.0
    network_input_timer = 0.0
    network_server_tick = 0
    last_received_server_tick = -1
    active_map_path = str(network_config.get("map_path", ""))
    if not active_map_path.begins_with("res://maps/") or active_map_path.contains("..") or not FileAccess.file_exists(active_map_path) or active_map_path.get_extension().to_lower() not in ["map", "tscn", "scn"]:
        network_mode = false
        if network_session != null:
            network_session.stop()
        if is_instance_valid(menu):
            menu.set_network_status("El anfitrión seleccionó un mapa inválido.")
        return
    active_weapon_path = _safe_network_weapon_path(str(network_config.get("weapon_path", "")))
    active_team = "B" if str(network_config.get("team", "A")) == "B" else "A"
    active_bot_count = 0
    active_difficulty = 1
    active_attachments = _safe_network_attachments(network_config.get("attachments", []))
    active_loadout = network_config.get("loadout", {}).duplicate(true)
    active_loadout["primary_path"] = active_weapon_path
    active_game_mode = "classic"
    if menu:
        menu.queue_free()
        menu = null
    clear_world()
    score_a = 0
    score_b = 0
    world_root = Node3D.new()
    world_root.name = "World"
    add_child(world_root)
    map_builder = MapBuilderScript.new()
    map_builder.name = "Map"
    world_root.add_child(map_builder)
    var info: Dictionary = map_builder.build(active_map_path)
    environment_root = Node3D.new()
    environment_root.name = "Environment"
    world_root.add_child(environment_root)
    build_environment(environment_root, info.get("environment", {}))
    connect_objectives(info.get("objectives", []))
    network_match_started = true
    if network_session != null and network_session.is_server():
        var host_payload := {"name": "Anfitrión", "config": network_config}
        var host_record := _make_network_player_record(1, host_payload)
        network_roster[1] = host_record
        _spawn_network_player(host_record)
        var waiting_peers: Array = pending_join_payloads.keys()
        for waiting_peer in waiting_peers:
            var waiting_payload: Dictionary = pending_join_payloads[waiting_peer]
            if not waiting_payload.is_empty():
                _accept_network_player(int(waiting_peer), waiting_payload)
    else:
        for record_value in network_roster.values():
            if record_value is Dictionary:
                _spawn_network_player(record_value)

func _safe_network_weapon_path(path: String) -> String:
    var clean := path.strip_edges().replace("\\", "/")
    if clean.begins_with("res://weapons/") and not clean.contains("..") and FileAccess.file_exists(clean) and (clean.ends_with(".gmdl") or clean.ends_with(".gmcl")):
        return clean
    return "res://weapons/ak12.gmdl"

func _safe_network_attachments(value: Variant) -> Array:
    var result: Array = []
    if not (value is Array):
        return result
    for item in value:
        var path := str(item).strip_edges().replace("\\", "/")
        if path.begins_with("res://weapons/attachments/") and not path.contains("..") and FileAccess.file_exists(path) and path.ends_with(".gmat"):
            result.append(path)
    return result

func _make_network_player_record(peer_id: int, payload: Dictionary) -> Dictionary:
    var client_config: Dictionary = payload.get("config", {}) if payload.get("config", {}) is Dictionary else {}
    var weapon_path := _safe_network_weapon_path(str(client_config.get("weapon_path", active_weapon_path)))
    var attachments := _safe_network_attachments(client_config.get("attachments", []))
    var loadout: Dictionary = client_config.get("loadout", {}).duplicate(true) if client_config.get("loadout", {}) is Dictionary else {}
    loadout["primary_path"] = weapon_path
    loadout["secondary_path"] = _safe_network_weapon_path(str(loadout.get("secondary_path", "res://weapons/mp5.gmdl")))
    loadout["secondary_accessories"] = _safe_network_attachments(loadout.get("secondary_accessories", []))
    var team := active_team
    if peer_id != 1:
        var team_a_count := 0
        var team_b_count := 0
        for existing in network_roster.values():
            if str(existing.get("team", "")) == "A":
                team_a_count += 1
            elif str(existing.get("team", "")) == "B":
                team_b_count += 1
        if team_a_count > team_b_count:
            team = "B"
        elif team_b_count > team_a_count:
            team = "A"
    var spawn_list: Array = map_builder.spawns.get(team, [])
    if spawn_list.is_empty():
        spawn_list = map_builder.spawns.get("B" if team == "A" else "A", [])
    var spawn_index := 0
    for existing in network_roster.values():
        if str(existing.get("team", "")) == team:
            spawn_index += 1
    var spawn_position: Vector3 = map_builder.get("spawn_position")
    var yaw_deg: float = float(map_builder.get("spawn_yaw_deg"))
    if not spawn_list.is_empty():
        var other_team := "B" if team == "A" else "A"
        var threat_positions := _living_opponent_positions(network_players.values(), team)
        if threat_positions.is_empty():
            threat_positions = _spawn_positions(map_builder.spawns.get(other_team, []))
        var spawn := BotScript.select_safe_spawn(spawn_list, threat_positions, spawn_index)
        if spawn.is_empty():
            spawn = spawn_list[spawn_index % spawn_list.size()]
        if not spawn.is_empty():
            spawn_position = spawn.get("position", spawn_position)
            yaw_deg = float(spawn.get("yaw_deg", yaw_deg))
    var display_name := str(payload.get("name", "Jugador %d" % peer_id)).strip_edges()
    if display_name.is_empty() or display_name.length() > 20:
        display_name = "Jugador %d" % peer_id
    return {
        "peer_id": peer_id,
        "display_name": display_name,
        "team": team,
        "weapon_path": weapon_path,
        "attachments": attachments,
        "loadout": loadout,
        "position": spawn_position,
        "yaw_deg": yaw_deg,
    }

func _accept_network_player(peer_id: int, payload: Dictionary) -> void:
    if network_session == null or not network_session.is_server() or not network_match_started or peer_id <= 1 or network_roster.has(peer_id):
        return
    var record := _make_network_player_record(peer_id, payload)
    network_roster[peer_id] = record
    _spawn_network_player(record)
    for connected_peer in multiplayer.get_peers():
        if connected_peer != peer_id:
            rpc_id(connected_peer, "_rpc_spawn_network_player", record)
    rpc_id(peer_id, "_rpc_start_network_match", network_config, _network_roster_array())

func _network_roster_array() -> Array:
    var result: Array = []
    for record in network_roster.values():
        result.append(record.duplicate(true))
    return result

func _spawn_network_player(record: Dictionary) -> void:
    if not is_instance_valid(world_root):
        return
    var peer_id := int(record.get("peer_id", -1))
    if peer_id <= 0 or network_players.has(peer_id):
        return
    var network_player := CharacterBody3D.new()
    network_player.set_script(PlayerScript)
    network_player.name = "P_%d" % peer_id
    network_player.set("networked", true)
    network_player.set("network_peer_id", peer_id)
    network_player.set("display_name", str(record.get("display_name", "Jugador %d" % peer_id)))
    var local_player := peer_id == multiplayer.get_unique_id()
    network_player.set("is_local_player", local_player)
    network_player.set("network_authority", network_session != null and network_session.is_server())
    network_player.set("network_input_authority", network_session != null and network_session.is_server() and peer_id != 1)
    network_player.set("network_replica", network_session != null and not network_session.is_server() and not local_player)
    network_player.set("team", str(record.get("team", "A")))
    network_player.set("weapon_path", str(record.get("weapon_path", active_weapon_path)))
    network_player.set("weapon_attachments", record.get("attachments", []))
    network_player.set("loadout_data", record.get("loadout", {}).duplicate(true))
    network_player.position = record.get("position", Vector3.ZERO)
    network_player.rotation_degrees.y = float(record.get("yaw_deg", 0.0))
    network_player.set("spawn_position", record.get("position", Vector3.ZERO))
    network_player.set("spawn_yaw", deg_to_rad(float(record.get("yaw_deg", 0.0))))
    world_root.add_child(network_player)
    network_players[peer_id] = network_player
    network_player.connect("died", Callable(self, "_on_combatant_died"))
    if peer_id == multiplayer.get_unique_id():
        player = network_player
        network_player.call("begin")
    elif network_session != null and network_session.is_server():
        network_player.set("started", true)
    network_player.set("score_a", score_a)
    network_player.set("score_b", score_b)

@rpc("authority", "call_remote", "reliable")
func _rpc_start_network_match(config: Dictionary, roster: Array) -> void:
    if network_session == null or not network_session.is_client():
        return
    network_mode = true
    network_config = config.duplicate(true)
    last_received_server_tick = -1
    network_roster.clear()
    network_players.clear()
    for record_value in roster:
        if record_value is Dictionary:
            network_roster[int(record_value.get("peer_id", -1))] = record_value.duplicate(true)
    _start_network_world()

@rpc("authority", "call_remote", "reliable")
func _rpc_spawn_network_player(record: Dictionary) -> void:
    var peer_id := int(record.get("peer_id", -1))
    if peer_id <= 0:
        return
    network_roster[peer_id] = record.duplicate(true)
    _spawn_network_player(record)

@rpc("authority", "call_remote", "reliable")
func _rpc_despawn_network_player(peer_id: int) -> void:
    network_roster.erase(peer_id)
    if network_players.has(peer_id):
        var old_player = network_players[peer_id]
        if is_instance_valid(old_player):
            old_player.queue_free()
        network_players.erase(peer_id)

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
    bot_waypoint_edge_cache.clear()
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
    var enemy_team: String = "B" if team == "A" else "A"
    var enemy_spawn_positions := _spawn_positions(spawns.get(enemy_team, []))
    var my_spawns: Array = spawns.get(team, [])
    if my_spawns.is_empty():
        my_spawns = spawns.get(enemy_team, [])
    if my_spawns.is_empty():
        my_spawns = [{"position": info["spawn_position"], "yaw_deg": info["spawn_yaw_deg"]}]
    var start := BotScript.select_safe_spawn(my_spawns, enemy_spawn_positions, 0)
    if start.is_empty():
        start = my_spawns[0]
    if waypoints.is_empty():
        waypoints = fallback_waypoints(spawns)
    # Jugador
    player = CharacterBody3D.new()
    player.set_script(PlayerScript)
    player.name = "Player"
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
    var ally_count: int = bot_count >> 1
    var enemy_count: int = bot_count - ally_count
    var combatants: Array = [player]
    var name_idx := 0
    for i in range(ally_count):
        var ally_threats := _living_opponent_positions(combatants, team)
        if ally_threats.is_empty():
            ally_threats = enemy_spawn_positions
        var bot = make_bot(team, BOT_NAMES[name_idx % BOT_NAMES.size()], spawns, waypoints, difficulty, i + 1, zones, navigation_links, bot_waypoint_edge_cache, ally_threats)
        name_idx += 1
        combatants.append(bot)
    for i in range(enemy_count):
        var enemy_threats := _living_opponent_positions(combatants, enemy_team)
        if enemy_threats.is_empty():
            enemy_threats = _spawn_positions(spawns.get(team, []))
        var bot = make_bot(enemy_team, BOT_NAMES[name_idx % BOT_NAMES.size()], spawns, waypoints, difficulty, i, zones, navigation_links, bot_waypoint_edge_cache, enemy_threats)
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
    bot_waypoint_edge_cache.clear()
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

func make_bot(bot_team: String, bot_name: String, spawns: Dictionary, waypoints: Array, difficulty: int, spawn_offset: int, zones: Array = [], navigation_links: Array = [], edge_cache: Dictionary = {}, threat_positions: Array = []):
    var bot = CharacterBody3D.new()
    bot.set_script(BotScript)
    bot.name = "Bot_" + bot_name
    var bot_spawns: Array = spawns.get(bot_team, [])
    if bot_spawns.is_empty():
        bot_spawns = spawns.get("A", [])
    if not bot_spawns.is_empty():
        var entry := BotScript.select_safe_spawn(bot_spawns, threat_positions, spawn_offset)
        if entry.is_empty():
            entry = bot_spawns[spawn_offset % bot_spawns.size()]
        bot.position = entry["position"]
        bot.rotation_degrees.y = float(entry.get("yaw_deg", 0.0))
    bot.set("zones", zones)
    bot.call("setup", bot_team, bot_name, bot_spawns, waypoints, difficulty, navigation_links, edge_cache)
    world_root.add_child(bot)
    bot.connect("died", Callable(self, "_on_combatant_died"))
    return bot

func _spawn_positions(entries: Array) -> Array:
    var positions: Array = []
    for entry in entries:
        if not (entry is Dictionary):
            continue
        var position_value: Variant = entry.get("position", null)
        if position_value is Vector3:
            positions.append(position_value)
    return positions

func _living_opponent_positions(combatants: Array, own_team: String) -> Array:
    var positions: Array = []
    for combatant in combatants:
        if not is_instance_valid(combatant) or not (combatant is Node3D):
            continue
        if str(combatant.get("team")) == own_team or bool(combatant.get("dead")):
            continue
        positions.append((combatant as Node3D).global_position)
    return positions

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
    var player_kill: bool = not network_mode and killer_name == "Jugador" and victim_name != "Jugador"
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
    if network_mode and network_session != null and network_session.is_server():
        rpc("_rpc_kill_event", killer_name, victim_name, score_a, score_b)

@rpc("authority", "call_remote", "reliable")
func _rpc_kill_event(killer_name: String, victim_name: String, new_score_a: int, new_score_b: int) -> void:
    if network_session == null or not network_session.is_client():
        return
    score_a = new_score_a
    score_b = new_score_b
    update_score_hud()
    if is_instance_valid(player):
        player.call("show_message", "%s  ▸  %s" % [killer_name, victim_name])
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
    if bool(data.get("scene_has_world_environment", false)):
        return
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
